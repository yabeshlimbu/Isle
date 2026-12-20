---
description: Critically review uncommitted changes before committing
---

Review the current uncommitted changes (`git status`, `git diff`, and any untracked files in full).

Be blunt. Report, most serious first:
1. **Bugs**: crashes, force unwraps on data that can be missing, main-thread blocking, retain cycles (closures without `[weak self]`), timers/observers never removed, races.
2. **Behaviour gaps**: no notch, external display, full screen, permission denied, sleep/wake, app or private API unavailable.
3. **Privacy**: any data leaving the Mac not documented in README.
4. **Consistency**: deviations from CLAUDE.md rules and existing style; new settings not defaulting to off; README out of date.
5. **Dead code** and leftover debug prints.

For each: file:line, what is wrong, the fix. Then say whether it is safe to commit as one commit or should be split (and how).
Do not edit anything unless I ask.
