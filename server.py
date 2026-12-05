from pathlib import Path
from uuid import uuid4

from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware

from main import PATH, analyze

app = FastAPI()
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:8000"],
    allow_methods=["POST"],
    allow_headers=["*"],
)

ALLOWED_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}
MAX_UPLOAD_BYTES = 20 * 1024 * 1024


@app.post("/analyze")
async def analyze_image(image: UploadFile = File(...), level: int = 2):
    extension = Path(image.filename or "").suffix.lower()
    if extension not in ALLOWED_EXTENSIONS:
        raise HTTPException(400, "Upload a JPG, PNG, or WEBP image.")
    if level not in (1, 2):
        raise HTTPException(400, "Level must be 1 or 2.")

    content = await image.read(MAX_UPLOAD_BYTES + 1)
    if not content or len(content) > MAX_UPLOAD_BYTES:
        raise HTTPException(400, "Image must be between 1 byte and 20 MB.")

    PATH.mkdir(parents=True, exist_ok=True)
    saved_name = f"{uuid4().hex}{extension}"
    saved_path = PATH / saved_name
    saved_path.write_bytes(content)
    try:
        result = analyze(saved_name, level)
        return {"filename": saved_name, "result": result}
    except Exception as exc:
        raise HTTPException(500, f"Analysis failed: {exc}") from exc
    finally:
        saved_path.unlink(missing_ok=True)
