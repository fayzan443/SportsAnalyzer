"""Cross-database column types (SQLite + PostgreSQL)."""

import uuid

from sqlalchemy import JSON, String
from sqlalchemy.orm import Mapped, mapped_column
from sqlalchemy.types import Uuid as SAUuid

# Use stdlib UUID type for portability
GUID = SAUuid(as_uuid=True).with_variant(String(36), "sqlite")


def uuid_pk() -> mapped_column:
    return mapped_column(GUID, primary_key=True, default=uuid.uuid4)
