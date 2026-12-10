from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

app = FastAPI(title="Nyaya Mitra API")

# Allow requests from local development origins (Flutter web runs on localhost/192.168.29.180)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

from section_routes import router as section_router
from chapter_routes import router as chapter_router

app.include_router(section_router)
app.include_router(chapter_router)

@app.get("/")
def home():
    return {
        "message": "Nyaya Mitra backend is running",
        "status": "success"
    }
