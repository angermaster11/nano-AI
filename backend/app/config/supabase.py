from functools import lru_cache

from supabase import Client, create_client

from app.config.settings import get_settings


@lru_cache
def get_supabase() -> Client:
    settings = get_settings()
    return create_client(settings.project_url, settings.anon_public)


@lru_cache
def get_supabase_admin() -> Client:
    settings = get_settings()
    return create_client(settings.project_url, settings.service_role)
