from datetime import datetime, timezone
from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field

from app.config.supabase import get_supabase_admin
from app.models.User import UserProfile
from app.utils.dependencies import get_current_user

router = APIRouter(prefix="/sessions", tags=["Sessions"])
_bearer = HTTPBearer(auto_error=True)


class SessionOut(BaseModel):
    id: str
    user_id: str
    title: str
    preview: str
    created_at: str
    updated_at: str


class CreateSessionRequest(BaseModel):
    title: str = Field(default="New Chat", max_length=200)
    preview: str = Field(default="", max_length=500)


class UpdateSessionRequest(BaseModel):
    title: Optional[str] = Field(default=None, max_length=200)
    preview: Optional[str] = Field(default=None, max_length=500)


def _row_to_out(row: dict) -> SessionOut:
    return SessionOut(
        id=str(row["id"]),
        user_id=str(row["user_id"]),
        title=row.get("title", "New Chat"),
        preview=row.get("preview", ""),
        created_at=str(row.get("created_at", "")),
        updated_at=str(row.get("updated_at", "")),
    )


@router.get("", response_model=list[SessionOut])
async def list_sessions(
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    admin = get_supabase_admin()
    res = (
        admin.table("chat_sessions")
        .select("*")
        .eq("user_id", str(current_user.id))
        .order("updated_at", desc=True)
        .execute()
    )
    return [_row_to_out(r) for r in (res.data or [])]


@router.post("", response_model=SessionOut, status_code=status.HTTP_201_CREATED)
async def create_session(
    body: CreateSessionRequest,
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    admin = get_supabase_admin()
    res = (
        admin.table("chat_sessions")
        .insert(
            {
                "user_id": str(current_user.id),
                "title": body.title,
                "preview": body.preview,
            }
        )
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=500, detail="Failed to create session")
    return _row_to_out(res.data[0])


@router.patch("/{session_id}", response_model=SessionOut)
async def update_session(
    session_id: str,
    body: UpdateSessionRequest,
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    admin = get_supabase_admin()
    update_data: dict = {"updated_at": datetime.now(timezone.utc).isoformat()}
    if body.title is not None:
        update_data["title"] = body.title
    if body.preview is not None:
        update_data["preview"] = body.preview

    res = (
        admin.table("chat_sessions")
        .update(update_data)
        .eq("id", session_id)
        .eq("user_id", str(current_user.id))
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=404, detail="Session not found")
    return _row_to_out(res.data[0])


@router.delete("/{session_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_session(
    session_id: str,
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    admin = get_supabase_admin()
    admin.table("chat_sessions").delete().eq("id", session_id).eq(
        "user_id", str(current_user.id)
    ).execute()
