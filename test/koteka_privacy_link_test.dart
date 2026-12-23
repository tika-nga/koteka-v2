import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/widgets/koteka_privacy_link.dart';

void main() {
  test('public policy and deletion URLs use the same HTTPS host', () {
    expect(kotekaPrivacyUri.scheme, 'https');
    expect(kotekaDeletionUri.host, kotekaPrivacyUri.host);
    expect(kotekaPrivacyUri.fragment, 'confidentialite');
    expect(kotekaDeletionUri.fragment, 'suppression');
  });

  testWidgets('opens policy and deletion pages, with copy fallback', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: KotekaPrivacyLink(openPage: (uri) async {
        opened.add(uri);
        return uri == kotekaPrivacyUri;
      })),
    ));
    await tester.tap(find.text('Politique de confidentialité complète'));
    await tester.pumpAndSettle();
    expect(opened.single, kotekaPrivacyUri);
    await tester.tap(find.text('Suppression de compte en ligne'));
    await tester.pumpAndSettle();
    expect(opened.last, kotekaDeletionUri);
    expect(find.textContaining('Impossible d’ouvrir le navigateur'), findsOneWidget);
    expect(find.text('Copier le lien'), findsOneWidget);
  });
}
