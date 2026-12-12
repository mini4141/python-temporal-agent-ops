from fastapi.testclient import TestClient

from tools.main import app

client = TestClient(app)


def test_plan_is_deterministic_and_has_tool_calls():
    body = {"title": "check items", "items": ["a-1", "a-2"]}
    first = client.post("/plan", json=body).json()
    second = client.post("/plan", json=body).json()
    assert first == second
    calls = first["message"]["tool_calls"]
    assert [c["function"]["name"] for c in calls] == ["fetch_page", "fetch_page", "summarise"]
    assert first["finish_reason"] == "tool_calls"


def test_summarise_tool_counts_statuses():
    out = client.post("/tool/summarise", json={"statuses": {"a": "ok", "b": "down"}}).json()
    assert out["counts"] == {"ok": 1, "degraded": 0, "down": 1}
    assert "Needs attention: b." in out["summary"]


def test_page_shows_status_and_health():
    assert client.get("/healthz").json() == {"status": "ok"}
    page = client.get("/page/a-1").text
    assert 'id="status"' in page
