# How to Use the Agent Memory and Instruction Files

## Purpose

This guide explains how to use the codified memory and instruction documents for the
FLUX habit-tracking application, so that any agent or developer can pick up work quickly
and consistently.

## Files and Their Purpose

- AGENTS.md - codified memory for AI coding agents. Always read this first.
- docs/instructions.md - full instructions: app purpose, user workflow, how the app works,
  database and schema, getting started, task instructions.
- docs/coding_rules.md - general coding rules to complete tasks cleanly without residual code.
- docs/current_state.md - current state of feature implementation; update after feature work.
- docs/how_to_use_agent_docs.md - this file.
- .github/copilot-instructions.md - codified memory for GitHub Copilot agents.

## Recommended Reading Order Before Starting a Task

1. AGENTS.md
2. docs/current_state.md
3. docs/instructions.md
4. docs/coding_rules.md

## How to Use Each File

- Use AGENTS.md as the always-on memory for stack, commands, architecture, and known issues.
- Use docs/instructions.md as the source for architecture, data flow, database schema, and
  task-level instructions.
- Use docs/coding_rules.md as the standard to follow while implementing; check the validation
  checklist before declaring a task complete.
- Use docs/current_state.md as the source of truth for what is implemented today; update it
  whenever features are added, changed, or removed.
- Use .github/copilot-instructions.md when working in GitHub Copilot agent mode.

## Keeping the Documentation Clean

- After completing a task, update docs/current_state.md in the same change.
- Keep AGENTS.md pointers accurate.
- Update docs/coding_rules.md when new standards are introduced.

## Summary

Follow this reading and update flow so every session starts from a clean, shared context and
ends with documentation that another agent can rely on.