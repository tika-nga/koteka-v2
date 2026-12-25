import 'package:flutter/material.dart';
import 'package:flutter_marketplace_template/models/annonce.dart';
import 'package:flutter_marketplace_template/models/koteka_promotion.dart';
import 'package:flutter_marketplace_template/widgets/koteka_promotion_offer.dart';
import 'package:flutter_test/flutter_test.dart';

final _start = DateTime.utc(2027, 1, 1);
final _end = _start.add(const Duration(days: kotekaPromotionDays));

Annonce _listing({
  bool active = true,
  bool promoted = true,
  DateTime? start,
  DateTime? end,
  DateTime? listingExpiry,
}) =>
    Annonce(
      id: 1,
      title: 'Annonce test',
      price: 20000,
      city: 'Kinshasa',
      district: '',
      description: '',
      family: '',
      category: '',
      imageUrl: '',
      isActive: active,
      promotionActive: promoted,
      promotionStartedAt: start,
      promotionExpiresAt: end,
      expiresAt: listingExpiry,
    );

void main() {
  test('the planned offer is 10000 CDF for 30 days and is off by default', () {
    expect(kotekaPromotionTargetPriceCdf, 10000);
    expect(kotekaPromotionDays, 30);
    expect(
      isKotekaPromotionVisible(_listing(start: _start, end: _end), now: _start),
      isFalse,
    );
  });

  test('visibility requires an active listing and valid promotion dates', () {
    bool visible(Annonce listing, DateTime now) =>
        isKotekaPromotionVisible(listing, now: now, enabled: true);

    final valid = _listing(start: _start, end: _end);
    expect(visible(valid, _start.subtract(const Duration(seconds: 1))), isFalse);
    expect(visible(valid, _start), isTrue);
    expect(visible(valid, _end.subtract(const Duration(seconds: 1))), isTrue);
    expect(visible(valid, _end), isFalse);
    expect(visible(_listing(start: _start), _start), isFalse);
    expect(visible(_listing(end: _end), _start), isFalse);
    expect(visible(_listing(start: _start, end: _start), _start), isFalse);
    expect(
      visible(_listing(active: false, start: _start, end: _end), _start),
      isFalse,
    );
    expect(
      visible(_listing(promoted: false, start: _start, end: _end), _start),
      isFalse,
    );
    expect(
      visible(
        _listing(start: _start, end: _end, listingExpiry: _start),
        _start,
      ),
      isFalse,
    );
  });

  test('promote at most two matches while keeping the remaining order', () {
    final filtered = [1, 2, 3, 4, 5, 6, 7];
    final result = prioritizeSponsoredResults(
      filtered,
      isSponsored: (id) => const {3, 5, 7}.contains(id),
    );
    expect(result, [3, 5, 1, 2, 4, 6, 7]);
    expect(filtered, [1, 2, 3, 4, 5, 6, 7]);
    expect(prioritizeSponsoredResults<int>([], isSponsored: (_) => true), []);
  });

  testWidgets('hide the offer without a payment handler or price', (tester) async {
    const key = ValueKey('offer');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              KotekaPromotionOffer(key: key, onPurchaseRequested: null),
              Text('Publier l’annonce'),
            ],
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byKey(key)).height, 0);
    expect(find.text('Publier l’annonce'), findsOneWidget);
    expect(find.text('Mettre mon annonce en avant'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              KotekaPromotionOffer(key: key, onPurchaseRequested: () {}),
            ],
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byKey(key)).height, 0);
  });

  testWidgets('available offer displays the price and asks before purchase',
      (tester) async {
    var requests = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: KotekaPromotionOffer(
            formattedPrice: '10 000 FC',
            onPurchaseRequested: () => requests++,
          ),
        ),
      ),
    );
    expect(find.text('10 000 FC • 30 jours'), findsOneWidget);
    expect(find.text('Vous pouvez aussi publier gratuitement.'), findsOneWidget);
    expect(requests, 0);
    await tester.tap(find.text('Mettre mon annonce en avant'));
    expect(requests, 1);
  });
}
