---
description: Plan, build and verify a new Isle feature
argument-hint: <what the feature should do>
---

Feature request: $ARGUMENTS

Follow these steps in order. Do not skip ahead.

1. **Clarify.** If the request is vague about what the user sees or does, ask up to 3 short questions. Otherwise go on.
2. **Read first.** Read CLAUDE.md and only the source files this feature touches. Check `git status`; if there are uncommitted changes, tell me before starting.
3. **Plan.** Reply with:
   - what the user will see and do (2–4 bullets)
   - files to create/change, and what changes in each
   - any new setting (default off), permission, network call or private API
   - risks or edge cases (no notch, full screen, multiple displays, permission denied, sleep/wake)
   Then **stop and wait for my OK.**
4. **Branch.** If the plan touches 3+ files, create a branch named after the feature.
5. **Build.** Implement the smallest version that works, following the wiring in CLAUDE.md. Run `swift build` after each file; fix all errors and new warnings.
6. **Install.** Run `./build.sh install`.
7. **Hand over.** Give me:
   - a manual test checklist (numbered, concrete: "hover the notch → Timer tab → …")
   - what you did *not* handle
   - the proposed commit message
   Do not commit until I confirm the checklist passed.
8. **After my OK:** update README.md if the feature is user-visible, then commit (my authorship, no co-author lines).
