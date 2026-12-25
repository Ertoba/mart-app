/// The completed order's own module determines its copy, not the user's current tab.
String orderDeliveredStatusKey(String? moduleType, {String? orderType}) {
  if (orderType == 'parcel' || moduleType == 'parcel') {
    return 'reached_your_destination_thanks_for_choosing';
  }
  switch (moduleType) {
    case 'food':
      return 'enjoy_your_food';
    case 'ecommerce':
      return 'order_delivered_technology_message';
    case 'grocery':
      return 'order_delivered_grocery_message';
    case 'pharmacy':
      return 'order_delivered_pharmacy_message';
    default:
      return 'order_delivered_generic_message';
  }
}

/// History previews are short; keep the approved technology wording.
String orderDeliveredHistoryKey(String? moduleType, {String? orderType}) {
  if (orderType == 'parcel' || moduleType == 'parcel') {
    return 'order_history_generic_delivered';
  }
  switch (moduleType) {
    case 'food':
      return 'will_enjoy_your_food';
    case 'ecommerce':
      return 'order_history_technology_delivered';
    case 'grocery':
      return 'order_history_grocery_delivered';
    case 'pharmacy':
      return 'order_history_pharmacy_delivered';
    default:
      return 'order_history_generic_delivered';
  }
}

/// A preparation preview should describe the order's own module.
String orderPreparingHistoryKey(String? moduleType, {String? orderType}) {
  if (orderType == 'parcel' || moduleType == 'parcel') {
    return 'order_history_preparing_parcel';
  }
  switch (moduleType) {
    case 'food':
      return 'order_history_preparing_food';
    case 'ecommerce':
      return 'your_item_are_preparing';
    case 'grocery':
      return 'order_history_preparing_grocery';
    case 'pharmacy':
      return 'order_history_preparing_pharmacy';
    default:
      return 'order_history_preparing_generic';
  }
}
