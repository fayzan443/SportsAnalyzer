from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.database import get_db
from app.core.deps import get_current_user
from app.models.notification import ChatConversation, ChatMessage
from app.models.user import User
from app.models.video import AIReport

router = APIRouter(prefix="/chat", tags=["AI Coach Chat"])


class NewConversationRequest(BaseModel):
    title: str | None = None
    context_report_id: UUID | None = None


class SendMessageRequest(BaseModel):
    content: str


@router.post("/conversations")
async def create_conversation(
    body: NewConversationRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    conv = ChatConversation(user_id=user.id, title=body.title or "AI Coach", context_report_id=body.context_report_id)
    db.add(conv)
    await db.flush()
    return {"id": conv.id, "title": conv.title}


@router.get("/conversations")
async def list_conversations(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(ChatConversation).where(ChatConversation.user_id == user.id).order_by(ChatConversation.created_at.desc())
    )
    convs = result.scalars().all()
    return [{"id": c.id, "title": c.title, "created_at": c.created_at} for c in convs]


@router.post("/conversations/{conversation_id}/messages")
async def send_message(
    conversation_id: UUID,
    body: SendMessageRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    conv = await db.get(ChatConversation, conversation_id)
    if not conv or conv.user_id != user.id:
        raise HTTPException(status_code=404, detail="Conversation not found")

    db.add(ChatMessage(conversation_id=conv.id, role="user", content=body.content))

    context = ""
    if conv.context_report_id:
        report = await db.get(AIReport, conv.context_report_id)
        if report:
            context = f"User's latest report scores: overall={report.overall_score}, footwork={report.footwork_score}"

    assistant_content = await _generate_chat_response(body.content, context, user)
    msg = ChatMessage(conversation_id=conv.id, role="assistant", content=assistant_content)
    db.add(msg)
    await db.flush()
    return {"role": "assistant", "content": assistant_content, "id": msg.id}


@router.get("/conversations/{conversation_id}/messages")
async def get_messages(
    conversation_id: UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    conv = await db.get(ChatConversation, conversation_id)
    if not conv or conv.user_id != user.id:
        raise HTTPException(status_code=404, detail="Conversation not found")
    result = await db.execute(
        select(ChatMessage).where(ChatMessage.conversation_id == conv.id).order_by(ChatMessage.created_at)
    )
    messages = result.scalars().all()
    return [{"id": m.id, "role": m.role, "content": m.content, "created_at": m.created_at} for m in messages]


async def _generate_chat_response(message: str, context: str, user: User) -> str:
    if not settings.openai_api_key:
        return (
            f"Thanks for your question about '{message[:50]}'. "
            f"As your AI coach, I recommend focusing on consistent practice and reviewing your latest analysis report. "
            f"{context}"
        )
    try:
        from openai import AsyncOpenAI

        client = AsyncOpenAI(api_key=settings.openai_api_key)
        response = await client.chat.completions.create(
            model="gpt-4o-mini",
            messages=[
                {
                    "role": "system",
                    "content": f"You are an expert sports AI coach. User skill level: {user.skill_level or 'intermediate'}. {context}",
                },
                {"role": "user", "content": message},
            ],
            max_tokens=500,
        )
        return response.choices[0].message.content or "I'm here to help with your training!"
    except Exception:
        return "I'm having trouble connecting right now. Please try again shortly."
