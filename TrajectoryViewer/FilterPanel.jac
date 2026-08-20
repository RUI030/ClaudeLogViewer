"""FilterPanel - Component for filtering node types.

Allows users to toggle visibility of different node types in the graph.
"""

import from "@jac/runtime" { Card, Badge }

def:pub FilterPanel(filters: dict = {}) -> JsxElement {
    <Card className="p-4 mb-4">
        <h2 className="text-xl font-semibold mb-4 text-gray-700">Filters</h2>
        <div className="flex flex-wrap gap-2">
            {[
                <Badge key={nodeType} className="px-3 py-1 rounded-full text-sm" active={filters.get(nodeType, True)}>
                    {nodeType.replace("_", " ").title()}
                </Badge>
                for nodeType in ["user", "llm", "tool_call", "tool_result"]
            ]}
        </div>
    </Card>
}
