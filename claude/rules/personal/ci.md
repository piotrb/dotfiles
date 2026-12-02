---
paths:
  - ".github/**"
---

# CI

- When setting up a repo, enable Dependabot for every ecosystem it uses, such as npm, Docker and GitHub Actions, with checks at least weekly, because manual updates get forgotten and vulnerabilities go unpatched. Group related updates and run CI on its PRs.
- When two or more workflows share logic, extract it into a reusable `workflow_call` workflow or a composite action with inputs, because duplicated CI drifts and every update touches many files.
- When wiring a release or deploy, make it depend on all checks passing, with no manual override and no `|| true`, because bypassing the gate for an urgent release erodes quality. A hotfix passes the gate too.
