import os;
import glob;
import json;
import from datetime { datetime }

# ---------------------------------------------------------------------------
# Wire types (see DESIGN.md - Data model)
# ---------------------------------------------------------------------------

obj ProjectSummary {
    has dir_name: str;
    has decoded_path: str;
    has session_count: int;
    has last_activity: str;
}

obj SessionSummary {
    has session_id: str;
    has file_path: str;
    has ai_title: str | None = None;
    has first_user_message: str | None = None;
    has message_count: int = 0;
    has tool_call_count: int = 0;
    has last_timestamp: str = "";
    has git_branch: str | None = None;
    has size_bytes: int = 0;
}

obj TrajectoryNode {
    has id: str;
    has record_uuid: str;
    has parent_id: str | None = None;
    has kind: str = "system_event";
    has timestamp: str = "";
    has is_sidechain: bool = False;
    has agent_id: str | None = None;
    has tool_use_id: str | None = None;
    has tool_name: str | None = None;
    has summary: str = "";
    has raw_json: str = "";
    has children: list[TrajectoryNode] = [];
}

obj SubagentRef {
    has agent_id: str;
    has file_path: str;
    has agent_type: str = "";
    has description: str = "";
    has spawn_depth: int = 1;
    has spawn_node_id: str = "";
}

obj SessionStats {
    has message_count: int = 0;
    has tool_call_count: int = 0;
    has duration_ms: int = 0;
    has git_branch: str | None = None;
}

obj ParsedSession {
    has session_id: str;
    has project_path: str;
    has main_trajectory: TrajectoryNode;
    has stats: SessionStats;
    has ai_title: str | None = None;
    has subagents: list[SubagentRef] = [];
}

# ---------------------------------------------------------------------------
# Path helpers
# ---------------------------------------------------------------------------

def _decode_project_path(dir_name: str) -> str {
    return dir_name.replace("-", "/");
}

def _claude_root_valid(claude_root: str) -> bool {
    return os.path.isdir(os.path.join(claude_root, "projects"));
}

# ---------------------------------------------------------------------------
# Project / session listing (lightweight - no full trajectory parse)
# ---------------------------------------------------------------------------

def:pub list_projects(claude_root: str) -> list[ProjectSummary] {
    projects_dir = os.path.join(claude_root, "projects");
    if not os.path.isdir(projects_dir) {
        return [];
    }

    results: list[ProjectSummary] = [];
    for dir_name in sorted(os.listdir(projects_dir)) {
        full_dir = os.path.join(projects_dir, dir_name);
        if not os.path.isdir(full_dir) {
            continue;
        }
        session_files = glob.glob(os.path.join(full_dir, "*.jsonl"));
        if len(session_files) == 0 {
            continue;
        }
        mtimes: list[float] = [os.path.getmtime(f) for f in session_files];
        last_mtime: float = max(mtimes) if len(mtimes) > 0 else 0.0;
        last_activity = datetime.fromtimestamp(last_mtime).isoformat() if last_mtime > 0.0 else "";
        results.append(ProjectSummary(
            dir_name=dir_name,
            decoded_path=_decode_project_path(dir_name),
            session_count=len(session_files),
            last_activity=last_activity,
        ));
    }

    results.sort(key=lambda (p: ProjectSummary) { p.last_activity }, reverse=True);
    return results;
}

def:pub list_sessions(project_dir: str) -> list[SessionSummary] {
    if not os.path.isdir(project_dir) {
        return [];
    }
    results: list[SessionSummary] = [];
    for file_path in sorted(glob.glob(os.path.join(project_dir, "*.jsonl"))) {
        results.append(_summarize_session(file_path));
    }
    results.sort(key=lambda (s: SessionSummary) { s.last_timestamp }, reverse=True);
    return results;
}

def _extract_first_text(blocks: list) -> str | None {
    for block in blocks {
        if isinstance(block, dict) and block.get("type") == "text" {
            text = block.get("text");
            if isinstance(text, str) and len(text) > 0 {
                return text;
            }
        }
    }
    return None;
}

