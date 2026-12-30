"""Store proposed and approved legal edits outside the bundled SQLite dataset."""
import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB

revision = "0006_content_review"
down_revision = "0005_shared_auth_rate_limits"


def upgrade():
    op.drop_constraint("ck_users_role", "users", type_="check")
    op.create_check_constraint("ck_users_role", "users", "role IN ('user', 'admin', 'content_admin')")
    op.create_table(
        "content_revisions",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("act", sa.String(8), nullable=False),
        sa.Column("section_number", sa.String(32), nullable=False),
        sa.Column("language", sa.String(2), nullable=False),
        sa.Column("author_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("reviewer_id", sa.Uuid(), sa.ForeignKey("users.id")),
        sa.Column("base_id", sa.Integer(), sa.ForeignKey("content_revisions.id")),
        sa.Column("before", JSONB(), nullable=False),
        sa.Column("document", JSONB(), nullable=False),
        sa.Column("reason", sa.Text(), nullable=False),
        sa.Column("review_note", sa.Text()),
        sa.Column("status", sa.String(12), nullable=False, server_default="pending"),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column("reviewed_at", sa.DateTime(timezone=True)),
        sa.CheckConstraint("status IN ('pending', 'rejected', 'published', 'superseded')"),
    )
    op.create_index("ix_content_revisions_published", "content_revisions",
                    ["act", "section_number", "language"], unique=True,
                    postgresql_where=sa.text("status = 'published'"))


def downgrade():
    op.drop_table("content_revisions")
    op.execute("UPDATE users SET role = 'user' WHERE role = 'content_admin'")
    op.drop_constraint("ck_users_role", "users", type_="check")
    op.create_check_constraint("ck_users_role", "users", "role IN ('user', 'admin')")
