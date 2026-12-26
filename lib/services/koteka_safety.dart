import 'package:flutter/material.dart';
import '../models/conversation_access.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// User-facing safety actions. Authorization and private moderation records
/// are enforced in the database, not by the visibility of the buttons.
class KotekaSafety {
  static SupabaseClient get _db => Supabase.instance.client;
  static const termsVersion = '2026-12-26-v2';

  static Future<bool> hasAcceptedTerms() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return false;
    final row = await _db.from('koteka_terms_acceptances')
        .select('terms_version').eq('user_id', uid)
        .eq('terms_version', termsVersion).maybeSingle();
    return row != null;
  }

  static Future<void> acceptTerms() async {
    try {
      await _db.from('koteka_terms_acceptances').insert({
        'terms_version': termsVersion,
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
    }
  }

  static Future<void> requestDeletion() async {
    try {
      await _db.from('koteka_account_deletion_requests').insert({
        'request_confirmation': true,
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
    }
  }

  static Future<String?> deletionRequestStatus() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await _db.from('koteka_account_deletion_requests')
        .select('status').eq('user_id', uid).maybeSingle();
    return row?['status'] as String?;
  }

  static Future<List<Map<String, dynamic>>> blockedUsers() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return [];
    final rows = await _db.from('koteka_user_blocks')
        .select('blocked_id,label,created_at').eq('blocker_id', uid)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  static Future<void> block(String target, String label) async {
    final cleanLabel = label.trim().isEmpty ? 'Utilisateur Koteka' : label.trim();
    try {
      await _db.from('koteka_user_blocks').insert({
        'blocked_id': target,
        'label': String.fromCharCodes(cleanLabel.runes.take(120)),
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
    }
  }

  static Future<void> unblock(String target) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw StateError('Connexion requise');
    await _db.from('koteka_user_blocks').delete()
        .eq('blocker_id', uid).eq('blocked_id', target);
  }

  static Future<ConversationAccess> conversationAccess(String chatId) async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) return ConversationAccess.unavailable;
      final row = await _db.from('conversations')
          .select('buyer_id,seller_id').eq('id', chatId).maybeSingle()
          .timeout(const Duration(seconds: 5));
      return ConversationAccess.fromRow(row, uid);
    } catch (_) {
      // Never enable the composer when the server could not be reached.
      return ConversationAccess.unavailable;
    }
  }

  static Future<Map<String, String>?> conversationParticipant(String chatId) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await _db.from('conversations')
        .select('buyer_id,seller_id,annonce_id').eq('id', chatId).maybeSingle();
    if (row == null) return null;
    final buyer = row['buyer_id'] as String?;
    final seller = row['seller_id'] as String?;
    final other = buyer == uid ? seller : (seller == uid ? buyer : null);
    if (other == null || other == uid) return null;
    String label = 'Contact Koteka';
    final adId = row['annonce_id'];
    final ad = adId == null ? null : await _db.from('annonces').select('title')
        .eq('id', adId).maybeSingle();
    final title = ad?['title'];
    if (title is String && title.trim().isNotEmpty) {
      label = 'Contact : $title';
    }
    return {'id': other, 'label': label};
  }

  static Future<void> report({
    required String target,
    required String kind,
    required String reason,
    required String details,
    int? annonceId,
    String? messageId,
  }) async {
    try {
      await _db.from('koteka_reports').insert({
        'target_user_id': target,
        'target_kind': kind,
        'reason': reason,
        'details': details.trim().isEmpty ? null : details.trim(),
        if (annonceId != null) 'annonce_id': annonceId,
        if (messageId != null) 'message_id': messageId,
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
    }
  }

  static void _notice(BuildContext context, String text) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  static Future<void> showReport(
    BuildContext context, {
    required String target,
    required String kind,
    int? annonceId,
    String? messageId,
  }) async {
    if (_db.auth.currentUser == null || _db.auth.currentUser!.id == target) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ReportDialog(
        target: target, kind: kind, annonceId: annonceId, messageId: messageId,
      ),
    );
  }

  static Future<bool> confirmBlock(BuildContext context, String target, String label) async {
    if (_db.auth.currentUser == null || _db.auth.currentUser!.id == target) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bloquer cet utilisateur ?'),
        content: const Text('Ses annonces et vos conversations seront masquées pour vos comptes. Vous ne pourrez plus échanger de messages. Vous pourrez le débloquer depuis votre profil.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Bloquer')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return false;
    try {
      await block(target, label);
      _notice(context, 'Utilisateur bloqué.');
      return true;
    } catch (_) {
      _notice(context, 'Le blocage a échoué. Réessayez.');
      return false;
    }
  }
}

