/// A missing participant is a permanently closed conversation.
/// An unavailable row or failed lookup must never enable sending.
enum ConversationAccess {
  checking,
  open,
  closed,
  unavailable;

  static ConversationAccess fromRow(Map<String, dynamic>? row, String? uid) {
    if (row == null || uid == null || uid.isEmpty) return unavailable;
    final buyer = row['buyer_id'] as String?;
    final seller = row['seller_id'] as String?;
    if (uid != buyer && uid != seller) return unavailable;
    if (buyer == null || buyer.isEmpty || seller == null || seller.isEmpty) {
      return closed;
    }
    return open;
  }
}
