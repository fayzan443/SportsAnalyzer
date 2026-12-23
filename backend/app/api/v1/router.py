from fastapi import APIRouter

from app.api.v1 import analyses, auth, chat, library, notifications, sharing, subscriptions, support, users, videos

api_router = APIRouter()
api_router.include_router(auth.router)
api_router.include_router(users.router)
api_router.include_router(videos.router)
api_router.include_router(library.router)
api_router.include_router(library.admin_router)
api_router.include_router(analyses.router)
api_router.include_router(sharing.router)
api_router.include_router(subscriptions.router)
api_router.include_router(subscriptions.plans_router)
api_router.include_router(subscriptions.admin_plans_router)
api_router.include_router(subscriptions.webhooks_router)
api_router.include_router(notifications.router)
api_router.include_router(notifications.admin_router)
api_router.include_router(support.router)
api_router.include_router(chat.router)
