/// The reorder dialog clears only the existing cart of the order's store.
/// Last-order cards may have an ID but omit the module type; use the matching
/// module's type, never a default restaurant or the current unrelated module.
String reorderResetDescriptionKey(String? orderModuleType, String? matchingModuleType) {
  final providedType = orderModuleType?.trim();
  final type = providedType != null && providedType.isNotEmpty
      ? providedType
      : matchingModuleType;
  switch (type) {
    case 'food':
      return 'reorder_reset_restaurant';
    case 'pharmacy':
      return 'reorder_reset_pharmacy';
    case 'grocery':
      return 'reorder_reset_market';
    default:
      return 'reorder_reset_store';
  }
}
