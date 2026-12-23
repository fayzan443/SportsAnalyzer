from celery import Celery

from app.core.config import settings

celery_app = Celery(
    "sportsanalyzer",
    broker=settings.celery_broker_url,
    backend=settings.celery_result_backend,
    include=["app.workers.tasks"],
)

celery_app.conf.update(
    task_serializer="json",
    accept_content=["json"],
    result_serializer="json",
    timezone="UTC",
    enable_utc=True,
    task_always_eager=settings.celery_task_always_eager,
    task_eager_propagates=settings.celery_task_always_eager,
    worker_prefetch_multiplier=1,
    task_acks_late=True,
    task_reject_on_worker_lost=True,
    task_soft_time_limit=600,
    task_time_limit=900,
    worker_max_tasks_per_child=50,
    task_routes={
        "app.workers.tasks.validate_video_task": {"queue": "video"},
        "app.workers.tasks.run_analysis_task": {"queue": "ai"},
    },
    task_default_queue="default",
)
