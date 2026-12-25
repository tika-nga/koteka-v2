import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/widgets/koteka_relay_dashboard.dart';

void main() {
  testWidgets('empty admin proposal does not claim transactions', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: KotekaRelayDashboard(reservations: [])),
    );
    expect(find.text('Aucune réservation'), findsOneWidget);
    expect(find.text('Clôturer la remise'), findsNothing);
  });

  testWidgets('show only actions eligible for the reservation status', (tester) async {
    final actions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: KotekaRelayDashboard(
          reservations: const [
            KotekaRelayReservationSummary(
              id: 'a',
              listingId: 1,
              priceCdf: 20000,
              status: KotekaRelayReservationStatus.accepted,
            ),
            KotekaRelayReservationSummary(
              id: 'b',
              listingId: 2,
              priceCdf: 50000,
              status: KotekaRelayReservationStatus.scheduled,
              buyerConfirmed: true,
            ),
            KotekaRelayReservationSummary(
              id: 'c',
              listingId: 3,
              priceCdf: 60000,
              status: KotekaRelayReservationStatus.scheduled,
              buyerConfirmed: true,
              sellerConfirmed: true,
            ),
          ],
          onSchedule: (r) => actions.add('schedule:${r.id}'),
          onComplete: (r) => actions.add('complete:${r.id}'),
        ),
      ),
    );
    expect(find.text('Programmer le rendez-vous'), findsOneWidget);
    expect(find.text('Clôturer la remise'), findsOneWidget);
    expect(find.text('Confirmations de remise : 1/2'), findsOneWidget);
    expect(find.text('Confirmations de remise : 2/2'), findsOneWidget);
    expect(actions, isEmpty);
    await tester.tap(find.text('Programmer le rendez-vous'));
    await tester.ensureVisible(find.text('Clôturer la remise'));
    await tester.tap(find.text('Clôturer la remise'));
    expect(actions, ['schedule:a', 'complete:c']);
  });
}
