import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef RelayRow = Map<String, dynamic>;

/// Server is authoritative for availability, seller, price, staff and address.
/// No payment or private address is stored in this client.
abstract class KotekaRelayApi {
  String? get userId;
  Future<List<RelayRow>> points();
  Future<List<RelayRow>> reservations({int offset = 0});
  Future<List<DateTime>> slots(String relayId, DateTime kinshasaDay);
  Future<List<RelayRow>> notifications();
  Future<void> markNotification(String id);
  Future<void> request(int listingId, String relayId, String key, DateTime slot, {required int buyerFee, required int sellerFee});
  Future<void> action(String id, String action, {DateTime? slot});
  Future<RelayRow> address(String id);
}

class SupabaseKotekaRelayApi implements KotekaRelayApi {
  SupabaseClient get _client => Supabase.instance.client;
  @override
  String? get userId => _client.auth.currentUser?.id;

  Future<dynamic> _rpc(String name, [Map<String, dynamic>? params]) async {
    final actor = userId;
    if (actor == null) throw StateError('Connexion requise');
    final value = await _client.rpc(name, params: params);
    if (userId != actor) throw StateError('Session modifiée');
    return value;
  }

  List<RelayRow> _rows(dynamic value) =>
      (value as List).map((r) => Map<String, dynamic>.from(r as Map)).toList();

  @override
  Future<List<RelayRow>> points() async =>
      _rows(await _rpc('koteka_available_relays'));
  @override
  Future<List<RelayRow>> reservations({int offset = 0}) async =>
      _rows(await _rpc('koteka_list_relay_reservations',
          {'p_limit': 50, 'p_offset': offset}));
  @override
  Future<List<DateTime>> slots(String relayId, DateTime kinshasaDay) async {
    final day = '${kinshasaDay.year.toString().padLeft(4,'0')}-${kinshasaDay.month.toString().padLeft(2,'0')}-${kinshasaDay.day.toString().padLeft(2,'0')}';
    final rows = _rows(await _rpc('koteka_relay_slots', {'p_relay_id':relayId,'p_day':day}));
    return rows.map((r)=>DateTime.parse(r['slot'] as String)).toList();
  }
  @override
  Future<List<RelayRow>> notifications() async => _rows(await _rpc('koteka_relay_notifications'));
  @override
  Future<void> markNotification(String id) async {
    await _rpc('koteka_relay_mark_notification', {'p_id':id});
  }
  @override
  Future<void> request(int listingId, String relayId, String key, DateTime slot, {required int buyerFee, required int sellerFee}) async {
    await _rpc('koteka_request_quoted_pickup', {
      'p_listing_id': listingId, 'p_relay_id': relayId, 'p_request_key': key,
      'p_slot': slot.toUtc().toIso8601String(), 'p_buyer_fee':buyerFee, 'p_seller_fee':sellerFee,
    });
  }
  @override
  Future<void> action(String id, String action, {DateTime? slot}) async {
    await _rpc('koteka_relay_action', {
      'p_reservation_id': id, 'p_action': action,
      'p_slot': slot?.toUtc().toIso8601String(),
    });
  }
  @override
  Future<RelayRow> address(String id) async =>
      Map<String, dynamic>.from(await _rpc('koteka_relay_address',
          {'p_reservation_id': id}) as Map);
}

String newRelayRequestKey() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-${hex.substring(16,20)}-${hex.substring(20)}';
}

const relayStatusLabels = {
  'requested': 'En attente du vendeur',
  'accepted': 'Acceptée',
  'expired': 'Demande expirée',
  'scheduled': 'Rendez-vous programmé',
  'completed': 'Remise terminée',
  'attended': 'Rendez-vous terminé sans vente',
  'no_show': 'Absence — frais annulés',
  'cancelled': 'Annulée',
  'rejected': 'Refusée',
  'disputed': 'Litige à traiter',
};

/// These buttons are presentation only. The RPC independently checks roles,
/// listing validity, transitions and assigned staff every time.
List<String> relayActions(RelayRow row, String? actor, DateTime now) {
  if (actor == null) return [];
  final buyer = row['buyer_id'] == actor;
  final seller = row['seller_id'] == actor;
  // A nonparticipant listed by the restricted RPC is assigned staff.
  final staff = !buyer && !seller;
  final status = row['status'];
  final deadline = DateTime.tryParse(row['request_expires_at']?.toString() ?? '');
  if (status == 'requested' && deadline != null && !deadline.isAfter(now)) return [];
  final slot = DateTime.tryParse(row['scheduled_for']?.toString() ?? '');
  final due = slot != null && !slot.isAfter(now);
  final buyerConfirmed = row['buyer_confirmed_at'] != null;
  final sellerConfirmed = row['seller_confirmed_at'] != null;
  return [
    if (seller && status == 'requested') ...['accept', 'reject'],
    if (status == 'scheduled' && due && buyer && !buyerConfirmed) 'confirm_buyer',
    if (status == 'scheduled' && due && seller && !sellerConfirmed) 'confirm_seller',
    if (staff && status == 'scheduled' && due && buyerConfirmed && sellerConfirmed) 'complete',
    if (staff && status == 'scheduled' && due) 'close_without_sale',
    if (staff && status == 'scheduled' && slot != null && !slot.add(Duration(minutes: (row['booked_slot_minutes'] as int?) ?? 30)).isAfter(now)) 'close_no_show',
    if (['requested','accepted','scheduled'].contains(status) &&
        !buyerConfirmed && !sellerConfirmed) 'cancel',
    if (status == 'scheduled' && (buyer || seller)) 'dispute',
  ];
}

/// Kinshasa uses UTC+1; display and schedule specifically in local relay time.
DateTime kinshasaClock(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 1));
DateTime kinshasaSlot(DateTime day, int hour, int minute) =>
    DateTime.utc(day.year, day.month, day.day, hour, minute)
        .subtract(const Duration(hours: 1));
