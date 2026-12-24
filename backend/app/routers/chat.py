from typing import List, Optional
from fastapi import APIRouter, Body, Depends, HTTPException, status
from sqlalchemy.orm import Session
from app.db.database import get_db
from app.db.models import Subject, Document, Message, User
from app.schemas import ChatRequest, DocumentFilterRequest, MessageResponse, SummaryResponse
from app.core.security import get_current_user
from app.services.ai_service import get_relevant_context, ask_study_assistant, generate_summary

router = APIRouter(prefix="/subjects/{subject_id}", tags=["AI Chat & Summary"])

def _get_subject_and_notes(
    subject_id: int,
    user_id: int,
    db: Session,
    document_ids: Optional[List[int]] = None,
):
    subject = db.query(Subject).filter(Subject.id == subject_id, Subject.user_id == user_id).first()
    if not subject:
        raise HTTPException(status_code=404, detail="Subject not found")

    query = db.query(Document).filter(Document.subject_id == subject_id)
    if document_ids:
        query = query.filter(Document.id.in_(document_ids))
    docs = query.all()
    if not docs:
        raise HTTPException(status_code=400, detail="Please upload or select at least one PDF first")

    combined_notes = "\n\n".join(f"=== {d.filename} ===\n{d.content_text}" for d in docs)
    return subject, combined_notes

@router.post("/chat", response_model=MessageResponse)
def chat_with_notes(
    subject_id: int,
    data: ChatRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    _, combined_notes = _get_subject_and_notes(
        subject_id, current_user.id, db, document_ids=data.document_ids
    )

    # 1. Fetch previous chat history from the database
    history = db.query(Message).filter(Message.subject_id == subject_id).order_by(Message.id).all()

    # 2. Save the user's question in the database
    user_msg = Message(role="user", content=data.question, subject_id=subject_id)
    db.add(user_msg)
    db.commit()

    # 3. RAG: Find relevant chunks and get the AI reply
    relevant_context = get_relevant_context(data.question, combined_notes)
    ai_reply = ask_study_assistant(data.question, relevant_context, history)

    # 4. Save the AI's reply in the database as well
    ai_msg = Message(role="assistant", content=ai_reply, subject_id=subject_id)
    db.add(ai_msg)
    db.commit()
    db.refresh(ai_msg)
    return ai_msg

@router.get("/messages", response_model=List[MessageResponse])
def get_chat_history(
    subject_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    subject = db.query(Subject).filter(Subject.id == subject_id, Subject.user_id == current_user.id).first()
    if not subject:
        raise HTTPException(status_code=404, detail="Subject not found")
    return db.query(Message).filter(Message.subject_id == subject_id).order_by(Message.id).all()

@router.delete("/messages", status_code=status.HTTP_204_NO_CONTENT)
def clear_chat_history(
    subject_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    subject = db.query(Subject).filter(Subject.id == subject_id, Subject.user_id == current_user.id).first()
    if not subject:
        raise HTTPException(status_code=404, detail="Subject not found")
    db.query(Message).filter(Message.subject_id == subject_id).delete(synchronize_session=False)
    db.commit()
    return None

@router.post("/summary", response_model=SummaryResponse)
def get_subject_summary(
    subject_id: int,
    data: Optional[DocumentFilterRequest] = Body(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    doc_ids = data.document_ids if data else None
    _, combined_notes = _get_subject_and_notes(subject_id, current_user.id, db, document_ids=doc_ids)
    summary_text = generate_summary(combined_notes)
    return {"summary": summary_text}