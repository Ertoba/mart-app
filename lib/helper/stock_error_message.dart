import 'package:get/get.dart';

/// Translate only known inventory failures. Product names remain literal and
/// arbitrary provider/backend messages are never used as translation keys.
class StockErrorMessage {
  const StockErrorMessage._();

  static String? localize(dynamic body, String? fallback) {
    String? code;
    String? itemName;
    String? message = fallback;
    if (body is Map) {
      code = body['code']?.toString();
      itemName = body['item_name'] is String ? body['item_name'] as String : null;
      final dynamic errors = body['errors'];
      if (errors is List && errors.isNotEmpty && errors.first is Map) {
        final Map error = errors.first as Map;
        code = error['code']?.toString() ?? code;
        message = error['message'] is String ? error['message'] as String : message;
        itemName = error['item_name'] is String ? error['item_name'] as String : itemName;
      }
    }
    final RegExpMatch? legacy = RegExp(
      r'^(.+?)\s+is out of stock[.!]?$', caseSensitive: false,
    ).firstMatch(message?.trim() ?? '');
    final bool knownCode = const <String>{
      'stock', 'out_of_stock', 'item_out_of_stock', 'insufficient_stock',
    }.contains(code?.toLowerCase());
    if (!knownCode && legacy == null) return null;
    final String name = (itemName ?? legacy?.group(1) ?? '').trim();
    return name.isEmpty
        ? 'out_of_stock'.tr
        : 'item_out_of_stock_message'.trParams(<String, String>{'item': name});
  }
}
