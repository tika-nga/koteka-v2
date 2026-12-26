import 'dart:async';
import 'package:flutter/material.dart';
import '../services/koteka_relay_service.dart';

String _label(RelayRow row) =>
    [row['label'], row['commune']].whereType<String>().join(' · ');
const _cashNotice =
    'Règlement en espèces directement au vendeur après vérification de l’article. '
    'Aucun paiement en ligne, aucun dépôt du prix de vente auprès de Koteka.';
const _feeNotice = 'Les frais de service sont réglés à l’agent si les deux participants se présentent, même sans vente. Si un participant est absent, aucun frais n’est dû.';
String _money(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
String _quote(RelayRow row) {
 final b=row['buyer_fee_cdf'] as int; final s=row['seller_fee_cdf'] as int;
 return 'Frais de service : ${_money(b+s)} FC au total · acheteur ${_money(b)} FC · vendeur ${_money(s)} FC';
}

bool _hasPilotFees(RelayRow row) => row['buyer_fee_cdf'] is int && row['seller_fee_cdf'] is int && (row['buyer_fee_cdf'] as int)>=0 && (row['seller_fee_cdf'] as int)>=0;
bool _calendarPoint(RelayRow row) => _hasPilotFees(row) && row['calendar_enabled'] == true;
String _appointment(BuildContext context, DateTime slot) {
  final local = kinshasaClock(slot);
  final format = MaterialLocalizations.of(context);
  return '${format.formatFullDate(local)} · ${local.hour.toString().padLeft(2,'0')} h ${local.minute.toString().padLeft(2,'0')} (Kinshasa)';
}
String _hours(RelayRow point) {
  final opening = (point['opens_at']?.toString() ?? '08:30').split(':');
  final closing = (point['closes_at']?.toString() ?? '18:00').split(':');
  const names=['Lun','Mar','Mer','Jeu','Ven','Sam','Dim'];
  final days=(point['open_days'] as List? ?? const [1,2,3,4,5,6]).whereType<int>().where((d)=>d>=1&&d<=7).map((d)=>names[d-1]).join(', ');
  return '$days · ${opening[0]} h ${opening[1]} – ${closing[0]} h ${closing[1]}';
}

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
    try { return (await _api.points()).where(_calendarPoint).toList(); } catch (_) { return []; }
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
                subtitle: Text('${_hours(point)}\n${_quote(point)}'),
                onTap: () => Navigator.pop(context, point),
              ),
          ],
        ),
      ),
    );
    if (!mounted || relay == null || _api.userId != _actor) return;
    final relayId = relay['id'];
    if (relayId is! String || relayId.isEmpty) return;
    final slot = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RelaySlotPicker(api: _api, point: relay),
    );
    if (!mounted || slot == null || _api.userId != _actor) return;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Demander un retrait au relais ?'),
        content: Text('${_label(relay)}\n\n$_cashNotice\n\n${_quote(relay)}\n$_feeNotice\n\nDate proposée : ${_appointment(context,slot)}. Le vendeur doit confirmer ce créneau.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Envoyer la demande')),
        ],
      ),
    );
    if (agreed != true || !mounted || _api.userId != _actor) return;
    setState(() => _busy = true);
    try {
      final keyId = '$relayId/${slot.toUtc().toIso8601String()}';
      final key = _keys.putIfAbsent(keyId, newRelayRequestKey);
      await _api.request(widget.listingId, relayId, key, slot, buyerFee:relay['buyer_fee_cdf'] as int, sellerFee:relay['seller_fee_cdf'] as int);
      _keys.remove(keyId);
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

/// The server proposes its next available appointment, and the buyer may
/// choose any available slot from the calendar. No address is returned here.
class _RelaySlotPicker extends StatefulWidget {
  const _RelaySlotPicker({required this.api,required this.point});
  final KotekaRelayApi api;
  final RelayRow point;
  @override
  State<_RelaySlotPicker> createState()=>_RelaySlotPickerState();
}
class _RelaySlotPickerState extends State<_RelaySlotPicker> {
  late final DateTime _today = DateTime(kinshasaClock(DateTime.now()).year,
      kinshasaClock(DateTime.now()).month,kinshasaClock(DateTime.now()).day);
  late final DateTime _last = _today.add(const Duration(days:30));
  late final Set<int> _days = (widget.point['open_days'] as List? ?? const [1,2,3,4,5,6]).whereType<int>().toSet();
  late DateTime _day = _today;
  List<DateTime> _slots=[];
  DateTime? _selected;
  bool _loading=true;
  bool _error=false;
  int _revision=0;
  bool _isOpen(DateTime day)=>_days.contains(day.weekday);
  String get _id=>widget.point['id'] as String;
  @override
  void initState() {
    super.initState();
    _propose();
  }
  Future<void> _propose() async {
    final revision=++_revision;
    var day=_today;
    for (var i=0;i<7;i++,day=day.add(const Duration(days:1))) {
      if (!_isOpen(day)) continue;
      try {
        final slots=await widget.api.slots(_id,day);
        if (!mounted || revision!=_revision) return;
        if(slots.isNotEmpty) {
          setState((){_day=day;_slots=slots;_selected=slots.first;_loading=false;});
          return;
        }
      } catch (_) {
        if(mounted && revision==_revision) setState((){_loading=false;_error=true;});
        return;
      }
    }
    if(mounted && revision==_revision) {
      var first=_today;
      while (!_isOpen(first) && first.isBefore(_last)) {first=first.add(const Duration(days:1));}
      setState((){_day=first;_loading=false;});
    }
  }
  Future<void> _chooseDay() async {
    var initial=_day;
    while (!_isOpen(initial) && initial.isBefore(_last)) {initial=initial.add(const Duration(days:1));}
    if(!_isOpen(initial))return;
    final day=await showDatePicker(context:context,initialDate:initial,firstDate:_today,lastDate:_last,
      selectableDayPredicate:_isOpen,helpText:'Date du rendez-vous à Kinshasa');
    if(!mounted||day==null)return;
    final revision=++_revision;
    setState((){_day=day;_loading=true;_error=false;_slots=[];_selected=null;});
    try{
      final slots=await widget.api.slots(_id,day);
      if(!mounted||revision!=_revision)return;
      setState((){_slots=slots;_selected=slots.isEmpty?null:slots.first;_loading=false;});
    }catch(_){if(mounted&&revision==_revision)setState((){_loading=false;_error=true;});}
  }
  @override
  Widget build(BuildContext context)=>SafeArea(
    child:SingleChildScrollView(
      padding:const EdgeInsets.all(20),
      child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('Choisir un rendez-vous',style:Theme.of(context).textTheme.titleLarge),
        const SizedBox(height:8),Text(_hours(widget.point)),
        const Text('Le vendeur doit confirmer le créneau. Aucun paiement en ligne.'),
        const SizedBox(height:12),
        if(_loading)const LinearProgressIndicator(),
        if(_error)const Text('Impossible de charger les créneaux. Choisissez une date pour réessayer.'),
        if(_selected!=null)Text('Date proposée : ${_appointment(context,_selected!)}',style:Theme.of(context).textTheme.titleMedium),
        OutlinedButton.icon(onPressed:_loading?null:_chooseDay,icon:const Icon(Icons.calendar_today_outlined),label:const Text('Choisir une autre date')),
        if(!_loading&&!_error&&_slots.isEmpty)const Text('Aucun créneau disponible. Choisissez une autre date.'),
        if(_slots.isNotEmpty)Wrap(spacing:8,runSpacing:6,children:[
          for(final slot in _slots)ChoiceChip(
            selected:_selected==slot,onSelected:(checked){if(checked)setState(()=>_selected=slot);},
            label:Text('${kinshasaClock(slot).hour.toString().padLeft(2,'0')}:${kinshasaClock(slot).minute.toString().padLeft(2,'0')}'))
        ]),
        const SizedBox(height:12),
        FilledButton(onPressed:_selected==null||_loading?null:()=>Navigator.pop(context,_selected),child:const Text('Continuer')),
      ]),
    ),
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
  Timer? _timer;
  bool _enabled=false;
  int _unread=0;
  @override
  void initState() {
    super.initState();
    _timer=Timer.periodic(const Duration(seconds:30),(_){if(_enabled)_refreshUnread();});
  }
  @override
  void dispose(){_timer?.cancel();super.dispose();}
  Future<void> _refreshUnread() async {
    if(_actor==null||_api.userId!=_actor)return;
    try{
      final rows=await _api.notifications();
      if(mounted&&_api.userId==_actor)setState(()=>_unread=rows.where((r)=>r['read_at']==null).length);
    }catch(_){}
  }
  Future<bool> _load() async {
    if (_actor == null) return false;
    try {
      _enabled=(await _api.points()).any(_calendarPoint)||(await _api.reservations()).isNotEmpty;
      if(_enabled)await _refreshUnread();
      return _enabled;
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
          subtitle: Text(_unread==0?'Messages et rendez-vous':'$_unread message(s) non lu(s)'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => KotekaRelayReservationsScreen(api: _api)));
            if(mounted)await _refreshUnread();
          },
        )),
      );
    },
  );
}

