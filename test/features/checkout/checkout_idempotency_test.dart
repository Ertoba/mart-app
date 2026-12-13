import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/features/checkout/domain/services/checkout_idempotency.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ambiguous checkout reuses its persisted key after reload', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String scope = CheckoutIdempotency.scope(guestId: '101', moduleId: '3');
    final String key = await CheckoutIdempotency.acquire(prefs, scope);
    expect(key, matches(r'^mili-mobile-[a-f0-9]{32}$'));
    await prefs.reload();
    expect(await CheckoutIdempotency.acquire(prefs, scope), key);
    expect(
        await CheckoutIdempotency.acquire(prefs,
          CheckoutIdempotency.scope(guestId: '102', moduleId: '3')),
        isNot(key));
    await prefs.remove(scope);
    expect(await CheckoutIdempotency.acquire(prefs, scope), isNot(key));
  });

  test('only a definite result releases the retry key', () {
    expect(CheckoutIdempotency.canForget(201, {'order_id': 91}), isTrue);
    expect(CheckoutIdempotency.canForget(200, {'order_id': '91'}), isTrue);
    for (final int? status in <int?>[null, 1, 200, 408, 409, 429, 502]) {
      expect(CheckoutIdempotency.canForget(status, {}), isFalse);
    }
    expect(CheckoutIdempotency.canForget(409, {
      'errors': [{'code': 'checkout_in_progress'}],
    }), isFalse);
    expect(CheckoutIdempotency.canForget(422, {
      'errors': [{'code': 'validation_error'}],
    }), isTrue);
  });
}
