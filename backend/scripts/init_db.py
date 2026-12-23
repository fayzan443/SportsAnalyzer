"""Create all tables (SQLite local dev) and seed initial data."""

import asyncio
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from app.core.database import Base, engine
import app.models  # noqa: F401


async def create_tables() -> None:
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    print("Database tables created.")


async def main() -> None:
    await create_tables()
    from scripts.seed_data import seed

    await seed()


if __name__ == "__main__":
    asyncio.run(main())
