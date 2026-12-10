from sqlalchemy import Column, Integer, String, Text, DateTime, ForeignKey
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from app.db.database import Base

class User(Base):
    __tablename__ = "users"

    id= Column(Integer, primary_key=True, index=True)
    full_name= Column(String, nullable=False)
    email= Column(String, unique=True , index=True, nullable=False)
    hashed_password= Column(String, nullable=False)
    created_at= Column(DateTime(timezone=True),server_default=func.now())

    subjects = relationship("Subject", back_populates="owner")

class Subject(Base):
    __tablename__ = "subjects"

    id= Column(Integer, primary_key=True, index=True)
    name= Column(String, nullable=False)
    user_id= Column(Integer, ForeignKey("users.id"), nullable=False)
    created_at= Column(DateTime(timezone=True), server_default=func.now())

    owner = relationship("User",back_populates="subjects")
    documents = relationship("Document", back_populates="subject")
    messages = relationship("Message", back_populates="subject")


class Document(Base):
    __tablename__ = "documents"

    id = Column(Integer, primary_key=True, index=True)
    filename = Column(String, nullable=False)
    content_text = Column(Text, nullable=False)
    subject_id = Column(Integer, ForeignKey("subjects.id"), nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

    subject = relationship("Subject", back_populates="documents")


class Message(Base):
    __tablename__ = "messages"

    id = Column(Integer, primary_key=True, index=True)
    role = Column(String, nullable=False)  # "user" හෝ "assistant"
    content = Column(Text, nullable=False)
    subject_id = Column(Integer, ForeignKey("subjects.id"), nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

    subject = relationship("Subject", back_populates="messages") 

class QuizResult(Base):
    __tablename__ = "quiz_results"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    subject_id = Column(Integer, ForeignKey("subjects.id"), nullable=False)
    quiz_type = Column(String, nullable=False)  # "mcq" or "essay"
    score = Column(Integer, nullable=False)
    total = Column(Integer, nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())  