# frozen_string_literal: true

# Shell init — rendered into ~/.tsi/{env,rc}.{sh,zsh} by the shell_init install module.
#
#   env — environment; sourced by login shells (and every zsh via zshenv)
#   rc  — runtime config; sourced by interactive shells
#
# Tools render in file order; each level only includes tools that define it.
# Ordering is load-bearing (macOS PATH backup is last in env, restore first in rc).
#
# Compile-time conditions are plain Ruby (`if command_exists?(...)`): a skipped
# tool never reaches the output. Conditions that must be checked when the shell
# starts are `add` options and get emitted as shell code.
#
# The file is evaluated once. `shell` is a placeholder: interpolate it
# ("starship init #{shell}") and each output file gets zsh / bash in its place.
#
#   env / rc do ... end   a block of `add` calls, in order
#   env / rc <snippet>, … same as a block with one `add`; may be called repeatedly
#
#   add <snippet>, shell: :zsh | :bash    only in that shell's output
#                  once: 'VAR'            only in the first shell of a session
#                  if_env: { VAR: 'val' } only when VAR == val at shell start
#
#   snippets:  'raw shell'                     copied in as-is
#              eval_command('cmd')             eval "$(cmd)" at shell start
#              eval_command('cmd').bake_in     run while planning, embed the output
#              export('NAME', 'value')         export NAME="value"
#              prepend_path('a', 'b')          export PATH="a:b:$PATH"  (order kept)
#              append_path('a', 'b')           export PATH="$PATH:a:b"
#              shell_alias('name', 'cmd')      alias name='cmd'
#   export/path values are double-quoted ($VARS expand; a leading ~/ becomes $HOME/);
#   shell_alias is single-quoted (expands when the alias is used).

if command_exists?('/usr/libexec/path_helper')
  tool 'apple path_helper' do
    env eval_command('env -i /usr/libexec/path_helper -s')
  end
end

tool '~/.local/bin on PATH' do
  env prepend_path('~/.local/bin')
end

tool 'restore PATH (macOS path_helper workaround)' do
  rc do
    add <<~'SH'
      # Restore the PATH captured in env, which /etc/zprofile clobbered.
      export PATH=$BACKUP_PATH
      unset BACKUP_PATH
    SH
  end
end

tool 'dev' do
  env do
    add export('LC_CTYPE', 'en_US.UTF-8')
    add export('LC_ALL', 'en_US.UTF-8')
    add prepend_path('$HOME/bin')
    add append_path('/usr/local/bin', '/usr/local/sbin')
    add 'ulimit -n 2048'
    add export('XDG_CONFIG_HOME', '$HOME/.config')
    add export('OBJC_DISABLE_INITIALIZE_FORK_SAFETY', 'YES')
  end
  rc shell_alias('fixtty', 'stty sane')
end

# Baked so we don't fork brew at every shell start. Must come before mise.
if command_exists?('/opt/homebrew/bin/brew')
  tool 'homebrew shellenv' do
    env eval_command("/opt/homebrew/bin/brew shellenv #{shell}").bake_in
  end
end

if command_exists?('mise')
  tool 'mise' do
    env do
      add export('MISE_GLOBAL_CONFIG_FILE', '${DOTFILES_DIR}/mise/config.toml')
      add eval_command("mise activate #{shell}")
      add export('HOMEBREW_GH_PATH', '$(which gh)')
    end
  end
end

if command_exists?('starship')
  tool 'starship' do
    rc eval_command("starship init #{shell}")
  end
end

if command_exists?('atuin')
  tool 'atuin' do
    env prepend_path('$HOME/.atuin/bin')
    rc eval_command("atuin init #{shell} --disable-ai")
  end
end

tool 'aws' do
  rc export('AWS_PAGER', '')
end

