---
paths:
  - "**/*.ts"
  - "**/*.tsx"
---

# TypeScript

- When typing a value whose shape isn't known, use `unknown` and narrow it, or a generic, and never use `any`, because `any` turns off type checking for everything it touches. In a legacy migration, a `@ts-expect-error` with a comment is the only exception.
- When configuring or writing a TypeScript project, keep `strict` on and give every `@ts-ignore` or `@ts-expect-error` a comment saying why, because strict mode catches null and type errors at compile time.
- When a function is exported, declare its return type, including `Promise<T>` for async functions, and let internal functions infer, because the declared type is the public contract and inference can widen silently.
- When an import is used only as a type, use `import type`, and split a mixed import into two statements, because type-only imports are elided and the intent is explicit.
- When importing, use individual named imports rather than `import * as`, unless you import about ten or more names and the namespace reads clearer, because named imports show the dependencies and allow tree-shaking.
- When importing a Node built-in, use the `node:` prefix, including for subpaths such as `node:fs/promises`, because it separates built-ins from npm packages.
- When naming a source, test or config file, use kebab-case, unless a framework convention says otherwise, such as PascalCase React component files, because it avoids case-sensitivity problems across file systems.
- When a module-level value is a true constant, such as a config value, a limit or an extracted magic number, name it in UPPER_SNAKE_CASE, and use PascalCase for enum members, because it tells constants apart from variables. A value computed per call, such as `const user = getCurrentUser()`, is not a constant.
- When writing TypeScript for Node, use ES modules only, with no `require`, `module.exports`, `__dirname` or `__filename`, because ESM is the standard and `import.meta` replaces those globals. Follow the project's own rule for import file extensions.
- When a function has error or edge cases, handle them with early returns and guard clauses at the top, avoid `else` where a return will do, and keep the happy path at the base indentation, because deep nesting is hard to read and breeds bugs. Aim for no more than two or three indentation levels.
- When writing asynchronous code, use async/await with try/catch instead of `.then` and `.catch` chains, and `Promise.all` for parallel work, because it reads like synchronous code. A `.catch` is fine at a top-level entry point.
- When writing file, network or database I/O in application or request-handling code, use async APIs, because a blocking call stalls everything else in the process. Synchronous calls are fine in short-lived CLI tools and in initialization before the process starts serving.
- When a thrown error must be told apart by callers, make it a class that extends `Error` with typed readonly fields and set `this.name`, and catch it with `instanceof` rather than by parsing the message, because it carries typed context and keeps the stack trace.
