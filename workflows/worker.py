"""Temporal worker process: hosts the AgentTask workflow and its five activities."""
import asyncio
import os

from temporalio.client import Client
from temporalio.worker import Worker

import jsonlog
from workflows.activities import WORKER_ID
from workflows.activities.agent import plan, summarise
from workflows.activities.browser import fetch_pages
from workflows.activities.store import notify, store
from workflows.workflow import AgentTask

logger = jsonlog.setup("worker")


async def connect() -> Client:
    address = os.environ.get("TEMPORAL_ADDRESS", "temporal:7233")
    for attempt in range(60):
        try:
            return await Client.connect(address, namespace=os.environ.get("TEMPORAL_NAMESPACE", "default"))
        except Exception as exc:  # noqa: BLE001  (server still starting)
            jsonlog.log(logger, "waiting for temporal", address=address, attempt=attempt, error=str(exc))
            await asyncio.sleep(5)
    raise SystemExit("temporal not reachable")


async def main() -> None:
    client = await connect()
    queue = os.environ.get("TEMPORAL_TASK_QUEUE", "agent-tasks")
    worker = Worker(client, task_queue=queue, workflows=[AgentTask],
                    activities=[plan, fetch_pages, summarise, store, notify], identity=WORKER_ID)
    jsonlog.log(logger, "worker started", identity=WORKER_ID, task_queue=queue,
                step_delay_seconds=int(os.environ.get("STEP_DELAY_SECONDS", "0")))
    await worker.run()


if __name__ == "__main__":
    asyncio.run(main())
