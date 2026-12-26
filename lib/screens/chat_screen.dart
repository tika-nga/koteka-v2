import 'dart:async';
import 'package:flutter/material.dart';
import '../models/conversation_access.dart';
import '../models/chat_read_tracker.dart';
import '../view_models/chats_list_view_model.dart';
import '../widgets/koteka_conversation_notice.dart';
import 'package:provider/provider.dart';

import 'package:flutter_marketplace_template/services/koteka_safety.dart';
import 'package:flutter_marketplace_template/models/message.dart';
import 'package:flutter_marketplace_template/view_models/chat_view_model.dart';

class ChatScreen extends StatefulWidget {
  final String chatId;

  // Conservés pour compatibilité avec les appels existants.
  final DateTime? chatDeletedAt;
  final String? lastReadMessageId;
  final bool hasUnreadMessages;

  const ChatScreen({
    super.key,
    required this.chatId,
    this.chatDeletedAt,
    this.lastReadMessageId,
    this.hasUnreadMessages = false,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final TextEditingController _messageController =
      TextEditingController();

  late ChatViewModel _chatVM;
  late ChatsListViewModel _chatsListVM;
  final _readTracker = ChatReadTracker();
  bool _readScheduled = false;
  bool _isForeground = true;
  late Stream<List<Message>> _messageUpdates;
  ConversationAccess _access = ConversationAccess.checking;
  Timer? _accessTimer;
  bool _refreshingAccess = false;
  bool _checkingSend = false;

  Future<void> _refreshAccess() async {
    if (_refreshingAccess || !mounted || _access == ConversationAccess.closed) return;
    _refreshingAccess = true;
    final access = await KotekaSafety.conversationAccess(widget.chatId);
    _refreshingAccess = false;
    if (!mounted || _access == ConversationAccess.closed) return;
    if (access != _access) {
      setState(() {
        _access = access;
        if (access == ConversationAccess.closed) {
          _messageUpdates = _chatVM.subscribeChatUpdates();
          _messageController.clear();
        }
      });
    }
    if (access == ConversationAccess.closed) _accessTimer?.cancel();
    if (access == ConversationAccess.open) _scheduleRead(_chatVM.messages);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed && _access != ConversationAccess.closed) {
      setState(() => _access = ConversationAccess.checking);
      unawaited(_refreshAccess());
    }
  }

  @override
  void initState() {
    super.initState();

    _chatVM = context.read<ChatViewModel>();
    _chatsListVM = context.read<ChatsListViewModel>();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _isForeground = lifecycle == null || lifecycle == AppLifecycleState.resumed;

    _chatVM.setChatId(widget.chatId);
    _chatVM.setChatDeletedAt(widget.chatDeletedAt);

    _messageUpdates = _chatVM.subscribeChatUpdates();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshAccess());
    _accessTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(_refreshAccess());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accessTimer?.cancel();
    _chatVM.exitChat();
    _messageController.dispose();

    super.dispose();
  }

  bool get _canMarkRead => mounted &&
      _isForeground &&
      _access == ConversationAccess.open &&
      ModalRoute.of(context)?.isCurrent == true;

