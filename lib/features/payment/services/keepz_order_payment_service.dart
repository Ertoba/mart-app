import 'package:get/get.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/util/app_constants.dart';

class KeepzOrderActionResult {
  final String state;
  final String message;

  const KeepzOrderActionResult({required this.state, required this.message});

  bool get isReady => state == 'ready' || state == 'active';
  bool get isPaid => state == 'paid';
  bool get isSuccess => state == 'success';
  bool get isCancellationPending => state == 'cancellation_pending';
}

class KeepzOrderPaymentService {
  static const _cardsUri = '/api/v1/customer/keepz-cards';

  static Future<Map<String, dynamic>?> savedCards(String orderId) async {
    final response = await Get.find<ApiClient>().getData(
      '$_cardsUri?order_id=$orderId', handleError: false,
    );
    final body = response.body;
    if (response.statusCode != 200 || body is! Map<String, dynamic> ||
        body['enabled'] != true || body['amount'] is! num ||
        body['currency'] is! String || body['cards'] is! List) {
      return null;
    }
    return body;
  }

  static Future<bool> forgetCard(String cardId) async {
    final response = await Get.find<ApiClient>().deleteData(
      '$_cardsUri/$cardId', handleError: false,
    );
    return response.statusCode == 204;
  }

  static Future<Map<String, dynamic>> cardIntent({
    required String orderId,
    required bool save,
    String? cardId,
    num? amount,
    String? currency,
  }) async {
    final response = await Get.find<ApiClient>().postData(
      '/api/v1/customer/order-payment/$orderId/intent',
      <String, dynamic>{
        'payment_platform': 'app',
        if (save) 'save_card': true,
        'saved_card_id': ?cardId,
        if (cardId != null) 'expected_amount': amount,
        if (cardId != null) 'expected_currency': currency,
      },
      handleError: false,
    );
    final body = response.body;
    if (body is! Map<String, dynamic> || body['order_id'].toString() != orderId) {
      throw 'გადახდის დაწყება ვერ დადასტურდა. გადაამოწმე შეკვეთის სტატუსი.';
    }
    if (body['state'] == 'paid' || response.statusCode == 202) return body;
    if (response.statusCode != 200) {
      throw 'ბარათით გადახდა ვერ დაიწყო. გადაამოწმე შეკვეთის სტატუსი.';
    }
    return body;
  }

  static Future<KeepzOrderActionResult> prepareRetry({
    required String orderId,
    required String guestId,
    required bool resumeActive,
  }) async {
    return _postAction(
      orderId: orderId,
      guestId: guestId,
      action: 'prepare-retry',
      successState: 'ready',
      resumeActive: resumeActive,
      fallbackMessage:
          'წინა გადახდის სტატუსი უსაფრთხოდ ვერ დადასტურდა. სცადე მოგვიანებით.',
    );
  }

  static Future<KeepzOrderActionResult> switchToCod({
    required String orderId,
    required String guestId,
  }) async {
    return _postAction(
      orderId: orderId,
      guestId: guestId,
      action: 'switch-to-cod',
      successState: 'success',
      fallbackMessage: 'ადგილზე გადახდაზე უსაფრთხოდ გადასვლა ვერ მოხერხდა.',
    );
  }

  static Future<bool> cancelOrder({
    required String orderId,
    required String guestId,
  }) async {
    final ApiClient apiClient = Get.find<ApiClient>();
    final Map<String, String> body = <String, String>{
      '_method': 'put',
      'order_id': orderId,
      'reason': 'Checkout address changed before Keepz payment',
      'silent_payment_replacement': '1',
    };
    if (guestId.isNotEmpty) {
      body['guest_id'] = guestId;
    }

    final response = await apiClient.postData(
      AppConstants.orderCancelUri,
      body,
      handleError: false,
    );
    return response.statusCode == 200;
  }

  static Future<KeepzOrderActionResult> requestCancellation({
    required String orderId,
    required String guestId,
  }) async {
    final response = await Get.find<ApiClient>().postData(
      AppConstants.orderCancelUri,
      <String, String>{
        '_method': 'put',
        'order_id': orderId,
        'reason': 'Digital payment issue',
        if (guestId.isNotEmpty) 'guest_id': guestId,
      },
      handleError: false,
    );
    return decodeAction(
      statusCode: response.statusCode,
      payload: response.body,
      successState: 'success',
      fallbackMessage: 'something_went_wrong'.tr,
    );
  }

  static Future<KeepzOrderActionResult> _postAction({
    required String orderId,
    required String guestId,
    required String action,
    required String successState,
    required String fallbackMessage,
    bool resumeActive = false,
  }) async {
    final ApiClient apiClient = Get.find<ApiClient>();
    final Map<String, String> body = <String, String>{};
    if (guestId.isNotEmpty) {
      body['guest_id'] = guestId;
    }
    if (resumeActive) {
      body['resume_active'] = '1';
    }

    final response = await apiClient.postData(
      '/api/v1/customer/order-payment/$orderId/$action',
      body,
      handleError: false,
    );
    return decodeAction(
      statusCode: response.statusCode,
      payload: response.body,
      successState: successState,
      fallbackMessage: fallbackMessage,
    );
  }

  static KeepzOrderActionResult decodeAction({
    required int? statusCode,
    required dynamic payload,
    required String successState,
    required String fallbackMessage,
  }) {
    final dynamic content = payload is Map && payload['content'] is Map
        ? payload['content']
        : payload;
    final String state = content is Map
        ? content['state']?.toString().toLowerCase() ?? ''
        : '';
    final String paymentStatus = content is Map
        ? content['payment_status']?.toString().toLowerCase() ?? ''
        : '';
    final String errorCode = _errorCode(payload);

    if (state == 'paid' ||
        paymentStatus == 'paid' ||
        errorCode == 'order_already_paid') {
      return KeepzOrderActionResult(
        state: 'paid',
        message: _message(payload, 'შეკვეთა უკვე გადახდილია.'),
      );
    }

    if (statusCode == 200) {
      return KeepzOrderActionResult(
        state: state.isNotEmpty ? state : successState,
        message: _message(payload, ''),
      );
    }

    return KeepzOrderActionResult(
      state: errorCode == 'payment_cancellation_pending'
          ? 'cancellation_pending'
          : (state.isNotEmpty ? state : 'blocked'),
      message: _message(payload, fallbackMessage),
    );
  }

  static String _errorCode(dynamic payload) {
    if (payload is! Map) {
      return '';
    }
    final dynamic errors = payload['errors'];
    if (errors is List && errors.isNotEmpty && errors.first is Map) {
      return (errors.first as Map)['code']?.toString() ?? '';
    }
    return '';
  }

  static String _message(dynamic payload, String fallback) {
    if (payload is Map) {
      final dynamic errors = payload['errors'];
      if (errors is List && errors.isNotEmpty && errors.first is Map) {
        final String errorMessage =
            (errors.first as Map)['message']?.toString() ?? '';
        if (errorMessage.isNotEmpty) {
          return errorMessage;
        }
      }
      final String direct = payload['message']?.toString() ?? '';
      if (direct.isNotEmpty && payload['identical_code'] != 'already_exists_409') {
        return direct;
      }
    }
    return fallback;
  }
}
