import 'package:flutter/material.dart';
import '../models/message.dart';

/// The label "Lu" is reserved for the user who received and read a message.
/// A sender only sees the sending indicator, irrespective of the read receipt.
class KotekaMessageReadStatus extends StatelessWidget {
  final Message message;
  final String? currentUserId;

  const KotekaMessageReadStatus({
    super.key,
    required this.message,
    required this.currentUserId,
  });

  @override
  Widget build(BuildContext context) {
    final userId = currentUserId;
    if (userId == null || userId.isEmpty || message.senderId.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: message.senderId == userId
          ? const Tooltip(
              message: 'Envoyé',
              child: Icon(Icons.done, size: 15, color: Colors.white70),
            )
          : KotekaReceivedReadStatus(isRead: message.readAt != null),
    );
  }
}

/// Explicit, readable recipient-only badge, also used in the chat list.
class KotekaReceivedReadStatus extends StatelessWidget {
  final bool isRead;

  const KotekaReceivedReadStatus({super.key, required this.isRead});

  @override
  Widget build(BuildContext context) {
    final color = isRead ? Colors.green.shade800 : Colors.grey.shade700;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isRead) ...[
          Icon(Icons.check_circle_outline, size: 15, color: color),
          const SizedBox(width: 3),
        ],
        Text(
          isRead ? 'Lu' : 'Non lu',
          style: TextStyle(fontSize: 11, color: color),
        ),
      ],
    );
  }
}
