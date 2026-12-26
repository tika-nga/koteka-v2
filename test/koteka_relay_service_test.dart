import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/services/koteka_relay_service.dart';

void main() {
  test('request key is a UUID v4', () {
    final key = newRelayRequestKey();
    expect(key, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(newRelayRequestKey(), isNot(key));
  });
  test('seller confirms the proposed appointment; staff does not schedule it', () {
    final now = DateTime.utc(2026,12,25);
    final row = <String,dynamic>{'buyer_id':'buyer','seller_id':'seller','status':'requested'};
    expect(relayActions(row,'buyer',now), ['cancel']);
    expect(relayActions(row,'seller',now), ['accept','reject','cancel']);
    expect(relayActions(row,'agent',now), ['cancel']);
    row['status']='accepted';
    expect(relayActions(row,'agent',now), ['cancel']);
    expect(relayActions(row,'buyer',now), ['cancel']);
    expect(relayActions(row,null,now), isEmpty);
    row['status']='requested'; row['request_expires_at']='2026-12-24T00:00:00Z';
    expect(relayActions(row,'seller',now),isEmpty);
  });
  test('no early confirmation and no completion without both confirmations', () {
    final now = DateTime.utc(2026,12,25,11);
    final row = <String,dynamic>{'buyer_id':'buyer','seller_id':'seller','status':'scheduled','scheduled_for':'2026-12-25T12:00:00Z'};
    expect(relayActions(row,'buyer',now), isNot(contains('confirm_buyer')));
    row['scheduled_for']='2026-12-25T10:00:00Z';
    expect(relayActions(row,'buyer',now), contains('confirm_buyer'));
    expect(relayActions(row,'agent',now), isNot(contains('complete')));
    row['buyer_confirmed_at']='2026-12-25T10:30:00Z';
    row['seller_confirmed_at']='2026-12-25T10:30:00Z';
    expect(relayActions(row,'agent',now), ['complete','close_without_sale','close_no_show']);
    expect(relayActions(row,'buyer',now), ['dispute']);
  });
  test('appointment time uses Kinshasa UTC+1 regardless of phone zone', () {
    final slot=kinshasaSlot(DateTime(2026,12,31),10,30);
    expect(slot, DateTime.utc(2026,12,31,9,30));
    expect(kinshasaClock(slot).hour, 10);
  });
}
