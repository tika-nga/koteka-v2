import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/models/chat.dart';
import 'package:flutter_marketplace_template/models/conversation_access.dart';
import 'package:flutter_marketplace_template/models/message.dart';
import 'package:flutter_marketplace_template/widgets/koteka_conversation_notice.dart';
import 'package:flutter_marketplace_template/widgets/koteka_conversation_thumbnail.dart';

void main() {
  test('both surviving participants can send', () {
    final row = {'buyer_id': 'a', 'seller_id': 'b'};
    expect(ConversationAccess.fromRow(row, 'a'), ConversationAccess.open);
    expect(ConversationAccess.fromRow(row, 'b'), ConversationAccess.open);
    expect(ConversationAccess.fromRow(row, 'c'), ConversationAccess.unavailable);
    expect(ConversationAccess.fromRow(null, 'a'), ConversationAccess.unavailable);
  });

  test('deleted buyer or seller closes conversation', () {
    expect(ConversationAccess.fromRow({'buyer_id': null, 'seller_id': 'b'}, 'b'),
        ConversationAccess.closed);
    expect(ConversationAccess.fromRow({'buyer_id': 'a', 'seller_id': null}, 'a'),
        ConversationAccess.closed);
    expect(ConversationAccess.fromRow({'buyer_id': null, 'seller_id': null}, 'a'),
        ConversationAccess.unavailable);
  });

  test('archived history keeps message text and suppresses unread badge', () {
    final message = Message.fromJson({
      'id': 'm', 'conversation_id': 'c', 'sender_id': null, 'text': 'Bonjour',
    });
    expect(message.text, 'Bonjour');
    expect(message.senderId, '');
    final chat = Chat.fromJson({'id': 'c', 'buyer_id': 'a', 'seller_id': null});
    chat.lastMessageId = 'm';
    chat.lastMessageSenderId = 'b';
    expect(chat.isReadOnly, isTrue);
    expect(chat.isUnreadFor('a'), isFalse);
  });

  testWidgets('closed conversation notice has no sending control', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: KotekaConversationNotice(access: ConversationAccess.closed),
    )));
    expect(find.textContaining('Compte désactivé'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.byIcon(Icons.send_rounded), findsNothing);
  });
  testWidgets('disabled thumbnail is grey and not an advertisement link', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: KotekaConversationThumbnail(imageUrl: null, disabled: true),
    )));
    expect(find.byType(ColorFiltered), findsOneWidget);
    expect(find.byIcon(Icons.person_off_outlined), findsOneWidget);
    final thumbnail = find.byType(KotekaConversationThumbnail);
    expect(find.descendant(of: thumbnail, matching: find.byType(InkWell)), findsNothing);
    expect(find.descendant(of: thumbnail, matching: find.byType(GestureDetector)), findsNothing);
  });
}
