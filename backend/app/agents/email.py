import asyncio
import logging
import re
import smtplib
from concurrent.futures import ThreadPoolExecutor
from email.mime.text import MIMEText
from html.parser import HTMLParser
from typing import Optional

import pyzmail
from imapclient import IMAPClient
from langchain_core.tools import tool

from app.config.settings import get_settings

logger = logging.getLogger(__name__)

_executor = ThreadPoolExecutor(max_workers=8)


def _get_accounts() -> dict[str, dict]:
    s = get_settings()
    accounts: dict[str, dict] = {}
    for raw in s.email_accounts.split(";"):
        raw = raw.strip()
        if not raw:
            continue
        parts = raw.split(",", 2)
        if len(parts) != 3:
            continue
        name, email_addr, password = [p.strip() for p in parts]
        accounts[name] = {"email": email_addr, "password": password}
    return accounts


def _resolve_account(name: Optional[str] = None) -> dict:
    accounts = _get_accounts()
    if not accounts:
        raise ValueError("No email accounts configured. Set EMAIL_ACCOUNTS in .env")
    if name:
        key = name.strip().lower()
        # Match by account key name
        if key in accounts:
            return accounts[key]
        # Match by email address
        for acc in accounts.values():
            if acc["email"].lower() == key:
                return acc
        raise ValueError(f"Unknown account '{key}'. Available: {list(accounts.keys())}")
    return next(iter(accounts.values()))


class _HTMLStripper(HTMLParser):
    def __init__(self):
        super().__init__()
        self._parts: list[str] = []
        self._skip = False

    def handle_starttag(self, tag, attrs):
        if tag in ("script", "style"):
            self._skip = True

    def handle_endtag(self, tag):
        if tag in ("script", "style"):
            self._skip = False

    def handle_data(self, data):
        if not self._skip:
            self._parts.append(data)

    def get_text(self) -> str:
        return re.sub(r"\s+", " ", " ".join(self._parts)).strip()


def _extract_body(msg: pyzmail.PyzMessage) -> str:
    if msg.text_part:
        return msg.text_part.get_payload().decode(
            msg.text_part.charset or "utf-8", errors="replace"
        ).strip()
    if msg.html_part:
        html = msg.html_part.get_payload().decode(
            msg.html_part.charset or "utf-8", errors="replace"
        )
        stripper = _HTMLStripper()
        stripper.feed(html)
        return stripper.get_text()
    return "(no body)"


def _parse_sender(envelope) -> str:
    if not (envelope and envelope.from_):
        return ""
    f = envelope.from_[0]
    name = (f.name.decode(errors="replace") if f.name else "").strip()
    addr = (
        f"{f.mailbox.decode()}@{f.host.decode()}"
        if f.mailbox and f.host
        else ""
    )
    return f"{name} <{addr}>" if name else addr


def _fetch_emails_sync(
    criteria: list,
    limit: int,
    account_name: Optional[str],
    preview_len: int = 400,
) -> list[dict]:
    acc = _resolve_account(account_name)
    with IMAPClient("imap.gmail.com") as server:
        server.login(acc["email"], acc["password"])
        server.select_folder("INBOX", readonly=True)
        uids = server.search(criteria)
        uids = uids[-limit:]
        if not uids:
            return []
        raw = server.fetch(uids, ["BODY[]", "ENVELOPE"])
        results = []
        for uid in uids:
            data = raw[uid]
            msg = pyzmail.PyzMessage.factory(data[b"BODY[]"])
            sender = _parse_sender(data.get(b"ENVELOPE"))
            body = _extract_body(msg)
            results.append({
                "uid": uid,
                "account": acc["email"],
                "subject": msg.get_subject() or "(no subject)",
                "from": sender,
                "body_preview": body[:preview_len] + ("..." if len(body) > preview_len else ""),
                "body_full": body,
            })
        return results


def _fetch_by_uid_sync(uid: int, account_name: Optional[str]) -> Optional[dict]:
    acc = _resolve_account(account_name)
    with IMAPClient("imap.gmail.com") as server:
        server.login(acc["email"], acc["password"])
        server.select_folder("INBOX", readonly=True)
        raw = server.fetch([uid], ["BODY[]", "ENVELOPE"])
        if uid not in raw:
            return None
        data = raw[uid]
        msg = pyzmail.PyzMessage.factory(data[b"BODY[]"])
        return {
            "uid": uid,
            "account": acc["email"],
            "subject": msg.get_subject() or "(no subject)",
            "from": _parse_sender(data.get(b"ENVELOPE")),
            "body_full": _extract_body(msg),
        }


def _send_email_sync(to: str, subject: str, body: str, account_name: Optional[str]) -> None:
    acc = _resolve_account(account_name)
    msg = MIMEText(body)
    msg["Subject"] = subject
    msg["From"] = acc["email"]
    msg["To"] = to
    with smtplib.SMTP_SSL("smtp.gmail.com", 465) as server:
        server.login(acc["email"], acc["password"])
        server.send_message(msg)


