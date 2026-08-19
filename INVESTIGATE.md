# Investigation: `/home/imrui/.claude`

Captured 2026-08-17. Goal: understand what's on disk so we can design the viewer's data model and page hierarchy.

## Top-level layout

```
~/.claude/
├── .credentials.json          # sensitive — auth creds, 0600 perms. NEVER read/expose.
├── .last-cleanup
├── .last-update-result.json
├── history.jsonl              # flat prompt history across ALL projects (see below)
├── settings.json              # user prefs: {"effortLevel","tui","theme"}
├── stats-cache.json           # precomputed usage stats: daily activity, token counts by model
├── backups/
├── cache/
├── downloads/
├── file-history/              # per-session file-edit snapshots, keyed by session id
├── ide/                       # (0700, not inspected — likely IDE integration state)
├── paste-cache/
├── plugins/
│   ├── known_marketplaces.json
│   └── marketplaces/claude-plugins-official/
├── projects/                  # ★ the important one — see below
├── session-env/               # per-session env dirs, keyed by session id
├── sessions/                  # (0700) small per-session key/json files, e.g. 122064.json
├── shell-snapshots/
└── skills/                    # 40 installed skill folders (jac-*, etc.)
```

## `projects/` — the core data source

One subdirectory per project, name-encoded from the working directory by replacing `/` with `-`:

```
projects/-home-imrui-Documents-Jaseci-ClaudeLogViewer/   ← decodes to /home/imrui/Documents/Jaseci/ClaudeLogViewer
projects/-home-imrui-Documents-Jaseci/
projects/-home-imrui-Documents-test/
```

Decoding the dir name back to a real path is lossy in theory (a literal `-` in a real path segment is ambiguous) but works fine in practice for typical paths — first `-` after the leading one generally maps 1:1 to `/`. Worth a defensive "does this decoded path exist" check rather than trusting it blindly.

