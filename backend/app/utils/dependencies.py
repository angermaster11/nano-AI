from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.config.supabase import get_supabase
from app.models.User import UserProfile

_bearer = HTTPBearer(auto_error=True)


async def get_current_user(
    credentials: HTTPAuthorizationCredentials = Depends(_bearer),
) -> UserProfile:
    token = credentials.credentials
    supabase = get_supabase()

    try:
        response = supabase.auth.get_user(token)
        user = response.user
        if user is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid or expired token.",
            )
        meta = user.user_metadata or {}
        return UserProfile(
            id=user.id,
            email=user.email,
            full_name=meta.get("full_name", ""),
            avatar_url=meta.get("avatar_url"),
            phone=user.phone,
            bio=meta.get("bio"),
            updated_at=user.updated_at,
        )
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(exc),
        )
