from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import select

from app.api.v1.router import api_router
from app.core.config import settings
from app.core.database import Base, async_session_factory, engine


async def _migrate_sqlite_columns() -> None:
    """Add columns to existing SQLite DBs without Alembic."""
    import sqlite3

    db_path = Path(settings.sqlite_path)
    if not db_path.exists():
        return
    conn = sqlite3.connect(db_path)
    try:
        cols = {row[1] for row in conn.execute("PRAGMA table_info(users)")}
        if "training_goals" not in cols:
            conn.execute("ALTER TABLE users ADD COLUMN training_goals JSON")
        if "onboarding_completed" not in cols:
            conn.execute("ALTER TABLE users ADD COLUMN onboarding_completed BOOLEAN DEFAULT 0")
        for table in ("user_videos", "comparison_videos"):
            vcols = {row[1] for row in conn.execute(f"PRAGMA table_info({table})")}
            if "processing_error" not in vcols:
                conn.execute(f"ALTER TABLE {table} ADD COLUMN processing_error TEXT")
        analysis_cols = {row[1] for row in conn.execute("PRAGMA table_info(ai_analyses)")}
        if "keyframes" not in analysis_cols:
            conn.execute("ALTER TABLE ai_analyses ADD COLUMN keyframes JSON")
        conn.execute("CREATE INDEX IF NOT EXISTS ix_user_videos_user_created ON user_videos(user_id, created_at)")
        conn.execute("CREATE INDEX IF NOT EXISTS ix_comparison_videos_user_created ON comparison_videos(user_id, created_at)")
        conn.execute("CREATE INDEX IF NOT EXISTS ix_refresh_tokens_hash ON refresh_tokens(token_hash)")
        conn.commit()
    finally:
        conn.close()


async def _ensure_subscription_plans() -> None:
    """Ensure default EkkoU Pro plan exists ($5 one-time lifetime unlock, admin-editable)."""
    from app.core.config import settings
    from app.models.subscription import SubscriptionPlan

    async with async_session_factory() as db:
        result = await db.execute(select(SubscriptionPlan).where(SubscriptionPlan.slug == "ekkou_pro"))
        plan = result.scalar_one_or_none()
        if not plan:
            db.add(SubscriptionPlan(
                name="EkkoU Pro",
                slug="ekkou_pro",
                price_one_time_cents=500,
                price_monthly_cents=0,
                google_play_product_id=settings.google_play_product_id,
                limits={"analyses_per_month": -1, "max_video_seconds": 120},
                features={
                    "unlimited_comparisons": True,
                    "detailed_reports": True,
                    "lifetime_unlock": True,
                },
                is_active=True,
                sort_order=1,
            ))
        else:
            plan.price_one_time_cents = plan.price_one_time_cents or 500
            plan.price_monthly_cents = 0
            plan.google_play_product_id = plan.google_play_product_id or settings.google_play_product_id
            limits = dict(plan.limits or {})
            if limits.get("analyses_per_month", 30) < 0:
                pass
            else:
                limits["analyses_per_month"] = -1
            plan.limits = limits
        free = await db.execute(select(SubscriptionPlan).where(SubscriptionPlan.slug == "ekkou_free"))
        if not free.scalar_one_or_none():
            db.add(SubscriptionPlan(
                name="EkkoU Free",
                slug="ekkou_free",
                price_monthly_cents=0,
                limits={"analyses_per_month": 3, "max_video_seconds": 60},
                features={"detailed_reports": True, "video_comparisons_per_month": 3},
                is_active=True,
                sort_order=0,
            ))
        await db.commit()


async def _ensure_sport_catalog() -> None:
    """Ensure mobile sports (including cricket batting/bowling/fielding) exist in SQLite dev DBs."""
    from app.models.sport import Skill, Sport, SportScoringConfig
    from app.services.sport_catalog import MOBILE_SPORTS, PLACEHOLDER_SKILLS

    async with async_session_factory() as db:
        config_result = await db.execute(select(SportScoringConfig).limit(1))
        config = config_result.scalar_one_or_none()
        if not config:
            config = SportScoringConfig(name="Default", weights={}, joint_tolerances={}, joint_sets={})
            db.add(config)
            await db.flush()

        for i, (sport_name, slug, skills) in enumerate(MOBILE_SPORTS):
            result = await db.execute(select(Sport).where(Sport.slug == slug))
            sport = result.scalar_one_or_none()
            if not sport:
                sport = Sport(
                    name=sport_name, slug=slug, is_active=True, scoring_config_id=config.id, sort_order=i
                )
                db.add(sport)
                await db.flush()
            else:
                sport.is_active = True
                sport.sort_order = i

            for skill_name in skills:
                skill_slug = skill_name.lower().replace(" ", "-")
                sk_result = await db.execute(
                    select(Skill).where(Skill.sport_id == sport.id, Skill.slug == skill_slug)
                )
                if not sk_result.scalar_one_or_none():
                    db.add(Skill(sport_id=sport.id, name=skill_name, slug=skill_slug, is_active=True))

            placeholder_result = await db.execute(
                select(Skill).where(Skill.sport_id == sport.id, Skill.name.in_(PLACEHOLDER_SKILLS))
            )
            for placeholder in placeholder_result.scalars():
                placeholder.is_active = False

        await db.commit()


