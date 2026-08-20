"""Legend - Component for displaying graph legend.

Shows color coding for different node types.
"""

import from "@jac/runtime" { Card }

def:pub Legend() -> JsxElement {
    <Card className="p-4">
        <h2 className="text-xl font-semibold mb-4 text-gray-700">Legend</h2>
        <div className="space-y-2">
            <div className="flex items-center">
                <div className="w-4 h-4 rounded-full bg-green-500 mr-2"></div>
                <span className="text-sm text-gray-700">User Message</span>
            </div>
            <div className="flex items-center">
                <div className="w-4 h-4 rounded-full bg-blue-500 mr-2"></div>
                <span className="text-sm text-gray-700">LLM Response</span>
            </div>
            <div className="flex items-center">
                <div className="w-4 h-4 rounded-full bg-orange-500 mr-2"></div>
                <span className="text-sm text-gray-700">Tool Call</span>
            </div>
            <div className="flex items-center">
                <div className="w-4 h-4 rounded-full bg-purple-500 mr-2"></div>
                <span className="text-sm text-gray-700">Tool Result</span>
            </div>
        </div>
    </Card>
}
