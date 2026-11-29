# Shell Init System

Canonical reference for how shells get configured in this repo. Keep this up to
date as the system evolves.

## TL;DR

Shell init is **pre-rendered** instead of detected/assembled at every shell
start. `shell-init.rb` (a Ruby DSL) is rendered by the `shell_init` install
module into four flat scripts under `~/.tsi/`, which the shell entry points
just source.

```
shell-init.rb ─► shell_init module ─► ~/.tsi/{env,rc}.{sh,zsh} ─► sourced by zsh/bash
                 (.install/modules/shell_init.rb; detection and bakes happen here)
```

Win: no per-tool `command -v` / subshell forks at shell startup. Cost: you must
re-render when the config or the installed tools change.

Re-render with **`df-compile`** (`bin/df-compile`: `--diff` previews, `--yes`
skips the prompt), or the `Shell init` plan at the end of `ruby install.rb`.

## Targets & terminology

- **env** = environment (login/always): PATH, tool env. **rc** = runtime config
  (interactive): aliases, prompt, completion, keybindings.
- Two shell targets: **sh** (= bash) and **zsh**. So four outputs:
  `~/.tsi/env.sh`, `~/.tsi/env.zsh`, `~/.tsi/rc.sh`, `~/.tsi/rc.zsh`.

## Entry-point wiring (what sources what)

zsh maps perfectly onto env/rc; bash has no "always" file so `bashrc` is the
single source of truth and `bash_profile` just delegates to it.

```sh
# zshenv          ->  . ~/.tsi/env.zsh
# zshrc           ->  /etc/profile.d/*  (system, kept) ; then . ~/.tsi/rc.zsh
# bash_profile    ->  . ~/.bashrc
# bashrc          ->  . ~/.tsi/env.sh ; . ~/.tsi/rc.sh
```

Each entry point only sources a file if it exists (`[ -r … ]`), so a missing
`~/.tsi` fails **silently**: the shell just comes up without mise, starship,
`~/bin` on PATH, etc.

Coverage: every interactive shell sources env once + rc once; a `zsh -c` script
gets env only (correct); bash non-interactive relies on inherited env.

## `shell-init.rb` — the config (source of truth)

A list of **tools** in file order. Each level (env / rc) renders only the tools
that define it, so env-only and rc-only tools interleave freely. **Order is
load-bearing** (see the PATH dance below).

```ruby
if command_exists?('starship')            # compile-time: plain Ruby
  tool 'starship' do
    rc eval_command("starship init #{shell}")
  end
end

tool 'mise' do
  env do                                  # block form: several entries, in order
    add export('MISE_GLOBAL_CONFIG_FILE', '${DOTFILES_DIR}/mise/config.toml')
    add eval_command("mise activate #{shell}")
  end
end

tool 'kiro' do                            # shell-time condition: emitted as a shell `if`
  rc %(. "$(kiro --locate-shell-integration-path #{shell})"), if_env: { TERM_PROGRAM: 'kiro' }
end
```

The rule: **compile-time decisions are plain Ruby; anything that must be
decided when the shell starts is an `add` option and becomes shell code.**

- **Compile-time** (Ruby, evaluated once while planning): `if
  command_exists?('x')`, `path_exists?('~/…')`, `ENV['WSL_DISTRO_NAME'] ==
  'Ubuntu'`, `system('…')`. A skipped tool is never declared, so it leaves no
  trace in the output. Use `ENV[...]` only for per-machine facts: it reads the
  environment of whoever runs `df-compile`.
- **`env` / `rc`**: `env do … end` takes `add` calls; `env <snippet>, <opts>` is
  the same as a block with one `add` and may be repeated. Passing both is an error.
- **`add <snippet>, …` options** (applied while rendering):
  - `shell: :zsh | :bash` — only in that shell's files.
  - `once: 'VAR'` — `if [ -z "${VAR:-}" ]; then export VAR=1; …; fi`, i.e. only
    the first shell of a session (child shells inherit the exported var).
  - `if_env: { VAR: 'val' }` — `if [ "$VAR" = "val" ]; then …; fi`, for
    per-terminal facts like `TERM_PROGRAM`. Wraps outside `once`.
