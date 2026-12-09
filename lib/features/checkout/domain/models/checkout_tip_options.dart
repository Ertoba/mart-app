/// Presets for customer order checkout. Parcel tips use their own options.
abstract final class CheckoutTipOptions {
  static const List<String> amounts = ['0', '5', '10', '15', '20', 'custom'];

  static int indexFromSaved(String saved) {
    final int index = saved == 'custom' ? -1 : amounts.indexOf(saved);
    return index < 0 ? 0 : index;
  }

  static String amountAt(int index) =>
      index >= 0 && index < amounts.length ? amounts[index] : amounts.first;
}
