"""Bootstrap the first verified Main Admin on a new database."""

import argparse
import sys
from pathlib import Path

from sqlalchemy import select

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.db.account_models import SecurityEvent, User
from app.db.pg_database import get_pg_session_factory


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("public_id", help="Public account ID, such as NM000301")
    args = parser.parse_args()

    with get_pg_session_factory()() as db:
        user = db.scalar(select(User).where(
            User.public_user_id == args.public_id.upper()
        ).with_for_update())
        if user is None:
            parser.error("No account matches that public ID.")
        if (
            user.account_status != "active" or not user.email_verified
        ):
            parser.error("Administrators need an active, verified account.")
        from sqlalchemy import text
        db.execute(text("SELECT pg_advisory_xact_lock(721301)"))
        if db.scalar(select(User.id).where(User.role == "admin")):
            parser.error("Use Main Admin > Accounts to change access.")
        previous_role = user.role
        user.public_user_id = "NM000001"
        user.is_testing_account = False
        user.role = "admin"
        db.add(SecurityEvent(user_id=user.id, event_type="operator_role_change", status="success",
                             metadata_json={"previous_role": previous_role, "role": user.role}))
        db.commit()
        print(f"{user.public_user_id} now has role {user.role}.")


if __name__ == "__main__":
    main()
