from django.urls import path
from rest_framework.routers import SimpleRouter

from . import views

router = SimpleRouter(trailing_slash=False)
router.register("tasks", views.TaskViewSet)

urlpatterns = router.urls + [
    path("exports", views.exports),
    path("exports/<int:pk>", views.export_detail),
    path("audit", views.audit),
]
