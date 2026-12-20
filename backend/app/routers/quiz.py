from typing import List, Optional
from fastapi import APIRouter, Body, Depends, status
from sqlalchemy.orm import Session
from app.db.database import get_db
from app.db.models import QuizResult, Subject, User
from app.schemas import DocumentFilterRequest, EssayGradeRequest, QuizScoreSave, QuizScoreResponse
from app.core.security import get_current_user
from app.routers.chat import _get_subject_and_notes
from app.services.ai_service import generate_mcq_quiz, generate_essay_questions, grade_essay_answer

router = APIRouter(prefix="/subjects/{subject_id}/quiz", tags=["Quiz & Practice"])
scores_router = APIRouter(prefix="/quiz", tags=["Quiz & Practice"])

@router.post("/mcq")
def get_mcq_quiz(
    subject_id: int,
    data: Optional[DocumentFilterRequest] = Body(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    doc_ids = data.document_ids if data else None
    _, combined_notes = _get_subject_and_notes(subject_id, current_user.id, db, document_ids=doc_ids)
    return {"questions": generate_mcq_quiz(combined_notes)}

@router.post("/essay")
def get_essay_questions(
    subject_id: int,
    data: Optional[DocumentFilterRequest] = Body(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    doc_ids = data.document_ids if data else None
    _, combined_notes = _get_subject_and_notes(subject_id, current_user.id, db, document_ids=doc_ids)
    return {"questions": generate_essay_questions(combined_notes)}

@router.post("/grade-essay")
def grade_essay(
    subject_id: int,
    data: EssayGradeRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    _get_subject_and_notes(subject_id, current_user.id, db)  # User & Subject check
    return grade_essay_answer(data.question, data.model_answer, data.user_answer)

@router.post("/score", response_model=QuizScoreResponse)
def save_quiz_score(
    subject_id: int,
    data: QuizScoreSave,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    _get_subject_and_notes(subject_id, current_user.id, db)
    result = QuizResult(
        user_id=current_user.id,
        subject_id=subject_id,
        quiz_type=data.quiz_type,
        score=data.score,
        total=data.total
    )
    db.add(result)
    db.commit()
    db.refresh(result)
    return result

@router.get("/scores", response_model=List[QuizScoreResponse])
def get_quiz_scores(
    subject_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    return db.query(QuizResult).filter(
        QuizResult.subject_id == subject_id,
        QuizResult.user_id == current_user.id
    ).all()

@router.delete("/scores", status_code=status.HTTP_204_NO_CONTENT)
def clear_subject_quiz_scores(
    subject_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    db.query(QuizResult).filter(
        QuizResult.subject_id == subject_id,
        QuizResult.user_id == current_user.id
    ).delete(synchronize_session=False)
    db.commit()
    return None

@scores_router.get("/scores", response_model=List[QuizScoreResponse])
def get_all_quiz_scores(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    return db.query(QuizResult).filter(
        QuizResult.user_id == current_user.id
    ).all()

@scores_router.delete("/scores", status_code=status.HTTP_204_NO_CONTENT)
def clear_all_quiz_scores(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    db.query(QuizResult).filter(
        QuizResult.user_id == current_user.id
    ).delete(synchronize_session=False)
    db.commit()
    return None