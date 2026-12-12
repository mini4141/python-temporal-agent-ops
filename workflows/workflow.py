"""AgentTask: five durable steps. Completed steps are never repeated after a worker crash."""
from datetime import timedelta

from temporalio import workflow
from temporalio.common import RetryPolicy

STEPS = ["plan", "fetch_pages", "summarise", "store", "notify"]
RETRY = RetryPolicy(initial_interval=timedelta(seconds=1), backoff_coefficient=2.0,
                    maximum_interval=timedelta(seconds=20), maximum_attempts=5)


@workflow.defn(name="AgentTask")
class AgentTask:
    def __init__(self) -> None:
        self.cancelled = False
        self.step = "queued"

    @workflow.signal
    def cancel(self) -> None:
        self.cancelled = True

    @workflow.query
    def progress(self) -> str:
        return self.step

    async def _run(self, name: str, arg: dict):
        self.step = name
        return await workflow.execute_activity(
            name, arg, start_to_close_timeout=timedelta(minutes=3),
            heartbeat_timeout=timedelta(seconds=15), retry_policy=RETRY)

    async def _stop_if_cancelled(self, task_id: int) -> bool:
        if self.cancelled:
            await self._run("store", {"task_id": task_id, "status": "cancelled", "summary": "cancelled by operator"})
            self.step = "cancelled"
        return self.cancelled

    @workflow.run
    async def run(self, inp: dict) -> dict:
        task_id = inp["task_id"]
        plan = await self._run("plan", inp)
        if await self._stop_if_cancelled(task_id):
            return {"status": "cancelled"}
        statuses = await self._run("fetch_pages", {"task_id": task_id, "items": plan["items"]})
        if await self._stop_if_cancelled(task_id):
            return {"status": "cancelled"}
        summary = await self._run("summarise", {"task_id": task_id, "statuses": statuses})
        if await self._stop_if_cancelled(task_id):
            return {"status": "cancelled"}
        await self._run("store", {"task_id": task_id, "status": "done", "summary": summary["summary"]})
        await self._run("notify", {"task_id": task_id})
        self.step = "done"
        return {"status": "done", "summary": summary["summary"], "counts": summary["counts"]}
