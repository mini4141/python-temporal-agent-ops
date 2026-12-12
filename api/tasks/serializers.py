from rest_framework import serializers

from .models import AuditLog, Export, Result, Task


class ResultSerializer(serializers.ModelSerializer):
    class Meta:
        model = Result
        fields = ["step", "output", "attempt", "worker", "at"]


class TaskSerializer(serializers.ModelSerializer):
    results = ResultSerializer(many=True, read_only=True)
    items = serializers.ListField(child=serializers.CharField(max_length=60), min_length=1, max_length=50)

    class Meta:
        model = Task
        fields = ["id", "title", "items", "status", "workflow_id", "summary", "notified_at", "created_at", "results"]
        read_only_fields = ["status", "workflow_id", "summary", "notified_at", "created_at"]


class AuditSerializer(serializers.ModelSerializer):
    class Meta:
        model = AuditLog
        fields = ["id", "table", "op", "row", "lsn", "at"]


class ExportSerializer(serializers.ModelSerializer):
    class Meta:
        model = Export
        fields = ["id", "status", "rows", "created_at"]
