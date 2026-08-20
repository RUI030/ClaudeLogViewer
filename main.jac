"""ClaudeLogViewer - Entry Point.

Combines server-side endpoints with the client-side UI.
"""

# Server-side imports
import from endpoints { TrajectoryMessage, TrajectoryEdge, ListTrajectories, ListProjects, PostTrajectoryMessage }

# Client-side UI
import from .TrajectoryViewer { TrajectoryViewerShell }

def:pub app -> JsxElement {
    <TrajectoryViewerShell/>
}