const _actionLabels = {
  'accept': 'Confirmer le rendez-vous',
  'reject': 'Refuser',
  'confirm_buyer': 'Confirmer la remise',
  'confirm_seller': 'Confirmer la remise',
  'complete': 'Vente conclue et frais reçus',
  'close_without_sale': 'Deux présents, sans vente — frais reçus',
  'close_no_show': 'Absence — aucun frais',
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
  late Future<List<RelayRow>> _notices=widget.api.notifications();
  Timer? _timer;
  int _offset = 0;
  bool _busy = false;
  @override
  void initState(){super.initState();_timer=Timer.periodic(const Duration(seconds:30),(_){
    if(mounted&&_sameActor&&!_busy)setState(()=>_notices=widget.api.notifications());
  });}
  @override
  void dispose(){_timer?.cancel();super.dispose();}
  bool get _sameActor => _actor != null && widget.api.userId == _actor;

  Future<void> _refresh([int? offset]) async {
    if (!mounted || !_sameActor) return;
    setState(() {
      _offset = offset ?? _offset;
      _rows = widget.api.reservations(offset: _offset);
      _notices=widget.api.notifications();
    });
  }

  Future<void> _act(RelayRow row, String action) async {
    if (_busy || !_sameActor) return;
    if (!mounted || !_sameActor) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_actionLabels[action] ?? action),
        content: Text(action == 'complete' || action == 'close_without_sale'
            ? 'Confirmez uniquement si les deux participants étaient présents et les deux frais effectivement encaissés sur place. ${_quote(row)}'
            : action == 'close_no_show' ? 'Confirmez l’absence d’au moins un participant après le créneau. Aucun frais ne doit être encaissé.'
            : action.startsWith('confirm_') ? 'Confirmez uniquement si la remise a réellement eu lieu. Le prix du bien est indépendant des frais de service.'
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
      await widget.api.action(row['id'] as String, action);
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
          content: Text('${address['address'] ?? ''}\n\nAdresse privée, réservée aux participants du rendez-vous confirmé.'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
        ),
      );
    } catch (_) {
      if (mounted && _sameActor) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Adresse non disponible pour cette réservation.')));
      }
    }
  }

  String _message(RelayRow row) {
    final kind=row['kind'];
    if(kind=='requested')return 'Nouvelle demande de rendez-vous';
    if(kind=='scheduled')return 'Rendez-vous confirmé';
    if(kind=='cancelled')return 'Rendez-vous annulé';
    if(kind=='rejected')return 'Demande refusée';
    if(kind=='disputed')return 'Litige signalé';
    if(kind=='completed')return 'Remise terminée';
    if(kind=='attended')return 'Rendez-vous terminé sans vente';
    if(kind=='no_show')return 'Absence — frais annulés';
    return 'Message du relais';
  }
  Future<void> _readNotice(RelayRow row)async{
    if(!_sameActor||_busy)return;
    try{
      await widget.api.markNotification(row['id'] as String);
      await _refresh();
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Impossible de marquer le message comme lu.')));
    }
  }
  Widget _inbox()=>FutureBuilder<List<RelayRow>>(
    future:_notices,
    builder:(context,snapshot){
      if(snapshot.hasError)return const ListTile(title:Text('Messages indisponibles'),subtitle:Text('Actualisez pour réessayer.'));
      final rows=snapshot.data??[];
      final unread=rows.where((r)=>r['read_at']==null).length;
      return Card(child:ExpansionTile(
        leading:const Icon(Icons.notifications_none),
        title:Text('Messages du relais (${unread} non lu(s))'),
        initiallyExpanded:true,
        children:[
          if(rows.isEmpty)const ListTile(title:Text('Aucun nouveau message')),
          for(final row in rows)ListTile(
            title:Text(_message(row),style:TextStyle(fontWeight:row['read_at']==null?FontWeight.bold:FontWeight.normal)),
            subtitle:Text('Annonce n° ${row['listing_id']}' + (DateTime.tryParse(row['appointment_at']?.toString()??'')==null?'':'\n'+_appointment(context,DateTime.parse(row['appointment_at'].toString())))),
            trailing:row['read_at']==null?TextButton(onPressed:()=>_readNotice(row),child:const Text('Lu')):null,
          ),
        ],
      ));
    },
  );

  Widget _card(RelayRow row) {
    final slot = DateTime.tryParse(row['scheduled_for']?.toString() ?? '');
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
              Text(_quote(row)),
              if (row['buyer_cash_received_cdf'] != null) Text('Frais encaissés : ${_money((row['buyer_cash_received_cdf'] as int)+(row['seller_cash_received_cdf'] as int))} FC'),
            ],
            if (slot != null) Text('${status == 'requested' ? 'Créneau proposé' : 'Rendez-vous'} : ${_appointment(context,slot)}'),
            if (status == 'requested') const Text('En attente de confirmation du vendeur.'),
            if (status == 'scheduled') Text('Remise confirmée : ${(row['buyer_confirmed_at'] != null ? 1 : 0) + (row['seller_confirmed_at'] != null ? 1 : 0)}/2'),
            if (status == 'scheduled')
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
              _inbox(),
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
