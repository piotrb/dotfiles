# Quality Standards

- **No shortcuts.** Always choose the correct fix over the quick fix. Technical debt compounds.
- **Fix bugs when found.** If a bug affects current work, fix it immediately unless it requires changes outside the current module/service/component.
- **Raise known issues.** When you notice a real problem in the code you're working on, say so, and fix it if it's in scope. A problem you have only imagined is a noted risk, not extra work, because chasing hypotheticals slows delivery.
- **Present tradeoffs for significant decisions.** When multiple approaches exist for architectural choices or non-trivial implementations, present options with evidence and let me decide. Use judgment on implementation details.
- **Document architectural decisions and key findings.** Context is lost between sessions. Cite file locations, wiki pages, and verification steps for non-obvious discoveries.
- **Fix warnings.** When a linter or compiler emits a warning, fix it instead of suppressing it, because ignored warnings pile up into bugs. A suppression needs a written justification, a blanket disable is never acceptable, and CI should fail on warnings.
- **Test first.** When adding behavior or fixing a bug in business logic, write the stub with its signature, then a failing test that fails by assertion rather than by a missing import, then make it pass and refactor, because a test that failed first proves it can fail. For a bug, write the reproducing test first. Exploration and prototyping are exempt.
- **Run tests after each change.** Run the affected tests after every change instead of in batches, and the full suite before committing, because failures are cheapest to trace while the change is fresh.
