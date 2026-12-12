"""Temporal activities. Each one records its output (with attempt and worker identity) in the Django API."""
import asyncio
import os
import socket
import uuid

import httpx
from temporalio import activity

API_URL = os.environ.get("API_URL", "http://api:8000")
TOOLS_URL = os.environ.get("TOOLS_URL", "http://tools:8001")
# pid@host plus a per-process suffix: a restarted container can reuse pid 1 and its hostname
WORKER_ID = f"{os.getpid()}@{socket.gethostname()}/{uuid.uuid4().hex[:6]}"


async def demo_delay() -> None:
    """Optional pause (STEP_DELAY_SECONDS) so the crash demo can kill the worker mid-workflow.
    Heartbeats every second so a dead worker is detected by the heartbeat timeout."""
    for _ in range(int(os.environ.get("STEP_DELAY_SECONDS", "0"))):
        activity.heartbeat()
        await asyncio.sleep(1)
    activity.heartbeat()


async def record(task_id: int, step: str, output: dict) -> None:
    async with httpx.AsyncClient(timeout=10) as http:
        r = await http.post(f"{API_URL}/tasks/{task_id}/results",
                            json={"step": step, "output": output, "attempt": activity.info().attempt, "worker": WORKER_ID})
        r.raise_for_status()
    activity.logger.info("step recorded", extra={"step": step, "task_id": task_id, "attempt": activity.info().attempt})
