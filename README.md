<div align="center">

# 🤖 Nano AI

**A smart, multi-modal AI assistant — available on your phone.**  
FastAPI backend · Flutter mobile app · GPT-4o · LangGraph agents · Supabase

[![Python](https://img.shields.io/badge/Python-3.10-blue?logo=python&logoColor=white)](https://www.python.org/)
[![FastAPI](https://img.shields.io/badge/FastAPI-0.115-009688?logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com/)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev/)
[![OpenAI](https://img.shields.io/badge/GPT--4o-OpenAI-412991?logo=openai&logoColor=white)](https://openai.com/)
[![Supabase](https://img.shields.io/badge/Supabase-PostgreSQL-3ECF8E?logo=supabase&logoColor=white)](https://supabase.com/)
[![License](https://img.shields.io/badge/License-MIT-yellow)](LICENSE)

</div>

---

## ✨ Features

| Feature | Description |
|---|---|
| 💬 **AI Chat** | Conversational AI powered by GPT-4o with persistent session history |
| 📧 **Email Agent** | Read, search, compose & reply to Gmail across multiple accounts |
| 🔐 **Auth** | Email/password + Google OAuth via Supabase |
| 🎙️ **Voice** | Speech-to-text (STT) + text-to-speech (TTS) via Sarvam AI |
| 📝 **Sessions** | Multiple named chat sessions, stored in PostgreSQL |
| 👤 **Profile** | User profile with name, bio, avatar |
| 🌙 **Dark UI** | Minimal dark-mode Flutter app with smooth animations |
| 🔄 **Streaming** | SSE streaming responses for real-time token output |
| 📱 **Markdown** | AI replies rendered as rich markdown (bold, lists, code blocks, links) |

---

## 🏗️ Architecture

```
nano-ai/
├── backend/                  # FastAPI Python server
│   ├── app/
│   │   ├── agents/
│   │   │   ├── agents.py     # LangGraph ReAct agent (GPT-4o)
│   │   │   └── email.py      # Multi-account Gmail tools
│   │   ├── config/
│   │   │   ├── settings.py   # Pydantic settings (.env)
│   │   │   └── supabase.py   # Supabase clients
│   │   ├── controllers/
│   │   │   └── auth_controller.py
│   │   ├── models/
│   │   │   └── User.py
│   │   ├── routes/
│   │   │   ├── auth.py       # Login, register, Google OAuth
│   │   │   ├── chat.py       # /chat/message, /chat/stream, /chat/history
│   │   │   ├── sessions.py   # CRUD chat sessions
│   │   │   ├── profile.py    # User profile
│   │   │   └── voice.py      # STT + TTS
│   │   ├── utils/
│   │   │   └── dependencies.py
│   │   └── app.py            # FastAPI app entry point
│   └── requirements.txt
│
└── nano/                     # Flutter mobile app
    └── lib/
        ├── core/
        │   ├── theme/        # Colors, text styles
        │   └── widgets/      # Shared widgets (NanoAppBar, SoftCard…)
        ├── screens/
        │   ├── auth/         # Login / register
        │   ├── chat/         # Chat screen + bubbles + typing indicator
        │   ├── sessions/     # Session list
        │   ├── profile/      # Profile bottom sheet
        │   ├── voice/        # Voice screen
        │   ├── onboarding/   # Onboarding
        │   └── splash/       # Splash screen
        └── services/
            ├── auth_service.dart
            ├── session_service.dart
            ├── profile_service.dart
            └── token_storage.dart
```

---

## 🚀 Getting Started

### Prerequisites

| Tool | Version |
|---|---|
| Python | 3.10+ |
| Conda | Any |
| Flutter | 3.x |
| Dart | 3.x |
| Supabase account | — |
| OpenAI API key | GPT-4o access |
| Gmail App Password | 2FA enabled |

---

### 1. Clone

```bash
git clone https://github.com/your-username/nano-ai.git
cd nano-ai
```

---

### 2. Backend Setup

```bash
cd backend

# Create conda environment
conda create -n nano python=3.10 -y
conda activate nano

# Install dependencies
pip install -r requirements.txt
pip install langchain-openai imapclient pyzmail36
```

#### Configure `.env`

Create `backend/app/.env`:

```env
# Supabase
PROJECT_URL=https://your-project.supabase.co
ANON_PUBLIC=your_anon_key
SERVICE_ROLE=your_service_role_key

# OpenAI
OPENAI_API_KEY=sk-proj-...

# Sarvam AI (voice)
SARVAM_API_KEY=sk_...

# Google OAuth (optional)
GOOGLE_CLIENT_ID=...
GOOGLE_CLIENT_SECRET=...
GOOGLE_REDIRECT_URI=http://localhost:8000/auth/google/callback

# Gmail accounts — semicolon-separated: name,email,app_password
# Get app password: Google Account → Security → 2FA → App Passwords
EMAIL_ACCOUNTS=personal,you@gmail.com,abcd efgh ijkl mnop;work,work@gmail.com,wxyz abcd efgh ijkl
```

#### Run the server

```bash
# Development (auto-reload)
conda run -n nano uvicorn app.app:app --reload --host 0.0.0.0 --port 8000

# Production
conda run -n nano uvicorn app.app:app --host 0.0.0.0 --port 8000 --workers 4
```

API docs available at: `http://localhost:8000/docs`

---

### 3. Flutter Setup

```bash
cd nano
flutter pub get
```

#### Configure API base URL

Edit `nano/lib/services/auth_service.dart`:

```dart
static const String baseUrl = 'http://YOUR_LAN_IP:8000';
// Example: 'http://192.168.1.10:8000'
```

Find your LAN IP:
```bash
ip route get 1 | awk '{print $7; exit}'
```

#### Run the app

```bash
# Android (USB or wireless debug)
flutter run

# Release APK
flutter build apk --release
```

---

## 🔌 API Reference

### Auth
| Method | Endpoint | Description |
|---|---|---|
| `POST` | `/auth/register` | Register with email + password |
| `POST` | `/auth/login` | Login, returns `access_token` |
| `GET` | `/auth/google` | Google OAuth redirect |
| `GET` | `/auth/google/callback` | OAuth callback |

### Chat
| Method | Endpoint | Description |
|---|---|---|
| `POST` | `/chat/message` | Send message, get AI reply |
| `POST` | `/chat/stream` | Streaming SSE response |
| `GET` | `/chat/history/{session_id}` | Fetch message history |

### Sessions
| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/sessions` | List all sessions |
| `POST` | `/sessions` | Create session |
| `PATCH` | `/sessions/{id}` | Update title/preview |
| `DELETE` | `/sessions/{id}` | Delete session |

### Profile
| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/profile/me` | Get current user profile |
| `PATCH` | `/profile/me` | Update name, bio, avatar |

### Voice
| Method | Endpoint | Description |
|---|---|---|
| `POST` | `/voice/stt` | Speech-to-text (audio → text) |
| `POST` | `/voice/tts` | Text-to-speech (text → audio) |

---

## 🤖 AI Agent & Tools

The agent uses **LangGraph ReAct** with **GPT-4o**. Available tools:

| Tool | Description |
|---|---|
| `get_current_time` | Returns current date/time |
| `list_accounts_tool` | Lists configured Gmail accounts |
| `get_unread_emails_tool` | Fetches unread emails |
| `get_last_n_emails_tool` | Fetches last N emails |
| `search_emails_tool` | Searches emails by keyword |
| `get_full_email_body_tool` | Gets full email body by UID |
| `send_email_tool` | Sends a new email |
| `reply_to_email_tool` | Replies to an email |

### Example prompts

```
"Show me my last 5 emails"
"Any unread emails from Capgemini?"
"Show me full body of UID 1234"
"Send a mail to friend@gmail.com: subject Hello, body Hi there!"
"Reply to that email saying Thank you"
"Switch to my work account and check unread emails"
```

---

## 🛠️ Tech Stack

### Backend
- **[FastAPI](https://fastapi.tiangolo.com/)** — async Python web framework
- **[LangGraph](https://langchain-ai.github.io/langgraph/)** — ReAct agent with tool calling
- **[LangChain OpenAI](https://python.langchain.com/)** — GPT-4o integration
- **[Supabase](https://supabase.com/)** — PostgreSQL + Auth
- **[IMAPClient](https://imapclient.readthedocs.io/)** + **[pyzmail36](https://github.com/aspineux/pyzmail)** — Gmail IMAP
- **[Sarvam AI](https://sarvam.ai/)** — Indian-language STT/TTS
- **[Uvicorn](https://www.uvicorn.org/)** — ASGI server

### Frontend
- **[Flutter](https://flutter.dev/)** — cross-platform mobile framework
- **[Dio](https://pub.dev/packages/dio)** — HTTP client
- **[flutter_markdown_plus](https://pub.dev/packages/flutter_markdown_plus)** — markdown rendering
- **[flutter_animate](https://pub.dev/packages/flutter_animate)** — animations
- **[go_router](https://pub.dev/packages/go_router)** — navigation
- **[google_sign_in](https://pub.dev/packages/google_sign_in)** — OAuth
- **[just_audio](https://pub.dev/packages/just_audio)** + **[record](https://pub.dev/packages/record)** — voice

---

## 🗄️ Database Schema (Supabase)

```sql
-- Users managed by Supabase Auth

create table user_profiles (
  id          uuid references auth.users primary key,
  full_name   text default '',
  bio         text default '',
  avatar_url  text default '',
  created_at  timestamptz default now()
);

create table chat_sessions (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid references auth.users not null,
  title       text default 'New Chat',
  preview     text default '',
  created_at  timestamptz default now(),
  updated_at  timestamptz default now()
);

create table chat_messages (
  id          uuid primary key default gen_random_uuid(),
  session_id  uuid references chat_sessions not null,
  role        text check (role in ('user', 'assistant')),
  content     text not null,
  created_at  timestamptz default now()
);
```

---

## 📂 Environment Variables

| Variable | Required | Description |
|---|---|---|
| `PROJECT_URL` | ✅ | Supabase project URL |
| `ANON_PUBLIC` | ✅ | Supabase anon key |
| `SERVICE_ROLE` | ✅ | Supabase service role key |
| `OPENAI_API_KEY` | ✅ | OpenAI API key (GPT-4o) |
| `EMAIL_ACCOUNTS` | ✅ | Gmail accounts (see format above) |
| `SARVAM_API_KEY` | ⚠️ | Required for voice features |
| `GOOGLE_CLIENT_ID` | ⚠️ | Required for Google OAuth |
| `GOOGLE_CLIENT_SECRET` | ⚠️ | Required for Google OAuth |
| `GROQ_API_KEY` | ❌ | Legacy, no longer used |

---

## 🔒 Security Notes

- Never commit `.env` files — they are in `.gitignore`
- Use **Gmail App Passwords** (not your account password) — enable 2FA first
- `SERVICE_ROLE` key has full DB access — keep it server-side only
- Rotate `OPENAI_API_KEY` if accidentally exposed hh

---

## 📄 License

MIT © 2026 nano-ai
