# Design sketch: trajectory graph viewer

Companion to `CLAUDE.md` / `INVESTIGATE.md`. Covers the data model for turning a session's JSONL into a node graph, and the component breakdown for rendering it (main trajectory + drill-down into subagents).

## 1. Data model

### 1.1 Node kinds (drives graph color)

```ts
type NodeKind =
  | "user_message"     // human turn
  | "assistant_text"   // model's visible reply text
  | "thinking"         // model's extended-thinking block
  | "tool_use"         // a tool call (Bash, Read, Write, Edit, Grep, ...)
  | "tool_result"       // that tool's result, paired to a tool_use
  | "subagent_spawn"   // tool_use where name is Agent/Task — promoted to its own kind
  | "system_event"     // mode, permission-mode, file-history-*, last-prompt (de-emphasized)
  | "ai_title";         // session title metadata (not graph content, used in session list)
```

Suggested color families (finalize with the `dataviz` skill when we build the UI): one hue for conversation (user/assistant/thinking), one for tool activity, one distinct accent for `subagent_spawn` (it's the "portal" node), neutral/gray for `system_event`.

### 1.2 Canonical node

Raw JSONL records don't map 1:1 to graph nodes — a single `assistant` record's `message.content` array can contain several blocks (thinking + tool_use, or text + tool_use), each of which should be its own node. So parsing has two layers: **record** (one JSONL line) → **node(s)** (one per content block, or one for non-message record types).

```ts
interface TrajectoryNode {
  id: string;                 // record.uuid, or `${record.uuid}#${blockIndex}` for content blocks
  recordUuid: string;         // always the owning record's uuid (for detail modal / raw lookup)
  parentId: string | null;    // see linking rules below
  kind: NodeKind;
  timestamp: string;
  sessionId: string;
  isSidechain: boolean;
  agentId?: string;           // for subagent_spawn nodes: which subagents/agent-<id>.jsonl to load on drill-down
  spawnDepth?: number;        // from the subagent's meta.json, for recursive nesting
  toolUseId?: string;         // for tool_use / tool_result nodes, the pairing id
  toolName?: string;          // "Bash", "Write", "Agent", ...
  summary: string;            // one-line label shown on the graph node (truncated)
  raw: unknown;                // original record (+ block, if applicable) for the detail modal
}
```

### 1.3 Linking rules (building the tree from a flat record list)

1. **Primary chain**: `parentId = record.parentUuid` for the node representing the first/only block of that record; content blocks within one record chain off each other in array order.
2. **Tool pairing**: a `tool_result` node's real predecessor for graph purposes is its matching `tool_use` node (same `toolUseId`), not necessarily the literal previous record — attach it as that `tool_use` node's child even if `parentUuid` disagrees, and prefer the top-level `toolUseResult` field over the inline `tool_result` content string for the detail view (it's richer, e.g. full file contents for a Write).
3. **Subagent linking — confirmed via live capture, not inline sidechains**: subagent transcripts are **separate files**, not `isSidechain: true` records mixed into the main file. Layout: `<session-dir>/subagents/agent-<agentId>.jsonl` + a sibling `agent-<agentId>.meta.json` (`{agentType, description, toolUseId, spawnDepth}`). The `toolUseId` in the meta file is the bridge back to the parent's `Agent` tool_use node. The subagent `.jsonl` is otherwise a structurally normal session (same record/block/linking rules apply recursively — `spawnDepth` tells us how deep), just with `isSidechain: true` + `agentId` stamped on every record, plus extra `attachment` records (`deferred_tools_delta`, `skill_listing`) that are session-setup noise and get filtered like other bookkeeping types. So: `subagent_spawn` nodes don't have inline children pulled from the same file — they carry a *reference* (`agentId`) that the loader resolves to a second `ParsedSession`, lazily, on drill-down.
4. **Async completion linking**: the `Agent` tool_use's immediate `toolUseResult` is just an async-launch ack (`{isAsync: true, status: "async_launched", agentId, outputFilePath, ...}`), not the real answer. The subagent's actual completion shows up later in the parent file as a separate synthetic `user`-role "task-notification" record, linked back via `sourceToolAssistantUUID` (matching the `Agent` tool_use's owning assistant-message uuid) rather than via `tool_use_id` pairing. Treat this as a second edge type (`spawn_result`) distinct from normal `tool_use`→`tool_result` pairing.
5. Anything left unattached after these passes (orphans, e.g. `mode`/`file-history-*` records with no message content) becomes a `system_event` node parented on the nearest preceding record in file order — these are filtered out of the graph by default and only shown via a toggle.

### 1.4 Output shape from the parser

```ts
interface ParsedSession {
  sessionId: string;
  projectPath: string;
  aiTitle?: string;
  mainTrajectory: TrajectoryNode;      // root node, .children recursively populated
  subagents: Map<string, SubagentRef>; // agentId -> pointer + metadata, NOT the parsed content
  stats: { messageCount: number; toolCallCount: number; durationMs: number; gitBranch?: string };
}

