import from "@jac/runtime" { useLocation }
import from ...logs.ProjectListShell { ProjectListShell }

def:pub ProjectsPage() -> JsxPage {
    location = useLocation();
    params = new(URLSearchParams, location.search);  # jac:ignore[E1053]
    claudeRoot: str = (params.get("claudeRoot") or "") as str;  # jac:ignore[E1031]

    if not claudeRoot {
        return <div className="p-6 text-sm text-muted-foreground">No .claude path given.</div>;
    }

    <ProjectListShell claudeRoot={claudeRoot} />
}
