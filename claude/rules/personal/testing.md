---
paths:
  - "**/*.test.ts"
  - "**/*.test.tsx"
  - "**/*.spec.ts"
  - "**/*.spec.tsx"
---

# Testing

- When writing a test, structure it as arrange, act, assert with a single act and one behavior per test, because separate phases make a failure easy to read.
- When writing tests, give each test fresh state through setup hooks, keep no mutable module-level state shared between tests, and reset mocks between tests, because shared state makes tests depend on order and fail intermittently.
- When a test needs a mock, mock only external boundaries such as databases, HTTP, the file system, time and randomness, and use internal code and trusted libraries as they are, because mocking internals breaks on refactors and tests the mock. Mocking an internal service boundary, such as the repository layer under a controller test, is the exception.
- When a test needs data, keep it inline and keep setup explicit, even with some duplication, and avoid loops or parameterized tests unless they make the test clearer, because a failing test should be understandable at a glance. Setup logic that two tests both need is shared, since sharing logic is different from sharing data.
- When an assertion checks a few fields of a larger object, use a partial matcher such as `toMatchObject` or `objectContaining` and name only the relevant fields, because it keeps the test short and robust to added fields.
- When code reads environment variables, take them as a parameter and have tests pass their own object, never mutating the real environment, because mutation leaks between tests and breaks parallel runs. Initialization guards at module level are the exception.
- When writing a unit test, put it beside the source file as `name.test.ts`, and keep test files out of the production build, because tests are easier to find and move with the code. Integration tests may live elsewhere.
- When writing a test helper, mock or fake, give it its own test file, because a bug in it invalidates every test that uses it.
- When an integration test starts a server, return the instance from setup, close it in teardown, and listen on port 0 so the OS picks a free port, because leaked servers hold resources and fixed ports collide in parallel runs.
- When a file only runs SDK initialization, re-exports or declares types, don't unit test it and cover it through integration tests, while still testing config builders that contain logic, because mocking the SDK is brittle and gives false confidence.
