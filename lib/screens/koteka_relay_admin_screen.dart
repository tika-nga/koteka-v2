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
  Future<void> createPoint()async{
    await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>_CreateRelay(actor:actor!)));
    if(mounted)refresh();
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Administration du relais'),actions:[IconButton(onPressed:refresh,icon:const Icon(Icons.refresh),tooltip:'Actualiser')]),
    floatingActionButton:sameActor?FloatingActionButton(onPressed:createPoint,tooltip:'Ajouter un relais',child:const Icon(Icons.add)):null,
    body:!sameActor?const Center(child:Text('Reconnectez-vous.')):FutureBuilder<List<Map<String,dynamic>>>(
      future:points,builder:(context,snapshot){
        if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
        if(snapshot.hasError)return const Center(child:Text('Accès indisponible.'));
        final rows=snapshot.data??[];
        if(rows.isEmpty)return const Center(child:Text('Aucun point relais configuré. Utilisez + pour en créer un.'));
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
    OutlinedButton.icon(onPressed:busy?null:()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>_RelayStaff(relayId:widget.row['id'] as String,actor:widget.actor))),icon:const Icon(Icons.people_outline),label:const Text('Gérer les agents')),
    const Text('Les tarifs déjà réservés ne changent pas. Les horaires et l’adresse restent protégés en cas de réservations futures.'),
    if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
    FilledButton(onPressed:busy||days.isEmpty?null:save,child:Text(busy?'Enregistrement…':'Enregistrer')),
  ])));
}

class _CreateRelay extends StatefulWidget {
 const _CreateRelay({required this.actor});
 final String actor;
 @override State<_CreateRelay> createState()=>_CreateRelayState();
}
class _CreateRelayState extends State<_CreateRelay>{
 final name=TextEditingController(),commune=TextEditingController(),address=TextEditingController();
 final form=GlobalKey<FormState>();
 bool busy=false;
 String? error;
 @override void dispose(){name.dispose();commune.dispose();address.dispose();super.dispose();}
 Future<void> save()async{
  if(busy||!form.currentState!.validate())return;
  final client=Supabase.instance.client;
  if(client.auth.currentUser?.id!=widget.actor)return;
  setState(()=>busy=true);
  try{
   await client.rpc('koteka_admin_create_relay',params:{'p_label':name.text.trim(),'p_commune':commune.text.trim(),'p_address':address.text.trim()});
   if(mounted&&client.auth.currentUser?.id==widget.actor)Navigator.pop(context);
  }catch(_){if(mounted)setState(()=>error='Création refusée. Vérifiez les informations.');}
  finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Ajouter un relais')),body:Form(key:form,child:ListView(padding:const EdgeInsets.all(16),children:[
  for(final entry in {'Nom':name,'Commune':commune,'Adresse privée':address}.entries)
   Padding(padding:const EdgeInsets.only(bottom:12),child:TextFormField(controller:entry.value,enabled:!busy,decoration:InputDecoration(labelText:entry.key,border:const OutlineInputBorder()),validator:(v)=>(v??'').trim().isEmpty?'Champ obligatoire':null)),
  const Text('Le relais sera créé inactif. Vous serez affecté comme responsable.'),
  if(error!=null)Text(error!),
  FilledButton(onPressed:busy?null:save,child:const Text('Créer le relais')),
 ])));
}
class _RelayStaff extends StatefulWidget {
 const _RelayStaff({required this.relayId,required this.actor});
 final String relayId,actor;
 @override State<_RelayStaff> createState()=>_RelayStaffState();
}
class _RelayStaffState extends State<_RelayStaff>{
 final email=TextEditingController();
 SupabaseClient get client=>Supabase.instance.client;
 bool get sameActor=>client.auth.currentUser?.id==widget.actor;
 late Future<List<Map<String,dynamic>>> staff=load();
 bool busy=false;String? error;
 @override void dispose(){email.dispose();super.dispose();}
 Future<List<Map<String,dynamic>>> load()async{
  if(!sameActor)throw StateError('Connexion requise');
  final rows=await client.rpc('koteka_admin_relay_staff',params:{'p_relay_id':widget.relayId}) as List;
  if(!sameActor)throw StateError('Session modifiée');
  return rows.map((r)=>Map<String,dynamic>.from(r as Map)).toList();
 }
 Future<void> change({String? id})async{
  if(busy||!sameActor||(id==null&&email.text.trim().isEmpty))return;
  if(id!=null){
   final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Retirer cet agent ?'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Annuler')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Retirer'))]));
   if(ok!=true||!mounted||!sameActor)return;
  }
  setState((){busy=true;error=null;});
  try{
   if(id==null){
    await client.rpc('koteka_admin_assign_relay_staff',params:{'p_relay_id':widget.relayId,'p_email':email.text.trim()});
    if(mounted)email.clear();
   }else{
    await client.rpc('koteka_admin_remove_relay_staff',params:{'p_relay_id':widget.relayId,'p_user_id':id});
   }
   if(mounted&&sameActor)setState(()=>staff=load());
  }catch(_){if(mounted)setState(()=>error='Modification refusée. Le compte doit être vérifié et un relais actif doit garder un responsable.');}
  finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Agents du relais')),body:!sameActor?const Center(child:Text('Reconnectez-vous.')):ListView(padding:const EdgeInsets.all(16),children:[
  const Text('Ajoutez un compte Koteka dont l’adresse e-mail est confirmée.'),
  TextField(controller:email,enabled:!busy,keyboardType:TextInputType.emailAddress,decoration:const InputDecoration(labelText:'E-mail du compte agent')),
  FilledButton(onPressed:busy?null:()=>change(),child:const Text('Affecter au relais')),
  if(error!=null)Text(error!),
  FutureBuilder<List<Map<String,dynamic>>>(future:staff,builder:(context,snapshot){
   if(snapshot.connectionState==ConnectionState.waiting)return const LinearProgressIndicator();
   if(snapshot.hasError)return const Text('Liste indisponible.');
   return Column(children:[for(final row in snapshot.data??[])ListTile(title:Text(row['email']?.toString()??'Compte'),trailing:IconButton(onPressed:busy?null:()=>change(id:row['id'] as String),icon:const Icon(Icons.person_remove_outlined),tooltip:'Retirer'))]);
  }),
 ]));
}
