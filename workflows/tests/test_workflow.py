"""Workflow tests on Temporal's time-skipping test server: happy path, retries, signal, replay."""
import uuid

import pytest
from temporalio import activity
from temporalio.testing import WorkflowEnvironment
from temporalio.worker import Replayer, Worker

from workflows.workflow import AgentTask

calls: list[str] = []
flaky = {"left": 1}


@activity.defn(name="plan")
async def plan(inp):
    calls.append("plan")
    return {"items": inp["items"], "tool_calls": []}


@activity.defn(name="fetch_pages")
async def fetch_pages(inp):
    calls.append("fetch_pages")
    return {i: "ok" for i in inp["items"]}


@activity.defn(name="summarise")
async def summarise(inp):
    calls.append("summarise")
    if flaky["left"]:
        flaky["left"] -= 1
        raise RuntimeError("tool service unavailable")  # first attempt fails, the retry policy recovers
    return {"summary": f"{len(inp['statuses'])} items checked", "counts": {"ok": len(inp["statuses"])}}


@activity.defn(name="store")
async def store(inp):
    calls.append("store")
    return {"status": inp["status"]}


@activity.defn(name="notify")
async def notify(inp):
    calls.append("notify")
    return {"queued": True}


ACTIVITIES = [plan, fetch_pages, summarise, store, notify]


@pytest.mark.asyncio
async def test_five_steps_with_retry_then_replay():
    calls.clear()
    flaky["left"] = 1
    async with await WorkflowEnvironment.start_time_skipping() as env:
        async with Worker(env.client, task_queue="test", workflows=[AgentTask], activities=ACTIVITIES):
            handle = await env.client.start_workflow(
                AgentTask.run, {"task_id": 1, "title": "t", "items": ["a", "b"]}, id=f"wf-{uuid.uuid4()}", task_queue="test")
            result = await handle.result()
            history = await handle.fetch_history()
    assert result["status"] == "done" and result["summary"] == "2 items checked"
    assert calls == ["plan", "fetch_pages", "summarise", "summarise", "store", "notify"]
    # Replay: the recorded history must run through the current workflow code without nondeterminism errors
    await Replayer(workflows=[AgentTask]).replay_workflow(history)


@pytest.mark.asyncio
async def test_cancel_signal_stops_after_current_step():
    calls.clear()
    flaky["left"] = 0
    async with await WorkflowEnvironment.start_time_skipping() as env:
        async with Worker(env.client, task_queue="test", workflows=[AgentTask], activities=ACTIVITIES):
            handle = await env.client.start_workflow(
                AgentTask.run, {"task_id": 2, "title": "t", "items": ["a"]}, id=f"wf-{uuid.uuid4()}",
                task_queue="test", start_signal="cancel")
            result = await handle.result()
    assert result == {"status": "cancelled"}
    assert calls == ["plan", "store"]
