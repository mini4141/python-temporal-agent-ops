from django.db import models


class Task(models.Model):
    title = models.CharField(max_length=200)
    items = models.JSONField(default=list)
    status = models.CharField(max_length=40, default="created")
    workflow_id = models.CharField(max_length=100, blank=True)
    summary = models.TextField(blank=True)
    notified_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "task"
        ordering = ["-id"]


class Result(models.Model):
    task = models.ForeignKey(Task, related_name="results", on_delete=models.CASCADE)
    step = models.CharField(max_length=40)
    output = models.JSONField(default=dict)
    attempt = models.IntegerField(default=1)
    worker = models.CharField(max_length=100, blank=True)
    at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "result"
        ordering = ["id"]


class AuditLog(models.Model):
    """Written by the CDC consumer from the logical replication stream, never by the API."""
    table = models.CharField(max_length=60, db_column="table")
    op = models.CharField(max_length=10)
    row = models.JSONField(default=dict)
    lsn = models.CharField(max_length=40, blank=True)
    at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "audit_log"
        ordering = ["id"]


class Export(models.Model):
    status = models.CharField(max_length=20, default="pending")
    content = models.TextField(blank=True)
    rows = models.IntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "export"
