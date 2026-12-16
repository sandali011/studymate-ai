import json
import os
from dotenv import load_dotenv
from fastapi import HTTPException
from google import genai
from google.genai import types
from google.genai.errors import APIError

load_dotenv()
client = genai.Client(api_key=os.getenv("GEMINI_API_KEY"))
MODEL_NAME = "gemini-3.5-flash-lite"


def _call_gemini(contents, config=None):
    """Gemini API call කරලා 503/rate-limit ආවොත් clean JSON error එකක් දෙනවා."""
    try:
        return client.models.generate_content(
            model=MODEL_NAME,
            contents=contents,
            config=config,
        )
    except APIError as e:
        raise HTTPException(
            status_code=503,
            detail="AI is temporarily busy. Please try again in a few seconds.",
        ) from e


def extract_text_from_scanned_pdf(pdf_bytes: bytes) -> str:
    """Get text from a scanned/image based PDF using Gemini Vision."""
    response = _call_gemini(
        contents=[
            types.Part.from_bytes(data=pdf_bytes, mime_type="application/pdf"),
            "Extract all text from this PDF accurately, page by page. "
            "Format each page starting with [Page 1], [Page 2], etc."
        ]
    )
    return response.text or ""


def get_relevant_context(question: str, full_text: str, chunk_size: int = 1200, top_k: int = 4) -> str:
    """PDF text එක chunks වලට කඩලා, ප්‍රශ්නෙට වැඩියෙන්ම ගැලපෙන කොටස් ටික තෝරගන්නවා (RAG)."""
    chunks = [full_text[i:i + chunk_size] for i in range(0, len(full_text), chunk_size - 200)]
    if len(chunks) <= top_k:
        return full_text

    keywords = [w.lower() for w in question.split() if len(w) > 2]
    scored = []
    for chunk in chunks:
        chunk_lower = chunk.lower()
        score = sum(chunk_lower.count(word) for word in keywords)
        scored.append((score, chunk))

    scored.sort(key=lambda x: x[0], reverse=True)
    return "\n\n---\n\n".join(c for _, c in scored[:top_k])


def ask_study_assistant(question: str, context: str, chat_history: list) -> str:
    """Upload කරපු PDF context එකයි පරණ chat history එකයි බලලා AI උත්තරේ හදනවා."""
    history_text = "\n".join(f"{m.role.upper()}: {m.content}" for m in chat_history[-6:])

    prompt = (
        "You are StudyMate AI, a helpful university study and revision assistant.\n"
        "Use the provided uploaded document(s) below to help the student study and revise:\n"
        "1. If the document contains lecture notes or study material, answer clearly using the notes "
        "and cite [Page X] references whenever available.\n"
        "2. If the document is a past paper, tutorial, or practice worksheet containing questions, "
        "provide complete, well-structured model answers and step-by-step explanations to help the student learn and revise.\n"
        "Always be clear, educational, and reference [Page X] where relevant.\n\n"
        f"### UPLOADED DOCUMENT CONTENT:\n{context}\n\n"
        f"### RECENT CHAT HISTORY:\n{history_text}\n\n"
        f"### STUDENT QUESTION:\n{question}"
    )

    response = _call_gemini(contents=prompt)
    return response.text or "Sorry, I couldn't generate a response."


def generate_summary(full_text: str) -> str:
    """Upload කරපු notes වලින් exam-focused bullet-point summary එකක් හදනවා."""
    prompt = (
        "Create a clear, structured, exam-focused bullet-point summary of these study notes. "
        "Highlight key definitions, formulas, and important concepts, and include [Page X] references.\n\n"
        f"### STUDY NOTES:\n{full_text[:15000]}"
    )
    response = _call_gemini(contents=prompt)
    return response.text or "Could not generate summary."

def generate_mcq_quiz(full_text: str) -> list:
    """Generates 5 multiple-choice questions (MCQs) in JSON format from the PDF text."""
    prompt = (
        "Generate 5 multiple-choice questions based ONLY on these study notes. "
        "Return a JSON array of objects, each with keys: "
        "'question' (string), 'options' (array of 4 strings), "
        "'correct_answer' (string matching one option), and 'explanation' (string).\n\n"
        f"### STUDY NOTES:\n{full_text[:15000]}"
    )
    response = _call_gemini(
        contents=prompt,
        config=types.GenerateContentConfig(response_mime_type="application/json")
    )
    return json.loads(response.text)


def generate_essay_questions(full_text: str) -> list:
    """Generates 3 short-answer or essay questions in JSON format from the PDF text."""
    prompt = (
        "Generate 3 short-answer or essay practice questions based ONLY on these study notes. "
        "Return a JSON array of objects, each with keys: "
        "'question' (string) and 'model_answer' (string).\n\n"
        f"### STUDY NOTES:\n{full_text[:15000]}"
    )
    response = _call_gemini(
        contents=prompt,
        config=types.GenerateContentConfig(response_mime_type="application/json")
    )
    return json.loads(response.text)


def grade_essay_answer(question: str, model_answer: str, user_answer: str) -> dict:
    """Compares the student's answer with the model answer and grades it out of 10."""
    prompt = (
        "Grade the student's answer out of 10 based on the model answer. "
        "Return a JSON object with keys: 'score' (integer 0-10) and 'feedback' (string).\n\n"
        f"Question: {question}\n"
        f"Model Answer: {model_answer}\n"
        f"Student Answer: {user_answer}"
    )
    response = _call_gemini(
        contents=prompt,
        config=types.GenerateContentConfig(response_mime_type="application/json")
    )
    return json.loads(response.text)
