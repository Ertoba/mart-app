import 'package:flutter_test/flutter_test.dart';
import 'package:sixam_mart/features/checkout/domain/models/place_order_body_model.dart';

PlaceOrderBodyModel order({
  String type = 'delivery',
  String payment = 'digital_payment',
  bool selected = true,
  bool isPrescription = false,
  int buyNow = 0,
}) => PlaceOrderBodyModel(
  cart: <OnlineCart>[],
  couponDiscountAmount: 0,
  couponCode: null,
  orderAmount: 10,
  orderType: type,
  paymentMethod: payment,
  storeId: 5,
  distance: 1,
  discountAmount: 0,
  orderNote: '',
  receiverDetails: null,
  parcelCategoryId: null,
  chargePayer: null,
  dmTips: '',
  unavailableItemNote: '',
  cutlery: 0,
  partialPayment: 0,
  guestId: 0,
  isBuyNow: buyNow,
  extraPackagingAmount: null,
  createNewUser: 0,
  password: null,
  isPrescriptionOrder: isPrescription,
  selectedNativeKeepz: selected,
);

void main() {
  test('only selected native Keepz normal orders get enrollment headers', () {
    const Map<String, String> expected = <String, String>{
      'X-Mili-Checkout-Client': 'app',
      'X-Mili-Checkout-Gateway': 'keepz',
    };
    expect(order().checkoutPlacementHeaders(isWeb: false), expected);
    expect(order(type: 'take_away', buyNow: 1)
        .checkoutPlacementHeaders(isWeb: false), expected);
    expect(order().checkoutPlacementHeaders(isWeb: true), isEmpty);
    expect(order(selected: false).checkoutPlacementHeaders(isWeb: false), isEmpty);
    expect(order(type: 'parcel').checkoutPlacementHeaders(isWeb: false), isEmpty);
    expect(order(isPrescription: true).checkoutPlacementHeaders(isWeb: false), isEmpty);
    for (final String p in ['cash_on_delivery', 'wallet', 'offline_payment']) {
      expect(order(payment: p).checkoutPlacementHeaders(isWeb: false), isEmpty);
    }
    expect(order().toJson(), isNot(contains('selectedNativeKeepz')));
    expect(order().toJson(), isNot(contains('X-Mili-Checkout-Gateway')));
  });
}
