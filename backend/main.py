from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.auth_config import resolve_cors_settings
from app.db.pg_database import load_backend_env
from app.routes.api_v1_routes import router as api_v1_router
from app.routes.chapter_routes import router as chapter_router
from app.routes.section_routes import router as section_router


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

    application = FastAPI(title="Nyaya Mitra API")
    application.add_middleware(
        CORSMiddleware,
        allow_origins=allowed_origins,
        allow_credentials=allow_credentials,
        allow_methods=["GET", "HEAD", "POST", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=["Authorization", "Content-Type", "Accept"],
    )

    application.include_router(section_router)
    application.include_router(chapter_router)
    application.include_router(api_v1_router)

    @application.get("/")
    def home():
        return {
            "message": "Nyaya Mitra backend is running",
            "status": "success",
        }

    return application


app = create_app()
