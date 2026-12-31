import logging
import os
from time import perf_counter

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from starlette.datastructures import MutableHeaders
from starlette.middleware.gzip import GZipMiddleware
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from app.services.traffic import traffic_lifespan
from app.core.auth_config import resolve_cors_settings
from app.db.pg_database import load_backend_env
from app.routes.api_v1_routes import router as api_v1_router
from app.routes.chapter_routes import router as chapter_router
from app.routes.content_admin import router as content_admin_router
from app.routes.videos import router as video_router
from app.routes.section_routes import router as section_router


logger = logging.getLogger("uvicorn.error")
SLOW_RESPONSE_SECONDS = 1.0


class ResponseTiming:
    """Measure origin time to response headers without recording request data."""

    def __init__(self, app: ASGIApp):
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        started = perf_counter()
        traffic = getattr(scope["app"].state, "traffic", None)
        path = scope["path"]
        track = (traffic and scope["method"] != "OPTIONS"
                 and path.startswith(("/api/v1/", "/sections", "/chapters"))
                 and not path.startswith("/api/v1/admin/"))
        sent = False

        async def send_timed(message: Message) -> None:
            if message["type"] == "http.response.start":
                nonlocal sent
                sent = True
                elapsed = perf_counter() - started
                if track:
                    traffic.record(message["status"], elapsed)
                route = getattr(scope.get("route"), "path", "<unmatched>")
                if route == "/":
                    revision = os.getenv("RENDER_GIT_COMMIT")
                    if revision:
                        MutableHeaders(scope=message)["X-App-Revision"] = revision[:12]
                    MutableHeaders(scope=message).append(
                        "Server-Timing", f"origin;dur={elapsed * 1000:.1f}"
                    )
                if elapsed >= SLOW_RESPONSE_SECONDS:
                    logger.warning(
                        "Slow response route=%s status=%d origin_header_ms=%.1f",
                        route,
                        message["status"],
                        elapsed * 1000,
                    )
            await send(message)

        try:
            await self.app(scope, receive, send_timed)
        except Exception:
            if track and not sent:
                traffic.record(500, perf_counter() - started)
            raise


class PublicContentCompression:
    """Compress large statutory responses while leaving account traffic alone."""

    def __init__(self, app: ASGIApp):
        self.app = app
        self.compressed = GZipMiddleware(app, minimum_size=1024, compresslevel=3)

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] == "http" and scope["method"] == "GET":
            resource = scope["path"].strip("/").partition("/")[0]
            if resource in {"sections", "chapters"}:
                await self.compressed(scope, receive, send)
                return
        await self.app(scope, receive, send)


def create_app(
    *,
    environment: str | None = None,
    allowed_origins_raw: str | None = None,
) -> FastAPI:
    """Create the FastAPI application after loading backend environment config."""
    load_backend_env()
    allowed_origins, allow_credentials = resolve_cors_settings(
        environment=environment,
        raw_origins=allowed_origins_raw,
    )

    application = FastAPI(title="Nyaya Mitra API", lifespan=traffic_lifespan)
    application.add_middleware(PublicContentCompression)
    application.add_middleware(
        CORSMiddleware,
        allow_origins=allowed_origins,
        allow_credentials=allow_credentials,
        allow_methods=["GET", "HEAD", "POST", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=["Authorization", "Content-Type", "Accept"],
    )
    application.add_middleware(ResponseTiming)

    application.include_router(section_router)
    application.include_router(chapter_router)
    application.include_router(api_v1_router)
    application.include_router(content_admin_router)
    application.include_router(video_router)

    @application.get("/")
    def home():
        return {
            "message": "Nyaya Mitra backend is running",
            "status": "success",
        }

    return application


app = create_app()
