import base64
import httpx

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status
from fastapi.responses import StreamingResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel

from app.agents.agents import run_agent
from app.config.settings import get_settings
from app.models.User import UserProfile
from app.utils.dependencies import get_current_user

router = APIRouter(prefix="/voice", tags=["Voice"])
_bearer = HTTPBearer(auto_error=True)

_SARVAM_STT_WS = "wss://api.sarvam.ai/speech-to-text-streaming/connect"
_SARVAM_TTS_STREAM = "https://api.sarvam.ai/text-to-speech/stream"


class TTSRequest(BaseModel):
    text: str
    language_code: str = "hi-IN"
    speaker: str = "meera"
    pace: float = 1.0


class ConverseResponse(BaseModel):
    transcript: str
    reply: str
    session_id: str


async def _sarvam_stt(audio_bytes: bytes, api_key: str) -> str:
    import websockets
    import json

    audio_b64 = base64.b64encode(audio_bytes).decode("utf-8")
    uri = (
        f"{_SARVAM_STT_WS}"
        f"?model=saaras:v2"
        f"&language_code=unknown"
        f"&mode=transcribe"
        f"&high_vad_sensitivity=true"
    )

    transcript_parts: list[str] = []

    try:
        async with websockets.connect(
            uri,
            extra_headers={"api-subscription-key": api_key},
            open_timeout=15,
            close_timeout=10,
        ) as ws:
            # Send audio chunk
            await ws.send(json.dumps({"audio": audio_b64}))
            # Signal end of stream
            await ws.send(json.dumps({"audio": ""}))

            async for raw in ws:
                try:
                    msg = json.loads(raw)
                    text = msg.get("transcript") or msg.get("text") or ""
                    if text:
                        transcript_parts.append(text)
                    if msg.get("is_final") or msg.get("type") == "FINAL":
                        break
                except Exception:
                    continue
    except Exception as e:
        raise ValueError(f"Sarvam STT error: {e}")

    return " ".join(transcript_parts).strip()


@router.post("/stt")
async def speech_to_text(
    audio: UploadFile = File(...),
    session_id: str = Form(default=""),
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    settings = get_settings()
    if not settings.sarvam_api_key:
        raise HTTPException(status_code=503, detail="SARVAM_API_KEY not configured")

    audio_bytes = await audio.read()
    if not audio_bytes:
        raise HTTPException(status_code=400, detail="Empty audio file")

    try:
        transcript = await _sarvam_stt(audio_bytes, settings.sarvam_api_key)
    except ValueError as e:
        raise HTTPException(status_code=502, detail=str(e))

    return {"transcript": transcript, "session_id": session_id}


@router.post("/tts")
async def text_to_speech(
    body: TTSRequest,
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    settings = get_settings()
    if not settings.sarvam_api_key:
        raise HTTPException(status_code=503, detail="SARVAM_API_KEY not configured")

    payload = {
        "text": body.text,
        "target_language_code": body.language_code,
        "speaker": body.speaker,
        "model": "bulbul:v2",
        "pace": body.pace,
        "speech_sample_rate": 22050,
        "output_audio_codec": "mp3",
        "enable_preprocessing": True,
    }
    headers = {
        "api-subscription-key": settings.sarvam_api_key,
        "Content-Type": "application/json",
    }

    async def stream_audio():
        async with httpx.AsyncClient(timeout=60) as client:
            async with client.stream(
                "POST", _SARVAM_TTS_STREAM, json=payload, headers=headers
            ) as resp:
                if resp.status_code != 200:
                    body_text = await resp.aread()
                    raise HTTPException(
                        status_code=502,
                        detail=f"Sarvam TTS error {resp.status_code}: {body_text.decode()}",
                    )
                async for chunk in resp.aiter_bytes(chunk_size=4096):
                    if chunk:
                        yield chunk

    return StreamingResponse(
        stream_audio(),
        media_type="audio/mpeg",
        headers={"Cache-Control": "no-cache"},
    )


@router.post("/converse", response_model=ConverseResponse)
async def converse(
    audio: UploadFile = File(...),
    session_id: str = Form(default=""),
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    settings = get_settings()
    if not settings.sarvam_api_key:
        raise HTTPException(status_code=503, detail="SARVAM_API_KEY not configured")

    audio_bytes = await audio.read()
    if not audio_bytes:
        raise HTTPException(status_code=400, detail="Empty audio file")

    try:
        transcript = await _sarvam_stt(audio_bytes, settings.sarvam_api_key)
    except ValueError as e:
        raise HTTPException(status_code=502, detail=str(e))

    if not transcript:
        raise HTTPException(status_code=422, detail="Could not transcribe audio")

    user_id = str(current_user.id)
    session_key = f"{user_id}:{session_id}" if session_id else f"{user_id}:default"

    try:
        reply = run_agent(
            user_message=transcript,
            session_id=session_key,
            full_name=current_user.full_name or "",
            bio=current_user.bio or "",
        )
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Agent error: {e}")

    return ConverseResponse(
        transcript=transcript,
        reply=reply,
        session_id=session_id,
    )
