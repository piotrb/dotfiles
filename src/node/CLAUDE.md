# Node/TypeScript Scripts

This folder contains Node.js and TypeScript utilities and scripts for the dotfiles repository.

## Overview

This is a TypeScript project configured for creating command-line utilities. Scripts are written in TypeScript in the `src/` directory and run directly with ts-node, without a compile step.

## Configuration

- **TypeScript**: Configured for ES5 target with strict type checking
- **ESLint**: Uses Airbnb base style guide with TypeScript support
- **Dependencies**: lodash, random-seed, typescript
- **Dev Dependencies**: Full TypeScript toolchain, ESLint, Prettier, ts-node

## How It Works

1. TypeScript source files go in `src/`.
2. The `Binstubs` plan in the top-level `install.rb` generates a launcher in the
   top-level `bin/` for each `src/<name>.ts`. The launcher `cd`s here and runs
   `./node_modules/.bin/ts-node src/<name>.ts "$@"`. Launchers are gitignored
   (they contain absolute paths) and pruned when their source is removed.
3. The `Bin links` plan links them into `~/bin/`.

## Example: project-name-generator

Generates readable project names from version numbers (e.g., "1.2.3" → "Aged Art Band").

## Adding a New Script

1. Create your TypeScript file in `src/your-script.ts`.
2. Install dependencies if needed: `yarn add <package>`.
3. From the repo root, run `ruby install.rb` and approve the `Binstubs` and
   `Bin links` plans. That writes `bin/your-script` and links it into `~/bin/`.

## Development

```bash
# Install dependencies
yarn install

# Run a script directly
./node_modules/.bin/ts-node src/your-script.ts

# Lint code
yarn eslint src/
```
