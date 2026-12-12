import pytest
from django.core.cache import cache
from rest_framework.test import APIClient

from tasks.models import Task

pytestmark = pytest.mark.django_db


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setattr("tasks.temporal_client.start_workflow", lambda task_id, title, items: f"agent-task-{task_id}")
    return APIClient()


def test_create_task_starts_workflow(client):
    resp = client.post("/tasks", {"title": "collect status", "items": ["item-01", "item-02"]}, format="json")
    assert resp.status_code == 201
    task = Task.objects.get(pk=resp.json()["id"])
    assert task.workflow_id == f"agent-task-{task.id}"
    assert task.status == "running"


def test_list_is_cached_in_redis(client):
    client.post("/tasks", {"title": "t", "items": ["a"]}, format="json")
    first = client.get("/tasks")
    second = client.get("/tasks")
    assert first["X-Cache"] == "miss" and second["X-Cache"] == "hit"
    assert cache.get("tasks:list")[0]["title"] == "t"


def test_results_and_notification_via_celery(client):
    task_id = client.post("/tasks", {"title": "t", "items": ["a"]}, format="json").json()["id"]
    client.post(f"/tasks/{task_id}/results", {"step": "plan", "output": {"calls": 2}, "attempt": 1, "worker": "w1"},
                format="json")
    client.patch(f"/tasks/{task_id}", {"status": "done", "summary": "1 items checked"}, format="json")
    assert client.post(f"/tasks/{task_id}/notify").status_code == 202
    task = Task.objects.get(pk=task_id)
    assert task.status == "done" and task.notified_at is not None
    assert task.results.get().step == "plan"


def test_export_builds_csv(client):
    client.post("/tasks", {"title": "export me", "items": ["a"]}, format="json")
    export_id = client.post("/exports").json()["id"]
    assert client.get(f"/exports/{export_id}").json()["status"] == "ready"
    csv_text = client.get(f"/exports/{export_id}?download=1").content.decode()
    assert csv_text.splitlines()[0].startswith("task_id,title,status")
    assert "export me" in csv_text


def test_healthz(client):
    assert client.get("/healthz").json()["status"] == "ok"
