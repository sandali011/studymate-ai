from typing import List, Optional
from pydantic import BaseModel, EmailStr, Field, field_validator

class UserCreate(BaseModel):
    full_name:str = Field(min_length=2, max_length=100)
    email:EmailStr
    password:str= Field(min_length=8)

    @field_validator("password")
    @classmethod
    def validate_password(cls,value:str)->str:
        if not any(c.isupper() for c in value):
            raise ValueError("Password must contain at least one uppercase letter")
        if not any(c.isdigit() or (not c.isalnum() and not c.isspace()) for c in value):
            raise ValueError("Password must contain at least one number or symbol")
        return value
    
class UserResponse(BaseModel):
    id:int
    full_name:str
    email:EmailStr

    class Config:
        from_attributes = True

class UserLogin(BaseModel):
    email: EmailStr
    password: str

class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    full_name: str = ""

class SubjectCreate(BaseModel):
    name: str = Field(min_length=1, max_length=100)

class SubjectResponse(BaseModel):
    id: int
    name: str
    user_id: int

    class Config:
        from_attributes = True

class DocumentResponse(BaseModel):
    id: int
    filename: str
    subject_id: int

    class Config:
        from_attributes = True
class DocumentFilterRequest(BaseModel):
    document_ids: Optional[List[int]] = None

class ChatRequest(BaseModel):
    question: str = Field(min_length=1)
    document_ids: Optional[List[int]] = None

class MessageResponse(BaseModel):
    id: int
    role: str
    content: str

    class Config:
        from_attributes = True

class SummaryResponse(BaseModel):
    summary: str

class EssayGradeRequest(BaseModel):
    question: str
    model_answer: str
    user_answer: str = Field(min_length=1)

class QuizScoreSave(BaseModel):
    quiz_type: str  # "mcq" හෝ "essay"
    score: int
    total: int

class QuizScoreResponse(BaseModel):
    id: int
    subject_id: int
    quiz_type: str
    score: int
    total: int

    class Config:
        from_attributes = True