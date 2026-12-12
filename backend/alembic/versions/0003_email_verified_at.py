"""Add email_verified_at timestamp to users table.

Revision ID: 0003_email_verified_at
Revises: 0002_email_password_auth
Create Date: 2026-12-12
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0003_email_verified_at"
down_revision: Union[str, Sequence[str], None] = "0002_email_password_auth"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "users",
        sa.Column("email_verified_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.execute(
        sa.text(
            "UPDATE users SET email_verified_at = COALESCE(last_login_at, created_at) "
            "WHERE email_verified = true AND email_verified_at IS NULL"
        )
    )


def downgrade() -> None:
    op.drop_column("users", "email_verified_at")
