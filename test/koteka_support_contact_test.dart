import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/widgets/koteka_support_contact.dart';

void main() {
  test('the support URI opens mail with a subject', () {
    final uri = supportMailUri(' support@example.invalid ')!;
    expect(uri.scheme, 'mailto');
    expect(uri.path, 'support@example.invalid');
    expect(uri.queryParameters['subject'], 'Assistance Koteka');
  });

  test('empty, invalid or injected addresses are ignored', () {
    for (final value in ['', 'not-an-email', 'a@b.fr?bcc=x@y.fr', 'a@b.fr\nx@y.fr']) {
      expect(supportMailUri(value), isNull);
    }
  });

  testWidgets('contact is hidden without configuration', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: KotekaSupportContact(supportEmail: '')),
    ));
    expect(find.text('Contacter Koteka par e-mail'), findsNothing);
  });

  testWidgets('contact opens the correct mail URI and retains a copy option',
      (tester) async {
    Uri? opened;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: KotekaSupportContact(
          supportEmail: 'support@example.invalid',
          openMail: (uri) async {
            opened = uri;
            return false;
          },
        ),
      ),
    ));
    expect(find.text('support@example.invalid'), findsOneWidget);
    expect(find.text('Copier l’adresse'), findsOneWidget);
    await tester.tap(find.text('Contacter Koteka par e-mail'));
    await tester.pumpAndSettle();
    expect(opened?.path, 'support@example.invalid');
    expect(find.textContaining('Impossible d’ouvrir la messagerie'), findsOneWidget);
  });
}
