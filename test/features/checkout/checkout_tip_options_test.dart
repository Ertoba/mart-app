import 'package:flutter_test/flutter_test.dart';
import 'package:sixam_mart/features/checkout/domain/models/checkout_tip_options.dart';

void main() {
  test('order checkout offers 5, 10, 15 and 20 plus no tip or custom', () {
    expect(CheckoutTipOptions.amounts, ['0', '5', '10', '15', '20', 'custom']);
  });

  test('saved tips are restored by amount, not position', () {
    for (final String amount in CheckoutTipOptions.amounts.where((amount) => amount != 'custom')) {
      expect(
        CheckoutTipOptions.amountAt(CheckoutTipOptions.indexFromSaved(amount)),
        amount,
      );
    }
    expect(CheckoutTipOptions.indexFromSaved('15'), 3);
  });

  test('unsupported saved amounts and invalid indexes fall back to no tip', () {
    for (final String saved in ['', '40', 'custom', '-5', '2']) {
      expect(CheckoutTipOptions.indexFromSaved(saved), 0);
    }
    expect(CheckoutTipOptions.amountAt(-1), '0');
    expect(CheckoutTipOptions.amountAt(5), 'custom');
    expect(CheckoutTipOptions.amountAt(6), '0');
  });
}
