"""trajectories.sv.jac - Server-side JSONL processing and graph building.

This module handles:
- Scanning .claude directory for projects
- Reading and parsing JSONL files
- Building trajectory graphs (nodes and edges)
- Detecting content types (text/thinking/tool_use/tool_result)
"""

import glob;

# Module-level state
glob _CLAUDE_DIR: str = ""
glob _PROJECTS: list[dict] = []

"""Scan the .claude directory and find all projects."""
def:pub scan_claude_directory(claude_dir: str) -> list[dict] {
    _CLAUDE_DIR = claude_dir;
    projects = [];
    try {
        # List directory entries
        entries = glob _CLAUDE_DIR.listdir();
        for entry in entries {
            if entry.endswith(".jsonl") {
                project = {
                    "name": entry[:-6],
                    "path": glob _CLAUDE_DIR.path() + "/" + entry,
                    "file_count": 1,
                    "size": 0,
                    "date": "",
                };
                projects = projects + [project];
            }
        }
        return projects;
    } except Exception as e {
        console.log("Error scanning directory:", claude_dir, e);
        return [];
    }
}

"""Read a JSONL file and parse each line into a dictionary."""
def:pub read_jsonl_file(file_path: str) -> list[dict] {
    lines = [];
    try {
        # Read file content
        content = str(glob file_path.read());
        # Split by newlines
        raw_lines = content.split("\n");
        for line in raw_lines {
            if line.strip() != "" {
                # Parse JSON object
                record = json.loads(line);
                lines = lines + [record];
            }
        }
    } except Exception as e {
        console.log("Error reading JSONL file:", file_path, e);
    }
    return lines;
}

"""Parse a single JSONL record into trajectory nodes and edges."""
def:pub parse_jsonl_record(record: dict) -> tuple[list, list] {
    nodes = [];
    edges = [];
    try {
        # Extract basic fields
        uuid = record.get("uuid", "");
        node_type = record.get("type", "");
        message = record.get("message", {});
        content = message.get("content", []);
        parent_uuid = record.get("parentUuid", None);

        # Determine content type
        content_type: str = "";
        content_text: str = "";
        tool_name: str = "";
        tool_input: str = "";
        tool_result_content: str = "";

        if content and len(content) > 0 {
            part = content[0];
            part_type = part.get("type", "");

            if part_type == "text" {
                content_type = "text";
                content_text = part.get("text", "");
            } else if part_type == "thinking" {
                content_type = "thinking";
                content_text = part.get("thinking", "");
            } else if part_type == "tool_use" {
                content_type = "tool_use";
                tool_name = part.get("name", "");
                tool_input = str(part.get("input", {}));
            } else if part_type == "tool_result" {
                content_type = "tool_result";
                tool_result_content = part.get("content", "");
            }
        }

        # Create trajectory message node
        if uuid != "" {
            trajectory_node = {
                "uuid": uuid,
                "type": node_type,
                "node_type": content_type,
                "content": content_text,
                "tool_name": tool_name,
                "tool_input": tool_input,
                "tool_result_content": tool_result_content,
                "timestamp": record.get("timestamp", ""),
                "parent_uuid": parent_uuid,
            };
            nodes = nodes + [trajectory_node];

            # Create edge if parent exists
            if parent_uuid is not None and parent_uuid != "" {
                edge = {
                    "from_uuid": parent_uuid,
                    "to_uuid": uuid,
                };
                edges = edges + [edge];
            }
        }
    } except Exception as e {
        console.log("Error parsing JSONL record:", record, e);
    }
    return (nodes, edges);
}

"""Load trajectory data for a specific project."""
def:pub load_trajectory_data(project_path: str) -> tuple[list, list] {
    nodes = [];
    edges = [];
    try {
        # Read JSONL file
        records = read_jsonl_file(project_path);
        # Parse each record
        for record in records {
            parsed_nodes, parsed_edges = parse_jsonl_record(record);
            nodes = nodes + parsed_nodes;
            edges = edges + parsed_edges;
        }
    } except Exception as e {
        console.log("Error loading trajectory data:", project_path, e);
    }
    return (nodes, edges);
}

"""Get project metadata (file count, size, date)."""
def:pub get_project_metadata(project_path: str) -> dict {
    metadata = {
        "name": "",
        "file_count": 0,
        "size": 0,
        "date": "",
    };
    try {
        # Get file info
        file_info = glob project_path.stat();
        metadata["name"] = project_path;
        metadata["file_count"] = 1;
        metadata["size"] = file_info.get("size", 0);
        metadata["date"] = file_info.get("modified", "");
    } except Exception as e {
        console.log("Error getting project metadata:", project_path, e);
    }
    return metadata;
}

"""Filter trajectory nodes by type."""
def:pub filter_trajectory_nodes(nodes: list[dict], filter_types: dict[str, bool]) -> list[dict] {
    filtered = [];
    for node in nodes {
        node_type = node.get("node_type", "");
        include = filter_types.get(node_type, True);
        if include {
            filtered = filtered + [node];
        }
    }
    return filtered;
}

"""Build graph data structure from trajectory nodes and edges."""
def:pub build_graph_data(nodes: list[dict], edges: list[dict]) -> dict {
    graph_data = {
        "nodes": nodes,
        "edges": edges,
        "node_count": len(nodes),
        "edge_count": len(edges),
    };
    return graph_data;
}

"""Export graph data as JSON."""
def:pub export_graph_data(graph_data: dict) -> dict {
    return {
        "nodes": [
            {
                "uuid": node["uuid"],
                "type": node["type"],
                "node_type": node["node_type"],
                "content": node["content"],
                "tool_name": node.get("tool_name", ""),
                "tool_input": node.get("tool_input", ""),
                "tool_result_content": node.get("tool_result_content", ""),
                "timestamp": node["timestamp"],
                "parent_uuid": node.get("parent_uuid"),
            }
            for node in graph_data["nodes"]
        ],
        "edges": [
            {
                "from_uuid": edge["from_uuid"],
                "to_uuid": edge["to_uuid"],
            }
            for edge in graph_data["edges"]
        ],
    };
}
