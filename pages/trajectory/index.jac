import from "@jac/runtime" { useLocation }
import from ...logs.TrajectoryShell { TrajectoryShell }

def:pub TrajectoryPage() -> JsxPage {
    location = useLocation();
    params = new(URLSearchParams, location.search);  # jac:ignore[E1053]
    file: str = (params.get("file") or "") as str;  # jac:ignore[E1031]

    if not file {
        return <div className="p-6 text-sm text-muted-foreground">No session file selected.</div>;
    }

    <TrajectoryShell filePath={file} />
}
