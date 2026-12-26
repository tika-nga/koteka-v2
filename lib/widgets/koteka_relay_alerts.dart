import 'dart:async';
import 'package:flutter/material.dart';
import '../services/koteka_relay_service.dart';
import '../screens/koteka_relay_screen.dart';

/// Alerts while the app is in the foreground. Durable messages are generated
/// by the backend and remain in the inbox; this is not background FCM/SMS.
class KotekaRelayAlerts extends StatefulWidget {
  const KotekaRelayAlerts({super.key,required this.messengerKey,required this.navigatorKey,required this.child});
  final GlobalKey<ScaffoldMessengerState> messengerKey;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  @override
  State<KotekaRelayAlerts> createState()=>_KotekaRelayAlertsState();
}
class _KotekaRelayAlertsState extends State<KotekaRelayAlerts> with WidgetsBindingObserver {
  final KotekaRelayApi _api=SupabaseKotekaRelayApi();
  final Set<String> _seen={};
  String? _actor;
  Timer? _timer;
  bool _active=true;
  bool _busy=false;
  DateTime? _retryAfter;
  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _active=WidgetsBinding.instance.lifecycleState==null||WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed;
    _timer=Timer.periodic(const Duration(seconds:30),(_)=>_poll());
    WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)_poll();});
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    _active=state==AppLifecycleState.resumed;
    if(_active)_poll();
  }
  Future<void> _poll()async{
    if(!mounted||!_active||_busy)return;
    final actor=_api.userId;
    if(actor!=_actor){_actor=actor;_seen.clear();_retryAfter=null;}
    if(actor==null||(_retryAfter?.isAfter(DateTime.now())??false))return;
    _busy=true;
    try{
      final rows=await _api.notifications();
      if(!mounted||!_active||_api.userId!=actor)return;
      final unread=rows.where((r)=>r['read_at']==null&&r['id'] is String&&!_seen.contains(r['id'])).toList();
      if(unread.isEmpty)return;
      final messenger=widget.messengerKey.currentState;
      if(messenger==null||widget.navigatorKey.currentContext==null)return;
      for(final row in unread){_seen.add(row['id'] as String);}
      // No address, buyer identity or private payment information in the alert.
      messenger.showSnackBar(SnackBar(
        content:Text(unread.length==1?'Nouveau message du point relais':'${unread.length} nouveaux messages du point relais'),
        action:SnackBarAction(label:'Voir',onPressed:(){
          if(!mounted||_api.userId!=actor)return;
          widget.navigatorKey.currentState?.push(MaterialPageRoute(builder:(_)=>KotekaRelayReservationsScreen(api:_api)));
        }),
      ));
    }catch(_){
      // Missing/inactive backend before rollout, or temporary connectivity.
      _retryAfter=DateTime.now().add(const Duration(minutes:5));
    }finally{_busy=false;}
  }
  @override
  void dispose(){_timer?.cancel();WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override
  Widget build(BuildContext context)=>widget.child;
}
