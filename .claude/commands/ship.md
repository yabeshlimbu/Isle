---
description: Final check, update README, commit and push Isle
argument-hint: [optional commit message]
---

1. `git status` and `git diff --stat`. If unrelated changes are mixed together, propose how to split them into separate commits and wait for my OK.
2. `swift build` must pass with no new warnings. Then `./build.sh` to confirm the bundle builds.
3. Check README.md matches the features in this change (features list, permissions table, "Things to know"). Update it if not.
4. Commit using my git identity. Message: $ARGUMENTS — or, if empty, one imperative sentence-case line describing the user-visible effect. No `Co-Authored-By`, no "Generated with" lines.
5. If on a feature branch, ask whether to merge into `main`.
6. Ask before pushing. Then `git push` and report the commit hash(es) and branch.
