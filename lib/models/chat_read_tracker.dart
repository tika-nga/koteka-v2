import 'message.dart';

/// Tracks confirmed read receipts for one open conversation.
/// A failed request never marks the messages locally and can be retried.
class ChatReadTracker {
  final Set<String> _confirmed = {};
  bool _saving = false;

  bool get isSaving => _saving;
  bool isConfirmed(String messageId) => _confirmed.contains(messageId);

  Set<String> pending({
    required List<Message> messages,
    required String chatId,
    required String userId,
  }) => messages
      .where((m) =>
          m.chatId == chatId &&
          m.senderId.isNotEmpty &&
          m.senderId != userId &&
          m.readAt == null &&
          !_confirmed.contains(m.id))
      .map((m) => m.id)
      .toSet();

  Future<Set<String>> markDisplayed({
    required List<Message> messages,
    required String chatId,
    required String userId,
    required Future<Set<String>> Function(List<String>) save,
  }) async {
    if (_saving || userId.isEmpty) return {};
    final ids = pending(messages: messages, chatId: chatId, userId: userId);
    if (ids.isEmpty) return {};
    _saving = true;
    try {
      final result = (await save(ids.toList())).intersection(ids);
      _confirmed.addAll(result);
      return result;
    } finally {
      _saving = false;
    }
  }
}
