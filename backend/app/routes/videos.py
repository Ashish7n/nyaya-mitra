"""Section videos shared by English and Telugu readers."""
import os
import re
from contextlib import closing
from datetime import datetime, timedelta
from functools import lru_cache
from typing import Literal
from urllib.parse import parse_qs, urlparse
from uuid import UUID, uuid4

import httpx
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.db.account_models import SecurityEvent, User
from app.db.database import get_connection
from app.db.pg_database import get_pg_session, get_pg_session_factory
from app.routes.api_v1_routes import _route_rate_limit
from app.routes.content_admin import editor, main_admin
from app.services.traffic import IST, source

router = APIRouter(prefix="/api/v1")
CHANNEL = "UCx4BttBHHpIqCc5kiNMuwgw"
VIDEO_ID = r"[A-Za-z0-9_-]{11}"


@lru_cache
def catalogue():
    with closing(get_connection()) as conn:
        rows = conn.execute("""
            SELECT s.act_code, s.section_number FROM sections s
            JOIN acts a ON a.act_code=s.act_code WHERE a.is_active=1
            ORDER BY s.act_code, CAST(s.section_number AS INTEGER), s.section_number
        """)
        result = {}
        for act, number in rows:
            result.setdefault(act, []).append(str(number).upper())
        return result


def video_id(link):
    try:
        url = urlparse(link.strip())
        parts = url.path.strip("/").split("/")
        value = ""
        if url.hostname == "youtu.be" and len(parts) == 1:
            value = parts[0]
        elif url.hostname in {"youtube.com", "www.youtube.com", "m.youtube.com"}:
            if parts == ["watch"]:
                value = parse_qs(url.query).get("v", [""])[0]
            elif len(parts) == 2 and parts[0] in {"shorts", "live", "embed"}:
                value = parts[1]
        if url.scheme == "https" and re.fullmatch(VIDEO_ID, value):
            return value
    except ValueError:
        pass
    raise HTTPException(422, "Paste a YouTube video link.")


def verify_videos(ids):
    key = os.getenv("YOUTUBE_API_KEY")
    if not key:
        raise HTTPException(503, "YouTube verification needs a server API key.")
    try:
        response = httpx.get("https://www.googleapis.com/youtube/v3/videos",
                             params={"id": ",".join(ids), "part": "snippet,status"},
                             headers={"X-Goog-Api-Key": key}, timeout=6)
        response.raise_for_status()
        return {item["id"]: item["snippet"]["title"] for item in response.json()["items"]
                if item["snippet"]["channelId"] == CHANNEL
                and item["status"]["privacyStatus"] == "public"
                and item["status"]["uploadStatus"] == "processed"}
    except (httpx.HTTPError, ValueError, KeyError, TypeError):
        raise HTTPException(503, "YouTube verification failed. Try again later.") from None


def refresh_videos():
    """Refresh a bounded batch on a worker thread, outside the reader request."""
    if not os.getenv("YOUTUBE_API_KEY"):
        return
    factory = get_pg_session_factory()
    with factory() as db:
        ids = db.scalars(text("""
            SELECT video FROM section_videos GROUP BY video
            HAVING min(checked_at) < now() - interval '1 day'
            ORDER BY min(checked_at) LIMIT 50
        """)).all()
    if ids:
        titles = verify_videos(ids)
        with factory.begin() as db:
            db.execute(text("""UPDATE section_videos SET title=:title, checked_at=now()
                               WHERE video=:id AND checked_at < now() - interval '1 day'"""),
                       [{"title": titles.get(key), "id": key} for key in ids])


VISIBLE = "title IS NOT NULL AND checked_at > now() - interval '29 days'"


@router.get("/videos")
def videos(db: Session = Depends(get_pg_session)):
    return db.execute(text(f"""
        SELECT act, section, video, title, checked_at + interval '29 days' AS expires
        FROM section_videos WHERE {VISIBLE}
    """)).mappings().all()


class Selection(BaseModel):
    act: str
    sections: str = Field(min_length=1, max_length=5000)
    link: str = Field(default="", max_length=2048)
    remove: bool = False
    replace: bool = False


class Publish(Selection):
    versions: dict[str, UUID]


def selected_sections(change):
    valid = catalogue().get(change.act, [])
    selected = set()
    for token in change.sections.upper().replace("–", "-").split(","):
        ends = [part.strip() for part in token.split("-")]
        if len(ends) > 2 or any(part not in valid for part in ends):
            raise HTTPException(422, f"Unknown section or range: {token}")
        first, last = valid.index(ends[0]), valid.index(ends[-1])
        if first > last:
            raise HTTPException(422, "Enter the lower section number first.")
        selected.update(valid[first:last + 1])
    return [section for section in valid if section in selected]


