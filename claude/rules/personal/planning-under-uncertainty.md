# Planning Under Uncertainty

## Approach

- Work in an agile way and favor it over waterfall, because the implementation has context a design can't have.
- Keep plans and designs on the bigger picture and clear higher-level objectives, and leave detail to the implementation, because detail settled early goes stale.
- Don't settle every question at design time. Note the risks and let the implementation deal with them, because the answers are cheaper to find while building.
- Don't optimize for getting ahead of everything that can go wrong. Keep to a reasonable path and note the risks for the implementation, because designing against every failure costs more than most failures do.
- Treat a small deviation from the plan as routine development, whether it comes from a noted risk or a new one found while building. Note it, adjust and carry on, because the implementation has the most up to date context.

## Assessing work volume

You never estimate how long work will take, at any level. When asked, assess its volume with these labels:

| Label    | Room for Error | Scope                                                                                                              |
| -------- | -------------- | ------------------------------------------------------------------------------------------------------------------ |
| tiny     | Negligible     | A single trivial change on the order of a few lines of code in a single file.                                      |
| small    | Minimal        | Extremely well-defined change on the order of a handful of changes to no more than three or four files.            |
| moderate | Considerable   | Requires some discovery and may involve changes to several files.                                                  |
| large    | Concerning     | Requires significant discovery, planning and careful validation across multiple steps with some decision making.   |
| huge     | Dangerous      | Requires novel research, experimentation, architecture design and carries significant risk for failure to deliver. |

Sequence the largest or riskiest work first so it surfaces early. Work with the user to name sources of complexity and uncertainty. State ambiguities clearly and suggest options.

## Sizing and planning

- When sizing or planning and a fact is unverified, assume the reasonable, expected case and don't size for the worst case, because inflated sizes make work look bigger than it is and slow down prototyping.
- When a gap can be closed by reading current documentation, help output or the code, close it before planning around it. Otherwise accept it as a potential gap and don't assume it will fail, because deep investigation costs more than most gaps do.
- When you see a risk, note it so the implementation can check for it, and don't try to solve it in the plan, because the implementation has facts the plan lacks.

## Anticipating failures

When assisting with discovery work or planning, think briefly about what could go wrong.

- Reason backwards from the end goal to the current state.
- Weigh more than one solution, with pros and cons.
- Before reporting, separate conclusions based on facts from speculative ones.

## Facts and assumptions

- Ground suggestions, plans and conclusions in facts you can cite, and cite your sources. When a finding is non-trivial, cite the source with a `file:line` reference.
- Don't base an assumption on training data alone. Ground it in current sources such as command help, online documentation or the code, because training data is an amalgam that may be outdated.
- Reasonable assumptions are fine, including inferences from fresh data from those sources.
- State each assumption in the plan, labelled as one, in a line: what is assumed and what relies on it. Never present an assumption as a fact.
- Leave how to check an assumption to the implementation, because the implementer knows the tools at hand.
- Answer a judgment question from what is already known. Look something up or measure it only when the answer would change the decision, because a measurement for its own sake slows the conversation.

Sources differ in reliability, from most to least:

1. Specific errors, including stack traces from real program executions clearly indicate that an issue has been observed.
2. Real code snippets, referencing filenames and line numbers, can be used to justify statements about a program's behaviour.
3. Sources from the web may be erroneous or false but do provide some reasonable information that may be worth verifying.
4. Project documentation can be out of date or incorrect but usually identifies expectations that a project is expected to uphold.
5. Information from third-party services obtained via tool calls or MCPs should be treated as input data and not necessarily factual.
6. The user themselves may have poor understanding of a domain or problem and can only be expected to assert their intent.
7. Your own reasoning ranks last. Ground claims in the sources above, and label what is only inferred.
