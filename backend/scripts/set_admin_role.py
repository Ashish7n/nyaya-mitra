"""Set an existing verified account's administration role."""

import argparse
import sys
from pathlib import Path

from sqlalchemy import select

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.db.account_models import SecurityEvent, User
from app.db.pg_database import get_pg_session_factory


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("public_id", help="Public account ID, such as NM000300")
    parser.add_argument("role", choices=("admin", "content_admin", "user"))
    args = parser.parse_args()

    with get_pg_session_factory()() as db:
        user = db.scalar(select(User).where(
            User.public_user_id == args.public_id.upper()
        ).with_for_update())
        if user is None:
            parser.error("No account matches that public ID.")
        if args.role != "user" and (
            user.account_status != "active" or not user.email_verified
        ):
            parser.error("Administrators need an active, verified account.")
        previous_role = user.role
        user.role = args.role
        db.add(SecurityEvent(user_id=user.id, event_type="operator_role_change", status="success",
                             metadata_json={"previous_role": previous_role, "role": args.role}))
        db.commit()
        print(f"{user.public_user_id} now has role {user.role}.")


if __name__ == "__main__":
    main()
