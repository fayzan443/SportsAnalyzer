"""Google Play subscription fields

Revision ID: 002_google_play
Revises: 001_initial_schema
Create Date: 2026-10-02
"""

from alembic import op
import sqlalchemy as sa

revision = "002_google_play"
down_revision = "001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("subscriptions", sa.Column("google_purchase_token", sa.String(512), nullable=True))
    op.add_column("subscriptions", sa.Column("google_order_id", sa.String(200), nullable=True))
    op.add_column(
        "subscription_plans",
        sa.Column("google_play_product_id", sa.String(100), nullable=True),
    )


def downgrade() -> None:
    op.drop_column("subscription_plans", "google_play_product_id")
    op.drop_column("subscriptions", "google_order_id")
    op.drop_column("subscriptions", "google_purchase_token")
