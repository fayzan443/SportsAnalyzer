from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.deps import get_current_user
from app.models.notification import SupportTicket
from app.models.user import User

router = APIRouter(prefix="/support", tags=["Support"])

FAQ_ITEMS = [
    {
        "question": "How do I compare my performance to a player?",
        "answer": "Go to Analyze, pick your sport and skill, then upload your clip and a player reference video. Tap Run Comparison to get your coaching report.",
    },
    {
        "question": "Why is my video stuck processing?",
        "answer": "Processing usually takes under a minute. If it fails, re-upload a clear MP4 under 120 seconds with your full body visible.",
    },
    {
        "question": "Can I watch my uploaded videos later?",
        "answer": "Yes. Open My Analyses → Videos tab to replay any uploaded performance or reference clip.",
    },
    {
        "question": "How does subscription work?",
        "answer": "EkkoU Pro unlocks video comparisons. Manage your plan under Profile → Subscription.",
    },
    {
        "question": "How do I contact support?",
        "answer": "Submit a ticket below and our team will respond by email. Include your account email and a short description of the issue.",
    },
]


class CreateTicketRequest(BaseModel):
    subject: str = Field(min_length=3, max_length=200)
    description: str = Field(min_length=10, max_length=5000)


@router.get("/faq")
async def get_faq():
    return FAQ_ITEMS


@router.get("/tickets")
async def list_tickets(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(SupportTicket)
        .where(SupportTicket.user_id == user.id)
        .order_by(SupportTicket.created_at.desc())
        .limit(50)
    )
    tickets = result.scalars().all()
    return [
        {
            "id": t.id,
            "subject": t.subject,
            "description": t.description,
            "status": t.status,
            "priority": t.priority,
            "created_at": t.created_at,
            "resolved_at": t.resolved_at,
        }
        for t in tickets
    ]


@router.post("/tickets")
async def create_ticket(
    body: CreateTicketRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    ticket = SupportTicket(
        user_id=user.id,
        subject=body.subject.strip(),
        description=body.description.strip(),
        status="open",
        priority="normal",
    )
    db.add(ticket)
    await db.flush()
    return {
        "id": ticket.id,
        "subject": ticket.subject,
        "status": ticket.status,
        "created_at": ticket.created_at,
        "message": "Support ticket submitted. We'll get back to you soon.",
    }


@router.get("/tickets/{ticket_id}")
async def get_ticket(
    ticket_id: UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    ticket = await db.get(SupportTicket, ticket_id)
    if not ticket or ticket.user_id != user.id:
        raise HTTPException(status_code=404, detail="Ticket not found")
    return {
        "id": ticket.id,
        "subject": ticket.subject,
        "description": ticket.description,
        "status": ticket.status,
        "priority": ticket.priority,
        "created_at": ticket.created_at,
        "resolved_at": ticket.resolved_at,
    }
