"""ProjectList - Component for displaying projects.

Shows a list of available projects with metadata like file count and size.
"""

import from "@jac/runtime" { Card, Button }

def:pub ProjectList(projects: list[dict] = [], onSelect: (str) -> None, selected: str = "") -> JsxElement {
    <div className="mb-6">
        <h2 className="text-2xl font-semibold mb-4 text-gray-700">Projects</h2>

        {for project in projects {
            <Card className="p-4 mb-2 border border-gray-200 hover:border-blue-500 transition-colors" key={project["name"]}>
                <h3 className="text-lg font-medium text-gray-800 mb-2">{project["name"]}</h3>
                <p className="text-sm text-gray-600">
                    {project["jsonl_count"]} JSONL files, {project["total_size"]} bytes
                </p>
                <Button className="mt-2 bg-blue-500 text-white hover:bg-blue-600" onClick={lambda () -> onSelect(project["name"])}>
                    View Trajectory
                </Button>
            </Card>
        }}
    </div>
}
