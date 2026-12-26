import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The server checks authorization on every read and write. Missing RPCs
/// or an unassigned account hide the menu without exposing private data.
class KotekaRelayAdminEntry extends StatefulWidget {
  const KotekaRelayAdminEntry({super.key});
  @override
  State<KotekaRelayAdminEntry> createState() => _KotekaRelayAdminEntryState();
}
class _KotekaRelayAdminEntryState extends State<KotekaRelayAdminEntry> {
  SupabaseClient get client => Supabase.instance.client;
  late final String? actor = client.auth.currentUser?.id;
  late final Future<bool> allowed = _allowed();
  Future<bool> _allowed() async {
    if(actor==null) return false;
    try { return await client.rpc('koteka_relay_is_admin') == true; } catch (_) { return false; }
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: allowed,
    builder: (context,snapshot) => snapshot.data==true && actor==client.auth.currentUser?.id
      ? Card(child:ListTile(leading:const Icon(Icons.admin_panel_settings_outlined),
          title:const Text('Administration du point relais'),
          onTap:()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>const KotekaRelayAdminScreen()))))
      : const SizedBox.shrink(),
  );
}

class KotekaRelayAdminScreen extends StatefulWidget {
  const KotekaRelayAdminScreen({super.key});
  @override
  State<KotekaRelayAdminScreen> createState()=>_KotekaRelayAdminScreenState();
}
class _KotekaRelayAdminScreenState extends State<KotekaRelayAdminScreen> {
  SupabaseClient get client=>Supabase.instance.client;
  late final String? actor=client.auth.currentUser?.id;
  late Future<List<Map<String,dynamic>>> points=_load();
  bool get sameActor=>actor!=null&&actor==client.auth.currentUser?.id;
  Future<List<Map<String,dynamic>>> _load() async {
    if(!sameActor) throw StateError('Connexion requise');
    final rows=await client.rpc('koteka_admin_relay_points') as List;
    if(!sameActor)throw StateError('Session modifiée');
    return rows.map((r)=>Map<String,dynamic>.from(r as Map)).toList();
  }
  void refresh(){if(mounted)setState(()=>points=_load());}
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Administration du relais'),actions:[IconButton(onPressed:refresh,icon:const Icon(Icons.refresh),tooltip:'Actualiser')]),
    body:!sameActor?const Center(child:Text('Reconnectez-vous.')):FutureBuilder<List<Map<String,dynamic>>>(
      future:points,builder:(context,snapshot){
        if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
        if(snapshot.hasError)return const Center(child:Text('Accès indisponible.'));
        final rows=snapshot.data??[];
        if(rows.isEmpty)return const Center(child:Text('Aucun point relais configuré.'));
        return ListView(padding:const EdgeInsets.all(12),children:[
          for(final row in rows)Card(child:ListTile(title:Text(row['label'].toString()),subtitle:Text("${row['commune']} · ${row['is_active']==true?'Ouvert':'Inactif'}"),trailing:const Icon(Icons.edit_outlined),
            onTap:()async{
              await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>_RelaySettings(row:row,actor:actor!)));
              if(mounted)refresh();
            }))
        ]);
      }),
    );
}
class _RelaySettings extends StatefulWidget {
  const _RelaySettings({required this.row,required this.actor});
  final Map<String,dynamic> row;
  final String actor;
  @override
  State<_RelaySettings> createState()=>_RelaySettingsState();
}
class _RelaySettingsState extends State<_RelaySettings> {
  final form=GlobalKey<FormState>();
  late final fields={for(final key in ['label','commune','private_address','buyer_fee_cdf','seller_fee_cdf','opens_at','closes_at'])
    key:TextEditingController(text:widget.row[key]?.toString()??'')};
  late bool active=widget.row['is_active']==true;
  late int duration=widget.row['slot_minutes'] as int;
  late Set<int> days=(widget.row['open_days'] as List).whereType<int>().toSet();
  bool busy=false;
  String? error;
  @override
  void dispose(){for(final f in fields.values){f.dispose();}super.dispose();}
  String? validate(String key,String? value){
    final v=(value??'').trim();
    if(key.endsWith('_cdf')){
      final n=int.tryParse(v);if(n==null||n<0||n>1000000)return 'Montant invalide';
    }else if(key.endsWith('_at')){
      if(!RegExp(r'^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$').hasMatch(v))return 'Format HH:MM';
    }else if(v.isEmpty)return 'Champ obligatoire';
    return null;
  }
  Future<void> save()async{
    if(busy||!form.currentState!.validate()||days.isEmpty)return;
    final client=Supabase.instance.client;
    if(client.auth.currentUser?.id!=widget.actor)return;
    setState((){busy=true;error=null;});
    try{
      await client.rpc('koteka_admin_save_relay',params:{'p_id':widget.row['id'],'p_settings':{
        for(final e in fields.entries) e.key:e.key.endsWith('_cdf')?int.parse(e.value.text.trim()):e.value.text.trim(),
        'is_active':active,'slot_minutes':duration,'open_days':days.toList()..sort(),
      }});
      if(mounted&&client.auth.currentUser?.id==widget.actor)Navigator.pop(context);
    }catch(_){if(mounted)setState(()=>error='Modification refusée. Vérifiez les horaires, les réservations en cours et l’affectation du personnel.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Paramètres du relais')),body:Form(key:form,child:ListView(padding:const EdgeInsets.all(16),children:[
    SwitchListTile(title:const Text('Accepter les nouvelles réservations'),value:active,onChanged:busy?null:(v)=>setState(()=>active=v)),
    for(final e in const {'label':'Nom','commune':'Commune','private_address':'Adresse privée','buyer_fee_cdf':'Frais acheteur (FC)','seller_fee_cdf':'Frais vendeur (FC)','opens_at':'Ouverture (HH:MM)','closes_at':'Fermeture (HH:MM)'}.entries)
      Padding(padding:const EdgeInsets.only(bottom:12),child:TextFormField(controller:fields[e.key],enabled:!busy,decoration:InputDecoration(labelText:e.value,border:const OutlineInputBorder()),keyboardType:e.key.endsWith('_cdf')?TextInputType.number:TextInputType.text,validator:(v)=>validate(e.key,v))),
    const Text('Jours d’ouverture'),
    Wrap(spacing:6,children:[for(var i=1;i<=7;i++)FilterChip(label:Text(const ['Lun','Mar','Mer','Jeu','Ven','Sam','Dim'][i-1]),selected:days.contains(i),onSelected:busy?null:(v)=>setState(()=>v?days.add(i):days.remove(i)))]),
    DropdownButtonFormField<int>(value:duration,decoration:const InputDecoration(labelText:'Durée du créneau'),items:[for(final n in [15,30,60])DropdownMenuItem(value:n,child:Text('$n minutes'))],onChanged:busy?null:(v)=>setState(()=>duration=v!)),
    const SizedBox(height:12),
    const Text('Les tarifs déjà réservés ne changent pas. Les horaires et l’adresse restent protégés en cas de réservations futures.'),
    if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
    FilledButton(onPressed:busy||days.isEmpty?null:save,child:Text(busy?'Enregistrement…':'Enregistrer')),
  ])));
}
