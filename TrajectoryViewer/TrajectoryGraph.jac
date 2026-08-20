"""TrajectoryGraph - Component for rendering the trajectory graph.

Uses D3.js for force-directed layout and interactive graph visualization.
"""

import from endpoints { TrajectoryMessage, TrajectoryEdge }
import from "@jac/runtime" { Card, Badge }
import from "d3" { select, selectAll, zoom, forceSimulation, forceLink, forceManyBody, forceCenter }

def:pub TrajectoryGraph(nodes: list[dict] = [], edges: list[dict] = [], filters: dict = {}, onNodeClick: (dict) -> None) -> JsxElement {
    <Card className="p-4">
        <h2 className="text-xl font-semibold mb-4 text-gray-700">Trajectory Graph</h2>
        <div className="relative" style={{"width": "100%", "height": "600px"}}>
            <div className="graph-container" id="graph">
                <svg style={{"width": "100%", "height": "100%"}}>
                    <g>
                        {/* Edges */}
                        {[
                            <line key={idx} x1={edge.source.x} y1={edge.source.y} x2={edge.target.x} y2={edge.target.y}
                                stroke="#999" strokeWidth="0.5"
                                for (idx, edge) in enumerate(edges)
                            />
                        ]}
                        {/* Nodes */}
                        {[
                            <circle key={idx} cx={node.x} cy={node.y} r="10" fill={node.color}
                                onMouseOver={lambda () -> None {}}
                                onMouseOut={lambda () -> None {}}
                                onClick={lambda (e: MouseEvent) -> onNodeClick(node)}
                                for (idx, node) in enumerate(nodes)
                            />
                        ]}
                    </g>
                </svg>
            </div>
        </div>
    </Card>
}