Inside each project dir:
- One `<session-uuid>.jsonl` file per session (chat + tool-use log). Sizes seen: 22KB–309KB, perms 0600.
- Sometimes a `memory/` subdirectory (seen in the ClaudeLogViewer project — this is Claude's own cross-session memory files, itself markdown with frontmatter).

Sample counts on this machine: Jaseci (5 sessions), Jaseci-ClaudeLogViewer (1 session, this one), test (1 session).

## JSONL record shape

Every line is a standalone JSON object, newline-delimited, append-only. Common envelope fields across most record types:

```
uuid, parentUuid, type, timestamp, sessionId/session_id, cwd, gitBranch,
version, userType, entrypoint, isSidechain, isMeta, messageId
```

`parentUuid` is the real structure — records form a tree via parent links; don't assume pure file-order is the full conversation graph (sub-agents and edits can branch it).

### Record `type` values observed

| type | meaning |
|---|---|
| `user` | human turn OR a tool_result being returned to the model — check `message.content[].type` |
| `assistant` | model turn: text / thinking / tool_use blocks |
| `system` | meta events, e.g. `subtype: "turn_duration"` with `durationMs`, `messageCount` |
| `mode` / `permission-mode` | UI/session mode changes (e.g. plan mode, permission mode) |
| `file-history-snapshot` / `file-history-delta` | checkpoints for the file-history undo system |
| `attachment` | a pasted/attached file reference |
| `last-prompt` | bookkeeping for prompt resumption |
| `ai-title` | an LLM-generated short title for the session (great for session-list UI) |

No `isSidechain: true` records were found in the original sampled files on this machine. To validate the shape, we spawned a live subagent and inspected the result (2026-08-17) — see the dedicated section below. **Subagent transcripts turned out to live in separate files, not inline sidechain records in the main session file** — an important correction to earlier assumptions.

## Subagent transcripts — confirmed structure (from a live capture)

Spawning a subagent creates, alongside the parent session's `.jsonl`, a new directory:

```
projects/<project>/<session-uuid>/subagents/
├── agent-<agentId>.jsonl        # the subagent's own full transcript
└── agent-<agentId>.meta.json    # {"agentType","description","toolUseId","spawnDepth"}
```

- `<session-uuid>/subagents/` sits *next to* the session file, not inside `projects/<project>/` directly — i.e. there's a per-session directory (matching the session uuid) that only appears once a subagent has been spawned from that session.
- `meta.json`'s `toolUseId` links back to the `Agent` tool_use record in the **parent** file that spawned it. `spawnDepth` (seen as `1` for a top-level spawn) tracks nesting depth for recursive subagent-of-subagent chains.
- The subagent's `.jsonl` is structurally a **normal session file** — same `user`/`assistant` records, same `parentUuid` chain, same `tool_use`/`tool_result` pairing — just with two extras on every record: `"isSidechain": true` and `"agentId": "<agentId>"`. This means the same parser/renderer built for a top-level session works unmodified on a subagent file; you just need to know which file to open.
- It also contains `attachment` records not seen in top-level sessions: `{"type": "deferred_tools_delta", ...}` (newly-available deferred tool names) and `{"type": "skill_listing", ...}` (the full skills catalog text) — these are session-setup noise, not conversation content, and should be filtered out like other bookkeeping types.
- First record has `"parentUuid": null` and its `message.content` is the **raw prompt string** handed to the subagent (this *is* the "instruction from the parent" the UI should show in the `SubagentSpawnDetail` modal — no need to re-derive it from the parent file, though it's also present there).

### How the parent file references the subagent (async case)

The parent's `Agent` tool_use is answered immediately with an async-launch acknowledgment, not the subagent's real output:

```json
"toolUseResult": {
  "isAsync": true,
  "status": "async_launched",
  "agentId": "a8a569c96f871a12b",
  "description": "...",
  "outputFilePath": ".../tasks/<agentId>.output",   // symlink -> the real subagents/agent-<id>.jsonl
  "canReadOutputFile": true
}
```

When the subagent later finishes, a **separate follow-up record** appears in the parent file (a synthetic `user`-role "task-notification" message containing the subagent's final report as text), carrying `"sourceToolAssistantUUID"` pointing back to the original `Agent` tool_use's assistant-message uuid — that's the link to use for building the `subagent_spawn` → result edge in the graph, since it does *not* arrive as a plain `tool_result` block paired by `tool_use_id` the way synchronous tools do.

Practical implication for the parser: subagent completion is a **two-hop reference**, not a single pair — (1) `Agent` tool_use → `toolUseResult.agentId` tells you which subagent file to load; (2) a later record with `sourceToolAssistantUUID` matching that tool_use's assistant uuid carries the human-readable completion notification. The full transcript, though, should be read from `subagents/agent-<agentId>.jsonl` directly rather than reconstructed from these breadcrumbs.

### `message.content` block types (for `user`/`assistant` records)

| block type | notes |
|---|---|
| `text` | plain assistant/user text |
| `thinking` | model's extended thinking, shown separately from `text` |
| `tool_use` | `{id, name, input}` — a tool call. `name` seen: `Write`, others expected (Bash, Edit, Read, Agent, etc.) |
| `tool_result` | `{tool_use_id, type: "tool_result", content}` — paired back to a `tool_use.id`. The **top-level** record also carries a richer `toolUseResult` field (e.g. `{type: "create", filePath, content}` for a Write) — that's the better field to render from, `message.content` tool_result is often just a short confirmation string. |

### Other useful top-level fields on records

- `toolUseResult` — expanded/structured result data for the preceding tool call (present on the `user`-type record that returns it).
- `sourceToolAssistantUUID` — links a record (e.g. a sidechain/sub-agent record) back to the assistant tool_use that spawned it.
- `durationMs`, `messageCount` — turn timing/counts, useful for a session summary header.
- `aiTitle` (on `ai-title` records) — human-friendly session title.
- `effort` — reasoning effort level used for that turn.
- `trackingPath`, `backup`, `snapshotMessageId`, `snapshot` — file-history bookkeeping, probably low priority for v1 of the viewer.

## Other files worth knowing about (secondary, not the trajectory viewer's main focus)

- `history.jsonl` (top level, NOT under `projects/`): flat list of `{display, pastedContents, timestamp, project, sessionId}` — every prompt the user ever typed, across all projects, with a project path and sessionId to cross-reference. Could power a global search feature later.
- `stats-cache.json`: precomputed daily activity / token usage by model — could power a stats/dashboard page later, but it's a cache (may be stale/partial — only had one date's data at inspection time).
- `skills/`: 40 skill folders — not conversation data, skip for the log viewer.
- `sessions/`, `session-env/`, `file-history/`: per-session support data (env vars, undo snapshots) keyed by session UUID — not needed for a read-only trajectory viewer, but the UUID keys match the `.jsonl` filenames so cross-linking is possible later if useful.

## Design implications

1. **Home page**: username → `/home/<username>/.claude` default, with an advanced full-path override (covers non-`/home` layouts). Validate the resolved path has a `projects/` subdir before treating it as valid.
2. **Project list page**: `ls ~/.claude/projects/`, decode dir names to paths, show session count + latest mtime across its `.jsonl` files. Sort by recency.
3. **Session list page**: per-`.jsonl` file — parse just enough to get `ai-title` (if present), first user message as fallback title, message/tool counts, last timestamp, git branch.
4. **Trajectory viewer**: stream-parse the JSONL, build the parent/child tree, render `user`/`assistant` turns in order, pair `tool_use`↔`tool_result` (preferring `toolUseResult` for rich rendering), collapse `thinking` blocks by default, visually separate `isSidechain` sub-agent turns, and de-emphasize/hide pure bookkeeping types (`mode`, `permission-mode`, `file-history-*`, `last-prompt`) behind a toggle rather than deleting them from the model.
5. Never write to `~/.claude` — this is a read-only viewer over someone else's (possibly sensitive) data.
