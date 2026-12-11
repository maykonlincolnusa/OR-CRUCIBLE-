from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_healthz() -> None:
    r = client.get("/healthz")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_run_task() -> None:
    r = client.post("/v1/tasks", json={"payload": "ping", "work_ms": 1})
    assert r.status_code == 200
    assert r.json()["status"] == "ok"


def test_metrics_exposed() -> None:
    client.post("/v1/tasks", json={"payload": "ping", "work_ms": 0})
    r = client.get("/metrics")
    assert r.status_code == 200
    assert "agent_tasks_total" in r.text
