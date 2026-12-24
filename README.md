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

- **📂 Subject Workspaces & Live Search:** Organize lecture notes, past papers, chats, and quiz history cleanly by university module/subject with instant subject search and delete confirmation safeguards.
- **📄 Multi-PDF Upload & Scanned PDF OCR:** Upload one or multiple PDFs at once (with file-size, empty-file, and encrypted/corrupted PDF validation). Uses `pypdf` for fast text extraction with automatic **Gemini Vision Multimodal OCR fallback** for scanned/image-based PDFs, preserving `[Page X]` references.
- **🎯 NotebookLM-Style Selective Source Filtering (RAG):** Choose **1 specific PDF**, **multiple PDFs**, or **All PDFs** from a persistent left sidebar (Desktop Web) or slide-out drawer (Mobile) to scope AI Chat, Summaries, and Quizzes.
- **🤖 3D AI Tutor Chat, Quick Prompts & Voice Input:** Interactive AI Tutor welcome screen with one-tap Quick Prompts, **Voice-to-Text (🎤 Mic)** input, formatted Markdown responses (headings, bold, bullets, inline code), persistent PostgreSQL chat history, and one-tap **Clear Chat**.
- **📝 One-Click Exam Summary:** Generates structured, exam-focused Markdown summaries from selected PDFs with one-tap **Copy Summary**.
- **🧠 Interactive Practice, AI Grading & Progress Analytics:**
  - **MCQ Quiz Generator:** Generates 5 structured JSON multiple-choice questions with instant circular score ring, color-coded review, and explanations.
  - **Short-Answer / Essay Practice:** Generates practice questions and grades typed student answers out of 10 with personalized AI feedback.
  - **My Progress Analytics & Reset:** Animated **Circular Mastery Progress Ring**, per-subject breakdown bars, best-score tracking, and one-tap **Clear / Reset Progress** (per-subject or global).
- **🔐 Secure Authentication & Session Persistence:** JWT (`HS256`) authentication with automatic startup session verification (`/auth/me`), `bcrypt` password hashing, strong Pydantic password validation (8+ chars, uppercase, number/symbol), and strict per-user data isolation.
- **🎨 Responsive Adaptive UI & Web Performance:** Single Flutter codebase with **persisted Light & Dark Theme Toggle**, bespoke 3D AI Tutor & study illustrations, instant branded HTML splash loader with backend warm-up ping, and immutable Vercel asset caching.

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
| `POST` | `/auth/login` | Authenticate user and issue JWT Bearer token + user full name |
| `GET` | `/auth/me` | Verify current JWT session and return authenticated user profile |
| `GET / POST` | `/subjects/` | List or create user's study subjects |
| `DELETE` | `/subjects/{id}` | Cascade-delete a subject and its documents/messages/scores |
| `GET / POST` | `/subjects/{id}/documents/` | List or upload PDFs (with validation & Gemini OCR fallback) |
| `DELETE` | `/subjects/{id}/documents/{doc_id}` | Delete a specific uploaded PDF |
| `POST` | `/subjects/{id}/chat` | RAG AI Chat with optional `document_ids` filter |
| `GET / DELETE` | `/subjects/{id}/messages` | Fetch or clear persistent chat history for a subject |
| `POST` | `/subjects/{id}/summary` | Generate exam summary for selected or all PDFs |
| `POST` | `/subjects/{id}/quiz/mcq` | Generate 5 structured MCQ questions |
| `POST` | `/subjects/{id}/quiz/essay` | Generate 3 short-answer / essay practice questions |
| `POST` | `/subjects/{id}/quiz/grade-essay` | Grade student's essay answer with AI score & feedback |
| `GET / POST / DELETE` | `/subjects/{id}/quiz/scores` | Retrieve, save, or clear practice scores for a subject |
| `GET / DELETE` | `/quiz/scores` | Retrieve or reset all practice scores across all subjects |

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
