# Overnight changelog (2026-12-27)

Branch `claude/sharp-newton-9n1lcu`, from main `923ba14`. Newest last. "Linux tests" are the logic tests in
`scripts/linux-tests`: real app code, stand-in PencilKit. Nothing here has run on a Simulator or an iPad unless it says so.

## Setup

- **Combined the open fix PRs** #33, #34, #37, #40, #45, #46, #47 and docs PR #42 on this branch, to test them together.
  Three merges conflicted, only in test files where both sides added tests; both sides were kept. The teammates' branches
  and PRs are untouched.
- **Linux logic tests** (`scripts/linux-tests`). Combined branch: 305 tests passed, 1 skipped by name (the stand-in glyph tracer).
- **Simulator CI** (`.github/workflows/ios.yml`): builds and tests on an iPad Air Simulator with Xcode 27.2. Not run yet.