def _summarize_session(file_path: str) -> SessionSummary {
    session_id = os.path.splitext(os.path.basename(file_path))[0];
    ai_title: str | None = None;
    first_user_message: str | None = None;
    message_count = 0;
    tool_call_count = 0;
    last_timestamp = "";
    git_branch: str | None = None;

    with open(file_path, "r") as fh {
        for raw_line in fh {
            line = raw_line.strip();
            if len(line) == 0 {
                continue;
            }
            try {
                record: dict = json.loads(line) as dict;
            } except Exception {
                continue;
            }

            rtype = record.get("type");
            ts = record.get("timestamp");
            if isinstance(ts, str) and len(ts) > 0 {
                last_timestamp = ts;
            }
            if git_branch is None {
                gb = record.get("gitBranch");
                if isinstance(gb, str) and len(gb) > 0 {
                    git_branch = gb;
                }
            }

            if rtype == "ai-title" {
                title = record.get("aiTitle");
                if isinstance(title, str) {
                    ai_title = title;
                }
            } elif rtype == "user" or rtype == "assistant" {
                message_count += 1;
                message = record.get("message");
                content = message.get("content") if isinstance(message, dict) else None;
                if isinstance(content, list) {
                    for block in content {
                        if isinstance(block, dict) and block.get("type") == "tool_use" {
                            tool_call_count += 1;
                        }
                    }
                    if first_user_message is None and rtype == "user" {
                        text = _extract_first_text(content);
                        if text is not None {
                            first_user_message = text[:200];
                        }
                    }
                } elif isinstance(content, str) {
                    if first_user_message is None and rtype == "user" and len(content) > 0 {
                        first_user_message = content[:200];
                    }
                }
            }
        }
    }

    return SessionSummary(
        session_id=session_id,
        file_path=file_path,
        ai_title=ai_title,
        first_user_message=first_user_message,
        message_count=message_count,
        tool_call_count=tool_call_count,
        last_timestamp=last_timestamp,
        git_branch=git_branch,
        size_bytes=os.path.getsize(file_path),
    );
}

# ---------------------------------------------------------------------------
# Full trajectory parse (see DESIGN.md S1.3 linking rules)
# ---------------------------------------------------------------------------

def _classify_block(role: str, block_type: str, tool_name: str | None) -> str {
    if block_type == "text" {
        return "user_message" if role == "user" else "assistant_text";
    } elif block_type == "thinking" {
        return "thinking";
    } elif block_type == "tool_use" {
        if tool_name == "Agent" or tool_name == "Task" {
            return "subagent_spawn";
        }
        return "tool_use";
    } elif block_type == "tool_result" {
        return "tool_result";
    }
    return "system_event";
}

def _block_summary(kind: str, block: dict) -> str {
    if kind == "user_message" or kind == "assistant_text" {
        text = block.get("text");
        return (text as str)[:120] if isinstance(text, str) else "";
    }
    if kind == "thinking" {
        text = block.get("thinking");
        return (text as str)[:120] if isinstance(text, str) else "";
    }
    if kind == "tool_use" or kind == "subagent_spawn" {
        name = block.get("name");
        return name as str if isinstance(name, str) else "tool_use";
    }
    if kind == "tool_result" {
        content = block.get("content");
        if isinstance(content, str) {
            return content[:120];
        }
        return "tool_result";
    }
    return kind;
}

obj _NodeDraft {
    has id: str;
    has record_uuid: str;
    has parent_id: str | None = None;
    has kind: str = "system_event";
    has timestamp: str = "";
    has is_sidechain: bool = False;
    has agent_id: str | None = None;
    has tool_use_id: str | None = None;
    has tool_name: str | None = None;
    has summary: str = "";
    has raw_json: str = "";
}

def _parse_records(file_path: str) -> list[dict] {
    records: list[dict] = [];
    with open(file_path, "r") as fh {
        for raw_line in fh {
            line = raw_line.strip();
            if len(line) == 0 {
                continue;
            }
            try {
                records.append(json.loads(line) as dict);
            } except Exception {
                continue;
            }
        }
    }
    return records;
}

