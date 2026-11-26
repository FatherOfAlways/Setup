# zsh-histlist — PSReadLine-style (ListView) history list for zsh
#
# As you type, shows history entries containing what you typed under the
# prompt, with the matched part highlighted. ↑/↓ select an entry.
# Optional: only commands whose last run succeeded; rank by frequency.
#
# Requirements: zsh 5.9+
# Load order:  after zsh-autosuggestions and zsh-history-substring-search,
#              before zsh-syntax-highlighting.

(( ${+_HISTLIST_LOADED} )) && return
typeset -g _HISTLIST_LOADED=1

zmodload zsh/parameter
zmodload -F zsh/stat b:zstat 2>/dev/null
autoload -Uz add-zle-hook-widget add-zsh-hook

# ==== Settings (set before sourcing to override) ============================
: ${HISTLIST_MAX:=8}                             # rows visible at once
: ${HISTLIST_MAX_RESULTS:=100}                   # results you can scroll through
: ${HISTLIST_COUNTER:=auto}                      # [n/total] line below the list: auto (when scrollable) | always | never
: ${HISTLIST_COUNTER_STYLE:='fg=cyan'}           # the [n/total] counter
: ${HISTLIST_KEYTIMEOUT=10}                      # how long zsh waits after Esc (1/100 s; zsh default 40, '' = leave alone)
: ${HISTLIST_MIN:=1}                             # start after this many chars
: ${HISTLIST_STYLE:='fg=8'}                      # list rows (subdued)
: ${HISTLIST_MATCH_STYLE:='fg=yellow,bold'}      # the part you typed
: ${HISTLIST_SELECTED_STYLE='fg=default,bg=236'} # selected row (whole width); '' = only the '>' marks it
: ${HISTLIST_SHOW_TIME:=1}                       # show when each entry was last run
: ${HISTLIST_TIME_FORMAT:='%Y-%m-%d %H:%M'}      # strftime format
: ${HISTLIST_TIME_STYLE:='fg=8'}
: ${HISTLIST_WIDTH:=75}                          # max row width, % of the terminal
# Enter on a selected row: 0 = put it on the line and close the list (like Tab)
#                          1 = run it straight away
: ${HISTLIST_ENTER_RUNS:=0}

# Only list commands whose last run succeeded
: ${HISTLIST_SUCCESS_ONLY:=1}
# Commands with no recorded result (e.g. from before the plugin was installed):
# 1 = list them, 0 = hide them until they've succeeded once
: ${HISTLIST_SHOW_UNKNOWN:=1}
# Exit statuses that count as success (130 = stopped with Ctrl-C)
(( ${+HISTLIST_OK_STATUS} )) || typeset -ga HISTLIST_OK_STATUS=( 0 130 )

# Rank by how often and how recently you ran a command (0 = most recent first)
: ${HISTLIST_RANK_FREQUENCY:=1}
: ${HISTLIST_RANK_HALFLIFE:=50}                  # a run's weight halves every N commands
: ${HISTLIST_RANK_POOL:=300}                     # most recent matches considered for ranking

# Run log used by both features above (status<TAB>command, one line per run)
: ${HISTLIST_LOG:=${XDG_DATA_HOME:-$HOME/.local/share}/zsh-histlist/runs}
: ${HISTLIST_LOG_MAX:=5000}                      # keep this many runs (trimmed at 2x)

# After completion (or Tab/Enter/Esc on the list) the list stays hidden until
# one of these edits the line. Completion moving through its menu doesn't count.
(( ${+HISTLIST_EDIT_WIDGETS} )) || typeset -ga HISTLIST_EDIT_WIDGETS=(
  'self-insert*' '*delete-char*' '*kill*' 'yank*' 'bracketed-paste*'
  'undo' 'redo' 'transpose-*' '*-case-word' 'capitalize-word' 'quoted-insert'
)
# Hide the list while these widgets run (zsh's completion menu etc.)
(( ${+HISTLIST_HIDE_WIDGETS} )) || typeset -ga HISTLIST_HIDE_WIDGETS=(
  '*complete*' 'menu-select' 'list-choices' 'fzf-*'
)

