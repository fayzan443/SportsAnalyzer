"""Seed initial data: roles, plans, sports, skills, admin user."""

import asyncio
import uuid

from sqlalchemy import select

from app.core.database import async_session_factory
from app.core.security import get_password_hash
from app.models.role import Role, UserRole
from app.models.sport import ProfessionalPlayer, Skill, Sport, SportScoringConfig
from app.models.subscription import SubscriptionPlan
from app.models.user import User


DEFAULT_WEIGHTS = {
    "similarity": 0.25,
    "footwork": 0.15,
    "timing": 0.15,
    "balance": 0.10,
    "alignment": 0.10,
    "technique": 0.15,
    "motion_quality": 0.10,
}

SPORTS = [
    ("Cricket", "cricket", ["Batting", "Bowling", "Fielding"]),
    ("Football", "football", ["Shooting", "Dribbling", "Passing"]),
    ("Tennis", "tennis", ["Serve", "Forehand", "Backhand"]),
    ("Basketball", "basketball", ["Shooting", "Dribbling", "Defense"]),
    ("Golf", "golf", ["Drive", "Putting", "Iron Play"]),
    ("Badminton", "badminton", ["Smash", "Serve", "Footwork"]),
    ("Volleyball", "volleyball", ["Spike", "Serve", "Block"]),
    ("Baseball", "baseball", ["Batting", "Pitching", "Fielding"]),
    ("Boxing", "boxing", ["Jab", "Hook", "Footwork"]),
    ("Fitness Training", "fitness", ["Squat", "Deadlift", "Plank"]),
]

PLANS = [
    ("Starter", "starter", None, None, 999, {"analyses_per_month": 3, "max_video_seconds": 30, "storage_gb": 1}),
    ("Premium Monthly", "premium_monthly", 1999, None, None, {"analyses_per_month": 20, "max_video_seconds": 60, "storage_gb": 10}),
    ("Premium Annual", "premium_annual", None, 14999, None, {"analyses_per_month": 30, "max_video_seconds": 90, "storage_gb": 25}),
    ("Pro Athlete", "pro_athlete", 3999, None, None, {"analyses_per_month": -1, "max_video_seconds": 120, "storage_gb": 50}),
]


async def seed() -> None:
    async with async_session_factory() as db:
        roles = ["user", "coach", "moderator", "admin", "super_admin"]
        for name in roles:
            existing = await db.execute(select(Role).where(Role.name == name))
            if not existing.scalar_one_or_none():
                db.add(Role(name=name, permissions={"all": name in ("admin", "super_admin")}))

        for name, slug, monthly, yearly, onetime, limits in PLANS:
            existing = await db.execute(select(SubscriptionPlan).where(SubscriptionPlan.slug == slug))
            if not existing.scalar_one_or_none():
                db.add(SubscriptionPlan(
                    name=name, slug=slug,
                    price_monthly_cents=monthly, price_yearly_cents=yearly, price_one_time_cents=onetime,
                    limits=limits, features={"all_sports": slug != "starter"},
                    is_active=True,
                ))

        config = SportScoringConfig(name="Default", weights=DEFAULT_WEIGHTS, joint_tolerances={"elbow": 15, "knee": 20})
        db.add(config)
        await db.flush()

        for i, (sport_name, slug, skills) in enumerate(SPORTS):
            existing = await db.execute(select(Sport).where(Sport.slug == slug))
            if existing.scalar_one_or_none():
                continue
            sport = Sport(name=sport_name, slug=slug, is_active=True, scoring_config_id=config.id, sort_order=i)
            db.add(sport)
            await db.flush()
            for skill_name in skills:
                db.add(Skill(sport_id=sport.id, name=skill_name, slug=skill_name.lower().replace(" ", "-"), is_active=True))
            if slug in ("cricket", "football", "tennis"):
                player = ProfessionalPlayer(sport_id=sport.id, name=f"Pro {sport_name} Athlete", is_featured=True)
                db.add(player)

        admin_email = "admin@ekkou.com"
        result = await db.execute(select(User).where(User.email == admin_email))
        if not result.scalar_one_or_none():
            admin = User(
                email=admin_email,
                password_hash=get_password_hash("Admin123!"),
                name="Platform Admin",
                email_verified=True,
                skill_level="pro",
            )
            db.add(admin)
            await db.flush()
            admin_role = await db.execute(select(Role).where(Role.name == "super_admin"))
            role = admin_role.scalar_one()
            db.add(UserRole(user_id=admin.id, role_id=role.id))

        await db.commit()
        print("Seed data created successfully.")
        print("Admin login: admin@ekkou.com / Admin123!")


if __name__ == "__main__":
    asyncio.run(seed())