class _ReportDialog extends StatefulWidget {
  final String target;
  final String kind;
  final int? annonceId;
  final String? messageId;
  const _ReportDialog({required this.target, required this.kind, this.annonceId, this.messageId});
  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  static const reasons = [
    'Fraude ou arnaque', 'Contenu interdit', 'Harcèlement ou menace',
    'Spam', 'Informations trompeuses', 'Autre',
  ];
  String _reason = reasons.first;
  final _details = TextEditingController();
  bool _sending = false;
  String? _error;
  @override
  void dispose() { _details.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_sending) return;
    setState(() { _sending = true; _error = null; });
    try {
      await KotekaSafety.report(
        target: widget.target, kind: widget.kind, reason: _reason,
        details: _details.text, annonceId: widget.annonceId, messageId: widget.messageId,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('Signalement enregistré. Merci.')));
    } catch (_) {
      if (mounted) setState(() { _error = 'Envoi impossible. Vérifiez votre connexion et réessayez.'; _sending = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Signaler ${widget.kind == 'annonce' ? 'l’annonce' : widget.kind == 'message' ? 'le message' : 'l’utilisateur'}'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Le signalement sera transmis à la modération. Il n’est pas montré à la personne signalée.'),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _reason,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Motif'),
          items: reasons.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
          onChanged: _sending ? null : (value) => setState(() => _reason = value ?? reasons.first),
        ),
        const SizedBox(height: 12),
        TextField(controller: _details, enabled: !_sending, maxLength: 500, maxLines: 3,
          decoration: const InputDecoration(labelText: 'Précisions (facultatif)', border: OutlineInputBorder())),
        if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ])),
      actions: [
        TextButton(onPressed: _sending ? null : () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(onPressed: _sending ? null : _submit, child: Text(_sending ? 'Envoi…' : 'Envoyer')),
      ],
    );
  }
}

class KotekaBlockedUsersScreen extends StatefulWidget {
  const KotekaBlockedUsersScreen({super.key});
  @override
  State<KotekaBlockedUsersScreen> createState() => _KotekaBlockedUsersScreenState();
}

class _KotekaBlockedUsersScreenState extends State<KotekaBlockedUsersScreen> {
  late Future<List<Map<String, dynamic>>> _users;
  final Set<String> _pending = {};
  @override
  void initState() { super.initState(); _users = KotekaSafety.blockedUsers(); }

  Future<void> _unblock(String id) async {
    if (_pending.contains(id)) return;
    setState(() => _pending.add(id));
    try {
      await KotekaSafety.unblock(id);
      if (mounted) setState(() => _users = KotekaSafety.blockedUsers());
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de débloquer cet utilisateur.')));
    } finally {
      if (mounted) setState(() => _pending.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text('Utilisateurs bloqués')),
      body: FutureBuilder<List<Map<String, dynamic>>>(future: _users, builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: TextButton(
          onPressed: () => setState(() => _users = KotekaSafety.blockedUsers()), child: const Text('Chargement impossible. Réessayer')));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final rows = snapshot.data!;
        if (rows.isEmpty) return const Center(child: Text('Aucun utilisateur bloqué.'));
        return ListView.separated(itemCount: rows.length, separatorBuilder: (context, index) => const Divider(),
          itemBuilder: (_, i) {
            final row = rows[i];
            final id = row['blocked_id'] as String;
            return ListTile(leading: const Icon(Icons.person_off_outlined), title: Text(row['label'] as String),
              trailing: TextButton(onPressed: _pending.contains(id) ? null : () => _unblock(id), child: const Text('Débloquer')));
          });
      }));
  }
}
