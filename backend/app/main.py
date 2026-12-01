from fastapi import FastAPI
from sqlalchemy import text
from app.db.database import engine,Base
from app.db import models

Base.metadata.create_all(bind=engine)

app = FastAPI(title="StudyMate AI API")

@app.get("/")
def health_check():
    with engine.connect() as conn:
        conn.execute(text("SELECT 1"))
    return {"status":"ok","db":"connected"}