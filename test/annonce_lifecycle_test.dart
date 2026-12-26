import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/models/annonce_lifecycle.dart';

void main() {
  test('renewal opens seven days before expiration and closes at expiry', () {
    final end = DateTime.utc(2027, 7, 1, 12);
    bool can(DateTime now, {bool active = true}) => canRenewAnnonce(
      expiresAt: end, isActive: active, now: now,
    );
    expect(can(end.subtract(const Duration(days: 7, seconds: 1))), isFalse);
    expect(can(end.subtract(const Duration(days: 7))), isTrue);
    expect(can(end.subtract(const Duration(seconds: 1))), isTrue);
    expect(can(end), isFalse);
    expect(can(end.add(const Duration(seconds: 1))), isFalse);
    expect(can(end.subtract(const Duration(days: 1)), active: false), isFalse);
    expect(canRenewAnnonce(expiresAt: null, isActive: true, now: end), isFalse);
  });
}