interface SubagentRef {
  agentId: string;
  filePath: string;      // <session-dir>/subagents/agent-<agentId>.jsonl
  agentType: string;      // from meta.json
  description: string;
  spawnDepth: number;
  spawnNodeId: string;    // the subagent_spawn node in the parent tree that references it
}
```

Parse once per session file, memoize (`ParsedSession` cached by session file path + mtime) — files can be hundreds of KB and shouldn't be re-parsed on every graph interaction. Subagent files are **not** eagerly parsed into `ParsedSession.subagents` — only their `meta.json` + file path are indexed at parse time; the actual `agent-<agentId>.jsonl` is parsed into its own `ParsedSession` lazily, the first time the user drills into it (same parser, different entry file — see §1.3 rule 3/4).

## 2. Component breakdown

### Pages

- **HomePage** — `PathResolverForm` (username → default `/home/<user>/.claude`, "advanced" toggle for a raw path). Validates the resolved path has a `projects/` dir before navigating on.
- **ProjectListPage** — grid/list of `ProjectCard`s (one per `projects/` subdir): decoded path, session count, most recent activity.
- **SessionListPage** — list of `SessionCard`s for the chosen project: AI title (fallback: first user message truncated), timestamp, message/tool counts, git branch.
- **TrajectoryViewerPage** — the graph itself, for either the main session or a drilled-into subagent (same component, different `ParsedSession` root — see navigation state below).

### Trajectory viewer internals

- **TrajectoryGraph** — the canvas/SVG node-link renderer (a library like React Flow is a reasonable fit if the stack ends up React-based: gives free pan/zoom/layout primitives). Takes a `TrajectoryNode` tree, lays it out top-to-bottom or left-to-right by timestamp/depth.
  - **GraphNode** — colored by `kind`, shows `summary`, click opens the detail modal. A `subagent_spawn` node renders visually distinct (e.g. a badge/portal icon) and shows a child-count badge when collapsed.
  - **GraphEdge** — connects `parentId` → `id`; style/dim edges into a collapsed subagent group differently from normal flow edges.
- **NodeDetailModal** — dispatches to a kind-specific detail view by `node.kind`:
  - `UserMessageDetail`, `AssistantTextDetail`, `ThinkingDetail` — render markdown/text.
  - `ToolUseDetail` — tool name + formatted `input`.
  - `ToolResultDetail` — prefers `toolUseResult` over the inline result string; renders diffs for Edit, file content for Write/Read, stdout/stderr for Bash, etc. (kind-of-tool-specific sub-renderers here too).
  - `SubagentSpawnDetail` — shows the instruction (`tool_use.input`, e.g. the `prompt` field), the subagent's final report (`toolUseResult`/paired `tool_result`), and a **"View subagent trajectory"** button.
- **Legend** — static color key for `NodeKind`.
- **FilterBar** — toggles: show system events, collapse thinking by default, collapse all subagents.

### Navigation between main trajectory and subagent trajectories

Model this as a **breadcrumb stack**, not a route replace, so "back" is cheap and the graph doesn't need to be re-fetched:

```ts
interface ViewStack {
  frames: Array<{ label: string; root: TrajectoryNode }>; // [mainSession, subagent1, subagent1.2, ...]
}
```

`SubagentSpawnDetail`'s button pushes a frame — it resolves `parsedSession.subagents.get(node.agentId)` to get the `filePath`, calls `getSession(filePath)` (parsed lazily, then cached same as any other session), and pushes its `mainTrajectory` as the new frame root. A `TrajectoryBreadcrumbs` component above the graph renders the stack and lets you jump back to any ancestor level. This reuses the exact same `TrajectoryGraph`/`NodeDetailModal` components for every level — a subagent's own trajectory is rendered identically to the main one, it's just a `ParsedSession` loaded from a `subagents/agent-<id>.jsonl` file instead of a top-level session file.

### Service / data-access layer

Since this reads arbitrary local filesystem paths (potentially another user's `.claude` folder on the same machine), file access can't be pure client-side JS — needs a small backend layer:

- `listProjects(claudeRoot)` → decode `projects/*` dir names to paths + stat summary.
- `listSessions(projectDir)` → stat each `*.jsonl`, peek first line for `cwd`/lightweight fallback title without full parse.
- `getSession(sessionFilePath)` → full parse → `ParsedSession` (this is the expensive one; cache by path+mtime). Works identically whether `sessionFilePath` is a top-level session or a `subagents/agent-<agentId>.jsonl` file — the only difference is which directory it's found under.

All three should validate/normalize input paths server-side and treat `~/.claude` as strictly read-only (open files read-only, no writes ever). If we go with Jac for the stack, this maps directly onto `def:pub` server endpoints per `jac-sv-endpoints`, with the parse/link logic in a plain server module and the graph/modal components as client `.jac` components per `jac-cl-components` / `jac-cl-organization`.

## Implementation status

- **Server data-access layer: built and verified (2026-08-17)** — `logs/store.jac`, wired into `main.jac`. `list_projects`, `list_sessions`, `get_session` all implemented per §1/§2 above and hit against real `~/.claude` data over `/function/*` RPC:
  - `list_projects("/home/imrui/.claude")` → correct 3 projects, decoded paths, session counts, last-activity.
  - `list_sessions(<project_dir>)` → correct `ai_title`, first-message preview, message/tool counts.
  - `get_session(<session_file>)` → 368-node tree; the real captured subagent's `subagent_spawn` node correctly resolved `agent_id` via the async `toolUseResult`, and its `tool_result` (async-launch ack) reparented under it as designed.
  - `get_session` run again directly on `subagents/agent-<id>.jsonl` (recursive case) parsed correctly with the same code path — confirms §1.3 rule 3's "same parser, different entry file" claim.
  - Bad paths (`list_projects`/`list_sessions` on a nonexistent dir) degrade to `[]` rather than erroring.
- **Client: built (2026-08-17).** File-based routing (`pages/`): `/` (HomeShell — username or advanced full-path form), `/projects?claudeRoot=` (ProjectListShell), `/sessions?projectDir=` (SessionListShell), `/trajectory?file=` (TrajectoryShell). All feature components live in `logs/` alongside `store.jac`, per the stateful-shell pattern — one shell per page owns fetch/state, stateless `*Card` components render list rows.
  - `logs/TrajectoryGraph.jac` — React Flow wrapper; `buildGraphElements` does a from-scratch tidy-tree layout (post-order leaf-counter x-position, depth-based y) since no layout library is installed. `logs/TrajGraphNode.jac` is the custom node renderer, colored via `logs/nodeKind.jac`.
  - `logs/TrajectoryShell.jac` holds the `ViewFrame` breadcrumb stack described in §2 "Navigation between main trajectory and subagent trajectories" — pushing a subagent frame calls `get_session(ref.file_path)` and re-renders the same `TrajectoryGraph`/`NodeDetailModal` against the new root, exactly as designed.
  - `logs/NodeDetailModal.jac` dispatches by `node.kind`, parsing `raw_json` client-side via `JSON.parse` (browser global, no import needed).
  - Verified: `jac check .` passes clean across all 28 files (only pre-existing shadcn-template warnings + documented `new(URLSearchParams, ...)` false-positive warnings remain). Every compiled client module was fetched from the Vite dev server directly (`/compiled/<module>.js`) and returns 200 — no unresolved imports or build errors. The backend RPC layer was re-verified live against real `~/.claude` data after the client wiring.
  - **Not yet verified: actual browser rendering/interaction.** No Chrome/Chromium binary is available in this environment, so `jac browse` (the intended QA path) could not run. The UI has only been checked at the compile/bundle level, not visually or interactively — worth a real browser pass before calling this done.

## Open questions to settle before/while building
- Graph library choice once the frontend stack is picked (React Flow, or hand-rolled SVG if we want tighter control over the "portal into subagent" transition animation).
- How deep do we auto-expand nested subagents by default — always collapsed one level at a time is the safe default per the earlier tradeoff discussion.
- ~~Do we need real sidechain sample data to validate the linking rules~~ — validated 2026-08-17 via a live subagent spawn; see INVESTIGATE.md "Subagent transcripts — confirmed structure". The linking model in §1.3 above reflects the real (file-per-subagent) shape, not the originally-guessed inline-sidechain shape.
- Not yet observed: a nested subagent-of-subagent (`spawnDepth > 1`) or a **synchronous** subagent completion (our capture used the async path — need to confirm whether sync subagents pair their result via plain `tool_use_id` instead of `sourceToolAssistantUUID`).
