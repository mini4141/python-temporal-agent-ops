from django.core.cache import cache
from django.db import connection
from django.http import HttpResponse, JsonResponse
from rest_framework import mixins, status, viewsets
from rest_framework.decorators import action, api_view
from rest_framework.response import Response

from . import jobs, temporal_client
from .models import AuditLog, Export, Task
from .serializers import AuditSerializer, ExportSerializer, ResultSerializer, TaskSerializer

LIST_CACHE_KEY = "tasks:list"


def healthz(request):
    with connection.cursor() as cur:
        cur.execute("select 1")
    return JsonResponse({"status": "ok", "redis": cache.get_or_set("healthz", "ok", 5)})


class TaskViewSet(mixins.CreateModelMixin, mixins.ListModelMixin, mixins.RetrieveModelMixin,
                  mixins.UpdateModelMixin, viewsets.GenericViewSet):
    queryset = Task.objects.prefetch_related("results")
    serializer_class = TaskSerializer

    def list(self, request, *args, **kwargs):
        data = cache.get(LIST_CACHE_KEY)
        hit = data is not None
        if not hit:
            data = TaskSerializer(self.get_queryset()[:50], many=True).data
            cache.set(LIST_CACHE_KEY, data, 10)
        return Response(data, headers={"X-Cache": "hit" if hit else "miss"})

    def perform_create(self, serializer):
        task = serializer.save()
        task.workflow_id = temporal_client.start_workflow(task.id, task.title, task.items)
        task.status = "running"
        task.save(update_fields=["workflow_id", "status"])
        cache.delete(LIST_CACHE_KEY)

    def perform_update(self, serializer):
        """Internal: the workflow's store step writes the final status and summary."""
        task = serializer.instance
        task.status = self.request.data.get("status", task.status)
        task.summary = self.request.data.get("summary", task.summary)
        task.save(update_fields=["status", "summary"])
        cache.delete(LIST_CACHE_KEY)

    @action(detail=True, methods=["post"])
    def results(self, request, pk=None):
        """Internal: each workflow activity records its output here."""
        task = self.get_object()
        ser = ResultSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        ser.save(task=task)
        if task.status not in ("done", "cancelled"):
            task.status = f"step:{request.data['step']}"
            task.save(update_fields=["status"])
        cache.delete(LIST_CACHE_KEY)
        return Response(ser.data, status=status.HTTP_201_CREATED)

    @action(detail=True, methods=["post"])
    def notify(self, request, pk=None):
        jobs.send_notification.delay(self.get_object().id)
        return Response({"queued": True}, status=status.HTTP_202_ACCEPTED)

    @action(detail=True, methods=["post"])
    def cancel(self, request, pk=None):
        temporal_client.cancel(self.get_object().workflow_id)
        return Response({"signalled": "cancel"}, status=status.HTTP_202_ACCEPTED)

    @action(detail=True, methods=["get"])
    def history(self, request, pk=None):
        return Response(temporal_client.history(self.get_object().workflow_id))

    @action(detail=True, methods=["get"])
    def audit(self, request, pk=None):
        rows = AuditLog.objects.filter(table="task", row__id=int(pk))
        return Response(AuditSerializer(rows, many=True).data)


@api_view(["GET", "POST"])
def exports(request):
    if request.method == "POST":
        export = Export.objects.create()
        jobs.build_export.delay(export.id)
        return Response(ExportSerializer(export).data, status=status.HTTP_202_ACCEPTED)
    return Response(ExportSerializer(Export.objects.order_by("-id")[:20], many=True).data)


@api_view(["GET"])
def export_detail(request, pk):
    export = Export.objects.get(pk=pk)
    if request.query_params.get("download") and export.status == "ready":
        resp = HttpResponse(export.content, content_type="text/csv")
        resp["Content-Disposition"] = f'attachment; filename="tasks-export-{export.id}.csv"'
        return resp
    return Response(ExportSerializer(export).data)


@api_view(["GET"])
def audit(request):
    return Response(AuditSerializer(AuditLog.objects.order_by("-id")[:100], many=True).data)
