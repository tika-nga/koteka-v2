import 'dart:async';
import 'package:flutter/material.dart';

import 'package:flutter_marketplace_template/models/chat.dart';
import 'package:flutter_marketplace_template/services/chat_service.dart';
import 'package:flutter_marketplace_template/services/fetch_response.dart';
import 'package:flutter_marketplace_template/services/user_service.dart';

class ChatsListViewModel extends ChangeNotifier {
  final IChatService _chatService;
  final IUserService _userService;

  String? _userId;
  bool _isLoading = false;
  String? _error;

  int _unreadMessagesCount = 0;
  bool _disposed = false;
  bool _counterRequested = false;
  Completer<void>? _counterRefresh;

  final Map<String, (DateTime?, String?)>
      _chatIdlastReadAt = {};

  final Map<String, String>
      _chatIdChatParticipantName = {};

  ChatsListViewModel(
    this._chatService,
    this._userService,
  );

  bool get isLoading => _isLoading;

  String? get error => _error;

  String? get userId => _userId;

  int get unreadMessagesCount => _userService.getCurrentUserId() == _userId
      ? _unreadMessagesCount : 0;

  Map<String, (DateTime?, String?)>
      get chatIdlastReadAt =>
          _chatIdlastReadAt;

  Map<String, String>
      get chatIdChatParticipantName =>
          _chatIdChatParticipantName;

  void _loadUser() {
    final current = _userService.getCurrentUserId();
    if (current != _userId) {
      _userId = current;
      _unreadMessagesCount = 0;
      _chatIdlastReadAt.clear();
      _chatIdChatParticipantName.clear();
    }
  }

  Future<bool> _checkUserId() async {
    _loadUser();

    if (_userId == null ||
        _userId!.isEmpty) {
      _error =
          'Utilisateur non connecté';

      _unreadMessagesCount = 0;

      return false;
    }

    return true;
  }

  // =========================================================
  // CHARGER LE NOMBRE TOTAL DE MESSAGES NON LUS
  // =========================================================

  Future<void> refreshUnreadMessagesCount() {
    if (_disposed) return Future.value();
    final previousUser = _userId;
    _loadUser();
    if (previousUser != _userId) notifyListeners();
    _counterRequested = true;
    final active = _counterRefresh;
    if (active != null) return active.future;
    final completion = Completer<void>();
    _counterRefresh = completion;
    unawaited(_drainCounterRefresh(completion));
    return completion.future;
  }

  Future<void> _drainCounterRefresh(Completer<void> completion) async {
    try {
      while (_counterRequested && !_disposed) {
        _counterRequested = false;
        _loadUser();
        final userId = _userId;
        if (userId == null || userId.isEmpty) continue;
        try {
          final count = await _chatService.fetchUnreadMessagesCount(userId: userId);
          // A read receipt or account change requested during the fetch
          // invalidates this result; fetch again instead of restoring an old badge.
          if (!_disposed &&
              !_counterRequested &&
              _userId == userId &&
              _userService.getCurrentUserId() == userId &&
              _unreadMessagesCount != count) {
            _unreadMessagesCount = count;
            notifyListeners();
          }
        } catch (_) {
          // A temporary network error must not falsely show zero unread.
        }
      }
    } finally {
      _counterRefresh = null;
      completion.complete();
    }
  }

  // =========================================================
  // ENTRER DANS LA LISTE DES CONVERSATIONS
  // =========================================================

  Future<void> enterChatsList() async {
    if (!await _checkUserId()) {
      notifyListeners();
      return;
    }

    final userId = _userId!;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response =
          await _chatService
              .fetchLastReadTimestampsForUser(
        userId: userId,
      );
      if (_disposed || _userService.getCurrentUserId() != userId) return;

      if (response
          is FetchOneSuccess<
              Map<
                  String,
                  (DateTime?, String?)>>) {
        _chatIdlastReadAt
          ..clear()
          ..addAll(response.item);
      }

      final participants =
          await _chatService
              .fetchChatParticipantsIdForUser(
        userId: userId,
      );
      if (_disposed || _userService.getCurrentUserId() != userId) return;

      if (participants
          is FetchOneSuccess<
              Map<String, String>>) {
        _chatIdChatParticipantName
            .clear();

        for (final entry
            in participants.item.entries) {
          _chatIdChatParticipantName[
              entry.key] = 'Utilisateur';
        }
      }

      await refreshUnreadMessagesCount();
    } catch (e) {
      _error =
          'Impossible de charger les conversations : $e';
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  // =========================================================
  // NOMS DES PARTICIPANTS
  // =========================================================

  Future<void>
      fetchChatsParticipantNames() async {
    if (!await _checkUserId()) {
      return;
    }

    final response =
        await _chatService
            .fetchChatParticipantsIdForUser(
      userId: _userId!,
    );

    if (response
        is FetchOneSuccess<
            Map<String, String>>) {
      _chatIdChatParticipantName.clear();

      for (final entry
          in response.item.entries) {
        _chatIdChatParticipantName[
            entry.key] = 'Utilisateur';
      }

      notifyListeners();
    }
  }

  Future<void> checkChatName({
    required String chatId,
  }) async {
    if (_chatIdChatParticipantName
        .containsKey(chatId)) {
      return;
    }

    if (!await _checkUserId()) {
      return;
    }

    final response =
        await _chatService
            .fetchChatParticipantId(
      chatId: chatId,
      userId: _userId!,
    );

    if (response
        is FetchOneSuccess<String>) {
      _chatIdChatParticipantName[
          chatId] = 'Utilisateur';

      notifyListeners();
    }
  }

  // =========================================================
  // TEMPS RÉEL DES CONVERSATIONS
  // =========================================================

  Stream<List<Chat>>
      subscribeChatsUpdates() {
    _loadUser();

    if (_userId == null ||
        _userId!.isEmpty) {
      return Stream.value([]);
    }

    return _chatService
        .subscribeToChatsUpdates(
      const [],
    );
  }

  // =========================================================
  // MARQUER UNE CONVERSATION COMME LUE
  // =========================================================

  void markChatAsRead({
    required String chatId,
    required DateTime lastReadAt,
    String? lastMessageId,
  }) {
    _chatIdlastReadAt[chatId] = (
      lastReadAt,
      lastMessageId,
    );

    notifyListeners();

    refreshUnreadMessagesCount();
  }

  void updateChatReadState({
    required String chatId,
    required DateTime timestamp,
    String? lastMessageId,
  }) {
    _chatIdlastReadAt[chatId] = (
      timestamp,
      lastMessageId,
    );

    notifyListeners();

    refreshUnreadMessagesCount();
  }
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

}
