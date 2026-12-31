"""One video per section and anonymous outgoing taps."""
from alembic import op

revision = "0008_section_videos"
down_revision = "0007_daily_traffic"


def upgrade():
    op.execute("""
        CREATE TABLE section_videos (
            act text NOT NULL, section text NOT NULL, video text NOT NULL,
            title text, checked_at timestamptz NOT NULL DEFAULT now(),
            revision uuid NOT NULL, PRIMARY KEY (act, section)
        )
    """)
    op.execute("""
        CREATE TABLE video_taps (
            id uuid PRIMARY KEY, source text NOT NULL, day date NOT NULL,
            act text NOT NULL, section text NOT NULL, video text,
            target text NOT NULL
        )
    """)
    op.create_index("video_taps_source_day", "video_taps", ["source", "day"])
    for table in ("section_videos", "video_taps"):
        op.execute(f"ALTER TABLE {table} ENABLE ROW LEVEL SECURITY")
        op.execute(f"REVOKE ALL ON {table} FROM PUBLIC")
        for role in ("anon", "authenticated"):
            op.execute(f"""DO $$ BEGIN
                IF EXISTS (SELECT FROM pg_roles WHERE rolname='{role}') THEN
                    REVOKE ALL ON {table} FROM {role};
                END IF;
            END $$""")


def downgrade():
    op.drop_table("video_taps")
    op.drop_table("section_videos")
