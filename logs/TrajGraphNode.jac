import from "reactflow" { Handle, Position }
import from .nodeKind { kindColor, kindLabel }

def:pub TrajGraphNode(props: any) -> JsxElement {
    data = props["data"];
    kind: str = data["kind"];
    color = kindColor(kind);
    label = kindLabel(kind);
    toolName = data["toolName"];
    summary: str = data["summary"] or "";

    <div
        className="rounded-md border-2 bg-card px-3 py-2 text-xs shadow-sm min-w-[150px] max-w-[220px]"
        style={{"borderColor": color}}
    >
        <Handle type="target" position={Position.Top} />
        <div className="mb-1 flex items-center gap-1 font-semibold" style={{"color": color}}>
            <span>{label}</span>
            {toolName and <span className="text-muted-foreground font-normal">· {toolName}</span>}
        </div>
        <div className="truncate text-muted-foreground">{summary if len(summary) > 0 else "…"}</div>
        <Handle type="source" position={Position.Bottom} />
    </div>
}
