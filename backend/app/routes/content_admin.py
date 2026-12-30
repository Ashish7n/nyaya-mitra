"""Review and publish structured provision edits."""
from contextlib import closing
from datetime import timedelta
import re
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field, model_validator
from sqlalchemy import func, select, text
from sqlalchemy.orm import Session

from app.db.account_models import ContentRevision, SecurityEvent, User, UserSession, utcnow
from app.db.database import get_connection, get_section, validate_active_act
from app.db.pg_database import get_pg_session
from app.routes.api_v1_routes import get_current_active_principal
from app.services.account_service import finalize_user_deletion_idempotent, suspend_user_account

router = APIRouter(prefix="/api/v1", tags=["Content administration"])


class Block(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    kind: Literal["heading", "text", "subsection", "clause", "subclause"]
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
    model_config = ConfigDict(str_strip_whitespace=True)
    action: Literal["suspend", "delete"]
    confirmation: str
    reason: str = Field(min_length=1, max_length=120)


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
                          document=proposal.document.model_dump(), reason=proposal.reason)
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
    editors = dict(db.execute(select(User.role, func.count()).where(
        User.account_status == "active"
    ).group_by(User.role)).all())
    return {"accounts": accounts, "requests": requests, "active_sessions": sessions, "active_accounts_by_role": editors}


@router.get("/admin/accounts")
def accounts(user: User = Depends(main_admin), db: Session = Depends(get_pg_session),
             offset: int = Query(0, ge=0)):
    rows = db.scalars(select(User).order_by(User.public_user_id).offset(offset).limit(50))
    return [{"id": row.public_user_id, "display_name": row.display_name,
             "email": row.email, "role": row.role, "status": row.account_status} for row in rows]


@router.post("/admin/accounts/{public_id}")
def manage_account(public_id: str, change: AccountAction, user: User = Depends(main_admin),
                   principal=Depends(get_current_active_principal),
                   db: Session = Depends(get_pg_session)):
    _, session = principal
    signed_in_at = db.scalar(select(func.min(UserSession.created_at)).where(
        UserSession.user_id == user.id,
        UserSession.token_family_id == session.token_family_id,
    ))
    if signed_in_at is None or utcnow() - signed_in_at > timedelta(minutes=5):
        raise HTTPException(403, "Sign in again before changing an account.")
    target = db.scalar(select(User).where(User.public_user_id == public_id).with_for_update())
    if target is None:
        raise HTTPException(404, "Account not found.")
    if target.role == "admin" or target.account_status == "deleted":
        raise HTTPException(409, "This account cannot be changed here.")
    if change.confirmation != public_id:
        raise HTTPException(422, "Enter the target account ID to confirm.")
    db.add(SecurityEvent(user_id=user.id, event_type=f"admin_{change.action}_account",
                         status="success", metadata_json={"target": public_id, "reason": change.reason}))
    if change.action == "suspend":
        suspend_user_account(db, user_id=target.id, reason=change.reason)
    else:
        finalize_user_deletion_idempotent(db, user=target, reauthenticated_at=signed_in_at,
                                          reason=f"Admin {user.public_user_id}: {change.reason}")
    return {"status": target.account_status}
