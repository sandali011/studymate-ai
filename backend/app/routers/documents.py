import io 
from typing import List
from fastapi import APIRouter, Depends, HTTPException, UploadFile, File, status
from sqlalchemy.orm import Session
from pypdf import PdfReader
from app.db.database import get_db
from app.db.models import Document, Subject, User
from app.schemas import DocumentResponse
from app.core.security import get_current_user
from app.services.ai_service import extract_text_from_scanned_pdf

router = APIRouter(prefix="/subjects/{subject_id}/documents", tags=["Documents"])

@router.post("/", response_model=DocumentResponse, status_code=status.HTTP_201_CREATED)
async def upload_document(
    subject_id:int,
    file:UploadFile = File(...),
    db:Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    subject = db.query(Subject).filter(
        Subject.id == subject_id,
        Subject.user_id == current_user.id
    ).first()
    if not subject:
        raise HTTPException(status_code=404, detail="Subject not found")

    if not file.filename or not file.filename.lower().endswith(".pdf"):
        raise HTTPException(status_code=400, detail="Only PDF files are allowed")

    # 3. PDF file size check & safe text extraction with Page numbers
    contents = await file.read()
    if len(contents) == 0:
        raise HTTPException(status_code=400, detail="Uploaded PDF file is empty")
    if len(contents) > 4 * 1024 * 1024:
        raise HTTPException(
            status_code=400,
            detail="PDF file is too large (max 4 MB per file). Please split or compress it.",
        )

    try:
        reader = PdfReader(io.BytesIO(contents))
        if reader.is_encrypted:
            raise HTTPException(
                status_code=400,
                detail="Password-protected PDFs are not supported. Please unlock the PDF first.",
            )
        extracted_pages = []
        for page_num, page in enumerate(reader.pages, start=1):
            text = page.extract_text() or ""
            if text.strip():
                extracted_pages.append(f"[Page {page_num}]\n{text.strip()}")
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(
            status_code=400,
            detail="Could not read this PDF. The file may be corrupted or invalid.",
        ) from e

    full_text = "\n\n".join(extracted_pages)
    if not full_text:
        full_text=extract_text_from_scanned_pdf(contents)
    if not full_text:
        raise HTTPException(status_code=400, detail="Could not extract text from this PDF")

    new_doc = Document(
        filename=file.filename,
        content_text=full_text,
        subject_id=subject.id
    )
    db.add(new_doc)
    db.commit()
    db.refresh(new_doc)
    return new_doc

@router.get("/", response_model=List[DocumentResponse])
def list_documents(
    subject_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    subject = db.query(Subject).filter(
        Subject.id == subject_id,
        Subject.user_id == current_user.id
    ).first()
    if not subject:
        raise HTTPException(status_code=404, detail="Subject not found")

    return db.query(Document).filter(Document.subject_id == subject_id).all()

@router.delete("/{document_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_document(
    subject_id: int,
    document_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):
    subject = db.query(Subject).filter(
        Subject.id == subject_id,
        Subject.user_id == current_user.id
    ).first()
    if not subject:
        raise HTTPException(status_code=404, detail="Subject not found")

    doc = db.query(Document).filter(
        Document.id == document_id,
        Document.subject_id == subject_id
    ).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

    db.delete(doc)
    db.commit()