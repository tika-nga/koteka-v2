import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/widgets/annonce_photo_slots.dart';

void main() {
  testWidgets('three numbered free places appear before selection', (tester) async {
    var addCalls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AnnoncePhotoSlots(
          photoPaths: const [],
          isPicking: false,
          onAdd: () => addCalls++,
          onRemove: (_) {},
        ),
      ),
    ));
    expect(find.text('3 photos gratuites par annonce'), findsOneWidget);
    expect(find.text('0/3 photos ajoutées'), findsOneWidget);
    for (var i = 1; i <= 3; i++) {
      expect(find.text('Photo $i'), findsOneWidget);
      expect(find.byKey(ValueKey('annonce-photo-slot-$i')), findsOneWidget);
    }
    expect(find.text('Principale'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('annonce-photo-slot-2')));
    expect(addCalls, 0);
    await tester.tap(find.byKey(const ValueKey('annonce-photo-slot-1')));
    expect(addCalls, 1);
  });

  testWidgets('filled places keep their numbers and the next place is enabled',
      (tester) async {
    var addCalls = 0;
    int? removed;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AnnoncePhotoSlots(
          photoPaths: const ['/nonexistent/1.jpg', '/nonexistent/2.jpg'],
          isPicking: false,
          onAdd: () => addCalls++,
          onRemove: (index) => removed = index,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('2/3 photos ajoutées'), findsOneWidget);
    for (var i = 1; i <= 3; i++) {
      expect(find.text('Photo $i'), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('annonce-photo-slot-3')));
    expect(addCalls, 1);
    await tester.tap(find.byTooltip('Retirer la photo 2'));
    expect(removed, 1);
  });

  testWidgets('three photos fill all places without a fourth', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AnnoncePhotoSlots(
          photoPaths: const [
            '/nonexistent/1.jpg',
            '/nonexistent/2.jpg',
            '/nonexistent/3.jpg',
          ],
          isPicking: false,
          onAdd: () {},
          onRemove: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('3/3 photos ajoutées'), findsOneWidget);
    expect(find.text('Photo 4'), findsNothing);
    expect(find.byIcon(Icons.add_photo_alternate_outlined), findsNothing);
  });
}
