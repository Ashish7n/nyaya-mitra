"""Batch anonymous request totals without adding database calls to app requests."""
import asyncio
import logging
import os
from collections import Counter, defaultdict
from contextlib import asynccontextmanager
from datetime import datetime, timedelta, timezone
from threading import Lock

from sqlalchemy import text

from app.db.pg_database import get_pg_session_factory

IST = timezone(timedelta(hours=5, minutes=30))
logger = logging.getLogger(__name__)


def source():
    host = os.getenv("RENDER_EXTERNAL_HOSTNAME")
    if host == "nyaya-mitra-dpho.onrender.com":
        return "production"
    if host == "nyaya-mitra-api-preview.onrender.com":
        return "staging"
    return os.getenv("TRAFFIC_SOURCE") or host or "local"


class Traffic:
    def __init__(self):
        self.lock = Lock()
        self.days = defaultdict(Counter)

    def record(self, status, elapsed):
        day = datetime.now(IST).date()
        with self.lock:
            totals = self.days[day]
            totals["requests"] += 1
            totals["errors"] += int(status >= 500)
            totals["slow"] += int(elapsed >= 1)
            totals["duration_ms"] += round(elapsed * 1000)

    def flush(self):
        with self.lock:
            if not self.days:
                return
            batch, self.days = self.days, defaultdict(Counter)
        try:
            with get_pg_session_factory().begin() as db:
                for day, counts in batch.items():
                    db.execute(text("""
                        INSERT INTO daily_api_traffic AS t
                        VALUES (:source, :day, :requests, :errors, :slow, :duration_ms)
                        ON CONFLICT (source, day) DO UPDATE SET
                            requests = t.requests + excluded.requests,
                            errors = t.errors + excluded.errors,
                            slow = t.slow + excluded.slow,
                            duration_ms = t.duration_ms + excluded.duration_ms
                    """), dict(counts, day=day, source=source()))
        except Exception:
            logger.warning("Traffic batch could not be stored. Retrying next interval.")
            with self.lock:
                for day, counts in batch.items():
                    self.days[day].update(counts)


@asynccontextmanager
async def traffic_lifespan(app):
    traffic = app.state.traffic = Traffic()
    stop = asyncio.Event()

    async def writer():
        while not stop.is_set():
            try:
                await asyncio.wait_for(stop.wait(), timeout=30)
            except asyncio.TimeoutError:
                pass
            await asyncio.to_thread(traffic.flush)

    async def maintain_videos():
        from app.routes.videos import refresh_videos
        while not stop.is_set():
            try:
                await asyncio.to_thread(refresh_videos)
            except Exception:
                logger.warning("Section video refresh failed. Will retry in 15 minutes.")
            try:
                await asyncio.wait_for(stop.wait(), timeout=900)
            except asyncio.TimeoutError:
                pass

    maintenance = asyncio.create_task(maintain_videos())
    task = asyncio.create_task(writer())
    try:
        yield
    finally:
        stop.set()
        await asyncio.gather(task, maintenance)


def daily_report(db):
    today = datetime.now(IST).date()
    start = today - timedelta(days=6)
    rows = db.execute(text("""
        WITH dates AS (
            SELECT CAST(:start AS date) + n AS day FROM generate_series(0, 6) AS n
        ), activity AS (
            SELECT (created_at AT TIME ZONE 'Asia/Kolkata')::date AS day,
                   count(*) FILTER (WHERE event_type='login_success') AS logins,
                   count(DISTINCT user_id) FILTER (WHERE event_type='login_success') AS people,
                   count(*) FILTER (WHERE event_type='registration_created'
                       OR metadata_json->>'new_account'='true') AS signups
            FROM security_events
            WHERE created_at >= :since AND status='success'
                AND event_type IN ('login_success', 'registration_created')
                AND metadata_json->>'traffic_source' = :source
            GROUP BY 1
        )
        SELECT d.day, t.requests, t.errors, t.slow, t.duration_ms,
               CASE WHEN t.day IS NOT NULL OR a.day IS NOT NULL THEN coalesce(logins,0) END AS logins,
               CASE WHEN t.day IS NOT NULL OR a.day IS NOT NULL THEN coalesce(people,0) END AS people,
               CASE WHEN t.day IS NOT NULL OR a.day IS NOT NULL THEN coalesce(signups,0) END AS signups
        FROM dates d LEFT JOIN daily_api_traffic t ON t.day=d.day AND t.source=:source
        LEFT JOIN activity a ON a.day=d.day
        ORDER BY d.day
    """), {"source": source(), "start": start, "since": datetime.combine(start, datetime.min.time(), IST)})
    return {"source": source(), "days": [dict(row) for row in rows.mappings()]}