  void _scheduleRead(List<Message> messages) {
    final userId = _chatVM.userId;
    if (!_canMarkRead || userId == null || _readScheduled ||
        _readTracker.isSaving ||
        _readTracker.pending(messages: messages, chatId: widget.chatId,
            userId: userId).isEmpty) {
      return;
    }
    _readScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _readScheduled = false;
      if (_canMarkRead && _chatVM.userId == userId) {
        unawaited(_markDisplayedMessages(messages, userId));
      }
    });
  }

  Future<void> _markDisplayedMessages(List<Message> messages, String userId) async {
    try {
      final confirmed = await _readTracker.markDisplayed(
        messages: messages,
        chatId: widget.chatId,
        userId: userId,
        save: (ids) => _chatVM.markDisplayedMessagesRead(
          chatId: widget.chatId, userId: userId, messageIds: ids,
        ),
      );
      // Refresh only after Supabase confirms the persisted read status.
      // Even if the route closed meanwhile, the account-wide badge must refresh.
      if (confirmed.isNotEmpty) {
        if (mounted) setState(() {});
        await _chatsListVM.refreshUnreadMessagesCount();
      }
    } catch (_) {
      // A network failure leaves messages unread; retry on the next refresh.
    }
  }

  Future<void> _sendMessage() async {
    if (_access != ConversationAccess.open || _checkingSend || _chatVM.isSending) return;
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    setState(() => _checkingSend = true);
    try {
      // Recheck immediately, even when the most recent periodic check was open.
      final access = await KotekaSafety.conversationAccess(widget.chatId);
      if (!mounted) return;
      if (_access == ConversationAccess.closed || access != ConversationAccess.open) {
        if (_access != ConversationAccess.closed) {
          setState(() {
            _access = access;
            if (access == ConversationAccess.closed) {
              _messageUpdates = _chatVM.subscribeChatUpdates();
              _messageController.clear();
            }
          });
        }
        if (_access == ConversationAccess.closed) _accessTimer?.cancel();
        return;
      }
      await _chatVM.sendMessage(text: text);
      if (!mounted) return;
      if (_chatVM.error == null) {
        if (_messageController.text.trim() == text) _messageController.clear();
        setState(() => _messageUpdates = _chatVM.subscribeChatUpdates());
      } else {
        unawaited(_refreshAccess());
      }
    } finally {
      if (mounted) setState(() => _checkingSend = false);
    }
  }

  Future<void> _safetyAction(String choice) async {
    try {
      final person = await KotekaSafety.conversationParticipant(widget.chatId);
      if (!mounted) return;
      if (person == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contact indisponible.')));
        return;
      }
      if (choice == 'block') {
        final blocked = await KotekaSafety.confirmBlock(context, person['id']!, person['label']!);
        if (blocked && mounted) Navigator.of(context).pop(true);
      } else {
        await KotekaSafety.showReport(context, target: person['id']!, kind: 'utilisateur');
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Action impossible. Réessayez.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatVM = context.watch<ChatViewModel>();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F7),

      appBar: AppBar(
        title: Text(_access == ConversationAccess.closed ? 'Compte désactivé' : 'Conversation'),
        actions: [
          if (_access == ConversationAccess.open) PopupMenuButton<String>(
            tooltip: 'Signalement et sécurité',
            onSelected: _safetyAction,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'report', child: Text('Signaler cet utilisateur')),
              PopupMenuItem(value: 'block', child: Text('Bloquer cet utilisateur')),
            ],
          ),
        ],
      ),

      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: StreamBuilder<List<Message>>(
                stream: _messageUpdates,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          'Impossible de charger les messages.\n'
                          '${snapshot.error}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator.adaptive(),
                    );
                  }

                  final messages = snapshot.data!;

                  chatVM.setMessages(messages);
                  _scheduleRead(messages);

                  if (messages.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _access == ConversationAccess.open
                            ? 'Aucun message pour le moment.\nEnvoyez le premier message.'
                            : 'Aucun message dans cette conversation.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            color: Color.fromRGBO(
                              16,
                              20,
                              94,
                              0.7,
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  final reversedMessages =
                      messages.reversed.toList();

                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 16,
                    ),
                    itemCount: reversedMessages.length,
                    itemBuilder: (context, index) {
                      final original = reversedMessages[index];
                      final message = original.readAt == null &&
                              _readTracker.isConfirmed(original.id)
                          ? original.copyWith(readAt: DateTime.now())
                          : original;

                      final isMine =
                          message.senderId ==
                              chatVM.userId;

                      if (isMine || message.senderId.isEmpty ||
                          _access == ConversationAccess.closed) {
                        return _MessageBubble(message: message, isMine: isMine);
                      }
                      return Row(children: [
                        Expanded(child: _MessageBubble(message: message, isMine: false)),
                        IconButton(
                          tooltip: 'Signaler ce message',
                          icon: const Icon(Icons.flag_outlined),
                          onPressed: () => KotekaSafety.showReport(context,
                            target: message.senderId, kind: 'message', messageId: message.id),
                        ),
                      ]);
                    },
                  );
                },
              ),
            ),

            if (chatVM.error != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                color: Colors.red.shade50,
                child: Text(
                  chatVM.error!,
                  style: TextStyle(
                    color: Colors.red.shade700,
                  ),
                ),
              ),

            if (_access != ConversationAccess.open)
              KotekaConversationNotice(access: _access)
            else
            Container(
              padding: const EdgeInsets.fromLTRB(
                12,
                8,
                12,
                12,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(
                    color: Color(0xFFE5E5E5),
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      enabled: !_checkingSend && !chatVM.isSending,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization:
                          TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText:
                            'Écrivez un message…',
                        filled: true,
                        fillColor:
                            const Color(0xFFF5F5F7),
                        contentPadding:
                            const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(24),
                          borderSide:
                              BorderSide.none,
                        ),
                      ),
                      onSubmitted: (_) {
                        if (!chatVM.isSending) {
                          _sendMessage();
                        }
                      },
                    ),
                  ),

                  const SizedBox(width: 8),

                  IconButton.filled(
                    onPressed:
                        chatVM.isSending || _checkingSend
                            ? null
                            : _sendMessage,
                    style: IconButton.styleFrom(
                      backgroundColor:
                          const Color.fromRGBO(
                        16,
                        20,
                        94,
                        1,
                      ),
                    ),
                    icon:
                        chatVM.isSending
                            ? const SizedBox(
                              width: 20,
                              height: 20,
                              child:
                                  CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                            : const Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                            ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final Message message;
  final bool isMine;

  const _MessageBubble({
    required this.message,
    required this.isMine,
  });

  @override
  Widget build(BuildContext context) {
    final time =
        '${message.createdAt.hour.toString().padLeft(2, '0')}:'
        '${message.createdAt.minute.toString().padLeft(2, '0')}';

    return Align(
      alignment:
          isMine
              ? Alignment.centerRight
              : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth:
              MediaQuery.of(context).size.width *
                  0.78,
        ),
        margin: const EdgeInsets.only(
          bottom: 8,
        ),
        padding: const EdgeInsets.fromLTRB(
          14,
          10,
          12,
          7,
        ),
        decoration: BoxDecoration(
          color:
              isMine
                  ? const Color.fromRGBO(
                    16,
                    20,
                    94,
                    1,
                  )
                  : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow:
              isMine
                  ? null
                  : const [
                    BoxShadow(
                      color: Color.fromRGBO(
                        0,
                        0,
                        0,
                        0.05,
                      ),
                      blurRadius: 4,
                    ),
                  ],
        ),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.end,
          children: [
            Align(
              alignment:
                  Alignment.centerLeft,
              child: Text(
                message.text,
                style: TextStyle(
                  fontSize: 16,
                  color:
                      isMine
                          ? Colors.white
                          : const Color.fromRGBO(
                            16,
                            20,
                            94,
                            1,
                          ),
                ),
              ),
            ),

            const SizedBox(height: 4),

            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  time,
                  style: TextStyle(
                    fontSize: 11,
                    color:
                        isMine
                            ? Colors.white70
                            : Colors.grey,
                  ),
                ),

                if (isMine) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: message.readAt != null ? 'Lu' : 'Envoyé',
                    child: Icon(
                      message.readAt != null ? Icons.done_all : Icons.done,
                      size: 15,
                      color: message.readAt != null
                          ? const Color(0xFF8EE6FF)
                          : Colors.white70,
                      semanticLabel: message.readAt != null ? 'Lu' : 'Envoyé',
                    ),
                  ),
                ] else if (message.senderId.isNotEmpty && message.readAt != null) ...[
                  const SizedBox(width: 4),
                  const Tooltip(
                    message: 'Lu',
                    child: Icon(Icons.check_circle_outline, size: 15,
                        color: Colors.green, semanticLabel: 'Lu'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

