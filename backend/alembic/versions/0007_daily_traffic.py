"""Store aggregate API traffic separately from account records."""
from alembic import op

revision = "0007_daily_traffic"
down_revision = "0006_content_review"


def upgrade():
    op.execute("""
        CREATE TABLE daily_api_traffic (
            source text NOT NULL,
            day date NOT NULL,
            requests bigint NOT NULL,
            errors bigint NOT NULL,
            slow bigint NOT NULL,
            duration_ms bigint NOT NULL,
            PRIMARY KEY (source, day)
        )
    """)
    op.execute("ALTER TABLE daily_api_traffic ENABLE ROW LEVEL SECURITY")
    op.execute("REVOKE ALL ON daily_api_traffic FROM PUBLIC")
    op.execute("""
        DO $$ BEGIN
          IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'anon') THEN
            REVOKE ALL ON daily_api_traffic FROM anon;
          END IF;
          IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'authenticated') THEN
            REVOKE ALL ON daily_api_traffic FROM authenticated;
          END IF;
        END $$
    """)


def downgrade():
    op.drop_table("daily_api_traffic")
