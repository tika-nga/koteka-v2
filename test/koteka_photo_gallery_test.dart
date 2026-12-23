import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/widgets/koteka_photo_gallery.dart';

void main() {
  testWidgets('gallery exposes three photos and navigation controls', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: KotekaPhotoGallery(
          local: true,
          sources: ['/nonexistent/1.jpg', '/nonexistent/2.jpg', '/nonexistent/3.jpg'],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('1/3'), findsOneWidget);
    await tester.tap(find.byTooltip('Photo suivante'));
    await tester.pumpAndSettle();
    expect(find.text('2/3'), findsOneWidget);
    await tester.tap(find.byTooltip('Photo suivante'));
    await tester.pumpAndSettle();
    expect(find.text('3/3'), findsOneWidget);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_right)).onPressed, isNull);
  });
}
