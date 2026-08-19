import from "@jac/runtime" { useLocation }
import from ...logs.SessionListShell { SessionListShell }

def:pub SessionsPage() -> JsxPage {
    location = useLocation();
    params = new(URLSearchParams, location.search);  # jac:ignore[E1053]
    projectDir: str = (params.get("projectDir") or "") as str;  # jac:ignore[E1031]

    if not projectDir {
        return <div className="p-6 text-sm text-muted-foreground">No project selected.</div>;
    }

    <SessionListShell projectDir={projectDir} />
}
