import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/models/koteka_purchase.dart';
import 'package:flutter_marketplace_template/widgets/koteka_purchase_entry.dart';

const _cashRelay = KotekaPurchaseOption(
  handoff: KotekaHandoff.relay,
  settlement: KotekaSettlement.cashAtRelay,
);
const _orangeRelay = KotekaPurchaseOption(
  handoff: KotekaHandoff.relay,
  settlement: KotekaSettlement.orangeMoney,
);
const _mpesaDelivery = KotekaPurchaseOption(
  handoff: KotekaHandoff.delivery,
  settlement: KotekaSettlement.mpesa,
);
const _airtelDirect = KotekaPurchaseOption(
  handoff: KotekaHandoff.directMeeting,
  settlement: KotekaSettlement.airtelMoney,
);
const _cashDelivery = KotekaPurchaseOption(
  handoff: KotekaHandoff.delivery,
  settlement: KotekaSettlement.cashAtRelay,
);
const _cashDirect = KotekaPurchaseOption(
  handoff: KotekaHandoff.directMeeting,
  settlement: KotekaSettlement.cashAtRelay,
);

Widget _screen({
  required List<KotekaPurchaseOption> options,
  ValueChanged<KotekaPurchaseIntent>? onRequest,
  int listingId = 12,
}) =>
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            KotekaPurchaseEntry(
              key: const ValueKey('purchase'),
              listingId: listingId,
              availableOptions: options,
              onRequest: onRequest,
            ),
          ],
        ),
      ),
    );

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('cash is allowed only at the pilot relay', () {
    expect(
      compatibleKotekaOptions([
        _cashRelay,
        _orangeRelay,
        _mpesaDelivery,
        _airtelDirect,
        _cashDelivery,
        _cashDirect,
      ]),
      [_cashRelay, _orangeRelay, _mpesaDelivery, _airtelDirect],
    );
  });

  testWidgets('no configured options or handler leaves no visible space',
      (tester) async {
    await tester.pumpWidget(_screen(options: [_cashRelay]));
    expect(tester.getSize(find.byKey(const ValueKey('purchase'))).height, 0);
    expect(find.text('Acheter avec Koteka'), findsNothing);

    await tester.pumpWidget(
      _screen(options: [_cashDelivery], onRequest: (_) {}),
    );
    expect(tester.getSize(find.byKey(const ValueKey('purchase'))).height, 0);

    await tester.pumpWidget(
      _screen(options: [_cashRelay], onRequest: (_) {}, listingId: 0),
    );
    expect(find.text('Acheter avec Koteka'), findsNothing);
  });

  testWidgets('cash relay passes only an explicitly confirmed intention',
      (tester) async {
    final intents = <KotekaPurchaseIntent>[];
    await tester.pumpWidget(
      _screen(
        options: [_cashRelay, _orangeRelay, _mpesaDelivery, _airtelDirect],
        onRequest: intents.add,
      ),
    );
    await _tap(tester, 'Acheter avec Koteka');
    expect(intents, isEmpty);
    expect(
      tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continuer'),
      ).onPressed,
      isNull,
    );
    await _tap(tester, 'Retrait au point relais Koteka');
    await _tap(tester, 'Espèces au point relais');
    expect(intents, isEmpty);
    await _tap(tester, 'Continuer');
    expect(intents, hasLength(1));
    expect(intents.single.listingId, 12);
    expect(intents.single.option, _cashRelay);
  });

  testWidgets('changing delivery method clears the payment selection',
      (tester) async {
    final intents = <KotekaPurchaseIntent>[];
    await tester.pumpWidget(
      _screen(
        options: [_cashRelay, _mpesaDelivery, _airtelDirect, _cashDelivery],
        onRequest: intents.add,
      ),
    );
    await _tap(tester, 'Acheter avec Koteka');
    const addressHint =
        'Adresse communiquée après confirmation du retrait au relais.';
    expect(find.text(addressHint), findsNothing);
    await _tap(tester, 'Retrait au point relais Koteka');
    expect(find.text(addressHint), findsOneWidget);
    await _tap(tester, 'Espèces au point relais');
    await _tap(tester, 'Livraison à domicile');
    expect(find.text(addressHint), findsNothing);
    expect(find.text('Espèces au point relais'), findsNothing);
    expect(
      tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continuer'),
      ).onPressed,
      isNull,
    );
    await _tap(tester, 'M-Pesa');
    await _tap(tester, 'Continuer');
    expect(intents.single.option, _mpesaDelivery);
  });

  testWidgets('closing the options without continuing does not request anything',
      (tester) async {
    final intents = <KotekaPurchaseIntent>[];
    await tester.pumpWidget(
      _screen(options: [_cashRelay], onRequest: intents.add),
    );
    await _tap(tester, 'Acheter avec Koteka');
    await _tap(tester, 'Retrait au point relais Koteka');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(intents, isEmpty);
  });
}
