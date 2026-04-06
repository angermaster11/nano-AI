import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/nano_app_bar.dart';
import '../../services/profile_service.dart';
import '../../services/session_service.dart';
import '../profile/profile_sheet.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  bool _showSidebar = false;

  ChatSession? _activeSession;
  final List<_ChatMessage> _messages = [];
  List<ChatSession> _sidebarSessions = [];
  bool _sidebarLoading = false;
  bool _isTyping = false;
  String _typingStatus = '';
  bool _loadingHistory = false;

  // Per-session message cache: sessionId → messages
  final Map<String, List<_ChatMessage>> _sessionCache = {};

  // Cached user profile
  UserProfileData? _userProfile;

  String get _displayName => _userProfile?.fullName.isNotEmpty == true
      ? _userProfile!.fullName
      : 'You';

  @override
  void initState() {
    super.initState();
    _loadSidebarSessions();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final profile = await ProfileService.getProfile();
    if (mounted && profile != null) setState(() => _userProfile = profile);
  }

  Future<void> _loadSidebarSessions() async {
    setState(() => _sidebarLoading = true);
    final sessions = await SessionService.getSessions();
    if (!mounted) return;
    setState(() {
      _sidebarSessions = sessions;
      _sidebarLoading = false;
    });
  }

  String _formattedNow() {
    final t = DateTime.now();
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  /// Load chat history from the backend DB for a session
  Future<void> _loadHistoryFromDB(String sessionId) async {
    if (_sessionCache.containsKey(sessionId)) {
      setState(() {
        _messages.clear();
        _messages.addAll(_sessionCache[sessionId]!);
      });
      _scrollToBottom();
      return;
    }

    setState(() => _loadingHistory = true);
    final history = await SessionService.getHistory(sessionId);
    if (!mounted) return;

    final msgs = history.map((m) {
      return _ChatMessage(
        text: m.content,
        isUser: m.role == 'user',
        time: '',
      );
    }).toList();

    setState(() {
      _messages.clear();
      _messages.addAll(msgs);
      _loadingHistory = false;
    });
    _sessionCache[sessionId] = List.from(msgs);
    _scrollToBottom();
  }

  Future<void> _sendMessage() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _isTyping) return;

    // Ensure a session exists
    if (_activeSession == null) {
      final session = await SessionService.createSession(
        title: text.length > 60 ? '${text.substring(0, 57)}...' : text,
        preview: text,
      );
      if (!mounted) return;
      if (session != null) {
        setState(() => _activeSession = session);
      }
    }

    final userMsg = _ChatMessage(text: text, isUser: true, time: _formattedNow());
    setState(() {
      _messages.add(userMsg);
      _inputCtrl.clear();
      _isTyping = true;
      _typingStatus = 'Thinking...';
    });
    _cacheMessages();
    _scrollToBottom();

    // Show 'Accessing emails...' after 4s if still waiting
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted && _isTyping) {
        setState(() => _typingStatus = 'Accessing emails...');
      }
    });
    // Show 'Almost there...' after 20s
    Future.delayed(const Duration(seconds: 20), () {
      if (mounted && _isTyping) {
        setState(() => _typingStatus = 'Almost there...');
      }
    });

    final reply = await SessionService.sendMessage(
      message: text,
      sessionId: _activeSession?.id ?? '',
    );

    if (!mounted) return;
    final aiMsg = _ChatMessage(
      text: reply ?? 'Sorry, something went wrong. Please try again.',
      isUser: false,
      time: _formattedNow(),
    );
    setState(() {
      _isTyping = false;
      _typingStatus = '';
      _messages.add(aiMsg);
    });
    _cacheMessages();
    _scrollToBottom();

    // Single update: title (first message only) + preview, then refresh sidebar once
    if (_activeSession != null) {
      final isFirst = _messages.where((m) => m.isUser).length == 1;
      final title = isFirst
          ? (text.length > 60 ? '${text.substring(0, 57)}...' : text)
          : null;
      final preview = (reply ?? text).length > 80
          ? '${(reply ?? text).substring(0, 77)}...'
          : (reply ?? text);
      final updated = await SessionService.updateSession(
        _activeSession!.id,
        title: title,
        preview: preview,
      );
      if (updated != null && mounted) {
        setState(() => _activeSession = updated);
      }
      _loadSidebarSessions();
    }
  }

  void _cacheMessages() {
    final sid = _activeSession?.id;
    if (sid != null) {
      _sessionCache[sid] = List.from(_messages);
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 120), () {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 100,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _startNewSession() async {
    setState(() {
      _messages.clear();
      _activeSession = null;
    });
  }

  Future<void> _deleteSession(ChatSession session) async {
    await SessionService.clearHistory(session.id);
    await SessionService.deleteSession(session.id);
    if (!mounted) return;
    _sessionCache.remove(session.id);
    setState(() {
      _sidebarSessions.removeWhere((s) => s.id == session.id);
      if (_activeSession?.id == session.id) {
        _activeSession = null;
        _messages.clear();
      }
    });
  }

  void _openSession(ChatSession session) {
    setState(() {
      _activeSession = session;
      _messages.clear();
      _showSidebar = false;
    });
    _loadHistoryFromDB(session.id);
  }

  void _copyMessage(String text) {
    Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
            SizedBox(width: 8),
            Text('Copied to clipboard'),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: AppColors.textPrimary,
        duration: const Duration(seconds: 2),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sw = MediaQuery.of(context).size.width;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeInOut,
            width: _showSidebar ? sw * 0.78 : 0,
            child: _showSidebar
                ? _ChatSidebar(
                    sessions: _sidebarSessions,
                    isLoading: _sidebarLoading,
                    activeSessionId: _activeSession?.id,
                    onClose: () => setState(() => _showSidebar = false),
                    onNewChat: () {
                      setState(() => _showSidebar = false);
                      _startNewSession();
                    },
                    onSelect: _openSession,
                    onDelete: _deleteSession,
                  )
                : const SizedBox.shrink(),
          ),
          Expanded(
            child: Column(
              children: [
                _buildAppBar(sw),
                _buildQuickActions(sw),
                Expanded(child: _buildMessages()),
                _buildInput(sw),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar(double sw) {
    return SafeArea(
      bottom: false,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: sw * 0.03, vertical: sw * 0.02),
        decoration: BoxDecoration(
          color: AppColors.background,
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: sw * 0.1,
              height: sw * 0.1,
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.menu_rounded, color: AppColors.textPrimary),
                onPressed: () => setState(() => _showSidebar = !_showSidebar),
              ),
            ),
            NanoLogo(size: sw * 0.075),
            SizedBox(width: sw * 0.02),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _activeSession?.title ?? 'Nano AI',
                    style: AppTextStyles.titleMedium,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6, height: 6,
                        decoration: const BoxDecoration(
                          color: AppColors.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text('Online', style: AppTextStyles.bodySmall),
                    ],
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: () => Navigator.pushNamed(context, '/voice'),
              child: Container(
                padding: EdgeInsets.symmetric(
                    horizontal: sw * 0.028, vertical: sw * 0.014),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.mic_rounded, color: Colors.white, size: 14),
                    const SizedBox(width: 4),
                    Text('Voice',
                        style: AppTextStyles.bodySmall.copyWith(
                            color: Colors.white, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
            SizedBox(width: sw * 0.02),
            GestureDetector(
              onTap: () async {
                await ProfileSheet.show(context);
                _loadProfile();
              },
              child: Container(
                width: sw * 0.09,
                height: sw * 0.09,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Center(
                  child: _userProfile?.fullName.isNotEmpty == true
                      ? Text(
                          _displayName[0].toUpperCase(),
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16),
                        )
                      : const Icon(Icons.person_rounded,
                          color: Colors.white, size: 18),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActions(double sw) {
    return Padding(
      padding: EdgeInsets.fromLTRB(sw * 0.04, sw * 0.02, sw * 0.04, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _QuickActionChip(
              label: 'New Chat',
              icon: Icons.add_rounded,
              onTap: _startNewSession,
            ),
            SizedBox(width: sw * 0.02),
            _QuickActionChip(
              label: 'History',
              icon: Icons.history_rounded,
              onTap: () async {
                final result = await Navigator.pushNamed(context, '/sessions');
                if (result is ChatSession && mounted) {
                  _openSession(result);
                }
              },
            ),
            SizedBox(width: sw * 0.02),
            _QuickActionChip(
              label: 'Voice',
              icon: Icons.graphic_eq_rounded,
              onTap: () => Navigator.pushNamed(context, '/voice'),
              isPrimary: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessages() {
    if (_loadingHistory) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28, height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            SizedBox(height: 12),
            Text('Loading messages...'),
          ],
        ),
      );
    }
    if (_messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome_rounded,
                  color: AppColors.primary.withValues(alpha: 0.35), size: 48),
              const SizedBox(height: 12),
              Text('Start a conversation',
                  style: AppTextStyles.titleMedium
                      .copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 6),
              Text('Ask Nano anything\u2026',
                  style: AppTextStyles.bodyMedium,
                  textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      itemCount: _messages.length + (_isTyping ? 1 : 0),
      itemBuilder: (context, i) {
        if (_isTyping && i == _messages.length) {
          return _TypingIndicator(status: _typingStatus)
              .animate()
              .fadeIn(duration: 200.ms);
        }
        return _ChatBubble(
          message: _messages[i],
          onCopy: () => _copyMessage(_messages[i].text),
        ).animate().fadeIn(duration: 200.ms).slideY(begin: 0.1, duration: 200.ms);
      },
    );
  }

  Widget _buildInput(double sw) {
    return Container(
      padding: EdgeInsets.fromLTRB(sw * 0.04, sw * 0.02, sw * 0.04, sw * 0.03),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                constraints: BoxConstraints(maxHeight: sw * 0.35),
                decoration: BoxDecoration(
                  color: AppColors.inputFill,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextField(
                        controller: _inputCtrl,
                        style: AppTextStyles.bodyLarge,
                        maxLines: 5,
                        minLines: 1,
                        textInputAction: TextInputAction.send,
                        decoration: InputDecoration(
                          hintText: 'Ask Nano anything\u2026',
                          hintStyle: AppTextStyles.bodyMedium,
                          border: InputBorder.none,
                          filled: false,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onSubmitted: (_) => _sendMessage(),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.mic_rounded,
                          color: AppColors.textSecondary),
                      onPressed: () => Navigator.pushNamed(context, '/voice'),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: sw * 0.025),
            GestureDetector(
              onTap: _isTyping ? null : _sendMessage,
              child: Container(
                width: sw * 0.12,
                height: sw * 0.12,
                decoration: BoxDecoration(
                  gradient: _isTyping ? null : AppColors.primaryGradient,
                  color: _isTyping ? AppColors.border : null,
                  borderRadius: BorderRadius.circular(sw * 0.035),
                  boxShadow: _isTyping
                      ? []
                      : [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                ),
                child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Chat bubble with copy ─────────────────────────────────────────────────────

class _ChatBubble extends StatelessWidget {
  final _ChatMessage message;
  final VoidCallback onCopy;
  const _ChatBubble({required this.message, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[
            NanoLogo(size: 28, borderRadius: 14),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: GestureDetector(
              onLongPress: onCopy,
              child: Column(
                crossAxisAlignment:
                    isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.72,
                    ),
                    decoration: BoxDecoration(
                      gradient: isUser ? AppColors.primaryGradient : null,
                      color: isUser ? null : AppColors.card,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(18),
                        topRight: const Radius.circular(18),
                        bottomLeft: Radius.circular(isUser ? 18 : 4),
                        bottomRight: Radius.circular(isUser ? 4 : 18),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: isUser
                              ? AppColors.primary.withValues(alpha: 0.20)
                              : Colors.black.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                      border:
                          isUser ? null : Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isUser)
                          SelectableText(
                            message.text,
                            style: AppTextStyles.bodyLarge.copyWith(
                              color: Colors.white,
                              height: 1.5,
                            ),
                          )
                        else
                          MarkdownBody(
                            data: message.text,
                            selectable: true,
                            shrinkWrap: true,
                            fitContent: true,
                            styleSheet: MarkdownStyleSheet(
                              p: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.textPrimary,
                                height: 1.5,
                              ),
                              strong: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                height: 1.5,
                              ),
                              em: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.textPrimary,
                                fontStyle: FontStyle.italic,
                                height: 1.5,
                              ),
                              code: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.textPrimary,
                                backgroundColor: AppColors.border,
                                fontFamily: 'monospace',
                              ),
                              codeblockDecoration: BoxDecoration(
                                color: AppColors.border,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              blockquote: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.textSecondary,
                                height: 1.5,
                              ),
                              listBullet: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.textPrimary,
                                height: 1.5,
                              ),
                              h1: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 20,
                              ),
                              h2: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 18,
                              ),
                              h3: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        if (!isUser) ...[
                          const SizedBox(height: 6),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (message.time.isNotEmpty)
                                Text(message.time,
                                    style: AppTextStyles.caption.copyWith(
                                        color: AppColors.textTertiary)),
                              const Spacer(),
                              GestureDetector(
                                onTap: onCopy,
                                child: const Icon(Icons.copy_rounded,
                                    size: 14,
                                    color: AppColors.textTertiary),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (isUser && message.time.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(message.time, style: AppTextStyles.caption),
                  ],
                ],
              ),
            ),
          ),
          if (isUser) const SizedBox(width: 4),
        ],
      ),
    );
  }
}

// ── Sidebar ───────────────────────────────────────────────────────────────────

class _ChatSidebar extends StatefulWidget {
  final List<ChatSession> sessions;
  final bool isLoading;
  final String? activeSessionId;
  final VoidCallback onClose;
  final VoidCallback onNewChat;
  final ValueChanged<ChatSession> onSelect;
  final ValueChanged<ChatSession> onDelete;

  const _ChatSidebar({
    required this.sessions,
    required this.isLoading,
    required this.activeSessionId,
    required this.onClose,
    required this.onNewChat,
    required this.onSelect,
    required this.onDelete,
  });

  @override
  State<_ChatSidebar> createState() => _ChatSidebarState();
}

class _ChatSidebarState extends State<_ChatSidebar> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ChatSession> get _filtered {
    if (_query.isEmpty) return widget.sessions;
    return widget.sessions
        .where((s) =>
            s.title.toLowerCase().contains(_query.toLowerCase()) ||
            s.preview.toLowerCase().contains(_query.toLowerCase()))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    const groups = ['Today', 'Yesterday', 'This Week', 'Older'];
    final grouped = <String, List<ChatSession>>{};
    for (final s in filtered) {
      grouped.putIfAbsent(s.group, () => []).add(s);
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(right: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(
                children: [
                  Text('Chats', style: AppTextStyles.headlineMedium),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.edit_note_rounded,
                        color: AppColors.primary, size: 24),
                    tooltip: 'New Chat',
                    onPressed: widget.onNewChat,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        size: 20, color: AppColors.textSecondary),
                    onPressed: widget.onClose,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Container(
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.inputFill,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 10),
                    const Icon(Icons.search_rounded,
                        color: AppColors.textSecondary, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        style: AppTextStyles.bodySmall,
                        onChanged: (v) => setState(() => _query = v),
                        decoration: const InputDecoration(
                          hintText: 'Search chats\u2026',
                          border: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                        child: const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: Icon(Icons.close_rounded,
                              size: 16, color: AppColors.textSecondary),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: widget.isLoading
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : filtered.isEmpty
                      ? Center(
                          child: Text('No chats yet',
                              style: AppTextStyles.bodyMedium))
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                          children: [
                            for (final group in groups)
                              if (grouped[group] != null) ...[
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(8, 12, 8, 4),
                                  child: Text(group,
                                      style: AppTextStyles.labelMedium),
                                ),
                                ...grouped[group]!.map(
                                  (s) => _SidebarTile(
                                    session: s,
                                    isActive: s.id == widget.activeSessionId,
                                    onTap: () => widget.onSelect(s),
                                    onDelete: () => widget.onDelete(s),
                                  ),
                                ),
                              ],
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  final ChatSession session;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _SidebarTile({
    required this.session,
    required this.isActive,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key(session.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 2),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.delete_outline_rounded,
            color: AppColors.error, size: 20),
      ),
      confirmDismiss: (_) async {
        return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete chat?'),
            content: Text('"${session.title}" will be permanently deleted.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ?? false;
      },
      onDismissed: (_) => onDelete(),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        selected: isActive,
        selectedTileColor: AppColors.primary.withValues(alpha: 0.08),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        leading: const Icon(Icons.chat_bubble_outline_rounded,
            size: 16, color: AppColors.textSecondary),
        title: Text(
          session.title,
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textPrimary,
            fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          session.preview,
          style: AppTextStyles.bodySmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(session.displayTime, style: AppTextStyles.bodySmall),
        onTap: onTap,
      ),
    );
  }
}

// ── Quick action chip ─────────────────────────────────────────────────────────

class _QuickActionChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool isPrimary;

  const _QuickActionChip({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isPrimary = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          gradient: isPrimary ? AppColors.primaryGradient : null,
          color: isPrimary ? null : AppColors.card,
          borderRadius: BorderRadius.circular(20),
          border: isPrimary ? null : Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: isPrimary
                  ? AppColors.primary.withValues(alpha: 0.25)
                  : Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 14,
                color: isPrimary ? Colors.white : AppColors.textPrimary),
            const SizedBox(width: 5),
            Text(
              label,
              style: AppTextStyles.bodySmall.copyWith(
                color: isPrimary ? Colors.white : AppColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Typing indicator ──────────────────────────────────────────────────────────

class _TypingIndicator extends StatefulWidget {
  final String status;
  const _TypingIndicator({this.status = ''});

  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.3, end: 1.0).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          NanoLogo(size: 28, borderRadius: 14),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
              ),
              border: Border.all(color: AppColors.border),
            ),
            child: AnimatedBuilder(
              animation: _anim,
              builder: (_, child) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (i) {
                      final delay = i * 0.3;
                      final opacity = ((_anim.value + delay) % 1.0).clamp(0.3, 1.0);
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Opacity(
                          opacity: opacity,
                          child: Container(
                            width: 7, height: 7,
                            decoration: BoxDecoration(
                              color: AppColors.textSecondary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  if (widget.status.isNotEmpty) ...
                    [
                      const SizedBox(height: 6),
                      Text(
                        widget.status,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.textTertiary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Model ─────────────────────────────────────────────────────────────────────

class _ChatMessage {
  final String text;
  final bool isUser;
  final String time;
  const _ChatMessage(
      {required this.text, required this.isUser, required this.time});
}
