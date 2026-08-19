# ClaudeLogViewer

A local web app for browsing and pretty-rendering Claude Code's on-disk logs — primarily a **trajectory viewer** for the JSONL session transcripts Claude Code writes under `~/.claude`.

## Purpose

Claude Code stores one project folder per place it has been invoked (path-mangled into a directory name under `~/.claude/projects/`), and inside each project folder, one `.jsonl` file per session — a flat, append-only log of every message, tool call, tool result, and metadata event in that conversation. These files are structured but not human-friendly. This app's job is to turn them into a good reading/reviewing UI: project list → session list → a rendered trajectory (chat turns, tool calls/results, thinking blocks, sub-agent turns, timing, etc).

See `INVESTIGATE.md` for the full findings from exploring a real `~/.claude` folder — data shapes, record types, gotchas — captured 2026-08-17.

## Product shape (as currently envisioned)

- **Home page**: lets a person choose whose `.claude` folder to browse. Primary input: a username → resolves to `/home/<username>/.claude` (default/fastest path since most installs are Linux/`/home`). An "advanced" option lets them paste a full arbitrary path instead (covers macOS `/Users/<name>/.claude`, custom install locations, etc).
- **Project list page** (first real content page): one entry per directory in `<claude_home>/projects/`. Directory names are the cwd path with `/` replaced by `-` — decode this back to a real path for display. Show session count, last-modified/most recent session time, and ideally a friendly project name derived from the path.
- **Session list page**: sessions (`*.jsonl` files) within a project, newest first. Surface: message count, tool-call count, duration, an AI-generated title if present (`ai-title` records), git branch.
- **Trajectory viewer**: the main event — renders one session's JSONL as a scrollable conversation: user turns, assistant text, thinking blocks, tool_use → tool_result pairs (collapsed/expandable), sub-agent (sidechain) turns nested or visually distinguished, system/meta events de-emphasized or hidden by default.

## Key data facts to design around

- JSONL files are **append-only event logs**, not a clean message array — each line has a `type` (`user`, `assistant`, `system`, `mode`, `permission-mode`, `file-history-snapshot`, `file-history-delta`, `attachment`, `last-prompt`, `ai-title`, ...) and only `user`/`assistant` lines carry actual conversation `message.content`.
- `message.content` is a list of typed blocks: `text`, `thinking`, `tool_use`, `tool_result`. A tool's result often duplicates/expands into a top-level `toolUseResult` field on the `user`-type record that carries it back.
- Conversation structure is a tree, not a flat list: every record has `uuid` and `parentUuid`; reconstruct order/branching by following `parentUuid` rather than assuming file order is the full story (though in practice it's close to append order).
- **Sub-agents** show up as records with `isSidechain: true` interleaved in the same file (none observed yet in sampled data, but the field is load-bearing — must be handled). `sourceToolAssistantUUID` links a sidechain back to the tool_use that spawned it.
- Treat `~/.claude` as **read-only**. Several files there are sensitive: `.credentials.json`, session files under `sessions/` (0600 perms), `history.jsonl`. Never write into a user's `.claude` folder from this app.

## Stack / conventions

**Jac full-stack (`web-app` kind, `jac-shadcn` variant)** — decided 2026-08-17. Server (filesystem access) and client (UI) live in one project, one language. Scaffolded via `jac create --use jac-shadcn`.

- `jac.toml` — project config; `[jac-shadcn]` section configures theme (nova style, neutral base/theme, figtree font).
- `components/ui/` — shadcn primitives (installed so far: button, card, dialog, badge, tabs, separator, scroll-area, toggle, skeleton). Install more via `jac install --shadcn <name>` rather than hand-rolling — never mix raw HTML form/dialog elements into this project.
- `lib/utils.jac` — `cn()` helper for conditional classnames.
- `main.jac` — entry point; server endpoints (`def:pub`) for filesystem access (`listProjects` / `listSessions` / `getSession`, per `DESIGN.md` §2 "Service / data-access layer") belong in a server module here, client components import them via the generated RPC boundary.
- `reactflow` (npm) — the trajectory graph renderer (`TrajectoryGraph` in `DESIGN.md`). Chosen for free pan/zoom/layout primitives rather than hand-rolling SVG.
- Run: `jac start --dev main.jac` (hot reload). QA in a headless browser with `jac browse` per `AGENTS.md`. Validate every edit with `jac check .` before moving on.
- Before writing any `.jac` file, consult `AGENTS.md` (generated at scaffold time) and the relevant `jac-*` skills (`jac-core-cheatsheet`, `jac-types` baseline; `jac-cl-components`/`jac-cl-organization` for client structure; `jac-sv-endpoints` for the filesystem-reading endpoints) — Jac's syntax is easily confused with Python/JSX and the skills are the authoritative spec.

## Working agreement

- Don't guess at JSONL schema — check `INVESTIGATE.md` first, and re-sample real files under `~/.claude/projects/` when a new record `type` or content-block `type` shows up that isn't already documented there.
- This app reads other people's `.claude` folders by design (multi-user home page). Never assume the current OS user is the only subject — resolve paths from user input, and validate/sandbox path input since it's effectively a local file-browser.
