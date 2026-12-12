"""Activities that write back to the Django API (final status) and trigger Celery (notification)."""
import httpx
from temporalio import activity

from . import API_URL, demo_delay, record


@activity.defn(name="store")
async def store(inp: dict) -> dict:
    await demo_delay()
    async with httpx.AsyncClient(timeout=10) as http:
        r = await http.patch(f"{API_URL}/tasks/{inp['task_id']}", json={"status": inp["status"], "summary": inp["summary"]})
        r.raise_for_status()
    await record(inp["task_id"], "store", {"status": inp["status"]})
    return {"status": inp["status"]}


@activity.defn(name="notify")
async def notify(inp: dict) -> dict:
    await demo_delay()
    async with httpx.AsyncClient(timeout=10) as http:
        r = await http.post(f"{API_URL}/tasks/{inp['task_id']}/notify")
        r.raise_for_status()
    await record(inp["task_id"], "notify", {"celery": "send_notification queued"})
    return {"queued": True}