def:pub get_session(session_file_path: str) -> ParsedSession {
    records = _parse_records(session_file_path);

    drafts: dict[str, _NodeDraft] = {};
    order: list[str] = [];
    redirect: dict[str, str] = {};
    tool_use_node_by_tool_id: dict[str, str] = {};
    subagent_nodes: list[str] = [];

    last_node_id: str | None = None;
    ai_title: str | None = None;
    git_branch: str | None = None;
    message_count = 0;
    tool_call_count = 0;
    duration_ms = 0;

    idx = 0;
    for record in records {
        idx += 1;
        rtype = record.get("type");
        rec_uuid = record.get("uuid");
        uuid = rec_uuid if isinstance(rec_uuid, str) and len(rec_uuid) > 0 else f"synthetic-{idx}";
        parent_uuid = record.get("parentUuid");
        parent_uuid = parent_uuid if isinstance(parent_uuid, str) else None;
        is_sidechain = bool(record.get("isSidechain", False));
        ts = record.get("timestamp");
        ts = ts if isinstance(ts, str) else "";

        gb = record.get("gitBranch");
        if git_branch is None and isinstance(gb, str) and len(gb) > 0 {
            git_branch = gb;
        }
        if rtype == "ai-title" {
            title = record.get("aiTitle");
            if isinstance(title, str) {
                ai_title = title;
            }
        }
        if rtype == "system" and record.get("subtype") == "turn_duration" {
            d = record.get("durationMs");
            if isinstance(d, int) {
                duration_ms += d;
            }
        }

        if rtype == "user" or rtype == "assistant" {
            message_count += 1;
            message = record.get("message");
            content = message.get("content") if isinstance(message, dict) else None;
            role = message.get("role") if isinstance(message, dict) else rtype;
            role = role if isinstance(role, str) else (rtype as str);

            blocks: list[dict] = [];
            if isinstance(content, list) {
                for b in content {
                    if isinstance(b, dict) {
                        blocks.append(b);
                    }
                }
            } elif isinstance(content, str) {
                blocks.append({"type": "text", "text": content});
            }
            if len(blocks) == 0 {
                blocks.append({"type": "text", "text": ""});
            }

            prev_id: str | None = None;
            bi = 0;
            for block in blocks {
                # The FIRST block always keeps the bare record uuid - other
                # records' parentUuid always points at the record level, so
                # only block 0 is a valid attach point for external refs.
                block_node_id = uuid if bi == 0 else f"{uuid}#{bi}";
                block_type = block.get("type");
                block_type = block_type if isinstance(block_type, str) else "text";

                if block_type == "tool_result" {
                    tid = block.get("tool_use_id");
                    partner_tool_use_id = tid if isinstance(tid, str) else None;
                    partner_id: str | None = None;
                    if partner_tool_use_id is not None and partner_tool_use_id in tool_use_node_by_tool_id {
                        partner_id = tool_use_node_by_tool_id[partner_tool_use_id];
                    }
                    if partner_id is not None {
                        # Merge the result INTO its tool_use node instead of
                        # creating a separate node (user request: tool call +
                        # result should be one node).
                        partner = drafts[partner_id];
                        partner_call: dict = {};
                        try {
                            partner_call = json.loads(partner.raw_json) as dict;
                        } except Exception {
                            partner_call = {};
                        }
                        partner.raw_json = json.dumps({"tool_use": partner_call, "tool_result": block});

                        if partner.kind == "subagent_spawn" {
                            tur = record.get("toolUseResult");
                            if isinstance(tur, dict) {
                                aid = tur.get("agentId");
                                if isinstance(aid, str) {
                                    partner.agent_id = aid;
                                }
                            }
                        }

                        redirect[block_node_id] = partner_id;
                        bi += 1;
                        continue;
                    }
                    # No matching tool_use found - fall through and keep this
                    # as its own node so the data isn't silently dropped.
                }

                node_id = block_node_id;
                node_parent_id = parent_uuid if bi == 0 else prev_id;
                tool_name = block.get("name") if block_type == "tool_use" else None;
                tool_name = tool_name if isinstance(tool_name, str) else None;
                kind = _classify_block(role, block_type, tool_name);

                tool_use_id: str | None = None;
                if block_type == "tool_use" {
                    tid = block.get("id");
                    tool_use_id = tid if isinstance(tid, str) else None;
                } elif block_type == "tool_result" {
                    tid = block.get("tool_use_id");
                    tool_use_id = tid if isinstance(tid, str) else None;
                }

                if kind == "tool_use" or kind == "subagent_spawn" {
                    tool_call_count += 1;
                }

                draft = _NodeDraft(
                    id=node_id,
                    record_uuid=uuid,
                    parent_id=node_parent_id,
                    kind=kind,
                    timestamp=ts,
                    is_sidechain=is_sidechain,
                    tool_use_id=tool_use_id,
                    tool_name=tool_name,
                    summary=_block_summary(kind, block),
                    raw_json=json.dumps(block),
                );
                drafts[node_id] = draft;
                order.append(node_id);

                if block_type == "tool_use" and tool_use_id is not None {
                    tool_use_node_by_tool_id[tool_use_id as str] = node_id;
                }
                if kind == "subagent_spawn" {
                    subagent_nodes.append(node_id);
                }

                prev_id = node_id;
                bi += 1;
            }
            if prev_id is not None {
                last_node_id = prev_id;
            }
        } else {
            node_parent_id = parent_uuid if parent_uuid is not None else last_node_id;
            draft = _NodeDraft(
                id=uuid,
                record_uuid=uuid,
                parent_id=node_parent_id,
                kind="system_event",
                timestamp=ts,
                is_sidechain=is_sidechain,
                summary=(rtype as str) if isinstance(rtype, str) else "event",
                raw_json=json.dumps(record),
            );
            drafts[uuid] = draft;
            order.append(uuid);
            last_node_id = uuid;
        }
    }

    # Defensive fallback: a subagent_spawn whose completion only ever shows
    # up on a record linked via sourceToolAssistantUUID rather than a
    # matching tool_use_id (not observed in practice, but the schema allows
    # for it - see INVESTIGATE.md).
    for record in records {
        source_uuid = record.get("sourceToolAssistantUUID");
        if not isinstance(source_uuid, str) {
            continue;
        }
        for node_id in subagent_nodes {
            draft = drafts[node_id];
            if draft.agent_id is not None {
                continue;
            }
            if draft.record_uuid == source_uuid {
                tur = record.get("toolUseResult");
                if isinstance(tur, dict) {
                    aid = tur.get("agentId");
                    if isinstance(aid, str) {
                        draft.agent_id = aid;
                }
                }
            }
        }
    }

    def resolve(startId: str | None) -> str | None {
        current = startId;
        seen = 0;
        while current is not None and current in redirect and seen < 10 {
            current = redirect[current];
            seen += 1;
        }
        return current;
    }

    children_index: dict[str, list[str]] = {};
    roots: list[str] = [];
    for node_id in order {
        draft = drafts[node_id];
        resolved_parent = resolve(draft.parent_id);
        if resolved_parent is None or resolved_parent not in drafts {
            roots.append(node_id);
            continue;
        }
        if resolved_parent not in children_index {
            children_index[resolved_parent] = [];
        }
        children_index[resolved_parent].append(node_id);
    }

    def build(node_id: str) -> TrajectoryNode {
        draft = drafts[node_id];
        child_ids = children_index.get(node_id, []);
        return TrajectoryNode(
            id=draft.id,
            record_uuid=draft.record_uuid,
            parent_id=draft.parent_id,
            kind=draft.kind,
            timestamp=draft.timestamp,
            is_sidechain=draft.is_sidechain,
            agent_id=draft.agent_id,
            tool_use_id=draft.tool_use_id,
            tool_name=draft.tool_name,
            summary=draft.summary,
            raw_json=draft.raw_json,
            children=[build(cid) for cid in child_ids],
        );
    }

    contentRoots: list[str] = [rid for rid in roots if drafts[rid].kind != "system_event"];

    if len(roots) == 0 {
        main_trajectory = TrajectoryNode(id="empty", record_uuid="", kind="system_event", summary="empty session");
    } elif len(roots) == 1 {
        main_trajectory = build(roots[0]);
    } elif len(contentRoots) == 1 {
        # Only one root carries real conversation - the other roots are pure
        # bookkeeping records with no parent (e.g. the session's initial
        # "mode" event) and no children of their own. Skip the synthetic
        # wrapper so the graph starts directly at the real conversation.
        main_trajectory = build(contentRoots[0]);
    } else {
        main_trajectory = TrajectoryNode(
            id="virtual-root",
            record_uuid="",
            kind="system_event",
            summary="session root",
            children=[build(rid) for rid in roots],
        );
    }

    subagents = _find_subagent_refs(session_file_path, tool_use_node_by_tool_id);

    session_id = os.path.splitext(os.path.basename(session_file_path))[0];
    return ParsedSession(
        session_id=session_id,
        project_path=os.path.dirname(session_file_path),
        ai_title=ai_title,
        main_trajectory=main_trajectory,
        subagents=subagents,
        stats=SessionStats(
            message_count=message_count,
            tool_call_count=tool_call_count,
            duration_ms=duration_ms,
            git_branch=git_branch,
        ),
    );
}

