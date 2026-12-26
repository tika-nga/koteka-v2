import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/screens/koteka_relay_screen.dart';
import 'package:flutter_marketplace_template/services/koteka_relay_service.dart';

class FakeRelayApi implements KotekaRelayApi {
  bool enabled = true;
  DateTime? offered;
  DateTime? booked;
  int addressCalls = 0;
  @override String? get userId => 'buyer';
  @override Future<List<RelayRow>> points() async => enabled ? [
    {'id':'test-relay','label':'Relais fictif','commune':'Commune test','buyer_fee_cdf':3000,'seller_fee_cdf':3000,
      'calendar_enabled':true,'open_days':[1,2,3,4,5,6],'opens_at':'08:30:00','closes_at':'18:00:00'}
  ] : [];
  @override Future<List<DateTime>> slots(String relayId,DateTime day) async {
    offered=kinshasaSlot(day,10,30);
    return [offered!];
  }
  @override Future<List<RelayRow>> reservations({int offset=0}) async => [];
  @override Future<List<RelayRow>> notifications() async => [];
  @override Future<void> markNotification(String id) async {}
  @override Future<void> request(int listingId,String relayId,String key,DateTime slot,{required int buyerFee,required int sellerFee}) async {
    expect(buyerFee,3000);expect(sellerFee,3000);expect(listingId,42); expect(relayId,'test-relay'); booked=slot;
  }
  @override Future<void> action(String id,String action,{DateTime? slot}) async {}
  @override Future<RelayRow> address(String id) async {addressCalls++;return {'address':'Private test'};}
}
void main() {
  testWidgets('inactive calendar hides booking', (tester) async {
    final api=FakeRelayApi()..enabled=false;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:KotekaCashPickupEntry(listingId:42,api:api))));
    await tester.pumpAndSettle();
    expect(find.text('Réserver au point relais'),findsNothing);
  });
  testWidgets('buyer sees proposed slot and fee, submits only chosen slot', (tester) async {
    final api=FakeRelayApi();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:KotekaCashPickupEntry(listingId:42,api:api))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réserver au point relais')); await tester.pumpAndSettle();
    expect(find.textContaining('6 000 FC'),findsOneWidget);
    await tester.tap(find.text('Relais fictif · Commune test')); await tester.pumpAndSettle();
    expect(find.textContaining('Date proposée'),findsOneWidget);
    expect(find.text('Choisir une autre date'),findsOneWidget);
    await tester.tap(find.text('Continuer')); await tester.pumpAndSettle();
    expect(find.textContaining('Le vendeur doit confirmer'),findsOneWidget);
    await tester.tap(find.text('Envoyer la demande')); await tester.pumpAndSettle();
    expect(api.booked,api.offered);
    expect(api.addressCalls,0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
