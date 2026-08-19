glob KIND_COLORS: dict[str, str] = {
    "user_message": "#3b82f6",
    "assistant_text": "#6366f1",
    "thinking": "#a855f7",
    "tool_use": "#f59e0b",
    "tool_result": "#eab308",
    "subagent_spawn": "#ec4899",
    "system_event": "#6b7280",
};

glob KIND_LABELS: dict[str, str] = {
    "user_message": "User",
    "assistant_text": "Assistant",
    "thinking": "Thinking",
    "tool_use": "Tool call",
    "tool_result": "Tool result",
    "subagent_spawn": "Subagent",
    "system_event": "Event",
};

def:pub kindColor(kind: str) -> str {
    return KIND_COLORS[kind] if kind in KIND_COLORS else "#6b7280";
}

def:pub kindLabel(kind: str) -> str {
    return KIND_LABELS[kind] if kind in KIND_LABELS else kind;
}
