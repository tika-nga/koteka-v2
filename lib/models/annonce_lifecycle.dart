/// Server remains authoritative. The button appears only during the last
/// seven days of an active listing, not after its expiry.
bool canRenewAnnonce({
  required DateTime? expiresAt,
  required bool isActive,
  required DateTime now,
}) {
  if (!isActive || expiresAt == null || !expiresAt.isAfter(now)) return false;
  return !now.isBefore(expiresAt.subtract(const Duration(days: 7)));
}

String annonceDeadlineLabel(DateTime date) {
  final local = date.toLocal();
  final d = local.day.toString().padLeft(2, '0');
  final m = local.month.toString().padLeft(2, '0');
  return '$d/$m/${local.year}';
}
