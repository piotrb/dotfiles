# Dotfiles Repository

This repository contains personal dotfiles and utilities.

## Install system (`install.rb`)

`install.rb` is a list of **plans**, each a block of DSL calls. Every module
plans first (compares the desired state with what's on disk), prints what it
would change, asks for a literal `yes`, then applies. A plan with nothing to do
says so and is skipped. Plans run in order, so later plans can rely on earlier
ones (e.g. `System packages` installs direnv and build tools first; `Shell init`
runs last so it sees every installed tool).

Modules live in `.install/modules/*.rb`, one per DSL command. The main ones:

| Command | What it manages |
|---|---|
| `apt 'Aptfile'` / `brew 'Brewfile'` | System packages (their own small DSL files) |
| `link dst, from:` / `dir` / `clean` | Symlinks into `$HOME`, directories, dead-link cleanup |
| `git_config hash` | Global git config |
| `claude_code do … end` | `~/.claude/settings.json`: `env`, `set`/`unset` (dotted keys), `permissions` (`allow`/`ask` rules, only ever added), `marketplace`/`plugin`/`option` |
| `binstubs './bin'` | Generated `bin/` launchers for `src/ruby` and `src/node` commands |
| `shell_init 'shell-init.rb'` | Renders `~/.tsi` (see the shell init doc below) |

Plans are **collected**, not run on the spot: `install.rb` starts with
`collect_plans` and ends with `run_plans`, which first loads the overlay files
`~/.dotfiles-overlay/*.rb` (sorted; optional, e.g. a work profile kept
elsewhere), then runs the plans in order. Overlays use the same DSL:

- `plan 'Label' do … end` with an existing label **reopens** it: the block is
  appended and runs in the original plan's position. Unlabeled plans can't be
  reopened. New plans take `before:` / `after:` (a label); `drop_plan 'Label'`
  removes one.
- Modules are additive by default. Removing things needs module support:
  `claude_code` merges all its blocks in a plan into one state, so an overlay
  can reopen `marketplace 'name'`, override `plugin` options, `drop_plugin`,
  `drop_marketplace`, and `set`/`unset` keys (see the header of
  `.install/modules/claude_code.rb`). Merging modules define `evaluate_all`.
- `bin/df-compile` runs its plan immediately and does not load overlays.

Entry points:

- `ruby install.rb`: run everything interactively.
- `./install` / `./install_with_git`: non-interactive (`NON_INTERACTIVE=1`);
  `install` also sets `SKIP_GIT=1` to leave git config alone.
- `bin/df-compile`: just the `Shell init` plan (`--diff` to preview, `--yes`).
- `bootstrap-linux.sh`: a fresh Linux account (needs only curl and sudo):
  mise → Ruby only → `install.rb` → full `mise install` → `install.rb` again.
  The second pass lets `~/.tsi` pick up the tools the full install added.

## Scripts and Utilities

### src/node/ - Node.js/TypeScript Scripts

**Use this folder when creating new Node.js or TypeScript scripts.**

The `src/node/` directory is set up for TypeScript development with:
- Full TypeScript toolchain with strict type checking
- ESLint configured with Airbnb style guide
- ts-node for direct TypeScript execution

See [src/node/CLAUDE.md](src/node/CLAUDE.md) for structure and how to add a script.

### src/ruby/ - Ruby commands

Each command is `src/ruby/commands/<name>/main.rb` (optionally with its own
`Gemfile`), run through `src/ruby/init.rb`.

### bin/ - hand-written scripts and generated launchers

Hand-written scripts in `bin/` are committed. Launchers for `src/ruby` and
`src/node` commands are **generated** by the `Binstubs` plan (they bake absolute
per-machine paths, so they're never committed): it writes `bin/<name>`, keeps
them in a managed block of `bin/.gitignore`, and prunes launchers whose source
is gone. The `Bin links` plan then links everything in `bin/` into `~/bin`.

To add a command: create `src/ruby/commands/<name>/main.rb` or
`src/node/src/<name>.ts`, then run `ruby install.rb` (the `Binstubs` and
`Bin links` plans pick it up).

## Additional Context Files
@.ai/shell-init-and-stuff.md