if command_exists?('direnv')
  tool 'direnv' do
    env do
      add <<~'SH', shell: :zsh
        if [ "$CURSOR_AGENT" = "1" ] || [ "$CLAUDECODE" = "1" ]; then
            # Unset direnv vars before hooking to ensure clean state
            unset DIRENV_DIFF DIRENV_DIR DIRENV_FILE DIRENV_WATCHES
            old_direnv_config=$DIRENV_CONFIG
            export DIRENV_CONFIG=$DOTFILES_DIR/config/direnv
            eval "$(direnv hook zsh)"
            cd .
            # direnv status
            export DIRENV_CONFIG=$old_direnv_config
        fi
      SH
    end
    # Plain eval matches direnv's docs (the old `emulate zsh -c` wrapper isn't needed).
    rc eval_command("direnv hook #{shell}").bake_in
  end
end

tool 'docker' do
  rc shell_alias('dc', 'docker-compose')
end

tool 'git' do
  rc shell_alias('gco', 'git checkout')
  rc shell_alias('gcp', 'git cherry-pick')
  rc shell_alias('tigs', 'tig status')
end

if command_exists?('task')
  tool 'go-task' do
    rc eval_command("task --completion #{shell}")
  end
end

tool 'golang' do
  env do
    add export('GOPATH', '$HOME/.go')
    add append_path('$GOPATH/bin')
  end
end

if command_exists?('granted')
  tool 'granted' do
    rc shell_alias('assume', '. assume')
    rc shell_alias('aws_sso_login', 'granted sso login --sso-start-url https://janeapp.awsapps.com/start --sso-region us-east-1')
  end
end

tool 'janeseal' do
  rc append_path('~/Work/janeseal/bin')
end

# Checked at shell start: TERM_PROGRAM differs per terminal, not per machine.
tool 'kiro' do
  rc %(. "$(kiro --locate-shell-integration-path #{shell})"), if_env: { TERM_PROGRAM: 'kiro' }
end

if command_exists?('kubectl-krew')
  tool 'kubectl-krew' do
    rc append_path('${HOME}/.krew/bin')
  end
end

tool 'node' do
  env do
    # add prepend_path('./node_modules/.bin')
    add export('PNPM_HOME', '$HOME/.pnpm')
    add prepend_path('$PNPM_HOME', '$PNPM_HOME/bin')
  end
end

if path_exists?('~/.local/share/pi-node/current/bin/pi')
  tool 'pi' do
    env shell_alias('pi', '${HOME}/.local/share/pi-node/current/bin/pi')
  end
end

tool 'python' do
  rc prepend_path('~/.python/bin')
end

tool 'k8s' do
  rc shell_alias('kubectx', 'kubectl ctx')
end

tool 'ruby' do
  env export('RBENV_ROOT', '~/.rbenv')
end

tool 'rust' do
  rc prepend_path('$HOME/.cargo/bin')
end

tool 'spacelift' do
  rc do
    add <<~'SH'
      function tf_sl_login() {
        tofu login spacelift.io
        direnv reload
      }
      alias tofu_sl_login=tf_sl_login
      alias spacelift_tofu_login=tf_sl_login
    SH
  end
end

tool 'terraform' do
  rc do
    add <<~'SH'
      function tf() {
        cmd_args=( "$@" )
        tf_cmd="${MUX_TF_BASE_CMD:-terraform}"
        if [ -z "$MUX_TF_AUTH_WRAPPER" ]; then
          $tf_cmd ${cmd_args[@]}
        else
          eval $MUX_TF_AUTH_WRAPPER $tf_cmd '${cmd_args[@]}'
        fi
      }
    SH
  end
end

tool 'vim' do
  rc do
    add <<~'SH'
      if command -v nvim >/dev/null; then
        alias vim="nvim"
        alias vimdiff="nvim -d"
        export EDITOR=nvim
        export GIT_EDITOR=nvim
      else
        alias vimdiff="vim -d"
        export EDITOR=vim
        export GIT_EDITOR=vim
      fi
    SH
  end
end

