from django.urls import include, path
from tasks.views import healthz

urlpatterns = [path("healthz", healthz), path("", include("tasks.urls"))]
