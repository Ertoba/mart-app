import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persist only the random checkout key. No address, cart, or credential is
/// stored here. The server binds the key to the original request fingerprint.
class CheckoutIdempotency {
  static final Random _random = Random.secure();

  static String scope({String? authorization, String? guestId, String? moduleId}) {
    final bool authenticated = authorization != null &&
        authorization != '' && authorization != 'Bearer null' &&
        authorization != 'Bearer ';
    final String owner = authenticated ? 'user:$authorization' : 'guest:${guestId ?? ''}';
    return 'mili.mobile.checkout.${sha256.convert(utf8.encode('$owner|${moduleId ?? ''}'))}';
  }

  static Future<String> acquire(SharedPreferences preferences, String scope) async {
    final String? previous = preferences.getString(scope);
    if (previous != null && RegExp(r'^mili-mobile-[a-f0-9]{32}$').hasMatch(previous)) {
      return previous;
    }
    final String nonce = List<String>.generate(
      16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final String key = 'mili-mobile-$nonce';
    if (!await preferences.setString(scope, key)) {
      // SharedPreferences updates its memory cache even if persistence fails.
      await preferences.reload();
      throw StateError('Checkout key was not persisted');
    }
    return key;
  }

  static String? _errorCode(dynamic body) {
    final dynamic errors = body is Map ? body['errors'] : null;
    if (errors is List && errors.isNotEmpty && errors.first is Map) {
      return errors.first['code']?.toString();
    }
    return null;
  }

  static bool canForget(int? statusCode, dynamic body) {
    if (statusCode == null) return false;
    if (statusCode >= 200 && statusCode < 300) {
      final String orderId = body is Map ? body['order_id']?.toString() ?? '' : '';
      return RegExp(r'^[1-9][0-9]*$').hasMatch(orderId);
    }
    // A structured backend rejection is conclusive, except where the
    // idempotency middleware or a transport status says to reconcile first.
    return statusCode >= 400 && statusCode < 500 &&
        !const <int>{408, 409, 425, 429}.contains(statusCode) &&
        _errorCode(body) != null;
  }

  static bool mustReconcile(int? statusCode, dynamic body) =>
      !canForget(statusCode, body);
}
