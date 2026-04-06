from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import StreamingResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field

from app.agents.agents import clear_session_history, get_session_history, run_agent, stream_agent
from app.models.User import UserProfile
from app.utils.dependencies import get_current_user

router = APIRouter(prefix="/chat", tags=["Chat"])
_bearer = HTTPBearer(auto_error=True)


class ChatRequest(BaseModel):
    session_id: str = Field(default="")
    message: str = Field(..., min_length=1, max_length=4000)


class ChatResponse(BaseModel):
    reply: str
    session_id: str


class ChatMessage(BaseModel):
    role: str
    content: str


def _make_session_key(user_id: str, session_id: str) -> str:
    if session_id:
        return f"{user_id}:{session_id}"
    return f"{user_id}:default"


@router.get("/history/{session_id}", response_model=list[ChatMessage])
async def get_history(
    session_id: str,
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    session_key = _make_session_key(str(current_user.id), session_id)
    return get_session_history(session_key)


@router.post("/message", response_model=ChatResponse)
async def send_message(
    body: ChatRequest,
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    session_key = _make_session_key(str(current_user.id), body.session_id)
    try:
        reply = run_agent(
            user_message=body.message,
            session_id=session_key,
            full_name=current_user.full_name or "",
            bio=current_user.bio or "",
        )
        return ChatResponse(reply=reply, session_id=body.session_id)
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                            detail=str(e))
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                            detail=f"Agent error: {e}")


@router.post("/stream")
async def stream_message(
    body: ChatRequest,
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    session_key = _make_session_key(str(current_user.id), body.session_id)

    async def event_generator():
        try:
            async for token in stream_agent(
                user_message=body.message,
                session_id=session_key,
                full_name=current_user.full_name or "",
                bio=current_user.bio or "",
            ):
                safe = token.replace("\n", "\\n")
                yield f"data: {safe}\n\n"
        except Exception as e:
            yield f"data: [ERROR] {e}\n\n"
        yield "data: [DONE]\n\n"

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
    )


@router.delete("/history/{session_id}", status_code=status.HTTP_204_NO_CONTENT)
async def clear_history(
    session_id: str,
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    session_key = _make_session_key(str(current_user.id), session_id)
    clear_session_history(session_key)
