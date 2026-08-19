import from .store { ProjectSummary }
import from "..components.ui.card" { Card, CardHeader, CardTitle, CardDescription, CardContent }
import from "..components.ui.badge" { Badge }

def:pub ProjectCard(project: ProjectSummary, onOpen: Callable[[ProjectSummary], None]) -> JsxElement {
    def handle_click(e: MouseEvent) {
        onOpen(project);
    }

    <Card className="cursor-pointer transition-colors hover:bg-muted/50" onClick={handle_click}>
        <CardHeader>
            <CardTitle className="truncate">{project.decoded_path}</CardTitle>
            <CardDescription>Last active {project.last_activity if len(project.last_activity) > 0 else "unknown"}</CardDescription>
        </CardHeader>
        <CardContent>
            <Badge variant="outline">{str(project.session_count)} session{"s" if project.session_count != 1 else ""}</Badge>
        </CardContent>
    </Card>
}
