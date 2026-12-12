"""Celery jobs: notification (mocked, nothing is sent) and CSV export."""
import csv
import io
import logging

from celery import shared_task
from django.utils import timezone

import jsonlog

from .models import Export, Task

logger = logging.getLogger("celery.jobs")


@shared_task
def send_notification(task_id: int) -> None:
    task = Task.objects.get(pk=task_id)
    task.notified_at = timezone.now()
    task.save(update_fields=["notified_at"])
    jsonlog.log(logger, "notification sent (mock, no email)", task_id=task_id, to="ops-team", summary=task.summary)


@shared_task
def build_export(export_id: int) -> None:
    buf = io.StringIO()
    writer = csv.writer(buf, lineterminator="\n")
    writer.writerow(["task_id", "title", "status", "items", "summary", "workflow_id", "created_at"])
    tasks = list(Task.objects.order_by("id"))
    for t in tasks:
        writer.writerow([t.id, t.title, t.status, len(t.items), t.summary, t.workflow_id, t.created_at.isoformat()])
    Export.objects.filter(pk=export_id).update(status="ready", content=buf.getvalue(), rows=len(tasks))
    jsonlog.log(logger, "export built", export_id=export_id, rows=len(tasks))