def _find_subagent_refs(session_file_path: str, tool_use_node_by_tool_id: dict[str, str]) -> list[SubagentRef] {
    session_dir_name = os.path.splitext(os.path.basename(session_file_path))[0];
    subagents_dir = os.path.join(os.path.dirname(session_file_path), session_dir_name, "subagents");
    if not os.path.isdir(subagents_dir) {
        return [];
    }

    refs: list[SubagentRef] = [];
    for meta_path in sorted(glob.glob(os.path.join(subagents_dir, "agent-*.meta.json"))) {
        base = os.path.basename(meta_path);
        agent_id = base[len("agent-"):-len(".meta.json")];
        jsonl_path = os.path.join(subagents_dir, f"agent-{agent_id}.jsonl");
        if not os.path.isfile(jsonl_path) {
            continue;
        }
        try {
            with open(meta_path, "r") as fh {
                meta: dict = json.loads(fh.read()) as dict;
            }
        } except Exception {
            continue;
        }

        tool_use_id = meta.get("toolUseId");
        spawn_node_id = "";
        if isinstance(tool_use_id, str) and tool_use_id in tool_use_node_by_tool_id {
            spawn_node_id = tool_use_node_by_tool_id[tool_use_id];
        }

        agent_type = meta.get("agentType");
        description = meta.get("description");
        spawn_depth = meta.get("spawnDepth");

        refs.append(SubagentRef(
            agent_id=agent_id,
            file_path=jsonl_path,
            agent_type=agent_type if isinstance(agent_type, str) else "",
            description=description if isinstance(description, str) else "",
            spawn_depth=spawn_depth if isinstance(spawn_depth, int) else 1,
            spawn_node_id=spawn_node_id,
        ));
    }
    return refs;
}
