"""agent-worker: minimal target workload for OR-CRUCIBLE reliability trials."""

from __future__ import annotations

import asyncio
import os
import time
import uuid

from fastapi import FastAPI, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest
from pydantic import BaseModel, Field

SERVICE_NAME = os.getenv("SERVICE_NAME", "agent-worker")

TASKS_TOTAL = Counter("agent_tasks_total", "Tasks processed", ["status"])
TASK_LATENCY = Histogram(
    "agent_task_duration_seconds",
    "Task processing latency",
    buckets=(0.01, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10),
)

app = FastAPI(title=SERVICE_NAME, version="0.1.0")


class TaskRequest(BaseModel):
    payload: str = Field(..., max_length=4096)
    work_ms: int = Field(50, ge=0, le=10_000, description="Simulated work duration.")


class TaskResult(BaseModel):
    task_id: str
    status: str
    duration_ms: float


@app.get("/healthz")
async def healthz() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/readyz")
async def readyz() -> dict[str, str]:
    return {"status": "ready"}


@app.get("/metrics")
async def metrics() -> Response:
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)


@app.post("/v1/tasks", response_model=TaskResult)
async def run_task(req: TaskRequest) -> TaskResult:
    start = time.perf_counter()
    await asyncio.sleep(req.work_ms / 1000)
    elapsed = time.perf_counter() - start
    TASK_LATENCY.observe(elapsed)
    TASKS_TOTAL.labels(status="ok").inc()
    return TaskResult(task_id=str(uuid.uuid4()), status="ok", duration_ms=round(elapsed * 1000, 2))
