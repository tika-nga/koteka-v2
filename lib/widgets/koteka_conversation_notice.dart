import 'package:flutter/material.dart';
import '../models/conversation_access.dart';

class KotekaConversationNotice extends StatelessWidget {
  final ConversationAccess access;
  const KotekaConversationNotice({super.key, required this.access});

  @override
  Widget build(BuildContext context) {
    final closed = access == ConversationAccess.closed;
    final text = closed
        ? 'Compte désactivé. Vous pouvez consulter les messages précédents, mais vous ne pouvez plus envoyer de message.'
        : access == ConversationAccess.checking
            ? 'Vérification de la conversation…'
            : 'Conversation indisponible. Envoi désactivé jusqu’à vérification.';
    return Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        const Icon(Icons.lock_outline),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ]),
    );
  }
}
