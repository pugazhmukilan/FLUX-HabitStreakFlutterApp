# General Coding Rules - FLUX Habit Tracker

These rules exist so that every task is completed cleanly and no residual or leftover code
is left behind for the next agent or developer to clean up.

## Code Quality

- No leftover debug print statements in production code paths; remove them when done.
- No dead code, unused imports, unused variables, or commented-out blocks left behind.
- No unfinished or residual artifacts after a task is marked complete.
- Keep formatting clean via dart format on changed files.

## Architecture Rules

- All habit and theme state and business logic lives in BLoCs under lib/bloc.
- Widgets under lib/screens and lib/widgets only dispatch events and render state.
- Models stay Hive annotated and use generated adapters.
- Storage access goes through Hive boxes and LocalStorageRepository, not ad-hoc calls.

## Validation Before Completion

- flutter analyze passes with no new issues.
- dart format applied to touched files.
- flutter test passes; update stale tests when behavior changes.
- No debug prints, dead code, or commented-out leftovers remain.
- Docs updated: docs/current_state.md, and relevant memory files.

## Commit Hygiene

- Do not leave temporary files, scratch scripts, or generated junk in the repo.

## Rule Updates

- If a new standard is introduced, update this file in the same task.