- **Snippets**:
  - `'raw shell'` — copied in as-is. Heredocs as `<<~'SH'` (single-quoted, so
    Ruby leaves `$VAR` and `#{}` alone); nvim highlights `SH` heredocs as bash
    once the Ruby treesitter parser is installed. `<<~ZSH` does *not* highlight.
  - `eval_command('cmd')` — `eval "$(cmd)"` at shell start.
  - `eval_command('cmd').bake_in` — runs the command **while planning** and
    embeds its output after a `# rendered: cmd` line (no fork per shell start).
    A non-zero exit stops the plan.
  - `export('NAME', 'value')`, `prepend_path('a', 'b')`, `append_path('a', 'b')`
    — double-quoted (so `$VARS` expand), `"` escaped, and a leading `~/` becomes
    `$HOME/` (tilde doesn't expand inside double quotes).
  - `shell_alias('name', 'cmd')` — `alias name='cmd'`, single-quoted so `$vars`
    and `~` expand when the alias is used, not when the file is sourced.
- **`shell`** is a placeholder: interpolate it (`"starship init #{shell}"`) and
  each output file gets `zsh` / `bash` in its place. It can't be compared
  (`shell == :zsh` raises); use the `shell:` option instead.
- Errors (duplicate tool names, `add` outside `env`/`rc`, nested tools, …) stop
  the plan with a `shell-init:` message naming the tool.

The comment block at the top of `shell-init.rb` is the short reference.

## Output format

Each file: a generated header (`# AUTO-GENERATED … DO NOT EDIT`, no timestamp),
then a preamble with `DOTFILES_DIR="…"` / `current_shell="…"` only if the body
references them, then one section per tool:

```
# ============================================================================
# git
# ============================================================================
# @tool body:187c57843b0c config:187c57843b0c
alias gco='git checkout'
```

`@tool` hashes: `body` is the section as written; `config` is the section with
baked output left out (they're equal for tools without bakes). The plan uses
them to label changes, below. Runs of 3+ blank lines collapse to 2.

## The plan (what `df-compile` / `install.rb` show)

Bakes run and all four files are rendered while planning; a file is written
only if its full text differs. The summary is grouped **by tool**, by parsing
the section headers of the current and new files:

```
ShellInit: ~/.tsi  (from shell-init.rb)
             ~ (header)   env, rc  (sh, zsh)
                 - old header line
                 + new header line
             ~ node       env  (sh, zsh)
                 - export PATH="$PNPM_HOME:$PATH"
                 + export PATH="$PNPM_HOME:$PNPM_HOME/bin:$PATH"
             ~ direnv     rc  (sh, zsh)  [baked output changed]
             + wsl_home   rc  (sh, zsh)
```

- `+` / `-` / `~`: tool section added / removed / changed; places are levels
  plus shells. A tool that changed differently per file gets sub-headings.
- `[baked output changed]`: body changed, `config` hash didn't.
- `[edited by hand, will be overwritten]`: the current file's section no
  longer matches its own `body` hash.
- `(metadata)`: only `@tool` lines changed. `+ new files`: first run.
- A current file with no recognisable sections and no generated header shows
  `! <file>: changed (no tool sections found …)`.
- Skipped tools (false compile-time condition) can't be listed, by design: a
  tool appears as `+ name` once its condition becomes true.

## Baked detection: run from a complete environment

Conditions and bakes see the environment of the process running the plan.
Tools that only appear after another activates (mise-managed atuin, direnv
from apt, …) are included only if present then. That's why
`bootstrap-linux.sh` runs `install.rb` twice: once with just Ruby, then again
after the full `mise install`. Normally, run `df-compile` from a fully
initialised shell.

## The macOS PATH backup/restore dance

macOS `/etc/zprofile` runs `path_helper` *between* `zshenv` and `zshrc`,
clobbering PATH. So in `shell-init.rb`:

- The **last** tool is `backup PATH` (env only): `export BACKUP_PATH=$PATH`,
  after every other env section, capturing the post-tool PATH.
- An early tool, `restore PATH` (rc only), restores it first thing in rc:
  `export PATH=$BACKUP_PATH; unset BACKUP_PATH`. On non-login shells this is a
  harmless round-trip.

This is why ordering in `shell-init.rb` is load-bearing.

## History (resolved earlier; kept for context)

- **YAML + Python (`shell-init.yaml`, `src/python/df-compile.py`)** was replaced
  by `shell-init.rb` and the `shell_init` module. The port was verified
  byte-identical before the helpers (`export`, `prepend_path`, …) were adopted.
  This removed the venv/PyYAML dependency from shell setup; the old
  `tool-shell-integrations/` folder and `anchor:` lists went with it (one
  ordered tool list replaces them).
- **WSL2 Windows PATH injection**: ~60 `/mnt/c/...` paths made completion crawl
  the 9P FS (10s tab hangs). Fixed via `/etc/wsl.conf` `[interop]
  appendWindowsPath = false`, re-adding only what's needed (e.g. VS Code).
- **Double compinit**: zephyr + a custom `zz_compinit.zsh` both ran compinit;
  the custom one was dropped (zephyr handles it with
  `zstyle ':zephyr:plugin:completion' use-cache yes`).
- **p10k instant prompt** must stay at the very top of `.zshrc`.
- **Startup time** fell from ~3400ms → ~300ms across these fixes; pre-rendering
  removes the remaining per-start detection/loop overhead.
- Before pre-rendering, hooks were assembled at runtime via
  `profile.{env,rc}.d/*_tool-shell-integrations.sh` + `helpers.sh`.
