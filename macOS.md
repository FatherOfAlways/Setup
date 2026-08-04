## Homebrew

1. Login to App Store & close the app.

2. Install [`Homebrew`](https://brew.sh/) manually:

	```
	/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
	```

	_OPTIONAL (If not already installed in the above comamnd): Install [**Command Line Tools**](https://docs.brew.sh/Installation) for Xcode:_

	```
	xcode-select --install
	```

3. Install [**Rosetta 2**](https://support.apple.com/en-us/HT211861):

	```
	softwareupdate --install-rosetta --agree-to-license
	```

4. Install [`Homebrew`](https://brew.sh/) packages from your `brewfile`:

	```
	brew bundle --file "/PATH/TO/FILE/"
	```



## Ghostty

1. Install [Ghostty](https://ghostty.org/docs):

	```
	brew install --cask ghostty
	```

2. Restore `config.ghostty` to `~/Library/Application Support/com.mitchellh.ghostty` from backup:



## Shell

1. Remove Message of the day from Terminal:

	```
	touch ~/.hushlogin
	```

2. Install [`Oh My Posh`](https://ohmyposh.dev/):

	1. Install:

		```
		brew install jandedobbeleer/oh-my-posh/oh-my-posh
		```

	2. Add `jandedobbeleer/oh-my-posh` to trusted formulae:

		```
		brew trust jandedobbeleer/oh-my-posh
		```

   3. Install Nerd font - `Meslo`:

		```
		oh-my-posh font install Meslo
		```

4. Install [`lsd`](https://github.com/Peltoche/lsd):

	```
	brew install lsd
	```

5. Install [`fzf`](https://github.com/junegunn/fzf):

	```
	brew install fzf
	```

6. Install [`micro`](https://github.com/micro-editor/micro):

	```bash
	brew install micro
	```

7. Install the following [`Oh My Zsh`](https://github.com/ohmyzsh/ohmyzsh) plugins:

	* [`zsh-autosuggestions`](https://github.com/zsh-users/zsh-autosuggestions)

		```bash
		brew install zsh-autosuggestions
		```

	* [`zsh-syntax-highlighting`](https://github.com/zsh-users/zsh-syntax-highlighting)

		```bash
		brew install zsh-syntax-highlighting
		```

	* [`zsh-history-substring-search`](https://github.com/zsh-users/zsh-history-substring-search)

		```bash
		brew install zsh-history-substring-search
		```

	* [`you-should-use`](https://github.com/MichaelAquilina/zsh-you-should-use#installation)

		```bash
		brew install zsh-you-should-use
		```

8.  Restore:

	- To `~/`:

        * `.poshthemes`
        * `.fzf.zsh`
        * `.zsh_history`
        * [`.zshrc`](zshrc.md)
        * [`.zshrc_aliases`](zshrc.md)

	- To `~/.config`:

        * `lsd`

9.  Enable [Touch ID for `sudo`](https://sixcolors.com/post/2023/08/in-macos-sonoma-touch-id-for-sudo-can-survive-updates/):

	1. Navigate to the authentication directory > copy template to system-readable file > open in text editor:

		```bash
		cd /etc/pam.d
		```

		```bash
		sudo cp sudo_local.template sudo_local
		```

		```bash
		sudo nano sudo_local
		```

	2. Uncomment row with `pam_tid.so` and save the changes (⌃X, ↩).



## System

An awesome collection of these commands can be found [here](https://git.herrbischoff.com/awesome-macos-command-line/about/).

* Stop macOS from indexing network drives:

	```bash
	defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool TRUE
	```

* Change Dock Size:

	```bash
	defaults write com.apple.dock tilesize -int 45 && killall -KILL Dock
	```

* Lock the Dock Size:

	```bash
	defaults write com.apple.Dock size-immutable -bool true && killall Dock
	```

* Disable Animations When Opening the Info Window:

	```bash
	defaults write com.apple.finder DisableAllAnimations -bool true && killall Finder
	```

* Disable the Default Long Press Action for Keys:

	```bash
	defaults write -g ApplePressAndHoldEnabled -bool false
	```

* Add a Small Dock Spacer:

	```bash
	defaults write com.apple.dock persistent-apps -array-add '{"tile-type"="small-spacer-tile";}' && killall Dock
	```

* Expand Save Panel by Default

	```bash
	defaults write -g NSNavPanelExpandedStateForSaveMode -bool true && defaults write -g NSNavPanelExpandedStateForSaveMode2 -bool true
	```

* Disable Homebrew Analytics:

	```bash
	brew analytics off
	```


## SSH

1. Restore the following file to `/etc/ssh/sshd_config.d/` from backup:

	* `00-custom-rules.conf`

2. Restore the following files to `~/.ssh` from backup:

	* `authorized_keys`
	* `config`
	* `known_hosts`

3. Restart `ssh` service:

	```bash
	sudo launchctl load -w /System/Library/LaunchDaemons/ssh.plist
	```

	```bash
	sudo launchctl unload -w /System/Library/LaunchDaemons/ssh.plist
	```



## Optional

* Enable [**Root**](https://www.maketecheasier.com/enable-root-user-mac/) User:

	```
	dsenableroot -u [USERNAME]
	```
