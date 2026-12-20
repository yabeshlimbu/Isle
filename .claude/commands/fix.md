---
description: Find and fix a bug in Isle with a minimal change
argument-hint: <what goes wrong, and when>
---

Bug: $ARGUMENTS

1. **Restate** the bug in one line: expected vs actual, and the steps that trigger it. If the steps are unclear, ask me before reading code.
2. **Locate.** Find the responsible code. Explain the root cause in 1–3 sentences, quoting the file and lines. If you are guessing, say so and list what would confirm it (a log line, a check I can do).
3. **Fix** with the smallest change that addresses the root cause, not the symptom. No unrelated refactors.
4. **Verify.** `swift build` (no new warnings), then `./build.sh install`.
5. **Hand over:** the exact steps for me to confirm the bug is gone, anything nearby that could break, and the proposed commit message (imperative, user-visible effect, e.g. `Keep the music player visible after seeking`).
6. Commit only after I confirm.
