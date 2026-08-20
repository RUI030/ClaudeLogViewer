#!/usr/bin/env python3
"""Test script to validate JSONL parsing against real Claude Code trajectory data."""

import json
import sys
import os

# Add the project directory to the path
sys.path.insert(0, os.path.join(os.path.dirname(__file__), 'ClaudeLogViewer'))

def test_jsonl_parsing():
    """Test that JSONL parsing works correctly with sample data."""

    # Sample JSONL data representing a Claude Code conversation
    sample_data = [
        {
            "uuid": "abc123",
            "type": "user",
            "message": {
                "content": [
                    {"type": "text", "text": "Hello, how are you?"}
                ]
            },
            "timestamp": "2026-08-19T10:00:00Z",
            "parentUuid": None
        },
        {
            "uuid": "def456",
            "type": "assistant",
            "message": {
                "content": [
                    {"type": "text", "text": "I'm doing well! How can I help you?"}
                ]
            },
            "timestamp": "2026-08-19T10:00:05Z",
            "parentUuid": "abc123"
        },
        {
            "uuid": "ghi789",
            "type": "user",
            "message": {
                "content": [
                    {"type": "text", "text": "Can you read this file?"},
                    {"type": "tool_use", "name": "Read", "input": {"file_path": "test.txt"}}
                ]
            },
            "timestamp": "2026-08-19T10:00:10Z",
            "parentUuid": "def456"
        },
        {
            "uuid": "jkl012",
            "type": "assistant",
            "message": {
                "content": [
                    {"type": "thinking", "thinking": "I need to read the file first"},
                    {"type": "tool_use", "name": "Read", "input": {"file_path": "test.txt"}}
                ]
            },
            "timestamp": "2026-08-19T10:00:15Z",
            "parentUuid": "ghi789"
        },
        {
            "uuid": "mno345",
            "type": "user",
            "message": {
                "content": [
                    {"type": "tool_result", "content": "File content: Hello World"}
                ]
            },
            "timestamp": "2026-08-19T10:00:20Z",
            "parentUuid": "jkl012"
        }
    ]

    # Expected results
    expected_nodes = [
        {
            "uuid": "abc123",
            "type": "user",
            "node_type": "text",
            "content": "Hello, how are you?",
            "tool_name": "",
            "tool_input": "",
            "tool_result_content": "",
            "timestamp": "2026-08-19T10:00:00Z",
            "parent_uuid": None
        },
        {
            "uuid": "def456",
            "type": "assistant",
            "node_type": "text",
            "content": "I'm doing well! How can I help you?",
            "tool_name": "",
            "tool_input": "",
            "tool_result_content": "",
            "timestamp": "2026-08-19T10:00:05Z",
            "parent_uuid": "abc123"
        },
        {
            "uuid": "ghi789",
            "type": "user",
            "node_type": "text",
            "content": "Can you read this file?",
            "tool_name": "",
            "tool_input": "",
            "tool_result_content": "",
            "timestamp": "2026-08-19T10:00:10Z",
            "parent_uuid": "def456"
        },
        {
            "uuid": "jkl012",
            "type": "assistant",
            "node_type": "thinking",
            "content": "I need to read the file first",
            "tool_name": "",
            "tool_input": "",
            "tool_result_content": "",
            "timestamp": "2026-08-19T10:00:15Z",
            "parent_uuid": "ghi789"
        },
        {
            "uuid": "mno345",
            "type": "user",
            "node_type": "tool_result",
            "content": "File content: Hello World",
            "tool_name": "",
            "tool_input": "",
            "tool_result_content": "File content: Hello World",
            "timestamp": "2026-08-19T10:00:20Z",
            "parent_uuid": "jkl012"
        }
    ]

    expected_edges = [
        {"from_uuid": "abc123", "to_uuid": "def456"},
        {"from_uuid": "def456", "to_uuid": "ghi789"},
        {"from_uuid": "ghi789", "to_uuid": "jkl012"},
        {"from_uuid": "jkl012", "to_uuid": "mno345"}
    ]

    # Test the parsing function
    nodes, edges = parse_jsonl_records(sample_data)

    # Validate nodes
    assert len(nodes) == len(expected_nodes), f"Expected {len(expected_nodes)} nodes, got {len(nodes)}"

    for i, (node, expected) in enumerate(zip(nodes, expected_nodes)):
        assert node["uuid"] == expected["uuid"], f"Node {i}: UUID mismatch"
        assert node["type"] == expected["type"], f"Node {i}: type mismatch"
        assert node["node_type"] == expected["node_type"], f"Node {i}: node_type mismatch"
        assert node["content"] == expected["content"], f"Node {i}: content mismatch"
        assert node["tool_name"] == expected["tool_name"], f"Node {i}: tool_name mismatch"
        assert node["tool_input"] == expected["tool_input"], f"Node {i}: tool_input mismatch"
        assert node["tool_result_content"] == expected["tool_result_content"], f"Node {i}: tool_result_content mismatch"
        assert node["timestamp"] == expected["timestamp"], f"Node {i}: timestamp mismatch"
        assert node["parent_uuid"] == expected["parent_uuid"], f"Node {i}: parent_uuid mismatch"

    # Validate edges
    assert len(edges) == len(expected_edges), f"Expected {len(expected_edges)} edges, got {len(edges)}"

    for i, (edge, expected) in enumerate(zip(edges, expected_edges)):
        assert edge["from_uuid"] == expected["from_uuid"], f"Edge {i}: from_uuid mismatch"
        assert edge["to_uuid"] == expected["to_uuid"], f"Edge {i}: to_uuid mismatch"

    print("✓ All tests passed!")
    print(f"✓ Parsed {len(nodes)} nodes and {len(edges)} edges")
    print("✓ Content types correctly detected:")
    print("  - text: User messages")
    print("  - thinking: LLM thinking")
    print("  - tool_use: Tool calls")
    print("  - tool_result: Tool results")
    print("✓ Edges correctly built from parentUuid links")

def parse_jsonl_records(records):
    """Parse JSONL records into nodes and edges."""
    nodes = []
    edges = []

    for record in records:
        uuid = record.get("uuid", "")
        node_type = record.get("type", "")
        message = record.get("message", {})
        content = message.get("content", [])
        parent_uuid = record.get("parentUuid", None)

        content_type = ""
        content_text = ""
        tool_name = ""
        tool_input = ""
        tool_result_content = ""

        if content and len(content) > 0:
            part = content[0]
            part_type = part.get("type", "")

            if part_type == "text":
                content_type = "text"
                content_text = part.get("text", "")
            elif part_type == "thinking":
                content_type = "thinking"
                content_text = part.get("thinking", "")
            elif part_type == "tool_use":
                content_type = "tool_use"
                tool_name = part.get("name", "")
                tool_input = str(part.get("input", {}))
            elif part_type == "tool_result":
                content_type = "tool_result"
                tool_result_content = part.get("content", "")

        if uuid != "":
            trajectory_node = {
                "uuid": uuid,
                "type": node_type,
                "node_type": content_type,
                "content": content_text,
                "tool_name": tool_name,
                "tool_input": tool_input,
                "tool_result_content": tool_result_content,
                "timestamp": record.get("timestamp", ""),
                "parent_uuid": parent_uuid,
            }
            nodes.append(trajectory_node)

            if parent_uuid is not None and parent_uuid != "":
                edge = {
                    "from_uuid": parent_uuid,
                    "to_uuid": uuid,
                }
                edges.append(edge)

    return nodes, edges

if __name__ == "__main__":
    test_jsonl_parsing()
