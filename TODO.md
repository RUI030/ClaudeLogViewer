# ClaudeLogViewer - Implementation TODO

## Architecture Patterns

### Server Side
- **Endpoints**: `def:pub` functions (RPC style) - parameters = request body, return type = response
- **Walkers**: `walker:pub` (REST style) - `has` fields = request body, `report` values = response
- **Entry**: `can ... with NodeType entry` (walker side: `self`=walker, `here`=current node)
- **Node**: `can ... with WalkerType entry` (node side: `self`=node, `visitor`=walker)
- **Traversal**: `visit [-->]` (outgoing), `visit [edge -->]` (edges only)

### Client Side
- **Components**: `def:pub ComponentName(props) -> JsxElement { ... }`
- **State**: `has` fields (compile to `useState`)
- **Effects**: `async can with entry` (compile to `useEffect`)
- **Events**: `def` methods with typed events (`MouseEvent`, `ChangeEvent`, `FormEvent`)
- **JSX**: `className` (not `class`), `{expr}` interpolation
- **Iteration**: `{for x in items { <li>{x}</li> }}` (statement slot)
- **NO `useState`/`useEffect`** — use Jac idioms

### Fullstack Patterns
- **Imports**: `import from .store { fn, Types }` (sibling = 1 dot)
- **Client calls server**: `await server_func(args)` (always await)
- **Server RPC**: `root spawn Walker(args)` (kwargs only)
- **Entry module import**: Name every endpoint in `main.jac`'s import list
- **`main.jac`**: Server imports first, then client section with JSX

## Implementation Plan

### Phase 1: Server-Side Data Layer (JSONL Reader + Graph Builder)

- [ ] **Create `trajectories.sv.jac`** with:
  - JSONL file reader (read `.jsonl` files from disk)
  - JSONL parser (parse lines into TrajectoryMessage nodes)
  - Graph builder (build edges from parentUuid links)
  - Content type detection (text/thinking/tool_use/tool_result)
  - Project info extractor (file count, size, date)

### Phase 2: Client Handler Implementations

- [ ] **Update `TrajectoryViewerShell.jac`**:
  - `loadProjects()` — call server walker, populate projects list
  - `loadProject(projectId)` — load trajectory data
  - `toggleFilter(nodeType)` — toggle filter state
  - `handleProjectSelect(projectId)` — update state
- [ ] **Add Local Storage** — persist filter preferences

### Phase 3: Graph Rendering (D3.js Integration)

- [ ] **Rewrite `TrajectoryGraph.jac`**:
  - Import D3.js from npm
  - Force-directed layout
  - Color mapping (green/blue/orange/purple)
  - Zoom/pan controls
  - Click handler for node details

### Phase 4: UI Components

- [ ] **Refactor `ProjectList.jac`** — use typed fields
- [ ] **Refactor `FilterPanel.jac`** — wire to graph state
- [ ] **Refactor `Legend.jac`** — use semantic colors

### Phase 5: Styling & Polish

- [ ] **Create `assets/main.css`** — TailwindCSS import
- [ ] **Install TailwindCSS** — `jac install --npm --dev tailwindcss @tailwindcss/vite`
- [ ] **Style all components** — cards, buttons, filters, legend
- [ ] **Add tooltips** — hover shows message details

### Phase 6: Testing & Launch

- [ ] **Validate JSONL parsing** — test against real data
- [ ] **Test graph rendering** — verify colors, layout
- [ ] **Test filter functionality** — show/hide node types
- [ ] **Test Local Storage** — persist preferences
- [ ] **Run `jac start --dev main.jac`** — serve the app
- [ ] **Fix any bugs** — browser console, compile errors

## Current Status

- [x] Read and understand Jac skill files
- [x] Clean up project structure (remove stale files, unused directories)
- [x] Update CLAUDE.md with project observation
- [x] Update TODO.md with proper phases
- [x] Implement `trajectories.sv.jac` with real JSONL reader
- [ ] Fix validation errors in all files
- [ ] Implement TrajectoryViewerShell component
- [ ] Implement TrajectoryGraph component with D3.js
- [ ] Add proper styling with TailwindCSS
- [ ] Test the app

## Next Steps

1. Validate JSONL parsing against real data
2. Test server functions
3. Implement client handlers
4. Implement D3.js graph rendering
5. Add styling and polish
6. Test end-to-end
