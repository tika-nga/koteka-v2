import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/widgets/koteka_ad_slot.dart';

const _topKey = ValueKey('homeTop');
const _feedKey = ValueKey('homeFeed');
const _detailKey = ValueKey('listingDetail');

Widget _screen() => const MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            KotekaAdSlot(key: _topKey, placement: KotekaAdPlacement.homeTop),
            KotekaAdSlot(key: _feedKey, placement: KotekaAdPlacement.homeFeed),
            KotekaAdSlot(
              key: _detailKey,
              placement: KotekaAdPlacement.listingDetail,
              outerPadding: EdgeInsets.all(16),
            ),
          ],
        ),
      ),
    );

void _expectHidden(WidgetTester tester, Key key) {
  expect(tester.getSize(find.byKey(key)).height, 0);
}

void main() {
  testWidgets('no scope leaves all placements collapsed', (tester) async {
    await tester.pumpWidget(_screen());
    _expectHidden(tester, _topKey);
    _expectHidden(tester, _feedKey);
    _expectHidden(tester, _detailKey);
    expect(find.text('Publicité'), findsNothing);
  });

  testWidgets('default scope leaves all placements collapsed', (tester) async {
    await tester.pumpWidget(KotekaAdvertisingScope(child: _screen()));
    _expectHidden(tester, _topKey);
    _expectHidden(tester, _feedKey);
    _expectHidden(tester, _detailKey);
    expect(find.text('Publicité'), findsNothing);
  });

  testWidgets('enabled placement without creative remains collapsed',
      (tester) async {
    await tester.pumpWidget(
      KotekaAdvertisingScope(
        enabledPlacements: const {KotekaAdPlacement.listingDetail},
        child: _screen(),
      ),
    );
    _expectHidden(tester, _detailKey);
    expect(find.text('Publicité'), findsNothing);
  });

  testWidgets('only configured active campaign is displayed and labelled',
      (tester) async {
    var disabledBuilds = 0;
    await tester.pumpWidget(
      KotekaAdvertisingScope(
        enabledPlacements: const {KotekaAdPlacement.homeTop},
        creatives: {
          KotekaAdPlacement.homeTop: (_) => const Text('Campagne de test'),
          KotekaAdPlacement.homeFeed: (_) {
            disabledBuilds++;
            return const Text('Campagne inactive');
          },
        },
        child: _screen(),
      ),
    );
    expect(tester.getSize(find.byKey(_topKey)).height, greaterThan(0));
    expect(find.text('Publicité'), findsOneWidget);
    expect(find.text('Campagne de test'), findsOneWidget);
    expect(find.text('Campagne inactive'), findsNothing);
    expect(disabledBuilds, 0);
    _expectHidden(tester, _feedKey);
    _expectHidden(tester, _detailKey);

    await tester.pumpWidget(KotekaAdvertisingScope(child: _screen()));
    _expectHidden(tester, _topKey);
    expect(find.text('Publicité'), findsNothing);
  });

  test('feed shows at most one slot after six results', () {
    for (final total in [0, 1, 5, 6, 7, 12, 100]) {
      final slots = [
        for (var index = 0; index < total; index++)
          if (kotekaShouldInsertFeedAd(index: index, total: total)) index,
      ];
      expect(slots, total > 6 ? [5] : <int>[]);
    }
  });
}
