from fastapi import APIRouter, Depends, HTTPException, Request, status
from fastapi.responses import RedirectResponse
from pydantic import BaseModel, EmailStr, Field

from app.config.settings import get_settings
from app.config.supabase import get_supabase
from app.controllers.auth_controller import AuthController
from app.models.User import UserLoginRequest, UserLogoutRequest

router = APIRouter(prefix="/auth", tags=["Auth"])


class SignupRequest(BaseModel):
    full_name: str = Field(..., min_length=2, max_length=100)
    email: EmailStr
    password: str = Field(..., min_length=8, max_length=128)


@router.post("/signup", status_code=status.HTTP_201_CREATED)
async def signup(body: SignupRequest):
    ctrl = AuthController(get_supabase())
    try:
        return await ctrl.signup(body.full_name, body.email, body.password)
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e))


@router.post("/login")
async def login(body: UserLoginRequest):
    ctrl = AuthController(get_supabase())
    try:
        return await ctrl.login(body)
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(e))


@router.post("/logout")
async def logout(body: UserLogoutRequest):
    ctrl = AuthController(get_supabase())
    try:
        return await ctrl.logout(body)
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e))


@router.get("/google")
async def google_signin():
    settings = get_settings()
    ctrl = AuthController(get_supabase())
    try:
        url = await ctrl.google_signin_url(settings.google_redirect_uri)
        return RedirectResponse(url=url)
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=str(e))


@router.get("/google/callback")
async def google_callback(code: str):
    ctrl = AuthController(get_supabase())
    try:
        return await ctrl.google_callback(code)
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e))
