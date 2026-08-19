import from logs.store {
    list_projects, list_sessions, get_session,
    ProjectSummary, SessionSummary, ParsedSession,
    TrajectoryNode, SubagentRef, SessionStats,
}

import ".styles.global.css";

def:pub app(children: any) -> JsxElement {
    return <>{children}</>;
}
