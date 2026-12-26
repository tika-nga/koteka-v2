/// Conversation Koteka entre un acheteur et un vendeur.
class Chat {
  final String id;
  final String type;
  final String? title;

  final int? annonceId;
  final String? buyerId;
  final String? sellerId;

  final DateTime createdAt;
  DateTime? lastMessageAt;

  // Informations de l'annonce associée.
  String? annonceTitle;
  String? annonceImageUrl;

  // Informations du dernier message.
  String? lastMessageText;
  String? lastMessageSenderId;
  String? lastMessageId;
  DateTime? lastMessageCreatedAt;
  DateTime? lastMessageReadAt;
  int? unreadMessagesCount;

  // Compatibilité avec ChatScreen.
  DateTime? deletedAt;

  Chat({
    required this.id,
    this.type = 'private',
    this.title,
    this.annonceId,
    this.buyerId,
    this.sellerId,
    required this.createdAt,
    this.lastMessageAt,
    this.annonceTitle,
    this.annonceImageUrl,
    this.lastMessageText,
    this.lastMessageSenderId,
    this.lastMessageId,
    this.lastMessageCreatedAt,
    this.lastMessageReadAt,
    this.unreadMessagesCount,
    this.deletedAt,
  });

  factory Chat.fromJson(
    Map<String, dynamic> json,
  ) {
    final rawAnnonceId =
        json['annonce_id'];

    return Chat(
      id: json['id'].toString(),

      type:
          (json['type'] ?? 'private')
              .toString(),

      title:
          json['title']?.toString(),

      annonceId:
          rawAnnonceId is int
              ? rawAnnonceId
              : int.tryParse(
                  rawAnnonceId
                          ?.toString() ??
                      '',
                ),

      buyerId:
          json['buyer_id']?.toString(),

      sellerId:
          json['seller_id']?.toString(),

      createdAt:
          DateTime.tryParse(
            json['created_at']
                    ?.toString() ??
                '',
          ) ??
          DateTime.now(),

      lastMessageAt:
          DateTime.tryParse(
        json['updated_at']?.toString() ??
            json['last_message_at']
                ?.toString() ??
            '',
      ),

      deletedAt:
          DateTime.tryParse(
        json['deleted_at']?.toString() ??
            '',
      ),
    );
  }

  bool get isReadOnly => buyerId == null || buyerId!.isEmpty ||
      sellerId == null || sellerId!.isEmpty;

  /// Only the receiver can display the read status of the latest message.
  /// If another received message remains unread, keep the unread marker instead.
  bool isLastMessageReadFor(String? currentUserId) {
    if (currentUserId == null ||
        currentUserId.isEmpty ||
        isReadOnly ||
        (buyerId != currentUserId && sellerId != currentUserId) ||
        lastMessageId == null ||
        lastMessageSenderId == null ||
        lastMessageSenderId!.isEmpty ||
        lastMessageSenderId == currentUserId ||
        lastMessageReadAt == null) {
      return false;
    }
    return !isUnreadFor(currentUserId);
  }

  bool isUnreadFor(
    String currentUserId,
  ) {
    if (isReadOnly || (buyerId != currentUserId && sellerId != currentUserId)) {
      return false;
    }
    if (unreadMessagesCount != null) return unreadMessagesCount! > 0;
    if (lastMessageId == null) return false;

    if (lastMessageSenderId == null) {
      return false;
    }

    if (lastMessageSenderId ==
        currentUserId) {
      return false;
    }

    return lastMessageReadAt == null;
  }
}
