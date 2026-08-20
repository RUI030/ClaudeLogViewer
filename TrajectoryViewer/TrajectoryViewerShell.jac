"""TrajectoryViewer - Client-Side UI.

Main shell component for the trajectory viewer feature.
Implements the UI for browsing projects and viewing trajectory graphs.
"""

import from endpoints { TrajectoryMessage, TrajectoryEdge, ListTrajectories, ListProjects, PostTrajectoryMessage }
import from trajectories { scan_claude_directory, read_jsonl_file, parse_jsonl_record, load_trajectory_data, get_project_metadata, filter_trajectory_nodes, build_graph_data, export_graph_data }
import from "@jac/runtime" { Link, Button, Card, Badge }

def:pub TrajectoryViewerShell -> JsxElement {
    has username: str = "",
        claude_dir: str = "",
        projects: list[dict] = [],
        selectedProject: str = "",
        trajectoryNodes: list[dict] = [],
        trajectoryEdges: list[dict] = [],
        filteredNodes: list[dict] = [],
        filters: dict[str, bool] = {"user": True, "llm": True, "tool_call": True, "tool_result": True};

    async can with entry {
        detectUsername();
        loadProjects();
        loadFiltersFromStorage();
    }

    async def detectUsername -> None {
        username = localStorage.getItem("claude_log_viewer_username") or "";
        if username == "" {
            username = "Anonymous";
            try {
                localStorage.setItem("claude_log_viewer_username", username);
            } except Exception {
                console.log("Error setting username in Local Storage");
            }
        }
    }

    async def loadProjects -> None {
        try {
            result = root spawn ListProjects();
            projects = [];
            for p in result.reports {
                projects = projects + [{
                    "name": p.name,
                    "path": "projects/" + p.name + ".jsonl",
                    "jsonl_count": p.jsonl_count,
                    "total_size": p.total_size,
                    "date": p.date,
                }];
            }
        } except Exception as e {
            console.log("Error loading projects:", e);
        }
    }

    async def loadProject(projectId: str) -> None {
        trajectoryNodes = [];
        trajectoryEdges = [];
        try {
            project = None;
            for p in projects {
                if p["name"] == projectId {
                    project = p;
                    break;
                }
            }
            if project is not None {
                project_path = project["path"];
                nodes = await load_trajectory_data(project_path);
                edges = await load_trajectory_data(project_path);
                trajectoryNodes = nodes;
                trajectoryEdges = edges;
                # Filter nodes based on current filter state
                filteredNodes = filter_trajectory_nodes(trajectoryNodes, filters);
            }
        } except Exception as e {
            console.log("Error loading project:", projectId, e);
        }
    }

    async def toggleFilter(nodeType: str) -> None {
        filters[nodeType] = not filters.get(nodeType, True);
        try {
            localStorage.setItem("claude_log_viewer_filters", json.dumps(filters));
        } except Exception {
            console.log("Error saving filters to Local Storage");
        }
    }

    async def handleProjectSelect(projectId: str) -> None {
        selectedProject = projectId;
        await loadProject(projectId);
    }

    def handleNodeClick(n: dict) -> None {
        console.log("Node clicked:", n);
    }

    def loadFiltersFromStorage -> None {
        try {
            stored_filters = localStorage.getItem("claude_log_viewer_filters");
            if stored_filters is not None {
                filters = json.loads(stored_filters);
            }
        } except Exception {
            console.log("Error loading filters from Local Storage");
        }
    }

    <div className="max-w-7xl mx-auto p-6">
        <h1 className="text-3xl font-bold mb-6 text-gray-800">ClaudeLogViewer</h1>

        <ProjectList projects={projects} onSelect={lambda (projectId: str) { handleProjectSelect(projectId); }} selected={selectedProject}/>

        {selectedProject != "" and {
            <TrajectoryGraph nodes={filteredNodes} edges={trajectoryEdges} filters={filters} onNodeClick={handleNodeClick}/>,
            <FilterPanel filters={filters} onToggle={lambda (nodeType: str) { toggleFilter(nodeType); }}/>,
            <Legend/>
        }}
    </div>
}
