import threading
import logging
from typing import AsyncGenerator
from datetime import datetime

from langchain_core.messages import AIMessage, HumanMessage, SystemMessage
from langchain_openai import ChatOpenAI
from langgraph.prebuilt import create_react_agent
from langchain_core.tools import tool

from app.config.settings import get_settings
from app.config.supabase import get_supabase_admin
from app.agents.email import EMAIL_TOOLS

logger = logging.getLogger(__name__)

_history_cache: dict[str, list[dict]] = {}
_cache_lock = threading.Lock()
_loaded_from_db: set[str] = set()
_MAX_HISTORY = 40


def _db_session_id(session_id: str) -> str:
    parts = session_id.split(":", 1)
    return parts[1] if len(parts) == 2 else session_id


def _load_history_from_db(session_id: str) -> None:
    db_sid = _db_session_id(session_id)
    try:
        admin = get_supabase_admin()
        res = (
            admin.table("chat_messages")
            .select("role, content")
            .eq("session_id", db_sid)
            .order("created_at", desc=False)
            .execute()
        )
        rows = res.data or []
        with _cache_lock:
            msgs = [{"role": r["role"], "content": r["content"]} for r in rows]
            if len(msgs) > _MAX_HISTORY:
                msgs = msgs[-_MAX_HISTORY:]
            _history_cache[session_id] = msgs
    except Exception as e:
        logger.warning("Failed to load history for session %s: %s", session_id, e)
        with _cache_lock:
            _history_cache.setdefault(session_id, [])


def _persist_message(session_id: str, role: str, content: str) -> None:
    db_sid = _db_session_id(session_id)
    if db_sid == "default":
        return
    try:
        admin = get_supabase_admin()
        admin.table("chat_messages").insert(
            {"session_id": db_sid, "role": role, "content": content}
        ).execute()
    except Exception as e:
        logger.warning("Failed to persist message for session %s: %s", session_id, e)


def get_session_history(session_id: str) -> list[dict]:
    with _cache_lock:
        already_loaded = session_id in _loaded_from_db
    if not already_loaded:
        _load_history_from_db(session_id)
        with _cache_lock:
            _loaded_from_db.add(session_id)
    with _cache_lock:
        return list(_history_cache.get(session_id, []))


def append_session_history(session_id: str, role: str, content: str) -> None:
    _persist_message(session_id, role, content)
    with _cache_lock:
        msgs = _history_cache.setdefault(session_id, [])
        msgs.append({"role": role, "content": content})
        if len(msgs) > _MAX_HISTORY:
            _history_cache[session_id] = msgs[-_MAX_HISTORY:]


def clear_session_history(session_id: str) -> None:
    db_sid = _db_session_id(session_id)
    try:
        admin = get_supabase_admin()
        admin.table("chat_messages").delete().eq("session_id", db_sid).execute()
    except Exception as e:
        logger.warning("Failed to clear history for session %s: %s", session_id, e)
    with _cache_lock:
        _history_cache.pop(session_id, None)
        _loaded_from_db.discard(session_id)


@tool
def get_current_time() -> str:
    """Returns the current date and time."""
    return datetime.now().strftime("%A, %B %d %Y – %H:%M")


_TOOLS = [get_current_time, *EMAIL_TOOLS]


def _build_llm() -> ChatOpenAI:
    settings = get_settings()
    if not settings.openai_api_key:
        raise ValueError("OPENAI_API_KEY is not set in .env")
    return ChatOpenAI(
        api_key=settings.openai_api_key,
        model="gpt-4o",
        temperature=0.3,
        max_tokens=2048,
    )


def _build_system_prompt(full_name: str = "", bio: str = "") -> str:
    user_context = ""
    if full_name:
        user_context += f"\nThe user's name is: {full_name}."
    if bio:
        user_context += f"\nAbout the user: {bio}."
    if user_context:
        user_context += "\nAddress them by name when appropriate and tailor responses to their background."
    return (
        "You are Nano, a smart, concise, and helpful AI assistant."
        " Respond clearly and naturally. Be brief unless asked for more detail."
        " You have access to tools — use them when they would genuinely help.\n"
        "Email tools available: list accounts, read unread/last N emails, search by keyword,"
        " fetch full email body by UID, send or reply to emails across multiple accounts.\n"
        "IMPORTANT for email tools: account names are short keys like 'anger' or 'work' — "
        "NEVER pass an email address as the account name. Use the key from list_accounts_tool.\n"
        "When handling emails: always state which account you are reading from."
        " Strip and show plain text — never say you cannot display email content."
        " For send/reply always confirm the sender address after success."
        f"{user_context}"
    )


def _build_messages(session_id: str, user_message: str, system_prompt: str) -> list:
    messages: list = [SystemMessage(content=system_prompt)]
    for msg in get_session_history(session_id):
        if msg["role"] == "user":
            messages.append(HumanMessage(content=msg["content"]))
        else:
            messages.append(AIMessage(content=msg["content"]))
    messages.append(HumanMessage(content=user_message))
    return messages


def run_agent(
    user_message: str,
    session_id: str,
    full_name: str = "",
    bio: str = "",
) -> str:
    messages = _build_messages(session_id, user_message, _build_system_prompt(full_name, bio))
    agent = create_react_agent(_build_llm(), _TOOLS)
    result = agent.invoke({"messages": messages})

    reply = ""
    for msg in reversed(result["messages"]):
        if isinstance(msg, AIMessage) and msg.content:
            reply = str(msg.content)
            break

    if not reply:
        reply = "I'm sorry, I couldn't generate a response."

    append_session_history(session_id, "user", user_message)
    append_session_history(session_id, "assistant", reply)
    return reply


async def stream_agent(
    user_message: str,
    session_id: str,
    full_name: str = "",
    bio: str = "",
) -> AsyncGenerator[str, None]:
    messages = _build_messages(session_id, user_message, _build_system_prompt(full_name, bio))
    agent = create_react_agent(_build_llm(), _TOOLS)

    full_reply = []
    async for chunk in agent.astream({"messages": messages}):
        for m in chunk.get("agent", {}).get("messages", []):
            if isinstance(m, AIMessage) and m.content:
                token = str(m.content)
                full_reply.append(token)
                yield token

    append_session_history(session_id, "user", user_message)
    append_session_history(session_id, "assistant", "".join(full_reply))