if command_exists?('docker')
  tool 'dive' do
    rc shell_alias('dive', 'docker run -ti --rm  -v /var/run/docker.sock:/var/run/docker.sock docker.io/wagoodman/dive')
  end
end

tool 'ssh' do
  rc do
    add <<~'SH'
      SSH_AGENT_MODE=Auto

      function which_s() {
        env which $1 2>&1 >/dev/null && return 0 || return 1
      }

      # true if $1 is a socket some ssh-agent is actually answering on.
      # ssh-add exit codes: 0 = has keys, 1 = alive but no identities, 2 = dead/unreachable.
      function _ssh_agent_alive() {
        [ -n "$1" ] && [ -S "$1" ] || return 1
        SSH_AUTH_SOCK="$1" ssh-add -l >/dev/null 2>&1
        [ $? -ne 2 ]
      }

      # forwarded-agent sockets from every ssh session on this box, newest first.
      # OpenSSH >= 10.1 puts them in ~/.ssh/agent/s.*.sshd.*; older ones in /tmp/ssh-*.
      function _ssh_agent_candidates() {
        [ -n "$ZSH_VERSION" ] && setopt localoptions nullglob
        local socks=( ~/.ssh/agent/s.*.sshd.* /tmp/ssh-*/agent.* )
        [ ${#socks[@]} -gt 0 ] && ls -td "${socks[@]}" 2>/dev/null
      }

      # (re)point ~/.ssh/ssh_auth_sock at a live forwarded agent, skipping $1 if given.
      # run this by hand any time the symlink dies underneath you (e.g. the session
      # it pointed at closed). picks the newest alive candidate other than $1 --
      # tune the ordering in _ssh_agent_candidates if you'd rather prefer differently.
      function ssh-agent-relink() {
        local exclude="$1" sock
        for sock in $(_ssh_agent_candidates); do
          [ "$sock" = "$exclude" ] && continue
          if _ssh_agent_alive "$sock"; then
            ln -sf "$sock" ~/.ssh/ssh_auth_sock
            echo "ssh-agent-relink: ~/.ssh/ssh_auth_sock -> $sock"
            return 0
          fi
        done
        echo "ssh-agent-relink: no live forwarded ssh-agent found" >&2
        return 1
      }

      # export SSH_AUTH_SOCK=~/Library/Group\ Containers/2BUA8C4S2C.com.1password/t/agent.sock

      function detect_mode() {
        if [ -f ~/.ssh/config ]; then
          if grep -q 'IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"' ~/.ssh/config; then
            SSH_AGENT_MODE=1Password
            return
          fi
        fi

        if which launchctl 2>&1 >/dev/null; then
          if [ -n "$(launchctl getenv SSH_AUTH_SOCK)" ]; then
            SSH_AGENT_MODE=launchctl
            return
          fi
        fi

        if [ -n "${SSH_AUTH_SOCK}" ]; then
          SSH_AGENT_MODE=Existing
          return
        fi

        if [ -e ~/Library/Containers/com.maxgoedjen.Secretive.SecretAgent/Data/socket.ssh ] && [ -e /Applications/Secretive.app ]; then
          SSH_AGENT_MODE=Secretive
          return
        fi

        if which_s ssh-agent; then
          if ssh-add -h 2>&1 | grep "in your keychain" -q; then
            SSH_AGENT_MODE=SSH-MAC
          else
            SSH_AGENT_MODE=SSH
          fi
          return
        fi

        if which_s gpg-agent; then
          SSH_AGENT_MODE=GPG
          return
        fi
      }

      if [ "$SSH_AGENT_MODE" == "Auto" ]; then
        detect_mode
      fi

      case $SSH_AGENT_MODE in
        GPG)
          if ! `echo "BYE" | nc -U ~/.gnupg/S.gpg-agent > /dev/null`; then
            eval $(gpg-agent --daemon)
          fi

          export GPG_TTY=$(tty)
          export SSH_AUTH_SOCK=${HOME}/.gnupg/S.gpg-agent.ssh
          ;;
        Secretive)
          if [ -e ~/Library/Containers/com.maxgoedjen.Secretive.SecretAgent/Data/socket.ssh ]; then
            export SSH_AUTH_SOCK=~/Library/Containers/com.maxgoedjen.Secretive.SecretAgent/Data/socket.ssh
          fi
          ;;
        SSH)
          # no agent handed to us (e.g. new herdr panes): reuse the shared
          # forwarded-agent symlink instead of spawning a fresh ssh-agent
          if ! _ssh_agent_alive "$(readlink ~/.ssh/ssh_auth_sock)"; then
            ssh-agent-relink >/dev/null 2>&1
          fi
          [ -h ~/.ssh/ssh_auth_sock ] && export SSH_AUTH_SOCK=~/.ssh/ssh_auth_sock

          # disabled: spawning a fresh ssh-agent (and `rm -rf /tmp/ssh-*`) clobbers
          # forwarded/multiplexer agent sockets (e.g. herdr) that live elsewhere.
          # if [ -z "$(pgrep ssh-agent)" ]; then
          #   rm -rf /tmp/ssh-*
          #   eval $(ssh-agent -s) > /dev/null
          # else
          #   export SSH_AGENT_PID=$(pgrep ssh-agent)
          #   export SSH_AUTH_SOCK=$(find /tmp/ssh-* -name agent.*)
          # fi
          #
          # if [[ $(ssh-add -l | grep -v "no identities" | wc -l) -lt 1 ]]; then
          #   ssh-add -k
          # fi
          ;;
        SSH-MAC)
          if [[ $(ssh-add -l | grep -v "no identities" | wc -l) -lt 1 ]]; then
            ssh-add -A
          fi
          ;;
        1Password)
          export SSH_AUTH_SOCK="$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
          ;;
        launchctl)
          SSH_AUTH_SOCK="$(launchctl getenv SSH_AUTH_SOCK)"
          export SSH_AUTH_SOCK="${SSH_AUTH_SOCK/#\~/$HOME}"
          ;;
        Existing)
          # this session's own forwarded socket, before SSH_AUTH_SOCK gets clobbered below
          _SSH_AGENT_OWN_SOCK="$SSH_AUTH_SOCK"

          if [ -h ~/.ssh/ssh_auth_sock ] && _ssh_agent_alive "$(readlink ~/.ssh/ssh_auth_sock)"; then
            : # symlink already points at a live agent -- leave it, don't jump to
              # "newest session" just because a new shell/pane happened to start
          elif _ssh_agent_alive "$_SSH_AGENT_OWN_SOCK"; then
            ln -sf "$_SSH_AGENT_OWN_SOCK" ~/.ssh/ssh_auth_sock
          else
            ssh-agent-relink >/dev/null 2>&1
          fi
          export SSH_AUTH_SOCK=~/.ssh/ssh_auth_sock

          # on a clean shell exit, hand the symlink off to another live session
          # instead of leaving it pointed at the socket we're about to lose
          if [ -n "$ZSH_VERSION" ]; then
            function zshexit() {
              ssh-agent-relink "$_SSH_AGENT_OWN_SOCK" >/dev/null 2>&1
            }
          elif [ -n "$BASH_VERSION" ]; then
            trap 'ssh-agent-relink "$_SSH_AGENT_OWN_SOCK" >/dev/null 2>&1' EXIT
          fi
          ;;
      esac
    SH
  end
end

if ENV['WSL_DISTRO_NAME'] == 'Ubuntu'
  tool 'wsl_home' do
    rc 'cd ~', once: 'WSL_INIT_DONE'
  end
end

tool 'backup PATH (macOS path_helper workaround)' do
  env do
    add <<~'SH'
      # Apple nukes the whole PATH between zshenv and zshrc via /etc/zprofile,
      # so we back it up here and restore it in rc.
      export BACKUP_PATH=$PATH
    SH
  end
end
