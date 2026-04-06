from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.config.supabase import get_supabase, get_supabase_admin
from app.controllers.auth_controller import AuthController
from app.models.User import ProfileUpdateRequest, UserProfile
from app.utils.dependencies import get_current_user

router = APIRouter(prefix="/profile", tags=["Profile"])

_bearer = HTTPBearer(auto_error=True)


@router.get("/me", response_model=UserProfile)
async def get_my_profile(
    _: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    return current_user


@router.patch("/me", response_model=UserProfile)
async def update_my_profile(
    body: ProfileUpdateRequest,
    credentials: HTTPAuthorizationCredentials = Depends(_bearer),
    current_user: UserProfile = Depends(get_current_user),
):
    update_data = body.model_dump(exclude_none=True)
    if not update_data:
        return current_user

    try:
        admin = get_supabase_admin()
        admin.auth.admin.update_user_by_id(
            str(current_user.id),
            {"user_metadata": update_data},
        )
        # Re-fetch updated profile using the user's own token
        ctrl = AuthController(get_supabase())
        return await ctrl.get_profile(credentials.credentials)
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e))

