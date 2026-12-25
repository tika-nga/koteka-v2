import 'package:flutter/material.dart';
import '../services/koteka_relay_service.dart';

String _label(RelayRow row) =>
    [row['label'], row['commune']].whereType<String>().join(' · ');
const _cashNotice =
    'Règlement en espèces directement au vendeur après vérification de l’article. '
    'Aucun paiement en ligne, aucun dépôt du prix de vente auprès de Koteka.';
const _feeNotice = 'Frais de service au relais : 4 000 FC au total, soit 2 000 FC par personne, à régler sur place à l’agent. Le prix du bien est séparé.';

bool _hasPilotFees(RelayRow row) => row['buyer_fee_cdf'] == 2000 && row['seller_fee_cdf'] == 2000;

/// Availability is fetched from the server. Missing/inactive backend hides
/// the action; no address is fetched before an accepted reservation.
class KotekaCashPickupEntry extends StatefulWidget {
  const KotekaCashPickupEntry({super.key, required this.listingId, this.api});
  final int listingId;
  final KotekaRelayApi? api;
  @override
  State<KotekaCashPickupEntry> createState() => _KotekaCashPickupEntryState();
}

class _KotekaCashPickupEntryState extends State<KotekaCashPickupEntry> {
  late final KotekaRelayApi _api = widget.api ?? SupabaseKotekaRelayApi();
  late final String? _actor = _api.userId;
  late final Future<List<RelayRow>> _points = _load();
  bool _busy = false;
  final _keys = <String,String>{};

  Future<List<RelayRow>> _load() async {
    if (_actor == null) return [];
    try { return (await _api.points()).where(_hasPilotFees).toList(); } catch (_) { return []; }
  }

  Future<void> _reserve(List<RelayRow> points) async {
    if (_busy || _actor == null || _api.userId != _actor) return;
    final relay = await showModalBottomSheet<RelayRow>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text('Choisir un point relais', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(_cashNotice),
            const SizedBox(height: 8),
            const Text(_feeNotice),
            const SizedBox(height: 8),
            const Text('L’adresse est communiquée uniquement après acceptation de la demande.'),
            for (final point in points)
              ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: Text(_label(point)),
                onTap: () => Navigator.pop(context, point),
              ),
          ],
        ),
      ),
    );
    if (!mounted || relay == null || _api.userId != _actor) return;
    final relayId = relay['id'];
    if (relayId is! String || relayId.isEmpty) return;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Demander un retrait au relais ?'),
        content: Text('${_label(relay)}\n\n$_cashNotice\n\n$_feeNotice\n\nLe vendeur doit accepter et un rendez-vous sera programmé.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Envoyer la demande')),
        ],
      ),
    );
    if (agreed != true || !mounted || _api.userId != _actor) return;
    setState(() => _busy = true);
    try {
      final key = _keys.putIfAbsent(relayId, newRelayRequestKey);
      await _api.request(widget.listingId, relayId, key);
      if (!mounted || _api.userId != _actor) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Demande envoyée au vendeur.')));
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => KotekaRelayReservationsScreen(api: _api)));
    } catch (_) {
      if (mounted && _api.userId == _actor) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Demande non confirmée. Vérifiez vos réservations avant de réessayer.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<RelayRow>>(
    future: _points,
    builder: (context, snapshot) {
      final points = snapshot.data ?? [];
      if (points.isEmpty || _actor == null || _api.userId != _actor) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _reserve(points),
            icon: const Icon(Icons.storefront_outlined),
            label: const Text('Réserver au point relais'),
          ),
        ),
      );
    },
  );
}

class KotekaRelayMenuEntry extends StatefulWidget {
  const KotekaRelayMenuEntry({super.key, this.api});
  final KotekaRelayApi? api;
  @override
  State<KotekaRelayMenuEntry> createState() => _KotekaRelayMenuEntryState();
}

class _KotekaRelayMenuEntryState extends State<KotekaRelayMenuEntry> {
  late final KotekaRelayApi _api = widget.api ?? SupabaseKotekaRelayApi();
  late final String? _actor = _api.userId;
  late final Future<bool> _available = _load();
  Future<bool> _load() async {
    if (_actor == null) return false;
    try {
      if ((await _api.points()).any(_hasPilotFees)) return true;
      return (await _api.reservations()).isNotEmpty;
    } catch (_) { return false; }
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _available,
    builder: (context, snapshot) {
      if (snapshot.data != true || _actor == null || _api.userId != _actor) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Card(child: ListTile(
          leading: const Icon(Icons.storefront_outlined),
          title: const Text('Mes réservations au relais'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => KotekaRelayReservationsScreen(api: _api),
          )),
        )),
      );
    },
  );
}

const _actionLabels = {
  'accept': 'Accepter',
  'reject': 'Refuser',
  'schedule': 'Programmer',
  'confirm_buyer': 'Confirmer la remise',
  'confirm_seller': 'Confirmer la remise',
  'complete': 'Clôturer la remise',
  'cancel': 'Annuler',
  'dispute': 'Signaler un litige',
};

class KotekaRelayReservationsScreen extends StatefulWidget {
  const KotekaRelayReservationsScreen({super.key, required this.api});
  final KotekaRelayApi api;
  @override
  State<KotekaRelayReservationsScreen> createState() => _KotekaRelayReservationsScreenState();
}

