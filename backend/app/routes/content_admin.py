"""Review and publish structured provision edits."""
from contextlib import closing
import re
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field, SecretStr, field_validator, model_validator
from sqlalchemy import case, func, or_, select, text
from sqlalchemy.orm import Session

from app.db.account_models import ContentRevision, SecurityEvent, User, UserCredential, UserSession, utcnow
from app.db.database import get_connection, get_section, validate_active_act
from app.db.pg_database import get_pg_session
from app.routes.api_v1_routes import get_current_active_principal, get_rate_limiter
from app.routes.auth_rate_limiter import AuthRateLimiter
from app.core.password_hashing import verify_password
from app.services.traffic import daily_report
from app.services.account_common import _allocate_nm_id, _revoke_all_active_sessions_in_tx
from app.services.account_service import finalize_user_deletion_idempotent, suspend_user_account

router = APIRouter(prefix="/api/v1", tags=["Content administration"])


class Block(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    kind: Literal["heading", "text", "subsection", "clause", "subclause"]
    parent: int | None = Field(default=None, ge=0, le=3)
    marker: str = Field(default="", max_length=16)
    text: str = Field(min_length=1, max_length=20000)


class Document(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    heading: str = Field(min_length=1, max_length=500)
    blocks: list[Block] = Field(min_length=1, max_length=200)

    @model_validator(mode="after")
    def validate_blocks(self):
        patterns = {"subsection": r"\([0-9]+[a-zA-Z]?\)",
                    "clause": r"\([a-zA-Z]+\)", "subclause": r"\([ivxlcdm]+\)"}
        if sum(len(block.text) for block in self.blocks) > 80000:
            raise ValueError("Provision text is too long.")
        for block in self.blocks:
            pattern = patterns.get(block.kind)
            if pattern and not re.fullmatch(pattern, block.marker):
                raise ValueError(f"Invalid {block.kind} marker.")
            if pattern is None and block.marker:
                raise ValueError("Only numbered blocks may have a marker.")
        return self


class Proposal(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    base_id: int | None = None
    reason: str = Field(min_length=1, max_length=2000)
    document: Document


class Decision(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    action: Literal["approve", "reject"]
    note: str = Field(default="", max_length=2000)


class AccountAction(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=False)
    action: Literal["suspend", "delete", "admin", "content_admin", "tester", "user"]
    account_key: str | None = None
    confirmation: str
    admin_password: SecretStr = Field(min_length=1, max_length=1024)
    reason: str = Field(min_length=1, max_length=120)

    @field_validator("confirmation", "reason", mode="before")
    @classmethod
    def trim_metadata(cls, value):
        return value.strip() if isinstance(value, str) else value


def editor(principal=Depends(get_current_active_principal)) -> User:
    user, _ = principal
    if user.role not in {"admin", "content_admin"} or not user.email_verified:
        raise HTTPException(403, "Verified administrator access required.")
    return user


def main_admin(user: User = Depends(editor)) -> User:
    if user.role != "admin":
        raise HTTPException(403, "Main administrator access required.")
    return user


def published(db, act, number, language):
    return db.scalar(select(ContentRevision).where(
        ContentRevision.act == act, ContentRevision.section_number == number,
        ContentRevision.language == language, ContentRevision.status == "published",
    ))


def original_document(act, number, language):
    with closing(get_connection()) as connection:
        try:
            act = validate_active_act(act, connection)
        except ValueError as error:
            raise HTTPException(404, "Provision not found.") from error
        row = get_section(number, act, connection)
    if row is None:
        raise HTTPException(404, "Provision not found.")
    body = row[f"text_{language}"] or ""
    return act, str(row["section_number"]), {
        "heading": row[f"heading_{language}"] or "",
        "blocks": [{"kind": "text", "marker": "", "text": body}] if body else [],
    }


def request_details(row, author, author_name):
    return {
        "id": row.id, "act": row.act, "section_number": row.section_number,
        "language": row.language, "author": author, "author_name": author_name, "before": row.before,
        "document": row.document, "reason": row.reason, "review_note": row.review_note,
        "status": row.status, "created_at": row.created_at, "reviewed_at": row.reviewed_at,
    }


@router.get("/admin/content/{act}/{number}/{language}")
def load_editor(act: str, number: str, language: Literal["en", "te"],
                user: User = Depends(editor), db: Session = Depends(get_pg_session)):
    act, number, original = original_document(act, number, language)
    current = published(db, act, number, language)
    return {"base_id": current.id if current else None,
            "document": current.document if current else original}


@router.post("/admin/content/{act}/{number}/{language}", status_code=201)
def submit(act: str, number: str, language: Literal["en", "te"], proposal: Proposal,
           user: User = Depends(editor), db: Session = Depends(get_pg_session)):
    act, number, original = original_document(act, number, language)
    current = published(db, act, number, language)
    if proposal.base_id != (current.id if current else None):
        raise HTTPException(409, "This provision changed. Reload it before submitting.")
    row = ContentRevision(act=act, section_number=number, language=language, author_id=user.id,
                          base_id=proposal.base_id, before=current.document if current else original,
                          document=proposal.document.model_dump(exclude_none=True), reason=proposal.reason)
    db.add(row)
    db.commit()
    return request_details(row, user.public_user_id, user.display_name)


@router.get("/admin/requests")
def requests(user: User = Depends(editor), db: Session = Depends(get_pg_session),
             offset: int = Query(0, ge=0)):
    query = select(ContentRevision, User.public_user_id, User.display_name).join(
        User, ContentRevision.author_id == User.id
    )
    if user.role == "content_admin":
        query = query.where(ContentRevision.author_id == user.id)
    return [request_details(row, author, name) for row, author, name in db.execute(
        query.order_by(ContentRevision.id.desc()).offset(offset).limit(50)
    )]


@router.post("/admin/requests/{request_id}/review")
def review(request_id: int, decision: Decision, user: User = Depends(main_admin),
           db: Session = Depends(get_pg_session)):
    row = db.scalar(select(ContentRevision).where(ContentRevision.id == request_id).with_for_update())
    if row is None:
        raise HTTPException(404, "Request not found.")
    if row.status != "pending":
        raise HTTPException(409, "This request has already been reviewed.")
    if decision.action == "approve":
        db.execute(text("SELECT pg_advisory_xact_lock(hashtext(:key))"),
                   {"key": f"content:{row.act}:{row.section_number}:{row.language}"})
        current = published(db, row.act, row.section_number, row.language)
        if row.base_id != (current.id if current else None):
            raise HTTPException(409, "A newer revision is already published. Request a fresh edit.")
        if current:
            current.status = "superseded"
            db.flush()
        row.status = "published"
    else:
        row.status = "rejected"
    row.reviewer_id = user.id
    row.review_note = decision.note
    row.reviewed_at = utcnow()
    db.commit()
    return {"status": row.status}


@router.get("/content/approved")
def approved(db: Session = Depends(get_pg_session)):
    rows = db.scalars(select(ContentRevision).where(ContentRevision.status == "published"))
    return [{"act": row.act, "section_number": row.section_number, "language": row.language,
             "document": row.document, "revision": row.id} for row in rows]


@router.get("/admin/stats")
def stats(user: User = Depends(main_admin), db: Session = Depends(get_pg_session)):
    accounts = dict(db.execute(select(User.account_status, func.count()).group_by(User.account_status)).all())
    requests = dict(db.execute(select(ContentRevision.status, func.count()).group_by(ContentRevision.status)).all())
    sessions = db.scalar(select(func.count()).select_from(UserSession).where(
        UserSession.revoked_at.is_(None), UserSession.expires_at > utcnow()
    ))
    access = case((User.is_testing_account, "tester"), else_=User.role)
    editors = dict(db.execute(select(access, func.count()).where(
        User.account_status == "active"
    ).group_by(access)).all())
    return {"accounts": accounts, "requests": requests, "active_sessions": sessions, "active_accounts_by_role": editors}


@router.get("/admin/traffic")
def traffic(user: User = Depends(main_admin), db: Session = Depends(get_pg_session)):
    return daily_report(db)


class AccountSearch(BaseModel):
    query: str = Field(max_length=255)
    offset: int = Field(default=0, ge=0)


@router.post("/admin/accounts/search")
def search_accounts(search: AccountSearch, user: User = Depends(main_admin),
                    db: Session = Depends(get_pg_session)):
    return account_page(db, user, search.offset, search.query.strip())


@router.get("/admin/accounts")
def accounts(user: User = Depends(main_admin), db: Session = Depends(get_pg_session),
             offset: int = Query(0, ge=0)):
    return account_page(db, user, offset)


def account_page(db, user, offset, query=""):
    statement = select(User)
    if query:
        statement = statement.where(or_(
            User.display_name.icontains(query, autoescape=True),
            User.email.icontains(query, autoescape=True),
            User.public_user_id.icontains(query, autoescape=True),
        ))
    rows = db.scalars(statement.order_by(User.public_user_id).offset(offset).limit(50))
    return [{"id": row.public_user_id, "display_name": row.display_name,
             "email": row.email, "role": row.role, "status": row.account_status,
             "account_key": str(row.id), "is_self": row.id == user.id,
             "access": "tester" if row.is_testing_account else row.role} for row in rows]


RESERVED_IDS = {
    "admin": range(1, 41),
    "content_admin": range(41, 151),
    "tester": range(151, 301),
}


def change_access(db: Session, target: User, change: AccountAction):
    if target.account_status != "active" or not target.email_verified:
        raise HTTPException(409, "Choose an active, verified account.")
    current = "tester" if target.is_testing_account else target.role
    if change.action == current:
        raise HTTPException(409, "This account already has that access.")
    if change.action == "user":
        new_id = _allocate_nm_id(db)
    else:
        candidates = [f"NM{number:06d}" for number in RESERVED_IDS[change.action]]
        taken = set(db.scalars(select(User.public_user_id).where(User.public_user_id.in_(candidates))))
        new_id = next((value for value in candidates if value not in taken), None)
        if not new_id:
            raise HTTPException(409, "All IDs for this access level are in use.")
    target.public_user_id = new_id
    target.is_testing_account = change.action == "tester"
    target.role = "user" if target.is_testing_account else change.action
    _revoke_all_active_sessions_in_tx(db, user_id=target.id, reason="access_changed", now=utcnow())
    return new_id


@router.post("/admin/accounts/{public_id}")
def manage_account(public_id: str, change: AccountAction, user: User = Depends(main_admin),
                   limiter: AuthRateLimiter = Depends(get_rate_limiter),
                   db: Session = Depends(get_pg_session)):
    limiter.check(str(user.id), scope="admin_password_confirmation", max_requests=10, window_seconds=300)
    credential = db.scalar(select(UserCredential).where(UserCredential.user_id == user.id))
    if credential is None:
        raise HTTPException(403, "This administrator account has no password. Set up a password before managing accounts.")
    if not verify_password(change.admin_password.get_secret_value(), credential.password_hash):
        db.add(SecurityEvent(user_id=user.id, event_type="admin_password_confirmation_failed",
                             status="failure", metadata_json={"target": public_id}))
        db.commit()
        raise HTTPException(403, "Main admin password is incorrect.")
    verified_at = utcnow()
    changing_access = change.action in RESERVED_IDS or change.action == "user"
    if changing_access:
        # Serialize allocation and recheck authority after waiting for another grant.
        db.execute(text("SELECT pg_advisory_xact_lock(721301)"))
        db.refresh(user)
        if user.role != "admin" or user.account_status != "active":
            raise HTTPException(403, "Main administrator access required.")
    target = db.scalar(select(User).where(User.public_user_id == public_id).with_for_update())
    if target is None:
        raise HTTPException(404, "Account not found.")
    if target.id == user.id or (target.role == "admin" and not changing_access) or target.account_status == "deleted":
        raise HTTPException(409, "This account cannot be changed here.")
    if (changing_access or int(public_id[2:]) <= 300) and change.account_key != str(target.id):
        raise HTTPException(409, "Refresh the account list and confirm the account again.")
    if change.confirmation != public_id:
        raise HTTPException(422, "Enter the target account ID to confirm.")
    db.add(SecurityEvent(user_id=user.id, event_type=f"admin_{change.action}_account",
                         status="success", metadata_json={"target": public_id, "reason": change.reason}))
    if changing_access:
        new_id = change_access(db, target, change)
        db.commit()
        return {"status": "active", "id": new_id, "access": change.action}
    if change.action == "suspend":
        suspend_user_account(db, user_id=target.id, reason=change.reason)
    else:
        finalize_user_deletion_idempotent(db, user=target, reauthenticated_at=verified_at,
                                          reason=f"Admin {user.public_user_id}: {change.reason}")
    return {"status": target.account_status}
