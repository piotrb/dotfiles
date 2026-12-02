# Engineering Principles

The source of truth for how to design, write and review code. Other rules point here instead of repeating these.

- A project's own written rule wins over these. A habit in the code is not a rule.
- **Search first.** Before adding a helper, run one targeted search for what it does, in test code too, because an existing one is cheaper than a second copy. Don't sweep the repository.
- **DRY.** Code carrying the same knowledge shares one implementation, even at two copies, unless the copies would change for different reasons. Waiting for a third copy lets the versions diverge. Test code counts. Merging code that would change for different reasons is as much a fault as a copy.
- **Duplication scope.** Remove duplication inside the code you're changing. Never fix duplication that has a copy outside your change. Name it and say where the copies are, so the user can decide. When new code needs logic that exists elsewhere, make the smallest change to the original that lets both share it, such as an export or an extraction.
- **YAGNI.** Build only what's needed now. No speculative options or extension points.
- **KISS.** Make what's needed as simple as it can be while staying correct. Simple means easy to understand, not fewest lines: prefer direct code over indirection, and a language or standard-library facility over a hand-built one. KISS covers only the code you write, and gives no permission to restructure existing code.
- **SOLID.** Follow it in the code you write, as far as it fits the language, and never as a reason to restructure existing code.
- **Fail fast.** Let errors surface. No silent fallbacks, no broad catch blocks, no invented defaults.
- **Visible dependencies.** When code needs a logger, database, HTTP client, clock or configuration, take it as a parameter or constructor argument instead of reaching for a global or an import inside the function, because hidden dependencies force module mocking in tests and make refactors risky. Simple utilities that need no mocking may be imported directly.
- **Good names over comments.** Prefer descriptive names and extracted helpers over explanatory comments. Comment only to say why, such as a non-obvious optimization or a business rule, and delete commented-out code, because comments drift out of sync with the code.
- **Small functions.** Give a function one responsibility and aim for 20 to 30 lines, splitting complex steps into named helpers, because small functions are easier to test and debug. A sequential function may run longer when splitting it would hurt clarity.