async def _ensure_dev_admin() -> None:
    """Ensure dev admin account exists (works on DBs seeded before admin@ekkou.com)."""
    from app.core.security import get_password_hash
    from app.models.role import Role, UserRole
    from app.models.user import User

    async with async_session_factory() as db:
        result = await db.execute(
            select(User).where(User.email == "admin@ekkou.com", User.deleted_at.is_(None))
        )
        if result.scalar_one_or_none():
            return

        admin = User(
            email="admin@ekkou.com",
            password_hash=get_password_hash("Admin123!"),
            name="Platform Admin",
            email_verified=True,
        )
        db.add(admin)
        await db.flush()
        role = await db.execute(select(Role).where(Role.name == "super_admin"))
        super_admin = role.scalar_one_or_none()
        if super_admin:
            db.add(UserRole(user_id=admin.id, role_id=super_admin.id))
        await db.commit()
        print("Dev admin created: admin@ekkou.com / Admin123!")


async def _init_database() -> None:
    import app.models  # noqa: F401 — register all tables

    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)

    if settings.use_sqlite:
        await _migrate_sqlite_columns()
        await _ensure_subscription_plans()
        await _ensure_sport_catalog()
        await _ensure_dev_admin()
        from app.core.security import get_password_hash
        from app.models.role import Role, UserRole
        from app.models.sport import Skill, Sport, SportScoringConfig
        from app.models.subscription import SubscriptionPlan
        from app.models.user import User

        async with async_session_factory() as db:
            roles_exist = await db.execute(select(Role).limit(1))
            if roles_exist.scalar_one_or_none():
                return

            admin_exists = await db.execute(
                select(User).where(User.email.in_(["admin@ekkou.com", "admin@sportsanalyzer.com"]))
            )
            if admin_exists.scalar_one_or_none():
                return

            for name in ("user", "coach", "moderator", "admin", "super_admin"):
                db.add(Role(name=name, permissions={"all": name in ("admin", "super_admin")}))
            await db.flush()

            db.add(SubscriptionPlan(
                name="Starter", slug="starter", price_one_time_cents=999,
                limits={"analyses_per_month": 3, "max_video_seconds": 30}, features={}, is_active=True,
            ))
            db.add(SubscriptionPlan(
                name="Premium Monthly", slug="premium_monthly", price_monthly_cents=1999,
                limits={"analyses_per_month": 20, "max_video_seconds": 60}, features={}, is_active=True,
            ))
            config = SportScoringConfig(name="Default", weights={}, joint_tolerances={}, joint_sets={})
            db.add(config)
            await db.flush()

            from app.services.sport_catalog import MOBILE_SPORTS

            for i, (sport_name, slug, skills) in enumerate(MOBILE_SPORTS):
                sport = Sport(name=sport_name, slug=slug, is_active=True, scoring_config_id=config.id, sort_order=i)
                db.add(sport)
                await db.flush()
                for skill_name in skills:
                    db.add(
                        Skill(
                            sport_id=sport.id,
                            name=skill_name,
                            slug=skill_name.lower().replace(" ", "-"),
                            is_active=True,
                        )
                    )

            admin = User(
                email="admin@ekkou.com",
                password_hash=get_password_hash("Admin123!"),
                name="Platform Admin",
                email_verified=True,
            )
            db.add(admin)
            await db.flush()
            role = await db.execute(select(Role).where(Role.name == "super_admin"))
            db.add(UserRole(user_id=admin.id, role_id=role.scalar_one().id))
            await db.commit()
            print("Dev database seeded: admin@ekkou.com / Admin123!")


@asynccontextmanager
async def lifespan(app: FastAPI):
    if settings.app_env not in ("development", "test", "dev"):
        weak = {"change-me", "change-me-jwt", "change-me-in-production-use-openssl-rand-hex-32", "change-me-jwt-secret"}
        if settings.secret_key in weak or settings.jwt_secret_key in weak:
            raise RuntimeError("Refusing to start: set SECRET_KEY and JWT_SECRET_KEY for non-development environments")
        if settings.use_sqlite:
            raise RuntimeError("Refusing to start: USE_SQLITE must be false outside development")
        if settings.celery_task_always_eager:
            raise RuntimeError("Refusing to start: CELERY_TASK_ALWAYS_EAGER must be false outside development")
    Path(settings.local_storage_path).mkdir(parents=True, exist_ok=True)
    await _init_database()
    yield


app = FastAPI(
    title=settings.app_name,
    description="AI-powered sports coaching platform API",
    version="1.0.0",
    lifespan=lifespan,
    docs_url="/docs",
    redoc_url="/redoc",
)

from app.middleware.rate_limit import RateLimitMiddleware

_cors_origins = [o.strip() for o in settings.cors_origins.split(",") if o.strip()]
_cors_regex = (
    r"https?://("
    r"localhost|127\.0\.0\.1|149\.102\.159\.253"
    r"|(\d{1,3}\.){3}\d{1,3}"
    r")(:\d+)?"
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=_cors_origins,
    allow_origin_regex=_cors_regex,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.add_middleware(RateLimitMiddleware)
app.include_router(api_router, prefix=settings.api_v1_prefix)


@app.get("/health")
async def health():
    from app.services.video_processor import ffmpeg_status

    return {
        "status": "healthy",
        "app": settings.app_name,
        "env": settings.app_env,
        "ffmpeg": ffmpeg_status(),
    }


@app.get("/health/ready")
async def health_ready():
    from sqlalchemy import text

    checks = {"database": False, "storage": False}
    try:
        async with async_session_factory() as db:
            await db.execute(text("SELECT 1"))
            checks["database"] = True
    except Exception:
        pass
    try:
        Path(settings.local_storage_path).mkdir(parents=True, exist_ok=True)
        checks["storage"] = True
    except Exception:
        pass
    ok = all(checks.values())
    return {"status": "ready" if ok else "degraded", "checks": checks}
