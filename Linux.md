## General

Update system:

```bash
sudo apt update && sudo apt upgrade
```



## New User

1. Create a new user:

	```bash
	sudo useradd -m -s /bin/bash [USERNAME]
	```

2. Set a password for new user:

	```bash
	sudo passwd [USERNAME]
	```

3. Add new user to the `sudo` group:

	```bash
	sudo usermod -aG sudo [USERNAME]
	```

	OPTIONAL: [Add User to the sudoers File](https://linuxize.com/post/how-to-add-user-to-sudoers-in-ubuntu/) (creates a new file with the authorization rules in the `/etc/sudoers.d` folder):

	```bash
	echo "USERNAME  ALL=(ALL) NOPASSWD:ALL" | sudo tee /etc/sudoers.d/[USERNAME]
	```

4. Set Up SSH directories and permissions:

	```bash
	sudo su - [USERNAME]
	mkdir -p ~/.ssh
	chmod 700 ~/.ssh
	touch ~/.ssh/authorized_keys
	chmod 600 ~/.ssh/authorized_keys
	```

5. Copy the client's Public SSH key (`~/.ssh/id_rsa.pub`) to server's Authorized Keys (`~/.ssh/authorized_keys`):

	```bash
	echo '[YOUR_PUBLIC_KEY]' >> ~/.ssh/authorized_keys
	```

6.  Close the substitute user mode and the current terminal session (run below _twice_):

	```bash
	exit
	```

7. Login with the new user:

	```bash
	ssh -o PubkeyAuthentication=no [USERNAME]@[SERVER_IP]
	```

8. To ensure that the user has `sudo` privileges, run the `whoami` command:

	```bash
	sudo whoami
	```



## CLI

1. Remove Message of the day:

	```bash
	touch ~/.hushlogin
	```

2. Check current (if already `ZSH`, skip to step **6**):

	```bash
	echo $SHELL
	```

3. Install [`ZSH`](https://github.com/ohmyzsh/ohmyzsh/wiki/Installing-ZSH#ubuntu-debian--derivatives-windows-10-wsl--native-linux-kernel-with-windows-10-build-1903):

	```
	sudo apt update && sudo apt upgrade -y && sudo apt install zsh
	```

4. Append [ZSH's executable filepath to `/etc/shells`](https://www.jakewiesler.com/blog/zsh-as-default-shell#append-zshs-executable-filepath-to-etcshells):

	```bash
	command -v zsh | sudo tee -a /etc/shells
	```

5. Change current user's default shell to `ZSH`:

	```bash
	sudo chsh -s $(which zsh) $USER
	```

6. Close the current terminal session and start a new one.
	
7. Check shell (should be `ZSH`):

	```bash
	echo $SHELL
	```

8. Install [`homebrew`](https://brew.sh/):

	1. Install `homebrew`:

		```bash
		/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
		```

		*Before you continue to the next step, check for* "Next steps" *in the output in case anything changed.*

	2. Install [build tools](https://docs.brew.sh/Homebrew-on-Linux#requirements):

		```bash
		sudo apt-get install build-essential bubblewrap procps curl file git
		```

	3. Add [Homebrew path](https://docs.brew.sh/Homebrew-on-Linux#install) to your `.zshrc` file:

		```bash
		echo >> /home/[USERNAME]/.zshrc
		echo 'eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv zsh)"' >> /home/[USERNAME]/.zshrc
		eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv zsh)"
		```

9. Install [`micro`](https://github.com/micro-editor/micro):

	```bash
	sudo apt install micro -y
	```

10. Install [`Oh My Posh`](https://ohmyposh.dev/):

	1. Installation:

		```bash
		brew install jandedobbeleer/oh-my-posh/oh-my-posh
		```

	2. Add `jandedobbeleer/oh-my-posh` to trusted formulae:

		```
		brew trust jandedobbeleer/oh-my-posh
		```

	3.  Install Nerd font - `Meslo`:

		```bash
		oh-my-posh font install Meslo
		```

	4. Download my `Oh My Posh` theme:

		```bash
		cd ~ && mkdir ~/.poshthemes && cd .poshthemes/ && wget 'https://raw.githubusercontent.com/FatherOfAlways/Setup/refs/heads/main/poshthemes/MainLongpath-1.0.omp.json' && wget 'https://raw.githubusercontent.com/FatherOfAlways/Setup/refs/heads/main/poshthemes/MainStripped-1.0.omp.json'
		```

		_(Check if the `wget` link above is still correct.)_

11. Install [`lsd`](https://github.com/z-shell/zsh-lsd):

	```bash
	sudo apt install lsd -y
	```

12.  Install `ZSH` plugins:

	 Make a folder first:

		```bash
		mkdir -p ~/.zsh/plugins
		```

	 Then install:

	 * [`zsh-autosuggestions`](https://github.com/zsh-users/zsh-autosuggestions/blob/master/INSTALL.md)

		```bash
		git clone https://github.com/zsh-users/zsh-autosuggestions.git ~/.zsh/plugins/zsh-autosuggestions
		```

     * [`zsh-history-substring-search`](https://github.com/zsh-users/zsh-history-substring-search#install)

		```bash
		git clone https://github.com/zsh-users/zsh-history-substring-search.git ~/.zsh/plugins/zsh-history-substring-search
		```

     * [`zsh-syntax-highlighting`](https://github.com/zsh-users/zsh-syntax-highlighting/blob/master/INSTALL.md)

		```bash
		git clone https://github.com/zsh-users/zsh-syntax-highlighting.git ~/.zsh/plugins/zsh-syntax-highlighting
		```

     * [`you-should-use`](https://github.com/MichaelAquilina/zsh-you-should-use#installation)

		```bash
		git clone https://github.com/MichaelAquilina/zsh-you-should-use.git ~/.zsh/plugins/zsh-you-should-use
		```

13. Edit `.zshrc`

	```bash
	micro ~/.zshrc
	```

14. Replace the contents with the config found [on the `.zshrc` page](zshrc.md).

15. Reload your profile for the changes to take effect:

	```bash
	exec zsh
	```



## Docker

1. Install using the convenience script:

	```bash
	curl -sSL https://get.docker.com | sh
	```

2. Add your user *(current user)* to the `docker` group:

	```bash
	sudo usermod -aG docker $USER
	```

3. Reboot:

	```bash
	sudo reboot
	```

4. Check if your user was added to the `docker` group:

	```bash
	groups
	```

5. Verify:

	```bash
	sudo docker run hello-world
	```