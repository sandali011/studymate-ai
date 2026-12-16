from typing import List
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from app.db.database import get_db
from app.db.models import Subject, User, Document, Message, QuizResult
from app.schemas import SubjectCreate, SubjectResponse
from app.core.security import get_current_user

router = APIRouter(prefix="/subjects", tags=["Subjects"])

@router.post("/", response_model=SubjectResponse, status_code=status.HTTP_201_CREATED)
def create_subject(
    data: SubjectCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)  # Login වුණු user විතරයි!
):
    new_subject = Subject(name=data.name, user_id=current_user.id)
    db.add(new_subject)
    db.commit()
    db.refresh(new_subject)
    return new_subject

@router.get("/", response_model=List[SubjectResponse])
def get_my_subjects(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    # මේ user ට අයිති subjects විතරක් return කරනවා
    return db.query(Subject).filter(Subject.user_id == current_user.id).all()

@router.delete("/{subject_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_subject(
    subject_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    subject = db.query(Subject).filter(
        Subject.id == subject_id,
        Subject.user_id == current_user.id
    ).first()
    if not subject:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Subject not found")
    # Clean up related child records before deleting the subject
    db.query(Document).filter(Document.subject_id == subject_id).delete()
    db.query(Message).filter(Message.subject_id == subject_id).delete()
    db.query(QuizResult).filter(QuizResult.subject_id == subject_id).delete()
    db.delete(subject)
    db.commit()