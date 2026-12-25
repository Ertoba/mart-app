import 'package:sixam_mart/features/order/domain/models/order_model.dart';

/// Isolated read-only tracking state for one mounted tracking route.
/// Other order screens and their in-flight requests cannot overwrite it.
class OrderTrackingSnapshot {
  final String? orderId;
  OrderModel? _order;
  int _generation = 0;
  bool _disposed = false;

  OrderTrackingSnapshot(this.orderId);

  OrderModel? get order => _order;

  /// A later request invalidates earlier responses even for the same order.
  /// Invalid, mismatched or failed responses never replace the last valid view.
  Future<bool> refresh(Future<OrderModel?> Function() fetch) async {
    if (_disposed || orderId == null || orderId!.isEmpty) return false;
    final generation = ++_generation;
    OrderModel? candidate;
    try {
      candidate = await fetch();
    } catch (_) {
      return false;
    }
    if (_disposed || generation != _generation ||
        candidate?.id == null || candidate!.id.toString() != orderId) {
      return false;
    }
    _order = candidate;
    return true;
  }

  void dispose() {
    _disposed = true;
    _generation++;
  }
}
