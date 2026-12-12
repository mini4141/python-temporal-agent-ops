"""Thin synchronous wrapper around the Temporal Python SDK for Django views."""
import asyncio

from django.conf import settings
from temporalio.client import Client

WORKFLOW = "AgentTask"


async def _client() -> Client:
    return await Client.connect(settings.TEMPORAL_ADDRESS, namespace=settings.TEMPORAL_NAMESPACE)


def start_workflow(task_id: int, title: str, items: list[str]) -> str:
    workflow_id = f"agent-task-{task_id}"

    async def run():
        client = await _client()
        await client.start_workflow(WORKFLOW, {"task_id": task_id, "title": title, "items": items},
                                    id=workflow_id, task_queue=settings.TEMPORAL_TASK_QUEUE)

    asyncio.run(run())
    return workflow_id


def cancel(workflow_id: str) -> None:
    async def run():
        await (await _client()).get_workflow_handle(workflow_id).signal("cancel")

    asyncio.run(run())


def history(workflow_id: str) -> dict:
    """Workflow status plus a compact event list (type, activity, attempt) for the console and proof."""
    async def run():
        handle = (await _client()).get_workflow_handle(workflow_id)
        desc = await handle.describe()
        events, names = [], {}
        async for e in handle.fetch_history_events():
            kind = e.WhichOneof("attributes")
            row = {"id": e.event_id, "time": e.event_time.ToJsonString(), "type": kind.replace("_event_attributes", "")}
            if kind == "activity_task_scheduled_event_attributes":
                names[e.event_id] = e.activity_task_scheduled_event_attributes.activity_type.name
                row["activity"] = names[e.event_id]
            elif kind == "activity_task_started_event_attributes":
                a = e.activity_task_started_event_attributes
                row.update(activity=names.get(a.scheduled_event_id), attempt=a.attempt, worker=a.identity)
            elif kind == "activity_task_completed_event_attributes":
                a = e.activity_task_completed_event_attributes
                row.update(activity=names.get(a.scheduled_event_id), worker=a.identity)
            elif kind == "activity_task_timed_out_event_attributes":
                row["activity"] = names.get(e.activity_task_timed_out_event_attributes.scheduled_event_id)
            events.append(row)
        return {"workflow_id": workflow_id, "run_id": desc.run_id, "status": desc.status.name, "events": events}

    return asyncio.run(run())