async def fetch_emails(
    criteria: list,
    limit: int = 10,
    account_name: Optional[str] = None,
) -> list[dict]:
    loop = asyncio.get_event_loop()
    return await loop.run_in_executor(
        _executor, lambda: _fetch_emails_sync(criteria, limit, account_name)
    )


async def fetch_by_uid(uid: int, account_name: Optional[str] = None) -> Optional[dict]:
    loop = asyncio.get_event_loop()
    return await loop.run_in_executor(
        _executor, lambda: _fetch_by_uid_sync(uid, account_name)
    )


async def send_email(
    to: str,
    subject: str,
    body: str,
    account_name: Optional[str] = None,
) -> None:
    loop = asyncio.get_event_loop()
    await loop.run_in_executor(
        _executor, lambda: _send_email_sync(to, subject, body, account_name)
    )


def _format_emails(emails: list[dict], full_body: bool = False) -> str:
    if not emails:
        return "No emails found."
    parts = []
    for i, e in enumerate(emails):
        body = e.get("body_full" if full_body else "body_preview", "")
        parts.append(
            f"[{i + 1}] UID:{e['uid']}  (account: {e.get('account', '')})\n"
            f"  From   : {e['from']}\n"
            f"  Subject: {e['subject']}\n"
            f"  Body   :\n{body}"
        )
    return "\n\n---\n\n".join(parts)


def _list_accounts() -> str:
    accounts = _get_accounts()
    if not accounts:
        return "No accounts configured."
    return "\n".join(f"  [{name}] {acc['email']}" for name, acc in accounts.items())


@tool
def list_accounts_tool(placeholder: str = "") -> str:
    """List all configured Gmail accounts."""
    return _list_accounts()


@tool
def get_unread_emails_tool(account: str = "") -> str:
    """Get unread emails. Optionally specify account name (e.g. 'work'). Leave blank for default."""
    try:
        emails = _fetch_emails_sync(["UNSEEN"], limit=20, account_name=account or None)
        return _format_emails(emails)
    except Exception as e:
        logger.error("get_unread_emails_tool error: %s", e)
        return f"Error fetching unread emails: {e}"


@tool
def get_last_n_emails_tool(input: str = "10") -> str:
    """Get last N emails. Input format: 'N' or 'N account_name'. Example: '5' or '10 work'."""
    try:
        parts = input.strip().split(None, 1)
        n = int("".join(filter(str.isdigit, parts[0])) or "10")
        account_name = parts[1].strip() if len(parts) > 1 else None
        emails = _fetch_emails_sync(["ALL"], limit=n, account_name=account_name)
        return _format_emails(emails)
    except Exception as e:
        logger.error("get_last_n_emails_tool error: %s", e)
        return f"Error fetching emails: {e}"


@tool
def search_emails_tool(input: str) -> str:
    """Search emails by keyword. Input format: 'keyword' or 'keyword|account_name'."""
    try:
        parts = input.strip().split("|", 1)
        keyword = parts[0].strip()
        account_name = parts[1].strip() if len(parts) > 1 else None
        emails = _fetch_emails_sync(["TEXT", keyword], limit=5, account_name=account_name)
        return _format_emails(emails)
    except Exception as e:
        logger.error("search_emails_tool error: %s", e)
        return f"Error searching emails: {e}"


@tool
def get_full_email_body_tool(input: str) -> str:
    """Get the full body of an email by UID. Input format: 'UID' or 'UID account_name'."""
    try:
        parts = input.strip().split(None, 1)
        uid = int("".join(filter(str.isdigit, parts[0])))
        account_name = parts[1].strip() if len(parts) > 1 else None
        email = _fetch_by_uid_sync(uid, account_name=account_name)
        if not email:
            return f"No email found with UID {uid}."
        return (
            f"Account: {email['account']}\n"
            f"UID    : {email['uid']}\n"
            f"From   : {email['from']}\n"
            f"Subject: {email['subject']}\n\n"
            f"Full Body:\n{email['body_full']}"
        )
    except Exception as e:
        logger.error("get_full_email_body_tool error: %s", e)
        return f"Error fetching email body: {e}"


@tool
def send_email_tool(payload: str) -> str:
    """Send a new email. Input format: 'to|subject|body' or 'to|subject|body|account_name'."""
    parts = payload.split("|", 3)
    if len(parts) < 3:
        return "Error: use format 'to|subject|body' or 'to|subject|body|account_name'"
    to, subject, body = parts[0].strip(), parts[1].strip(), parts[2].strip()
    account_name = parts[3].strip() if len(parts) > 3 else None
    try:
        _send_email_sync(to, subject, body, account_name=account_name)
        acc = _resolve_account(account_name)
        return f"Email sent from {acc['email']} to {to}"
    except Exception as e:
        logger.error("send_email_tool error: %s", e)
        return f"Error sending email: {e}"


@tool
def reply_to_email_tool(payload: str) -> str:
    """Reply to an email. Input format: 'to|subject|body' or 'to|subject|body|account_name'."""
    return send_email_tool.invoke(payload)


EMAIL_TOOLS = [
    list_accounts_tool,
    get_unread_emails_tool,
    get_last_n_emails_tool,
    search_emails_tool,
    get_full_email_body_tool,
    send_email_tool,
    reply_to_email_tool,
]
