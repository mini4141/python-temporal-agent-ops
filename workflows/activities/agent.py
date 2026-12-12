"""Activities that call the FastAPI agent tool service (mock LLM)."""
import httpx
from temporalio import activity

from . import TOOLS_URL, demo_delay, record


@activity.defn(name="plan")
async def plan(inp: dict) -> dict:
    await demo_delay()
    async with httpx.AsyncClient(timeout=15) as http:
        r = await http.post(f"{TOOLS_URL}/plan", json={"title": inp["title"], "items": inp["items"]})
        r.raise_for_status()
    calls = r.json()["message"]["tool_calls"]
    pages = [c for c in calls if c["function"]["name"] == "fetch_page"]
    out = {"model": r.json()["model"], "tool_calls": len(calls), "pages": len(pages)}
    await record(inp["task_id"], "plan", out)
    return {"items": inp["items"], "tool_calls": calls}


@activity.defn(name="summarise")
async def summarise(inp: dict) -> dict:
    await demo_delay()
    async with httpx.AsyncClient(timeout=15) as http:
        r = await http.post(f"{TOOLS_URL}/tool/summarise", json={"statuses": inp["statuses"]})
        r.raise_for_status()
    out = r.json()
    await record(inp["task_id"], "summarise", {"counts": out["counts"], "summary": out["summary"]})
    return out
