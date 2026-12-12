import os
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

app = FastAPI(title="Nyaya Mitra API")

_raw_origins = os.getenv("ALLOWED_ORIGINS", "").strip()
_allowed_origins = (
    [origin.strip() for origin in _raw_origins.split(",") if origin.strip()]
    if _raw_origins
    else ["*"]
)
_has_explicit_origins = bool(_raw_origins) and "*" not in _allowed_origins

app.add_middleware(
    CORSMiddleware,
    allow_origins=_allowed_origins,
    allow_credentials=_has_explicit_origins,
    allow_methods=["GET", "HEAD", "POST", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "Accept"],
)

from section_routes import router as section_router
from chapter_routes import router as chapter_router
from api_v1_routes import router as api_v1_router

app.include_router(section_router)
app.include_router(chapter_router)
app.include_router(api_v1_router)

@app.get("/")
def home():
    return {
        "message": "Nyaya Mitra backend is running",
        "status": "success"
    }
