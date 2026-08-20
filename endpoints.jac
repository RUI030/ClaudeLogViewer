"""endpoints.jac - Server-Side Data Layer.

Trajectory messages are stored as `TrajectoryMessage` nodes on the graph and persist across
restarts. The walkers below are the API the client calls with `root spawn`.

They are `:pub`, so they need no login: `root` is the shared global graph and
every visitor reads and writes the same trajectory data.
"""

node Project {
    has name: str,
        jsonl_count: int = 0,
        total_size: int = 0,
        date: str = "";
}

node TrajectoryMessage {
    has uuid: str,
        content: str,
        timestamp: str,
        parentUuid: str?;
        messageType: str = "user" | "assistant";
        nodeType: str = "user" | "llm" | "tool_call" | "tool_result";
        metadata: dict[str, any] = {};
}

node TrajectoryEdge {
    has fromUuid: str,
        toUuid: str;
}

"""List all trajectory messages in the graph."""
walker:pub ListTrajectories {
    has reports: list[TrajectoryMessage] = [];

    can collect with Root entry {
        visit [-->];
    }

    can gather with TrajectoryMessage entry {
        report here;
    }
}

"""List all projects in the .claude directory."""
walker:pub ListProjects {
    has reports: list[Project] = [];

    can collect with Root entry {
        visit [-->];
    }

    can gather with Project entry {
        report here;
    }
}

"""Append a new trajectory message and report the created node."""
def:pub PostTrajectoryMessage(uuid: str, messageType: str, nodeType: str, content: str, timestamp: str, metadata: dict[str, any], parentUuid: str?) -> TrajectoryMessage {
    return TrajectoryMessage(uuid=uuid, messageType=messageType, nodeType=nodeType, content=content, timestamp=timestamp, metadata=metadata, parentUuid=parentUuid);
}
