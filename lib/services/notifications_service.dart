import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_marketplace_template/main.dart';
import 'package:flutter_marketplace_template/services/logger_service.dart';

/// Service for managing push notifications.
abstract class INotificationsService {
  Future<String?> getFcmToken();
  Future<void> saveFcmTokenToSupabase(String userId);
  Future<void> removeFcmTokenFromSupabase(String userId);
  Future<bool> hasTokenInSupabase(String userId);
}

/// Service for managing push notifications using Firebase Cloud Messaging (FCM) and Supabase for token storage.
class NotificationsServiceSupabase implements INotificationsService {
  NotificationsServiceSupabase() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      if(supabase.auth.currentUser==null)return;
      // Do not display identifiers, numbers or conversation content.
      final source=message.data['source'];
      if(source!='chat'&&source!='relay')return;
      try {
        await notificationsPlugin.show(
          (message.messageId ?? source).hashCode & 0x7fffffff,
          'Koteka',
          source=='chat'?'Vous avez reçu un nouveau message.':'Vous avez une nouvelle alerte de rendez-vous.',
          const NotificationDetails(android:AndroidNotificationDetails('koteka_alerts','Alertes Koteka',importance:Importance.high,priority:Priority.high)),
        );
      } catch(e) { Log.warning('Notification locale indisponible: $e'); }
    });
    FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
      final user=supabase.auth.currentUser;
      if(user==null)return;
      final permission=await FirebaseMessaging.instance.getNotificationSettings();
      if(permission.authorizationStatus!=AuthorizationStatus.authorized && permission.authorizationStatus!=AuthorizationStatus.provisional)return;
      if(supabase.auth.currentUser?.id==user.id)await _register(user.id,token);
    });
  }

  ///Fetchses the FCM token for the device.
    @override
  Future<String?> getFcmToken() async {
    try {
      final messaging = FirebaseMessaging.instance;

      final permission=await messaging.requestPermission();
      if(permission.authorizationStatus!=AuthorizationStatus.authorized&&permission.authorizationStatus!=AuthorizationStatus.provisional)return null;

      final token = await messaging.getToken();
      return token;
    } catch (e) {
      Log.error('Firebase Messaging indisponible: $e');
      return null;
    }
  }

  /// Saves the FCM token to Supabase for the given user ID.
  @override
  Future<void> saveFcmTokenToSupabase(String userId) async {
    final token = await getFcmToken();
    if (token == null) return;

    await _register(userId,token);
  }

  Future<void> _register(String userId,String token)async{
    if(supabase.auth.currentUser?.id!=userId)return;
    try {
      await supabase.rpc('koteka_register_device',params:{
        'p_token':token,
        'p_platform':Platform.isIOS?'ios':'android',
      });
    } catch (_) {
      Log.error('Impossible d’enregistrer l’appareil pour les notifications.');
    }
  }

  /// Removes the FCM token from Supabase for the given user ID.
  @override
  Future<void> removeFcmTokenFromSupabase(String userId) async {
    final token = await getFcmToken();
    if (token == null) return;

    try {
      await supabase
          .from('user_devices')
          .delete()
          .eq('user_id', userId)
          .eq('token', token);
    } catch (e) {
      Log.error('Failed to remove FCM token from Supabase: $e');
    }
  }

  /// Checks if the FCM token exists in Supabase for the given user ID.
  @override
  Future<bool> hasTokenInSupabase(String userId) async {
    final token = await getFcmToken();
    if (token == null) return false;

    final dynamic response;
    try {
      response = await supabase
          .from('user_devices')
          .select('token')
          .eq('user_id', userId)
          .eq('token', token)
          .limit(1);
    } catch (e) {
      Log.error('Failed to check FCM token in Supabase: $e');
      return false;
    }

    final data = response as List<dynamic>;
    return data.isNotEmpty;
  }
}
