import pytest
from agentops.celery import app as celery_app


@pytest.fixture(autouse=True)
def eager_celery_and_clean_cache():
    from django.core.cache import cache

    celery_app.conf.task_always_eager = True
    cache.clear()
    yield
    celery_app.conf.task_always_eager = False
