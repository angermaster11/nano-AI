from supabase import Client

try:
    from supabase_auth.errors import AuthApiError  # supabase >= 2.x
except ImportError:
    try:
        from gotrue.errors import AuthApiError  # older versions
    except ImportError:
        AuthApiError = Exception  # type: ignore[assignment,misc]

from app.models.User import (
    AuthTokens,
    UserLoginRequest,
    UserLogoutRequest,
    UserProfile,
)


class AuthController:
    def __init__(self, supabase: Client):
        self.sb = supabase

    async def signup(self, full_name: str, email: str, password: str) -> dict:
        try:
            response = self.sb.auth.sign_up(
                {
                    "email": email,
                    "password": password,
                    "options": {
                        "data": {"full_name": full_name}
                    },
                }
            )
            user = response.user
            session = response.session

            if user is None:
                return {
                    "message": "Signup successful. Please verify your email.",
                    "user": None,
                    "tokens": None,
                }

            tokens = None
            if session:
                tokens = AuthTokens(
                    access_token=session.access_token,
                    refresh_token=session.refresh_token,
                    expires_in=session.expires_in or 3600,
                )

            return {
                "message": "Signup successful.",
                "user": _serialize_user(user),
                "tokens": tokens,
            }
        except AuthApiError as e:
            raise ValueError(str(e))

    async def login(self, payload: UserLoginRequest) -> dict:
        try:
            response = self.sb.auth.sign_in_with_password(
                {"email": payload.email, "password": payload.password}
            )
            session = response.session
            user = response.user

            tokens = AuthTokens(
                access_token=session.access_token,
                refresh_token=session.refresh_token,
                expires_in=session.expires_in or 3600,
            )

            return {
                "message": "Login successful.",
                "user": _serialize_user(user),
                "tokens": tokens,
            }
        except AuthApiError as e:
            raise ValueError(str(e))

    async def logout(self, payload: UserLogoutRequest) -> dict:
        try:
            self.sb.auth.sign_out()
            return {"message": "Logged out successfully."}
        except AuthApiError as e:
            raise ValueError(str(e))

    async def google_signin_url(self, redirect_uri: str) -> str:
        response = self.sb.auth.sign_in_with_oauth(
            {
                "provider": "google",
                "options": {"redirect_to": redirect_uri},
            }
        )
        return response.url

    async def google_callback(self, code: str) -> dict:
        try:
            response = self.sb.auth.exchange_code_for_session({"auth_code": code})
            session = response.session
            user = response.user

            tokens = AuthTokens(
                access_token=session.access_token,
                refresh_token=session.refresh_token,
                expires_in=session.expires_in or 3600,
            )
            return {
                "message": "Google sign-in successful.",
                "user": _serialize_user(user),
                "tokens": tokens,
            }
        except AuthApiError as e:
            raise ValueError(str(e))

    async def get_profile(self, access_token: str) -> UserProfile:
        try:
            response = self.sb.auth.get_user(access_token)
            user = response.user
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
        except AuthApiError as e:
            raise ValueError(str(e))


# ------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------
def _serialize_user(user) -> dict:
    if user is None:
        return {}
    return {
        "id": str(user.id),
        "email": user.email,
        "full_name": (user.user_metadata or {}).get("full_name", ""),
        "email_verified": user.email_confirmed_at is not None,
        "created_at": str(user.created_at),
    }