# ==== State =================================================================
typeset -ga _histlist_items=() _histlist_events=()
typeset -gA _histlist_tscache=()
typeset -g  _histlist_tmp=${TMPDIR:-/tmp}/zsh-histlist.$$.$RANDOM
typeset -gi _histlist_sel=0 _histlist_off=0 _histlist_hss=0 _histlist_comp=0 _histlist_top=1
typeset -gi _histlist_clearlist=0 _histlist_compran=0
typeset -g  _histlist_query='' _histlist_selbuf='' _histlist_hssbuf=''
typeset -g  _histlist_compbuf='' _histlist_suffix=''
typeset -gA _histlist_status=() _histlist_score=()
typeset -gi _histlist_runs=0
typeset -g  _histlist_log_stamp='' _histlist_lastcmd=''

# ==== Run log: exit status + frequency ======================================
_histlist_log_enabled() { (( HISTLIST_SUCCESS_ONLY || HISTLIST_RANK_FREQUENCY )) }

_histlist_stamp() {
  local -A st
  zstat -H st -- "$HISTLIST_LOG" 2>/dev/null || { REPLY=''; return }
  REPLY="${st[mtime]}:${st[size]}"
}

# Read runs added to the log since last time (by any shell)
_histlist_log_sync() {
  emulate -L zsh -o extendedglob
  _histlist_stamp
  [[ $REPLY == "$_histlist_log_stamp" ]] && return
  _histlist_log_stamp=$REPLY
  local -a lines
  [[ -r $HISTLIST_LOG ]] && lines=( "${(@f)$(<$HISTLIST_LOG)}" )
  if (( $#lines < _histlist_runs )); then        # trimmed by another shell
    _histlist_status=() _histlist_score=() _histlist_runs=0
  fi
  local -i i
  local l c
  for (( i = _histlist_runs + 1; i <= $#lines; i++ )); do
    l=${lines[i]}
    [[ $l == [0-9]##$'\t'?* ]] || continue
    c=${l#*$'\t'}
    _histlist_status[$c]=${l%%$'\t'*}
    # Each run adds 2^(i/halflife): later runs weigh more
    _histlist_score[$c]=$(( ${_histlist_score[$c]:-0} + 2.0 ** (i / (1.0 * HISTLIST_RANK_HALFLIFE)) ))
  done
  _histlist_runs=$#lines
  if (( $#lines > 2 * HISTLIST_LOG_MAX )); then  # trim to the newest runs
    local tmp=$HISTLIST_LOG.tmp.$$
    print -rl -- "${(@)lines[-HISTLIST_LOG_MAX,-1]}" >| $tmp && mv -f -- $tmp $HISTLIST_LOG
    _histlist_status=() _histlist_score=() _histlist_runs=0 _histlist_log_stamp=''
    _histlist_log_sync
  fi
}

_histlist_preexec() { _histlist_lastcmd=$1 }

_histlist_precmd() {
  local -i rc=$?
  local cmd=$_histlist_lastcmd
  _histlist_lastcmd=''
  _histlist_log_enabled || return 0
  if [[ -n $cmd && $cmd != *$'\n'* ]]; then
    [[ -d ${HISTLIST_LOG:h} ]] || mkdir -p -- ${HISTLIST_LOG:h}
    print -r -- "$rc"$'\t'"$cmd" >> $HISTLIST_LOG
  fi
  _histlist_log_sync
  return 0
}

# Is $1 allowed in the list?
_histlist_ok() {
  (( HISTLIST_SUCCESS_ONLY )) || return 0
  (( ${+_histlist_status[$1]} )) || return $(( ! HISTLIST_SHOW_UNKNOWN ))
  (( ${HISTLIST_OK_STATUS[(Ie)${_histlist_status[$1]}]} ))
}

# ==== Search & render =======================================================
# Remove our rows and colours. The rows text is remembered until it has
# actually been removed: zsh-autosuggestions sometimes puts an old copy of
# POSTDISPLAY back, and that copy must still be recognised as ours.
_histlist_strip() {
  if [[ -n $_histlist_suffix && $POSTDISPLAY == *"$_histlist_suffix" ]]; then
    POSTDISPLAY=${POSTDISPLAY%"$_histlist_suffix"}
    _histlist_suffix=''
  fi
  region_highlight=( ${region_highlight:#*memo=histlist} )
}

_histlist_invalidate() {
  _histlist_items=() _histlist_events=()
  _histlist_sel=0
  _histlist_top=1
  _histlist_query=$'\0'
}

# Fill _histlist_items with history entries containing $BUFFER
_histlist_search() {
  emulate -L zsh -o extendedglob
  _histlist_items=()
  _histlist_query=$BUFFER
  (( ${#BUFFER} < HISTLIST_MIN )) && return
  [[ $BUFFER == *$'\n'* ]] && return

  local pat="(#i)*${(b)BUFFER}*" k line
  local -i rank=$HISTLIST_RANK_FREQUENCY j=0 si
  local -i limit=$(( rank ? (HISTLIST_RANK_POOL > HISTLIST_MAX_RESULTS ? HISTLIST_RANK_POOL : HISTLIST_MAX_RESULTS) : HISTLIST_MAX_RESULTS ))
  local -A seen
  local -a cand
  local -E norm=$(( 2.0 ** (-_histlist_runs / (1.0 * HISTLIST_RANK_HALFLIFE)) ))

  for k in ${(On)${(k)history[(R)$pat]}}; do   # newest first
    line=${history[$k]}
    [[ $line == *$'\n'* || $line == "$_histlist_query" ]] && continue
    (( ${+seen[$line]} )) && continue
    seen[$line]=1
    _histlist_ok "$line" || continue
    if (( rank )); then
      (( si = ${_histlist_score[$line]:-0} * norm * 1e6, j++ ))
      # sort key: score (desc), then recency
      cand+=( "${(l:15::0:)si}${(l:8::0:)$(( 99999999 - j ))}"$'\t'"$k"$'\t'"$line" )
    else
      cand+=( $'\t'"$k"$'\t'"$line" )
    fi
    (( $#cand >= limit )) && break
  done
  (( rank )) && cand=( ${(O)cand} )
  local c
  _histlist_events=()
  for c in ${cand[1,HISTLIST_MAX_RESULTS]}; do
    c=${c#*$'\t'}
    _histlist_events+=( ${c%%$'\t'*} )
    _histlist_items+=( "${c#*$'\t'}" )
  done
  _histlist_top=1
}

# ==== Timestamps ============================================================
# zsh doesn't allow `fc` while the line is being edited, so the run times are
# read between commands (before each prompt): the whole history once, then
# only events added since (by this or another shell).
zmodload -F zsh/datetime b:strftime 2>/dev/null
typeset -gA _histlist_epoch=()
typeset -gi _histlist_epoch_last=0

_histlist_time_sync() {
  (( HISTLIST_SHOW_TIME )) || return 0
  emulate -L zsh -o extendedglob
  local -i first=$(( _histlist_epoch_last + 1 ))
  fc -l -t '%s' $first >| $_histlist_tmp 2>/dev/null || return 0
  local l
  for l in "${(@f)$(<$_histlist_tmp)}"; do
    # "  123  1700000000  command"
    [[ $l == (#b)[[:space:]]#(<->)[*]#[[:space:]]##(<->)[[:space:]]* ]] || continue
    _histlist_epoch[$match[1]]=$match[2]
    (( match[1] > _histlist_epoch_last )) && _histlist_epoch_last=$match[1]
  done
  return 0
}

# Formatted run time of history event $1 (REPLY; '' if unknown)
_histlist_time() {
  REPLY=${_histlist_tscache[$1]-}
  [[ -n $REPLY ]] && return
  local e=${_histlist_epoch[$1]-}
  [[ -n $e ]] || { REPLY=''; return }
  strftime -s REPLY "$HISTLIST_TIME_FORMAT" $e
  _histlist_tscache[$1]=$REPLY
}

_histlist_render() {
  emulate -L zsh
  (( $#_histlist_items )) || return
  _histlist_suffix=''
  local needle=${_histlist_query:l} shown rest before match base ts line row
  local -i i pos start idx width n=$#_histlist_items last cols tw=0 pad
  local -a hl
  (( cols = COLUMNS - 1 ))                     # the whole row, minus the last column (avoids wrapping)
  (( last = _histlist_top + HISTLIST_MAX - 1, last > n && (last = n) ))

  # Timestamps for the visible rows
  local -a stamps
  if (( HISTLIST_SHOW_TIME )); then
    for (( i = _histlist_top; i <= last; i++ )); do
      _histlist_time ${_histlist_events[i]}
      stamps+=( "$REPLY" )
      (( $#REPLY > tw )) && tw=$#REPLY
    done
  fi

  # Command text: ~HISTLIST_WIDTH % of the terminal, and always leave room for the time
  (( width = COLUMNS * HISTLIST_WIDTH / 100 - 3 ))
  (( tw && width > cols - 3 - 2 - tw && (width = cols - 3 - 2 - tw) ))
  if (( width < 20 )); then                    # too narrow: drop the timestamps
    tw=0 stamps=()
    (( width = cols - 3, width < 10 && (width = 10) ))
  fi

  pos=$(( $#BUFFER + $#POSTDISPLAY + 1 ))
  for (( i = _histlist_top; i <= last; i++ )); do
    shown=${_histlist_items[i]}
    (( $#shown > width )) && shown="${shown[1,width-3]}..."
    ts=${stamps[i - _histlist_top + 1]-}
    start=$(( pos + 3 ))
    if (( i == _histlist_sel )); then
      row=' > '
      base=${HISTLIST_SELECTED_STYLE:-$HISTLIST_STYLE}
      match=${HISTLIST_SELECTED_STYLE:+$HISTLIST_SELECTED_STYLE,}$HISTLIST_MATCH_STYLE
    else
      row='   '
      base=$HISTLIST_STYLE
      match=$HISTLIST_MATCH_STYLE
    fi
    row+=$shown
    if (( tw )); then                           # timestamp right-aligned at the edge
      (( pad = cols - $#row - $#ts, pad < 1 && (pad = 1) ))
      row+=${(l:pad:: :)}$ts
    fi
    # Selected row: background across the whole row
    if (( i == _histlist_sel )) && [[ -n $HISTLIST_SELECTED_STYLE ]]; then
      hl+=( "$pos $(( pos + $#row )) $HISTLIST_SELECTED_STYLE memo=histlist" )
      hl+=( "$(( pos + 1 )) $(( pos + 2 )) $match memo=histlist" )          # '>'
    else
      hl+=( "$start $(( start + $#shown )) $base memo=histlist" )
      (( i == _histlist_sel )) && hl+=( "$(( pos + 1 )) $(( pos + 2 )) $match memo=histlist" )
    fi
    if [[ -n $ts ]]; then
      local tstyle=$HISTLIST_TIME_STYLE
      # On the selected row the time is shown like the rest of the row, not dimmed
      (( i == _histlist_sel )) && [[ -n $HISTLIST_SELECTED_STYLE ]] && tstyle=$HISTLIST_SELECTED_STYLE
      hl+=( "$(( pos + $#row - $#ts )) $(( pos + $#row )) $tstyle memo=histlist" )
    fi
    if [[ -n $needle && $needle != $'\0' ]]; then
      rest=${shown:l}
      idx=0
      while :; do
        before=${rest%%${(b)needle}*}
        [[ $before == "$rest" ]] && break
        idx+=$#before
        hl+=( "$(( start + idx )) $(( start + idx + $#needle )) $match memo=histlist" )
        idx+=$#needle
        rest=${rest[$(( $#before + $#needle + 1 )),-1]}
      done
    fi
    _histlist_suffix+=$'\n'"$row"
    pos+=$(( $#row + 1 ))
  done

  # Counter below the results
  if [[ $HISTLIST_COUNTER == always ]] || { [[ $HISTLIST_COUNTER == auto ]] && (( n > HISTLIST_MAX )) }; then
    line="[${${_histlist_sel:#0}:--}/$n]"
    hl+=( "$(( pos + 3 )) $(( pos + 3 + $#line )) $HISTLIST_COUNTER_STYLE memo=histlist" )
    _histlist_suffix+=$'\n'"   $line"
  fi

  POSTDISPLAY+=$_histlist_suffix
  region_highlight+=( $hl )
}

# Was the line just changed by you typing/deleting (not by completion)?
_histlist_is_edit() {
  local w=$WIDGET p
  # Called from the redraw hook: look at the widget that just ran instead
  [[ $w == (_histlist_update|zle-line-pre-redraw) ]] && w=$LASTWIDGET
  for p in $HISTLIST_EDIT_WIDGETS; do
    [[ $w == ${~p} ]] && return 0
  done
  return 1
}

_histlist_should_hide() {
  local p
  for p in $HISTLIST_HIDE_WIDGETS; do
    [[ $WIDGET == ${~p} ]] && return 0
  done
  return 1
}

_histlist_update() {
  (( ${+compstate} )) && return 0      # inside completion: leave the line alone
  { _histlist_update_inner } always { _histlist_tab_sync; _histlist_hook_completion }
}
_histlist_update_inner() {
  _histlist_strip
  (( _histlist_off )) && return
  if _histlist_should_hide; then                # completion running: hide
    _histlist_comp=1 _histlist_compbuf=$BUFFER _histlist_compran=1
    _histlist_invalidate
    return
  fi
  if (( _histlist_comp )); then                 # hidden (completion / accepted): until you edit
    if ! _histlist_is_edit; then
      _histlist_invalidate
      return
    fi
    _histlist_comp=0
    # After completion its own list may still be on screen: clear it
    (( _histlist_compran )) && _histlist_clearlist=1
    _histlist_compran=0
  fi
  if (( _histlist_hss )); then                  # walking history with ↑/↓: no list
    if [[ $BUFFER == "$_histlist_hssbuf" ]]; then
      _histlist_invalidate
      return
    fi
    _histlist_hss=0
  fi
  if ! (( _histlist_sel )) || [[ $BUFFER != "$_histlist_selbuf" ]]; then
    _histlist_sel=0                             # you edited the line: new search
    [[ $BUFFER == "$_histlist_query" ]] || _histlist_search
  fi
  _histlist_render
  if (( _histlist_clearlist )) && [[ $WIDGET != _histlist_update ]]; then
    _histlist_clearlist=0
    zle -R -c                                   # drop the old completion listing
  fi
}

# ==== ↑/↓ ===================================================================
_histlist_move() {
  local -i n=$#_histlist_items
  (( n )) || return 1
  if (( _histlist_sel == 0 )); then
    (( _histlist_sel = $1 > 0 ? 1 : n ))
  else
    (( _histlist_sel += $1 ))
    if (( _histlist_sel < 1 || _histlist_sel > n )); then _histlist_sel=0; fi
  fi
  if (( _histlist_sel == 0 )); then
    _histlist_top=1
  elif (( _histlist_sel < _histlist_top )); then
    _histlist_top=$_histlist_sel
  elif (( _histlist_sel >= _histlist_top + HISTLIST_MAX )); then
    _histlist_top=$(( _histlist_sel - HISTLIST_MAX + 1 ))
  fi
  if (( _histlist_sel )); then
    BUFFER=${_histlist_items[_histlist_sel]}
  else
    BUFFER=$_histlist_query                     # back to what you typed
  fi
  _histlist_selbuf=$BUFFER
  CURSOR=$#BUFFER
  _histlist_tab_sync
}

_histlist_up() {
  _histlist_move -1 && return
  if (( ${+widgets[history-substring-search-up]} )); then
    zle history-substring-search-up
  else
    zle .up-line-or-history
  fi
  _histlist_hss=1 _histlist_hssbuf=$BUFFER
  _histlist_accept                              # walking history: no list until you edit
}
_histlist_down() {
  _histlist_move 1 && return
  if (( ${+widgets[history-substring-search-down]} )); then
    zle history-substring-search-down
  else
    zle .down-line-or-history
  fi
  _histlist_hss=1 _histlist_hssbuf=$BUFFER
  _histlist_accept                              # walking history: no list until you edit
}
zle -N histlist-up   _histlist_up
zle -N histlist-down _histlist_down

# ==== Tab / Enter ===========================================================
typeset -g _histlist_tab_orig=expand-or-complete _histlist_enter_orig=accept-line

# Is a row selected (and still on the line unchanged)?
_histlist_selected() { (( _histlist_sel )) && [[ $BUFFER == "$_histlist_selbuf" ]] }

# Keep the selected command on the line and close the list until you edit.
# (The list itself is removed by the next update, which also catches the copy
# zsh-autosuggestions puts back when a widget leaves the line unchanged.)
_histlist_accept() {
  _histlist_comp=1 _histlist_compbuf=$BUFFER
  _histlist_invalidate
  CURSOR=$#BUFFER
}

typeset -gi _histlist_in_enter=0

# Tab stays bound to its normal widget (completion), so zsh's completion menu
# works untouched. Only while a row is selected is Tab pointed at us.
typeset -gi _histlist_tab_ready=0
typeset -g  _histlist_tab_bound=''
_histlist_tab_sync() {
  (( _histlist_tab_ready )) || return 0
  local want=$_histlist_tab_orig
  _histlist_selected && want=histlist-tab
  [[ $want == "$_histlist_tab_bound" ]] && return 0
  bindkey -- '^I' $want
  _histlist_tab_bound=$want
}
_histlist_tab() {
  if _histlist_selected; then
    _histlist_accept
  else
    zle ${_histlist_tab_orig:-expand-or-complete} -w -- "$@"
  fi
}

# When completion starts, take the list off the screen *before* completion
# draws its menu, so the menu sits right under the prompt and nothing is left
# behind. compprefuncs is run by zsh's completion system at its start (and is
# emptied after each use, so we re-register on every update).
_histlist_compstart() {
  _histlist_comp=1 _histlist_compbuf=$BUFFER _histlist_compran=1
  _histlist_items=() _histlist_sel=0 _histlist_query=$'\0'
  [[ -n $_histlist_suffix ]] && zle -R 2>/dev/null
  return 0
}
_histlist_hook_completion() {
  typeset -ga compprefuncs
  (( ${compprefuncs[(Ie)_histlist_compstart]} )) || compprefuncs+=( _histlist_compstart )
}
_histlist_enter() {
  if (( ! _histlist_in_enter )) && _histlist_selected && (( ! HISTLIST_ENTER_RUNS )); then
    _histlist_accept
    return
  fi
  local w=$_histlist_enter_orig
  (( _histlist_in_enter )) && w=accept-line
  local -i _histlist_in_enter=1
  zle $w -- "$@"
}
zle -N histlist-tab   _histlist_tab
zle -N histlist-enter _histlist_enter

# Esc: close the list and drop the selection (back to what you typed)
_histlist_escape() {
  (( $#_histlist_items )) || return 0
  if _histlist_selected; then
    BUFFER=$_histlist_query
    CURSOR=$#BUFFER
  fi
  _histlist_accept
}
zle -N histlist-escape _histlist_escape

# Bind ↑/↓. Runs now and again at the first prompt, so later `bindkey` lines
# in .zshrc that point the arrows at a history widget don't take them back.
_histlist_bind_keys() {
  local k cur
  local -a up=( '^[[A' '^[OA' ${terminfo[kcuu1]} ) down=( '^[[B' '^[OB' ${terminfo[kcud1]} )
  local takeover='(history-substring-search-*|*-line-or-history|*-line-or-beginning-search|up-history|down-history|history-beginning-search-*|undefined-key|histlist-*)'
  for k in $up; do
    cur=${${(z)"$(bindkey -- $k)"}[-1]}
    [[ $cur == ${~takeover} ]] && bindkey -- $k histlist-up
  done
  for k in $down; do
    cur=${${(z)"$(bindkey -- $k)"}[-1]}
    [[ $cur == ${~takeover} ]] && bindkey -- $k histlist-down
  done
}

# Tab and Enter: remember what they do (e.g. fzf-completion).
# Only done at the first prompt, after other plugins (fzf) have set them up,
# so they never record histlist-* as "the original" and loop back into us.
_histlist_bind_accept_keys() {
  local cur
  cur=${${(z)"$(bindkey -- '^I')"}[-1]}
  [[ $cur == (undefined-key|histlist-*) ]] || _histlist_tab_orig=$cur
  bindkey -- '^I' $_histlist_tab_orig
  _histlist_tab_bound=$_histlist_tab_orig _histlist_tab_ready=1
  cur=${${(z)"$(bindkey -- '^M')"}[-1]}
  if [[ $cur != histlist-enter ]]; then
    [[ $cur == (undefined-key|histlist-*) ]] || _histlist_enter_orig=$cur
    bindkey -- '^M' histlist-enter
  fi
  # Esc on its own (only if nothing else uses it, e.g. vi mode)
  cur=${${(z)"$(bindkey -- '^[')"}[-1]}
  [[ $cur == (undefined-key|histlist-escape) ]] && bindkey -- '^[' histlist-escape
}
_histlist_bind_once() {
  _histlist_bind_keys
  _histlist_bind_accept_keys
  add-zsh-hook -d precmd _histlist_bind_once
}
_histlist_bind_keys

# ==== Hooks =================================================================
_histlist_finish() { _histlist_off=1; _histlist_strip; zle -R }

# Ctrl-C at the prompt doesn't run line-finish, so clear the list here.
# The edit line can only be changed from a widget, so the trap calls one.
_histlist_clear() { _histlist_off=1; _histlist_strip; zle -R }
_histlist_init()  { _histlist_off=0 _histlist_comp=1 }
zle -N histlist-clear _histlist_clear
if (( ! ${+functions[TRAPINT]} )); then
  TRAPINT() {
    zle && zle histlist-clear 2>/dev/null
    return $(( 128 + $1 ))
  }
fi
_histlist_reset() {
  # Esc has to wait KEYTIMEOUT to be told apart from keys that start with Esc
  # (arrows etc.). zsh only picks the value up when a new line starts, so it's
  # set here, before each prompt.
  [[ -n $HISTLIST_KEYTIMEOUT ]] && KEYTIMEOUT=$HISTLIST_KEYTIMEOUT
  # A new line starts with the list closed: it only opens once you edit
  _histlist_off=0 _histlist_hss=0 _histlist_comp=1 _histlist_query=''
  _histlist_items=() _histlist_sel=0
}
add-zle-hook-widget line-pre-redraw _histlist_update
add-zle-hook-widget line-finish     _histlist_finish
add-zle-hook-widget line-init       _histlist_init
add-zsh-hook precmd  _histlist_reset
add-zsh-hook precmd  _histlist_bind_once
add-zsh-hook preexec _histlist_preexec
add-zsh-hook precmd  _histlist_time_sync
_histlist_cleanup() { rm -f -- $_histlist_tmp 2>/dev/null }
add-zsh-hook zshexit _histlist_cleanup
# Run first among precmd hooks so $? is still the command's exit status
precmd_functions=( _histlist_precmd ${precmd_functions:#_histlist_precmd} )
_histlist_log_enabled && _histlist_log_sync

# ==== zsh-autosuggestions integration =======================================
# Hide the ghost text while moving through the list
typeset -ga ZSH_AUTOSUGGEST_CLEAR_WIDGETS
ZSH_AUTOSUGGEST_CLEAR_WIDGETS+=( histlist-up histlist-down )

# Don't paste the list into the command when accepting the ghost text
for _histlist_f in _zsh_autosuggest_accept _zsh_autosuggest_partial_accept _zsh_autosuggest_execute; do
  (( $+functions[$_histlist_f] )) || continue
  functions[_histlist_orig$_histlist_f]=$functions[$_histlist_f]
  functions[$_histlist_f]="_histlist_strip; _histlist_orig$_histlist_f \"\$@\""
done
unset _histlist_f

# Redraw the list whenever autosuggestions updates the ghost text
if (( $+functions[_zsh_autosuggest_highlight_apply] )); then
  functions[_histlist_orig_hl_apply]=$functions[_zsh_autosuggest_highlight_apply]
  _zsh_autosuggest_highlight_apply() {
    _histlist_strip
    _histlist_orig_hl_apply "$@"
    _histlist_update
  }
fi