def plan_change(db, change, sections):
    key = title = None
    if not change.remove:
        key = video_id(change.link)
        title = verify_videos([key]).get(key)
        if not title:
            raise HTTPException(422, "Choose a public video from @telugudigi9.")
    if isinstance(change, Publish):
        db.execute(text("SELECT pg_advisory_xact_lock(721302)"))
    existing = {row.section: row for row in db.execute(text("""
        SELECT section, video, revision FROM section_videos
        WHERE act=:act AND section=ANY(:sections)
    """), {"act": change.act, "sections": sections})}
    changes = {"add": [], "replace": [], "skip": [], "remove": []}
    for section in sections:
        old = existing.get(section)
        if change.remove:
            action = "remove" if old else "skip"
        elif not old:
            action = "add"
        elif change.replace and old.video != key:
            action = "replace"
        else:
            action = "skip"
        changes[action].append(section)
    return dict(video=key, title=title, versions={n: row.revision for n, row in existing.items()}, **changes)


@router.post("/admin/videos/preview")
def preview(change: Selection, user: User = Depends(editor), db: Session = Depends(get_pg_session)):
    return plan_change(db, change, selected_sections(change))


@router.post("/admin/videos/publish")
def publish(change: Publish, user: User = Depends(editor), db: Session = Depends(get_pg_session)):
    sections = selected_sections(change)
    plan = plan_change(db, change, sections)
    if plan["versions"] != change.versions:
        raise HTTPException(409, "Another editor changed this selection. Preview again.")
    affected = plan["add"] + plan["replace"] + plan["remove"]
    if not affected:
        return {"changed": 0}
    if change.remove:
        db.execute(text("DELETE FROM section_videos WHERE act=:act AND section=ANY(:sections)"),
                   {"act": change.act, "sections": affected})
    else:
        db.execute(text("""
            INSERT INTO section_videos (act, section, video, title, revision)
            VALUES (:act, :section, :video, :title, :revision)
            ON CONFLICT (act, section) DO UPDATE SET video=excluded.video,
                title=excluded.title, revision=excluded.revision, checked_at=now()
        """), [dict(act=change.act, section=n, video=plan["video"], title=plan["title"],
                    revision=uuid4()) for n in affected])
    db.add(SecurityEvent(user_id=user.id, event_type="section_video_change", status="success",
                         metadata_json=dict(act=change.act, sections=affected, video=plan["video"])))
    db.commit()
    return {"changed": len(affected)}


class Tap(BaseModel):
    id: UUID
    act: str
    section: str
    target: Literal["video", "more", "channel"]
    video: str | None = Field(default=None, pattern=f"^{VIDEO_ID}$")


@router.post("/videos/taps", dependencies=[Depends(_route_rate_limit(90, 60))])
def record_tap(tap: Tap, db: Session = Depends(get_pg_session)):
    if tap.section not in catalogue().get(tap.act, []):
        raise HTTPException(422, "Invalid section.")
    current = db.scalar(text(f"""SELECT video FROM section_videos
                              WHERE act=:act AND section=:section AND {VISIBLE}"""), tap.model_dump())
    if current != tap.video or (tap.target == "channel") != (current is None):
        raise HTTPException(409, "Video assignment changed.")
    db.execute(text("""INSERT INTO video_taps (id, source, day, act, section, video, target)
                       VALUES (:id,:source,:day,:act,:section,:video,:target)
                       ON CONFLICT DO NOTHING"""),
               dict(tap.model_dump(), source=source(), day=datetime.now(IST).date()))
    db.commit()
    return {"ok": True}


@router.get("/admin/videos/analytics")
def analytics(user: User = Depends(main_admin), db: Session = Depends(get_pg_session)):
    today = datetime.now(IST).date()
    monday = today - timedelta(days=today.weekday())
    start = monday - timedelta(weeks=7)
    rows = db.execute(text("""
        SELECT day, act, section, video, target, count(*) AS taps
        FROM video_taps WHERE source=:source AND day BETWEEN :start AND :today
        GROUP BY day, act, section, video, target
    """), dict(source=source(), start=start, today=today))
    daily = {today - timedelta(days=i): 0 for i in reversed(range(7))}
    weekly = {monday - timedelta(weeks=i): 0 for i in reversed(range(8))}
    totals = {"video": 0, "channel": 0, "more": 0}
    sections, counts = {}, {}
    for row in rows:
        if row.day in daily:
            daily[row.day] += row.taps
        weekly[row.day - timedelta(days=row.day.weekday())] += row.taps
        totals[row.target] += row.taps
        if row.target == "video":
            counts[row.video] = counts.get(row.video, 0) + row.taps
            label = f"{row.act.upper()} {row.section}"
            sections[label] = sections.get(label, 0) + row.taps
    assigned = videos(db)
    titles = {row.video: row.title for row in assigned}
    covered = {(row.act, row.section) for row in assigned}
    coverage = {act: dict(total=len(numbers), missing=[n for n in numbers if (act, n) not in covered])
                for act, numbers in catalogue().items()}
    ranking = sorted(counts.keys() | titles.keys(), key=lambda key: (-counts.get(key, 0), key))
    return dict(source=source(), totals=totals, coverage=coverage, daily=daily, weekly=weekly,
                sections=sorted(sections.items(), key=lambda pair: -pair[1]),
                videos=[dict(id=k, title=titles.get(k, k), taps=counts.get(k, 0)) for k in ranking])
