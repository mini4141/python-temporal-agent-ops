"""FastAPI agent tool service: mock LLM planning, tool calls and the test pages the browser activity reads."""
import html
import time

from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field

import jsonlog
from tools import agent

logger = jsonlog.setup("tools")
app = FastAPI(title="Agent tool service", version="1.0.0")


class PlanRequest(BaseModel):
    title: str
    items: list[str] = Field(min_length=1)


class SummariseArgs(BaseModel):
    statuses: dict[str, str]


@app.middleware("http")
async def access_log(request: Request, call_next):
    start = time.perf_counter()
    response = await call_next(request)
    jsonlog.log(logger, "request", method=request.method, path=request.url.path,
                status=response.status_code, ms=round((time.perf_counter() - start) * 1000, 1))
    return response


@app.get("/healthz")
def healthz():
    return {"status": "ok"}


@app.post("/plan")
def plan(req: PlanRequest):
    result = agent.plan(req.title, req.items)
    jsonlog.log(logger, "plan", title=req.title, tool_calls=len(result["message"]["tool_calls"]))
    return result


@app.post("/tool/{name}")
def tool(name: str, body: dict):
    if name == "summarise":
        return agent.summarise(SummariseArgs(**body).statuses)
    if name == "fetch_page":
        item = str(body.get("item", ""))
        return {"item": item, "status": agent.item_status(item)}
    raise HTTPException(404, f"unknown tool {name}")


@app.get("/page/{item}", response_class=HTMLResponse)
def page(item: str):
    """Small HTML page standing in for an internal web tool; the Playwright activity reads #status."""
    status = agent.item_status(item)
    safe = html.escape(item)
    return f"""<!doctype html><html><head><title>Item {safe}</title></head>
<body><h1>Item {safe}</h1><p>Current status: <span id="status" data-status="{status}">{status}</span></p></body></html>"""
