import os
import secrets
import re
import unicodedata
from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel, Field

app = FastAPI(title="SthaniyaAI baseline", docs_url=None, redoc_url=None, openapi_url=None)

class Complaint(BaseModel):
    note: str = Field(min_length=1, max_length=3000)
    category: str = Field(pattern="^(power|water|streetlight|other)$")

TERMS = {
    "power": ("power outage", "electricity", "no power", "बिजली", "वीज", "लाईट गेली"),
    "water": ("water", "pipeline", "पानी", "पाणी", "नळ"),
    "streetlight": ("streetlight", "street light", "पथदिवा", "स्ट्रीट लाइट"),
}
HAZARDS = ("exposed live wire", "electric shock", "live wire", "करंट", "विद्युत धक्का")

def analyze(note: str, category: str) -> dict:
    normalized = unicodedata.normalize("NFKC", note).casefold()
    scores = {k: sum(term in normalized for term in terms) for k, terms in TERMS.items()}
    best = max(scores.values())
    winners = [k for k, v in scores.items() if v == best and v > 0]
    predicted = winners[0] if len(winners) == 1 else category
    hazard = any(term in normalized for term in HAZARDS)
    reasons = []
    if len(normalized.strip()) < 10:
        reasons.append("Limited detail; request clarification.")
    if len(winners) == 1 and predicted != category:
        reasons.append("Category mismatch; confirm with citizen.")
    return {
        "predicted_category": predicted,
        "category_confidence": None,
        "predicted_severity": 5 if hazard else None,
        "suspicious_score": None,
        "suspicious_reasons": reasons,
        "duplicate_score": None,
        "detected_language": None,
        "requires_human_review": True,
        "recommended_action": "Promptly assess reported electrical hazard; do not approach live wires." if hazard else "Officer should review complaint details and verify the reported issue.",
        "model_name": "keyword-baseline",
        "model_version": "0.1.0"
    }

@app.get("/health")
def health():
    return {"status": "ok", "version": "0.1.0"}

@app.post("/analyze")
def analyze_endpoint(body: Complaint, x_internal_token: str = Header(default="")):
    expected = os.environ.get("STH_INTERNAL_TOKEN", "")
    if len(expected) < 32:
        raise HTTPException(503, "Analysis unavailable")
    if not secrets.compare_digest(expected.encode(), x_internal_token.encode()):
        raise HTTPException(401, "Unauthorized")
    return analyze(body.note, body.category)


@app.post("/worker/run")
def run_worker(x_internal_token: str = Header(default="")):
    expected = os.environ.get("STH_INTERNAL_TOKEN", "")
    if len(expected) < 32:
        raise HTTPException(503, "Worker unavailable")
    if not secrets.compare_digest(expected.encode(), x_internal_token.encode()):
        raise HTTPException(401, "Unauthorized")
    from worker import process_batch
    try:
        return process_batch(analyze)
    except Exception as exc:
        import logging
        import psycopg
        state = getattr(exc, "sqlstate", None)
        # Never log exception text, DSN, tokens, or complaint content.
        logging.getLogger("uvicorn.error").error(
            "Worker failure: exception=%s sqlstate=%s",
            type(exc).__name__, state or "none"
        )
        raise HTTPException(503, "Worker processing unavailable") from None
