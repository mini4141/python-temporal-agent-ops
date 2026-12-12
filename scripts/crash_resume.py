"""Headline demo: start a 5-step workflow, kill the worker after step 2, restart it, and check that the
workflow resumes at step 3 without re-running steps 1 and 2. Standard library only.

usage: BASH_EXE=<bash path> python scripts/crash_resume.py <api_url> "<kill worker command>" "<start worker command>"
"""
import json
import os
import subprocess
import sys
import time
import urllib.request

API, KILL, START = sys.argv[1].rstrip("/"), sys.argv[2], sys.argv[3]
STEPS = ["plan", "fetch", "summarise", "store", "notify"]


def call(path, body=None, method=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method or ("POST" if data else "GET"),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read())


def log(msg):
    print(f"{time.strftime('%H:%M:%S')}  {msg}", flush=True)


def steps(task):
    return [r["step"] for r in task["results"]]


def wait(task_id, cond, what, timeout=420):
    end = time.time() + timeout
    while time.time() < end:
        task = call(f"/tasks/{task_id}")
        if cond(task):
            return task
        time.sleep(1)
    raise SystemExit(f"FAIL timeout waiting for {what}")


def sh(cmd):
    log(f"$ {cmd}")
    out = subprocess.run([os.environ.get("BASH_EXE", "bash"), "-c", cmd], capture_output=True, text=True)
    for line in (out.stdout + out.stderr).strip().splitlines()[-5:]:
        print("    " + line)
    if out.returncode:
        raise SystemExit(f"FAIL command exit {out.returncode}")


items = [f"item-{i:02d}" for i in range(1, 21)]
task = call("/tasks", {"title": "Crash demo: collect the status of 20 items", "items": items})
log(f"task {task['id']} created, workflow {task['workflow_id']}")
task = wait(task["id"], lambda t: "fetch" in steps(t), "step 2")
log(f"steps done before the crash: {steps(task)}")
sh(KILL)
log("worker killed; the workflow waits in Temporal (no worker polls the task queue)")
time.sleep(20)
task = call(f"/tasks/{task['id']}")
log(f"after 20 s without a worker: status={task['status']} steps={steps(task)}")
sh(START)
log("worker restarted")
task = wait(task["id"], lambda t: t["status"] == "done" and "notify" in steps(t), "workflow to finish")
log(f"finished: {task['summary']}")

print("\nResult rows written by the activities (one row per completed step):")
print(f"  {'step':<10} {'attempt':<8} worker")
for r in task["results"]:
    print(f"  {r['step']:<10} {r['attempt']:<8} {r['worker']}")

hist = call(f"/tasks/{task['id']}/history")
print(f"\nTemporal history of {hist['workflow_id']} ({hist['status']}), activity and worker events:")
for e in hist["events"]:
    if e["type"].startswith("activity_task") or e["type"].startswith("workflow_execution"):
        extra = " ".join(f"{k}={e[k]}" for k in ("activity", "attempt", "worker") if e.get(k) is not None)
        print(f"  #{e['id']:<3} {e['time'][11:19]}  {e['type']:<32} {extra}")

counts = {s: steps(task).count(s) for s in STEPS}
before = {r["worker"] for r in task["results"] if r["step"] in ("plan", "fetch")}
after = {r["worker"] for r in task["results"] if r["step"] in ("summarise", "store", "notify")}
scheduled = [e["activity"] for e in hist["events"] if e["type"] == "activity_task_scheduled"]
checks = {
    "every step completed exactly once": all(v == 1 for v in counts.values()),
    "steps 1-2 ran on the first worker, steps 3-5 on the restarted one": bool(before) and before.isdisjoint(after),
    "history schedules each activity once": scheduled == ["plan", "fetch_pages", "summarise", "store", "notify"],
    "workflow completed": hist["status"] == "COMPLETED",
}
print()
for name, ok in checks.items():
    print(f"{'PASS' if ok else 'FAIL'}  {name}")
sys.exit(0 if all(checks.values()) else 1)
