from fastapi import FastAPI
from sqlalchemy import text
from app.db.database import engine,Base
from app.db import models
from app.routers import auth
from app.routers import auth, subjects
from app.routers import auth, subjects, documents


Base.metadata.create_all(bind=engine)

app = FastAPI(title="StudyMate AI API")
app.include_router(auth.router)
app.include_router(subjects.router)
app.include_router(documents.router) 

@app.get("/")
def health_check():
    with engine.connect() as conn:
        conn.execute(text("SELECT 1"))
    return {"status":"ok","db":"connected"}