class _KotekaRelayReservationsScreenState extends State<KotekaRelayReservationsScreen> {
  late final String? _actor = widget.api.userId;
  late Future<List<RelayRow>> _rows = widget.api.reservations();
  int _offset = 0;
  bool _busy = false;
  bool get _sameActor => _actor != null && widget.api.userId == _actor;

  Future<void> _refresh([int? offset]) async {
    if (!mounted || !_sameActor) return;
    setState(() {
      _offset = offset ?? _offset;
      _rows = widget.api.reservations(offset: _offset);
    });
  }

  Future<DateTime?> _askSlot() async {
    final now = kinshasaClock(DateTime.now());
    final first = DateTime(now.year, now.month, now.day);
    final day = await showDatePicker(
      context: context, initialDate: first, firstDate: first,
      lastDate: first.add(const Duration(days: 30)),
      helpText: 'Date du rendez-vous à Kinshasa',
    );
    if (!mounted || day == null) return null;
    final time = await showTimePicker(
      context: context, initialTime: const TimeOfDay(hour: 10, minute: 0),
      helpText: 'Heure locale de Kinshasa',
    );
    if (time == null) return null;
    return kinshasaSlot(day, time.hour, time.minute);
  }

  Future<void> _act(RelayRow row, String action) async {
    if (_busy || !_sameActor) return;
    DateTime? slot;
    if (action == 'schedule') {
      slot = await _askSlot();
      if (slot == null || !slot.isAfter(DateTime.now())) return;
    }
    if (!mounted || !_sameActor) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_actionLabels[action] ?? action),
        content: Text(action.startsWith('confirm_') || action == 'complete'
            ? 'Confirmez uniquement si la remise a réellement eu lieu. Ceci n’est pas une preuve de paiement.'
            : 'Confirmer cette action sur la réservation ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Retour')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirmer')),
        ],
      ),
    );
    if (!mounted || confirm != true || !_sameActor) return;
    setState(() => _busy = true);
    try {
      await widget.api.action(row['id'] as String, action, slot: slot);
      await _refresh();
    } catch (_) {
      if (mounted && _sameActor) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Action impossible. Actualisez la réservation.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showAddress(RelayRow row) async {
    if (_busy || !_sameActor) return;
    try {
      final address = await widget.api.address(row['id'] as String);
      if (!mounted || !_sameActor) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(_label(address)),
          content: Text('${address['address'] ?? ''}\n\nAdresse privée : ne vous déplacez qu’après programmation du rendez-vous.'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
        ),
      );
    } catch (_) {
      if (mounted && _sameActor) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Adresse non disponible pour cette réservation.')));
      }
    }
  }

  Widget _card(RelayRow row) {
    final slot = DateTime.tryParse(row['scheduled_for']?.toString() ?? '');
    final local = slot == null ? null : kinshasaClock(slot);
    final status = row['status'];
    final actions = relayActions(row, _actor, DateTime.now());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Annonce n° ${row['listing_id']}', style: Theme.of(context).textTheme.titleMedium),
            Text(relayStatusLabels[status] ?? 'Statut inconnu'),
            Text('Prix du bien : ${row['price_cdf']} FC'),
            if (_hasPilotFees(row)) ...[
              const Text('Frais acheteur : 2 000 FC · frais vendeur : 2 000 FC'),
              if (row['buyer_id'] == _actor) Text('Total acheteur : ${(row['price_cdf'] as num) + 2000} FC (dont 2 000 FC de service)'),
            ],
            if (local != null) Text('Rendez-vous à Kinshasa : ${MaterialLocalizations.of(context).formatShortDate(local)} · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(local))}'),
            if (status == 'scheduled') Text('Remise confirmée : ${(row['buyer_confirmed_at'] != null ? 1 : 0) + (row['seller_confirmed_at'] != null ? 1 : 0)}/2'),
            if (status == 'accepted' || status == 'scheduled')
              TextButton.icon(
                onPressed: _busy ? null : () => _showAddress(row),
                icon: const Icon(Icons.location_on_outlined),
                label: const Text('Afficher l’adresse privée'),
              ),
            Wrap(
              spacing: 8,
              children: [
                for (final action in actions)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _act(row, action),
                    child: Text(_actionLabels[action] ?? action),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Réservations au relais'),
      actions: [IconButton(onPressed: _busy ? null : () => _refresh(), icon: const Icon(Icons.refresh), tooltip: 'Actualiser')]),
    body: !_sameActor ? const Center(child: Text('Reconnectez-vous.')) :
      FutureBuilder<List<RelayRow>>(
        future: _rows,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return const Center(child: Text('Impossible de charger les réservations. Actualisez.'));
          final rows = snapshot.data ?? [];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(_cashNotice),
              const SizedBox(height: 8),
              const Text(_feeNotice),
              const SizedBox(height: 12),
              if (rows.isEmpty) const Text('Aucune réservation'),
              for (final row in rows) _card(row),
              Row(children: [
                if (_offset > 0) TextButton(onPressed: _busy ? null : () => _refresh(_offset - 50), child: const Text('Précédent')),
                const Spacer(),
                if (rows.length >= 50) TextButton(onPressed: _busy ? null : () => _refresh(_offset + 50), child: const Text('Suivant')),
              ]),
            ],
          );
        },
      ),
  );
}
