import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/models/chat.dart';
import 'package:flutter_marketplace_template/models/chat_read_tracker.dart';
import 'package:flutter_marketplace_template/models/message.dart';
import 'package:flutter_marketplace_template/widgets/koteka_message_read_status.dart';
import 'package:flutter_marketplace_template/services/chat_service.dart';
import 'package:flutter_marketplace_template/services/user_service.dart';
import 'package:flutter_marketplace_template/services/koteka_polling_stream.dart';
import 'package:flutter_marketplace_template/view_models/chat_view_model.dart';
import 'package:flutter_marketplace_template/view_models/chats_list_view_model.dart';

class FakeUserService implements IUserService {
  String? current = 'buyer';

  @override
  String? getCurrentUserId() => current;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeChatService implements IChatService {
  final List<Completer<int>> counts = [];
  Set<String> marked = {};
  String? markedUser;

  @override
  Future<int> fetchUnreadMessagesCount({required String userId}) {
    final completion = Completer<int>();
    counts.add(completion);
    return completion.future;
  }

  @override
  Future<Set<String>> markMessagesRead({
    required String chatId,
    required String userId,
    required List<String> messageIds,
  }) async {
    marked = messageIds.toSet();
    markedUser = userId;
    return marked;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Message msg(String id, String sender, {String chat = 'chat', bool read = false}) =>
    Message.fromJson({
      'id': id, 'conversation_id': chat, 'sender_id': sender,
      'text': 'Test', 'created_at': '2026-12-26T12:00:00Z',
      if (read) 'read_at': '2026-12-26T12:01:00Z',
    });

void main() {
  test('conversation read label is shown only to the actual recipient', () {
    final chat = Chat(id: 'chat', buyerId: 'buyer', sellerId: 'seller',
        createdAt: DateTime(2026, 12, 26), unreadMessagesCount: 0,
        lastMessageSenderId: 'seller', lastMessageId: 'm',
        lastMessageReadAt: DateTime(2026, 12, 26, 12));
    expect(chat.isLastMessageReadFor('buyer'), isTrue);
    expect(chat.isLastMessageReadFor('seller'), isFalse);
    expect(chat.isLastMessageReadFor('outsider'), isFalse);
    expect(chat.isLastMessageReadFor(null), isFalse);

    chat.lastMessageReadAt = null;
    chat.unreadMessagesCount = 1;
    expect(chat.isLastMessageReadFor('buyer'), isFalse);
    expect(chat.isUnreadFor('buyer'), isTrue);
    chat.unreadMessagesCount = 0; // seller's own view
    expect(chat.isUnreadFor('seller'), isFalse);

    chat.lastMessageReadAt = DateTime(2026, 12, 26, 12);
    chat.unreadMessagesCount = 1; // another received message is unread
    expect(chat.isLastMessageReadFor('buyer'), isFalse);
    expect(chat.isUnreadFor('buyer'), isTrue);

    // Reverse the direction: the new receiver is the seller.
    chat.lastMessageSenderId = 'buyer';
    chat.unreadMessagesCount = 0;
    expect(chat.isLastMessageReadFor('seller'), isTrue);
    expect(chat.isLastMessageReadFor('buyer'), isFalse);
  });

  testWidgets('received message moves from Non lu to Lu, sender stays Envoyé',
      (tester) async {
    Future<void> render(String? userId, bool read, {String sender = 'seller'}) {
      return tester.pumpWidget(MaterialApp(
        home: Scaffold(body: KotekaMessageReadStatus(
          message: msg('receipt', sender, read: read),
          currentUserId: userId,
        )),
      ));
    }

    await render('buyer', false);
    expect(find.text('Non lu'), findsOneWidget);
    expect(find.text('Lu'), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);

    await render('buyer', true);
    expect(find.text('Non lu'), findsNothing);
    expect(find.text('Lu'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);

    for (final read in [false, true]) {
      await render('seller', read);
      expect(find.text('Lu'), findsNothing);
      expect(find.text('Non lu'), findsNothing);
      expect(find.byIcon(Icons.check_circle_outline), findsNothing);
      expect(find.byIcon(Icons.done), findsOneWidget);
      expect(find.byTooltip('Envoyé'), findsOneWidget);
    }

    await render(null, true);
    expect(find.text('Lu'), findsNothing);
    await render('buyer', true, sender: '');
    expect(find.text('Lu'), findsNothing);
  });

  test('only received, loaded, unread messages of the open chat are marked', () async {
    final tracker = ChatReadTracker();
    final messages = [
      msg('new', 'seller'), msg('old', 'seller', read: true),
      msg('mine', 'buyer'), msg('other', 'seller', chat: 'other'),
      msg('archived', ''),
    ];
    final confirmed = await tracker.markDisplayed(
      messages: messages, chatId: 'chat', userId: 'buyer',
      save: (ids) async { expect(ids, ['new']); return ids.toSet(); },
    );
    expect(confirmed, {'new'});
    expect(tracker.isConfirmed('new'), isTrue);
    expect(tracker.pending(messages: messages, chatId: 'chat', userId: 'buyer'), isEmpty);
  });

  test('failed or unconfirmed writes remain unread and are retried', () async {
    final tracker = ChatReadTracker();
    final messages = [msg('a', 'seller'), msg('b', 'seller')];
    Future<Set<String>> run(Future<Set<String>> Function(List<String>) save) =>
        tracker.markDisplayed(messages: messages, chatId: 'chat',
          userId: 'buyer', save: save);

    await expectLater(run((_) async => throw StateError('offline')), throwsStateError);
    expect(tracker.isSaving, isFalse);
    expect(await run((_) async => {'a'}), {'a'});
    expect(tracker.isConfirmed('b'), isFalse);
    expect(await run((ids) async { expect(ids, ['b']); return {'b'}; }), {'b'});
  });

  test('simultaneous refreshes do not mark a message twice', () async {
    final tracker = ChatReadTracker();
    final messages = [msg('a', 'seller')];
    final pending = Completer<Set<String>>();
    final first = tracker.markDisplayed(messages: messages, chatId: 'chat',
        userId: 'buyer', save: (_) => pending.future);
    final second = await tracker.markDisplayed(messages: messages, chatId: 'chat',
        userId: 'buyer', save: (_) async => throw StateError('duplicate'));
    expect(second, isEmpty);
    pending.complete({'a'});
    expect(await first, {'a'});
  });

  test('conversation marker is false when all messages are read', () {
    final chat = Chat(id: 'chat', buyerId: 'buyer', sellerId: 'seller',
        createdAt: DateTime(2026, 12, 26), unreadMessagesCount: 1,
        lastMessageSenderId: 'buyer', lastMessageId: 'm');
    expect(chat.isUnreadFor('buyer'), isTrue);
    expect(chat.isUnreadFor('outsider'), isFalse);
    chat.unreadMessagesCount = 0;
    expect(chat.isUnreadFor('buyer'), isFalse);
  });

  test('read refresh clears the badge without restoring a stale count', () async {
    final service = FakeChatService();
    final user = FakeUserService();
    final vm = ChatsListViewModel(service, user);

    final initial = vm.refreshUnreadMessagesCount();
    service.counts[0].complete(2);
    await initial;
    expect(vm.unreadMessagesCount, 2);

    final stale = vm.refreshUnreadMessagesCount();
    final afterRead = vm.refreshUnreadMessagesCount();
    service.counts[1].complete(2);
    await Future<void>.delayed(Duration.zero);
    service.counts[2].complete(0);
    await Future.wait([stale, afterRead]);
    expect(vm.unreadMessagesCount, 0);

    final failure = vm.refreshUnreadMessagesCount();
    service.counts[3].completeError(StateError('offline'));
    await failure;
    expect(vm.unreadMessagesCount, 0);
    vm.dispose();
  });

  test('switching accounts refreshes the correct user and blocks stale read receipts', () async {
    final service = FakeChatService();
    final user = FakeUserService();
    final vm = ChatViewModel(user, service)..setChatId('chat');
    user.current = 'seller';
    expect(await vm.markDisplayedMessagesRead(chatId: 'chat',
        userId: 'buyer', messageIds: ['a']), isEmpty);
    vm.setChatId('chat2');
    expect(vm.userId, 'seller');
    expect(await vm.markDisplayedMessagesRead(chatId: 'chat2',
        userId: 'seller', messageIds: ['b']), {'b'});
    expect(service.markedUser, 'seller');
    vm.dispose();
  });

  test('polling delivers fresh snapshots and stops upon cancellation', () async {
    var calls = 0;
    final values = await kotekaPollingStream(
      () async => ++calls, interval: const Duration(milliseconds: 10),
    ).take(2).toList();
    expect(values, [1, 2]);
    final after = calls;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(calls, after);
  });
}
