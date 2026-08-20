# ClaudeLogViewer

## Purpose

A Jac web app that visualizes Claude Code AI trajectories as an interactive graph. Users provide a path to a `.claude` directory and can browse through projects, seeing each message and tool interaction as colored nodes connected by edges.

## Project Structure

```
ClaudeLogViewer/
  ├── main.jac                    # Entry point: def:pub app
  ├── endpoints.jac               # Server: schema + walkers
  ├── trajectories.sv.jac         # Server: JSONL reader + graph builder
  ├── TrajectoryViewer/
  │   ├── TrajectoryViewerShell.jac      # Client: main component
  │   ├── ProjectList.jac         # Client: project list
  │   ├── TrajectoryGraph.jac     # Client: D3.js graph
  │   ├── FilterPanel.jac         # Client: filter controls
  │   └── Legend.jac              # Client: color legend
  ├── assets/
  │   └── main.css                # TailwindCSS import
  └── jac.toml                    # Project config
```

## What Has Been Built

### ✅ Done
- **Server schema**: `TrajectoryMessage`, `TrajectoryEdge` nodes in `endpoints.jac`
- **Walkers**: `ListTrajectories`, `ListProjects`, `ParseTrajectory` (defined but don't actually read JSONL files)
- **Client shell**: `TrajectoryViewerShell` with state fields and handler stubs
- **UI components**: `ProjectList`, `TrajectoryGraph`, `FilterPanel`, `Legend` (basic JSX, no real functionality)
- **Entry point**: `main.jac` renders `<TrajectoryViewerShell/>`
- **Project config**: `jac.toml` with dependencies

### ❌ Missing
- Server-side JSONL processing: No actual file reader/parser
- Client handler implementations: `TrajectoryViewerShell.impl.jac` is a stub
- D3.js graph rendering: `TrajectoryGraph.jac` has basic SVG but no D3.js logic
- Content type detection: No logic to identify text/thinking/tool_use/tool_result
- Filter logic: `FilterPanel.jac` exists but doesn't wire to graph
- Local Storage: No persistence for user preferences
- Styling: No `assets/main.css` with TailwindCSS import
- Error handling: No try/except on data loading

## Data Format

The app reads `.jsonl` files from `~/.claude/projects/<project-name>/`. Each line is a JSON object with:
- `type`: "user" or "assistant"
- `message.content`: text, thinking, or tool_use/tool_result
- `parentUuid`: links messages into a tree
- `timestamp`: when the message was created
- `usage`: token counts

## Graph Building Logic

Parse each JSONL line to extract nodes:
- **User(Message)**: `type="user"` with text content → Green
- **LLM(Message)**: `type="assistant"` with text content → Blue
- **Tool Call**: `type="assistant"` with `content[0].type="tool_use"` → Orange
- **Tool Result**: `type="user"` with `content[0].type="tool_result"` → Purple

Build edges from `parentUuid` links: each node points to its parent.

## Key Implementation Details

- Use vanilla JavaScript + D3.js for graph rendering
- File API for directory scanning (no server needed)
- Force-directed layout with zoom/pan controls
- Click nodes to see detailed message content
- Hover for tooltips with brief info
- Toggle visibility of node types via filter panel

## Design Decisions

- **Single-file-per-feature**: Keep it simple, no build tools
- **D3.js**: Lightweight but powerful for graph visualization
- **File API**: No server needed, works entirely in browser
- **Color coding**: Distinct colors for 4 node types for quick visual parsing

## Running

Open `index.html` in a browser. No build step, no server needed.
