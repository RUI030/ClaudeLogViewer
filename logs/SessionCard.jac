import from .store { SessionSummary }
import from "..components.ui.card" { Card, CardHeader, CardTitle, CardDescription, CardContent }
import from "..components.ui.badge" { Badge }

def:pub SessionCard(session: SessionSummary, onOpen: Callable[[SessionSummary], None]) -> JsxElement {
    def handle_click(e: MouseEvent) {
        onOpen(session);
    }

    title = session.ai_title if session.ai_title else (session.first_user_message if session.first_user_message else session.session_id);

    <Card className="cursor-pointer transition-colors hover:bg-muted/50" onClick={handle_click}>
        <CardHeader>
            <CardTitle className="truncate">{title}</CardTitle>
            <CardDescription>{session.last_timestamp}{" · " + session.git_branch if session.git_branch else ""}</CardDescription>
        </CardHeader>
        <CardContent className="flex gap-2">
            <Badge variant="outline">{str(session.message_count)} messages</Badge>
            <Badge variant="outline">{str(session.tool_call_count)} tools</Badge>
        </CardContent>
    </Card>
}
