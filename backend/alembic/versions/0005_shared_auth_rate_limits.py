"""Add PostgreSQL-backed shared authentication rate-limit table.

Revision ID: 0005_shared_auth_rate_limits
Revises: 0004_email_otp_auth
Create Date: 2026-12-15
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0005_shared_auth_rate_limits"
down_revision: Union[str, Sequence[str], None] = "0004_email_otp_auth"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "auth_rate_limits",
        sa.Column("bucket_key", sa.String(length=64), nullable=False),
        sa.Column("scope", sa.String(length=48), nullable=False),
        sa.Column(
            "attempt_count",
            sa.Integer(),
            server_default="1",
            nullable=False,
        ),
        sa.Column(
            "window_started_at", sa.DateTime(timezone=True), nullable=False
        ),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "attempt_count >= 0",
            name="ck_auth_rate_limits_count_nonneg",
        ),
        sa.CheckConstraint(
            "expires_at > window_started_at",
            name="ck_auth_rate_limits_expiry",
        ),
        sa.PrimaryKeyConstraint("bucket_key"),
    )
    op.create_index(
        "ix_auth_rate_limits_expires_at",
        "auth_rate_limits",
        ["expires_at"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(
        "ix_auth_rate_limits_expires_at",
        table_name="auth_rate_limits",
    )
    op.drop_table("auth_rate_limits")
