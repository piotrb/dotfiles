# Tooling

- **Prefer project task runners** over direct tool invocation. Check for and use: `Makefile` (`make help`), `package.json` scripts (`npm run` / `pnpm` / `yarn`), `Taskfile.yml` (`task --list`), `Rakefile` (`rake -T`), or similar project-defined tasks.
- **Use your built-in tools:** Edit tool for changes, Search/Grep for searching.
- **Use Skills** from `~/.claude/skills/` when tasks match their purpose.
- **Use Mermaid diagrams** for explaining complex systems.
- **Exploring an external GitHub repo:** clone it into a temp folder and read/grep the files locally. Do not fetch individual files one by one via the GitHub API or WebFetch — cloning gives you the full structure in one step and is far cheaper.
- **Autofix first.** When lint or format issues appear, run the project's autofix task before fixing anything by hand, because autofix is deterministic and hand formatting gets overwritten.
- **One quality command.** When setting up a project, provide one documented command that runs the linter, formatter check, type check and tests, exits non-zero on any failure, and is the same command CI runs, because checks that differ locally and in CI drift apart.
- **Pin tool versions in a file.** When a project uses runtimes or standalone tools, pin them in one versioned file such as `.tool-versions`, and have CI read the same file, because one source of truth stops version drift between machines.
