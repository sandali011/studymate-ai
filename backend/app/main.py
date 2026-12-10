from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text
from app.db.database import engine,Base
from app.db import models
from app.routers import auth, subjects, documents, chat, quiz

from app.routers import auth, subjects, documents,chat


Base.metadata.create_all(bind=engine)

app = FastAPI(title="StudyMate AI API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(subjects.router)
app.include_router(documents.router) 
app.include_router(chat.router)
app.include_router(quiz.router)

@app.get("/")
def health_check():
    with engine.connect() as conn:
        conn.execute(text("SELECT 1"))
    return {"status":"ok","db":"connected"}