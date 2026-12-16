# 📚 StudyMate AI

**An AI-powered Full-Stack Study & Revision Workspace built with Flutter (Web & Mobile), Python (FastAPI), PostgreSQL, and Google Gemini AI.**

[![Live Web App](https://img.shields.io/badge/Live%20Demo-Vercel-000000?style=for-the-badge&logo=vercel&logoColor=white)](https://web-rho-tan-46.vercel.app)
[![Live API Docs](https://img.shields.io/badge/API%20Docs-Swagger%20UI-009688?style=for-the-badge&logo=fastapi&logoColor=white)](https://studymate-ai-api.vercel.app/docs)
[![Flutter](https://img.shields.io/badge/Flutter-Web%20%26%20Mobile-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Python](https://img.shields.io/badge/Python-FastAPI-3776AB?style=for-the-badge&logo=python&logoColor=white)](https://fastapi.tiangolo.com)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-Neon%20Cloud-4169E1?style=for-the-badge&logo=postgresql&logoColor=white)](https://neon.tech)

---

## 🌐 Live Links

| Service | URL |
| :--- | :--- |
| **Live Web Application** | [https://web-rho-tan-46.vercel.app](https://web-rho-tan-46.vercel.app) |
| **Backend API & Swagger Docs** | [https://studymate-ai-api.vercel.app/docs](https://studymate-ai-api.vercel.app/docs) |

---

## ✨ Key Features

- **📂 Subject Workspaces:** Organize lecture notes, past papers, chats, and quiz history cleanly by university module/subject.
- **📄 Multi-PDF Upload & Scanned PDF OCR:** Upload one or multiple PDFs at once. Uses `pypdf` for fast text extraction with automatic **Gemini Vision Multimodal OCR fallback** for scanned/image-based PDFs, preserving `[Page X]` references.
- **🎯 NotebookLM-Style Selective Source Filtering (RAG):** Choose **1 specific PDF**, **multiple PDFs**, or **All PDFs** from a persistent left sidebar (Desktop Web) or slide-out drawer (Mobile) to scope AI Chat, Summaries, and Quizzes.
- **💬 Context-Aware AI Chat & Voice Input:** Ask questions by typing or using **Voice-to-Text (🎤 Mic)** with persistent PostgreSQL chat history. Supports both grounded lecture-note Q&A (with page citations) and step-by-step model answers for past exam papers.
- **📝 One-Click Exam Summary:** Generates structured, exam-focused bullet-point summaries from selected PDFs.
- **🧠 Interactive Practice & AI Grading:**
  - **MCQ Quiz Generator:** Generates 5 structured JSON multiple-choice questions from selected notes with instant scoring and explanations.
  - **Short-Answer / Essay Practice:** Generates practice questions and grades typed student answers out of 10 with personalized AI feedback.
  - **Score Tracking:** Persists quiz and practice scores in PostgreSQL.
- **🔐 Secure Authentication:** JWT (`HS256`) authentication, `bcrypt` password hashing, custom Pydantic password strength validation (8+ chars, uppercase, number/symbol), and strict per-user data isolation.
- **🎨 Responsive Adaptive UI:** Built from a single Flutter codebase with **Light & Dark Theme Toggle**, 60fps 3D-perspective hero card, adaptive bottom navigation (Mobile) / top tabs & left sidebar (Desktop), optimistic UI updates, and user initial avatars.

---

## 🏗️ Architecture

```text
┌────────────────────────────────────┐
│  Flutter Frontend (Web & Mobile)   │  Hosted on Vercel
│  • Adaptive Sidebar / Mobile Drawer│
│  • Voice Input • Dark/Light Theme  │
└─────────────────┬──────────────────┘
                  │ HTTPS / REST (JWT Bearer Auth)
                  ▼
┌────────────────────────────────────┐
│  Python FastAPI Backend            │  Hosted on Vercel Serverless
│  • Auth (JWT + Bcrypt)             │
│  • PDF Parser (pypdf) + RAG Chunking│
│  • AI Service (Google Gemini API)  │
└──────────┬──────────────┬──────────┘
           │              │
           ▼              ▼
┌──────────────────┐  ┌─────────────────────────┐
│ PostgreSQL DB    │  │ Google Gemini API       │
│ (Neon Cloud /    │  │ • Vision OCR (Scanned)  │
│  Docker Local)   │  │ • RAG Chat & Summary    │
│                  │  │ • Structured JSON Quiz  │
└──────────────────┘  └─────────────────────────┘
```

---

## 🛠️ Tech Stack

| Layer | Technologies |
| :--- | :--- |
| **Frontend (Web & Mobile)** | Flutter, Dart, Material 3, `http`, `shared_preferences`, `file_picker`, `speech_to_text` |
| **Backend & APIs** | Python 3.12, FastAPI, Uvicorn, SQLAlchemy ORM, Pydantic v2, PyJWT, Bcrypt, `pypdf` |
| **AI & RAG** | Google Gemini API (`google-genai` SDK), Chunk-based Retrieval (RAG), Structured JSON Output |
| **Database** | PostgreSQL 16 (Docker Compose locally, Neon Cloud in production) |
| **Deployment & DevOps** | Vercel (Frontend & Serverless Backend), Docker, Git Feature-Branch Workflow |

---

## 📡 Core API Endpoints

| Method | Endpoint | Description |
| :--- | :--- | :--- |
| `GET` | `/` | Health check & PostgreSQL connectivity verification |
| `POST` | `/auth/register` | Register a new user with strong password validation |
| `POST` | `/auth/login` | Authenticate user and issue JWT Bearer token |
| `GET / POST` | `/subjects/` | List or create user's study subjects |
| `DELETE` | `/subjects/{id}` | Cascade-delete a subject and its documents/messages |
| `GET / POST` | `/subjects/{id}/documents/` | List or upload PDFs (with Gemini OCR fallback) |
| `DELETE` | `/subjects/{id}/documents/{doc_id}` | Delete a specific uploaded PDF |
| `POST` | `/subjects/{id}/chat` | RAG AI Chat with optional `document_ids` filter |
| `GET` | `/subjects/{id}/messages` | Fetch persistent chat history |
| `POST` | `/subjects/{id}/summary` | Generate exam summary for selected or all PDFs |
| `POST` | `/subjects/{id}/quiz/mcq` | Generate 5 structured MCQ questions |
| `POST` | `/subjects/{id}/quiz/essay` | Generate 3 short-answer / essay practice questions |
| `POST` | `/subjects/{id}/quiz/grade-essay` | Grade student's essay answer with AI score & feedback |
| `GET / POST` | `/subjects/{id}/quiz/scores` | Save and retrieve practice score history |

---

## 💻 Running Locally

### 1. Start PostgreSQL (Docker)
```bash
docker compose up -d
```

### 2. Run FastAPI Backend
```bash
cd backend
python -m venv venv
venv\Scripts\activate      # Windows
pip install -r requirements.txt
```
Create `backend/.env`:
```env
DATABASE_URL=postgresql://postgres:password123@localhost:15434/studymate_db
JWT_SECRET=your_secret_key
GEMINI_API_KEY=your_gemini_api_key
```
Start the server:
```bash
uvicorn app.main:app --reload
```

### 3. Run Flutter App (Web or Mobile)
```bash
cd frontend
flutter pub get
flutter run -d chrome      # Web
# or: flutter run          # Android Emulator / Physical Device
```

---

## 👩‍💻 Author

**D.M.S.A.K Dissanayaka** — IT Undergraduate, Institute of Technology, University of Moratuwa (ITUM)
- **Portfolio:** [sandali-portfolio-mocha.vercel.app](https://sandali-portfolio-mocha.vercel.app)
- **GitHub:** [github.com/sandali011](https://github.com/sandali011)
- **LinkedIn:** [linkedin.com/in/sandali-aloka](https://www.linkedin.com/in/sandali-aloka)
