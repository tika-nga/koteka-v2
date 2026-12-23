import 'package:flutter/material.dart';

/// A display-only thumbnail. The surrounding list row opens the conversation,
/// never the listing. Deleted listing photos are not copied or retained.
class KotekaConversationThumbnail extends StatelessWidget {
  final String? imageUrl;
  final bool disabled;

  const KotekaConversationThumbnail({
    super.key,
    required this.imageUrl,
    required this.disabled,
  });

  static const grayscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  Widget _placeholder() => Container(
    width: 52,
    height: 52,
    color: disabled ? Colors.grey.shade200 : const Color(0xFFECECF2),
    child: Icon(
      disabled ? Icons.person_off_outlined : Icons.chat_bubble_outline,
      color: disabled ? Colors.grey.shade600 : const Color(0xFF10145E),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim();
    final Widget thumbnail = url == null || url.isEmpty
      ? _placeholder()
      : Image.network(url, width: 52, height: 52, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _placeholder());
    return Semantics(
      label: disabled ? 'Compte désactivé, miniature grisée' : 'Miniature de conversation',
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: disabled ? ColorFiltered(colorFilter: grayscale, child: thumbnail) : thumbnail,
      ),
    );
  }
}
