"""Deterministic mock LLM with an OpenAI-style tool-calling response shape.

The same input always produces the same tool calls, so workflows replay cleanly
and tests can assert exact output. No network calls, no API keys.
"""
import hashlib
import json

MODEL = "mock-agent-1"
TOOLS = [
    {"type": "function", "function": {"name": "fetch_page", "description": "Open the item page and read its status",
                                      "parameters": {"type": "object", "properties": {"item": {"type": "string"}}}}},
    {"type": "function", "function": {"name": "summarise", "description": "Count statuses and write a summary",
                                      "parameters": {"type": "object", "properties": {"statuses": {"type": "object"}}}}},
]
STATUSES = ["ok", "degraded", "down"]


def _id(*parts: str) -> str:
    return "call_" + hashlib.sha256("|".join(parts).encode()).hexdigest()[:12]


def plan(title: str, items: list[str]) -> dict:
    calls = [
        {"id": _id(title, item), "type": "function",
         "function": {"name": "fetch_page", "arguments": json.dumps({"item": item})}}
        for item in items
    ]
    calls.append({"id": _id(title, "summary"), "type": "function",
                  "function": {"name": "summarise", "arguments": json.dumps({"items": len(items)})}})
    return {
        "model": MODEL,
        "tools": [t["function"]["name"] for t in TOOLS],
        "message": {"role": "assistant", "content": None, "tool_calls": calls},
        "finish_reason": "tool_calls",
    }


def item_status(item: str) -> str:
    """Status shown on the item's test page: stable per item, mostly "ok"."""
    n = int(hashlib.sha256(item.encode()).hexdigest(), 16) % 10
    return "down" if n == 9 else "degraded" if n == 8 else "ok"


def summarise(statuses: dict[str, str]) -> dict:
    counts = {s: 0 for s in STATUSES}
    for value in statuses.values():
        counts[value] = counts.get(value, 0) + 1
    worst = [k for k, v in statuses.items() if v != "ok"]
    text = f"{len(statuses)} items checked: {counts['ok']} ok, {counts['degraded']} degraded, {counts['down']} down."
    if worst:
        text += " Needs attention: " + ", ".join(sorted(worst)) + "."
    return {"model": MODEL, "counts": counts, "summary": text}
