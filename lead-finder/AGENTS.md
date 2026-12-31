# Project instructions

## File organization

- Keep lead discovery, Google Places integration, and lead testing shell scripts in the project root.
- Keep shared n8n/API inspection and bridge shell scripts in `commonsh/`.
- Keep `.env`, `AGENTS.md`, and `CHAT_HISTORY.md` at this project root (`E:\laragon\www\qb-automate\lead-finder`). Run local commands from this directory, for example `-m '.\inspect-leads.sh'`.

## Persistent context

- Read `CHAT_HISTORY.md` at the start of a session or after context compaction, before repeating discovery or asking for information already recorded.
- Keep `CHAT_HISTORY.md` as the single rolling record of chat context, project state, decisions, blockers, and next actions. Do not create separate session logs.
- During active work, update it when at least 10 minutes have elapsed since its last update. Check at natural task boundaries; do not interrupt a running operation merely to meet the interval.
- Also update it before a final handoff, planned context compaction, or stopping substantial work. If automatic compaction happens without warning, read and reconcile the notes on resuming.
- This is a best-effort instruction during active agent turns, not a background timer. Do not create scheduled tasks or keep a session alive just to update notes.

## Keep context small

- Summarize outcomes and decisions instead of transcribing chat, tool output, or private reasoning.
- Rewrite and consolidate the existing notes rather than appending an endless chronological log. Target at most 150 lines and roughly 1,500 words; use less whenever possible.
- Preserve the user's current objective, relevant preferences, verified findings, changed files, validation results, unresolved blockers, and concrete next steps.
- Remove stale plans, duplicate facts, and resolved troubleshooting details unless they explain a current constraint.
- Clearly distinguish verified facts from assumptions and proposals. Never record an action as completed without evidence.
- Record update times in Asia/Dhaka using an explicit UTC offset.
- These notes help reduce repeated discovery; they do not control Codex token accounting or automatic compaction.

## Scope exclusions

- Exclude workflows whose names contain GI-YT from bulk video/link changes unless the user explicitly includes them.

## Secrets and external actions

- Never copy secret values from `.env` into notes, source files, chat, or tool output. Record variable names and whether values are configured only.
- Keep API keys, passwords, private keys, access tokens, authorization headers, and recipient personal data out of the history file.
- Follow the user's authorized scope. Check the saved state before changing remote workflows or sending messages to avoid duplicate actions.
