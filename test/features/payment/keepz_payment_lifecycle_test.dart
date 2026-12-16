import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/features/checkout/domain/models/payment_model.dart';
import 'package:sixam_mart/features/dashboard/widgets/payment_incomplete_bottomsheet.dart';
import 'package:sixam_mart/features/payment/domain/models/keepz_payment_intent.dart';
import 'package:sixam_mart/features/payment/services/keepz_order_payment_service.dart';
import 'package:sixam_mart/features/payment/services/keepz_payment_lifecycle.dart';

void main() {
  test('checkout order return is a neutral signal and is separate from wallet', () async {
    int signals = 0;
    final subscription = KeepzOrderReturn.events.listen((_) => signals++);
    expect(KeepzOrderReturn.consume(Uri.parse('mili-customer://payment-return/wallet')), isFalse);
    expect(KeepzOrderReturn.consume(Uri.parse('${KeepzOrderReturn.url}?flag=success')), isFalse);
    expect(KeepzOrderReturn.consume(Uri.parse(KeepzOrderReturn.url)), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(signals, 1);
    await subscription.cancel();
  });

  test('order cancel return is not authoritative; decline stays recoverable', () async {
    String? backend;
    final lifecycle = KeepzPaymentLifecycle(
      readPaymentStatus: () async => backend,
      verifyCancelHint: true,
    );
    expect(await lifecycle.resolve(terminalHint: 'cancel'), isNull);
    expect(lifecycle.isCompleted, isFalse);
    backend = 'fail';
    expect(await lifecycle.resolve(terminalHint: 'cancel'), 'fail');
    expect(lifecycle.isCompleted, isTrue);
  });

  test('background status distinguishes an unconfirmed session from decline', () {
    for (final state in ['ready', 'absent', 'active', 'unknown']) {
      expect(KeepzPaymentLifecycle.backendStatus(statusCode: 200,
        body: {'state': state}, confirmedFailureOnly: true), isNull);
    }
    expect(KeepzPaymentLifecycle.backendStatus(statusCode: 200,
      body: {'state': 'terminal'}, confirmedFailureOnly: true), 'fail');
    expect(KeepzPaymentLifecycle.backendStatus(statusCode: 200,
      body: {'state': 'paid'}, confirmedFailureOnly: true), 'success');
    for (final status in ['failed', 'failure', 'canceled', 'cancelled', 'expired']) {
      expect(KeepzPaymentLifecycle.backendStatus(statusCode: 200,
        body: {'state': 'ready', 'provider_status': status}, confirmedFailureOnly: true), 'fail');
    }
    expect(KeepzPaymentLifecycle.backendStatus(statusCode: 200,
      body: {'state': 'active', 'provider_status': 'failed'}, confirmedFailureOnly: true), isNull);
    expect(KeepzPaymentLifecycle.backendStatus(statusCode: 409,
      body: {'state': 'ready', 'provider_status': 'failed'}, confirmedFailureOnly: true), isNull);
  });
  test('only a verified order failure is kept in the opt-in payment sheet', () {
    int recoveries = 0;
    void recover() { recoveries++; }
    for (final status in <String?>[null, 'success', 'cancel', 'superseded']) {
      expect(KeepzPaymentLifecycle.keepFailureInSheet(status, recover), isFalse);
    }
    expect(KeepzPaymentLifecycle.keepFailureInSheet('fail', null), isFalse);
    expect(KeepzPaymentLifecycle.keepFailureInSheet('fail', recover), isTrue);
    expect(recoveries, 1);
  });

  testWidgets('a dismissed Keepz order leaves other reminders available', (
    _,
  ) async {
    SharedPreferences.setMockInitialValues({
      'dismissed_keepz_payment_order.1001': true,
      'dismissed_keepz_payment_order.1002': true,
    });
    final preferences = await SharedPreferences.getInstance();
    Get.put(preferences);
    addTearDown(() => Get.delete<SharedPreferences>(force: true));

    expect(
      PaymentIncompleteBottomSheet.wasDismissed(
        PaymentModel(orderID: '1001', paymentMethod: 'keepz'),
      ),
      isTrue,
    );
    expect(
      PaymentIncompleteBottomSheet.wasDismissed(
        PaymentModel(orderID: '1002', paymentMethod: 'keepz'),
      ),
      isTrue,
    );
    expect(
      PaymentIncompleteBottomSheet.wasDismissed(
        PaymentModel(orderID: '1003', paymentMethod: 'keepz'),
      ),
      isFalse,
    );
  });

  test('localized cancellation conflict is shown as pending', () {
    const message = 'გაუქმების მოთხოვნა მიღებულია.';
    final result = KeepzOrderPaymentService.decodeAction(
      statusCode: 409,
      payload: {
        'identical_code': 'already_exists_409',
        'message': 'Already exists',
        'errors': [
          {'code': 'payment_cancellation_pending', 'message': message},
        ],
      },
      successState: 'success',
      fallbackMessage: 'Try again',
    );
    expect(result.isCancellationPending, isTrue);
    expect(result.isSuccess, isFalse);
    expect(result.message, message);
  });

  test('active hosted payment can be resumed in the sheet', () {
    final result = KeepzOrderPaymentService.decodeAction(
      statusCode: 200,
      payload: {'state': 'active', 'order_id': 1001},
      successState: 'ready',
      fallbackMessage: 'Try again',
    );
    expect(result.isReady, isTrue);
    expect(result.isPaid, isFalse);
  });

  test(
    'hosted checkout stays embedded even when bank handoff is preferred',
    () {
      final intent = KeepzPaymentIntent.fromJson({
        'url': 'https://app.keepz.me/pay?test=1',
        'action': 'bottom_sheet_webview',
      });
      expect(intent.shouldOpenBankApp(externalFirst: true), isFalse);
      expect(intent.shouldOpenBankApp(externalFirst: false), isFalse);
      const bank = KeepzPaymentIntent(
        url: 'https://bank.example/pay',
        action: 'external_non_browser',
      );
      expect(bank.shouldOpenBankApp(externalFirst: true), isTrue);
      expect(bank.shouldOpenBankApp(externalFirst: false), isFalse);
      expect(
        () => KeepzPaymentIntent.fromJson({'url': 'javascript:alert(1)'}),
        throwsFormatException,
      );
    },
  );

  test('a success redirect alone cannot declare the order paid', () async {
    String? backend;
    final lifecycle = KeepzPaymentLifecycle(
      readPaymentStatus: () async => backend,
    );
    expect(await lifecycle.resolve(terminalHint: 'success'), isNull);
    expect(lifecycle.isCompleted, isFalse);
    backend = 'success';
    expect(await lifecycle.resolve(), 'success');
    expect(lifecycle.isCompleted, isTrue);
    expect(await lifecycle.resolve(terminalHint: 'success'), isNull);
  });

  test('concurrent callbacks produce one terminal result', () async {
    final response = Completer<String?>();
    int reads = 0;
    final lifecycle = KeepzPaymentLifecycle(
      readPaymentStatus: () {
        reads++;
        return response.future;
      },
    );
    final first = lifecycle.resolve(terminalHint: 'success');
    expect(await lifecycle.resolve(terminalHint: 'success'), isNull);
    response.complete('success');
    expect(await first, 'success');
    expect(reads, 1);
  });

  test(
    'unknown and network errors can be retried without clearing payment',
    () async {
      int reads = 0;
      final lifecycle = KeepzPaymentLifecycle(
        readPaymentStatus: () async {
          if (++reads == 1) throw StateError('offline');
          return reads == 2 ? null : 'fail';
        },
      );
      expect(await lifecycle.resolve(terminalHint: 'fail'), isNull);
      expect(await lifecycle.resolve(), isNull);
      expect(await lifecycle.resolve(), 'fail');
      expect(lifecycle.isCompleted, isTrue);
    },
  );

  test('cancel is neutral and makes no provider/status write', () async {
    int reads = 0;
    final lifecycle = KeepzPaymentLifecycle(
      readPaymentStatus: () async {
        reads++;
        return 'success';
      },
    );
    expect(await lifecycle.resolve(terminalHint: 'cancel'), 'cancel');
    expect(reads, 0);
  });

  test('only successful authoritative responses can report paid', () {
    expect(
      KeepzPaymentLifecycle.backendStatus(
        statusCode: 500,
        body: {'payment_status': 'paid'},
      ),
      isNull,
    );
    expect(
      KeepzPaymentLifecycle.backendStatus(
        statusCode: 200,
        body: {'state': 'active', 'payment_status': 'unpaid'},
      ),
      isNull,
    );
    expect(
      KeepzPaymentLifecycle.backendStatus(
        statusCode: 200,
        body: {'state': 'paid'},
      ),
      'success',
    );
    expect(
      KeepzPaymentLifecycle.backendStatus(
        statusCode: 200,
        body: {'state': 'superseded'},
      ),
      'superseded',
    );
  });

  test('terminal URLs require the configured origin and exact path', () {
    String? hint(String url) => KeepzPaymentLifecycle.terminalHint(
      url,
      baseUrl: 'https://mili.ge',
      returnScheme: 'mili',
    );
    expect(hint('https://mili.ge/payment-success'), 'success');
    expect(hint('https://mili.ge/payment-fail?anything=1'), 'fail');
    expect(hint('https://mili.ge/payment-cancel'), 'cancel');
    expect(hint('https://evil.example/payment-success'), isNull);
    expect(hint('http://mili.ge/payment-success'), isNull);
    expect(hint('https://mili.ge:444/payment-success'), isNull);
    expect(hint('https://mili.ge/payment-success/forged'), isNull);
    expect(hint('mili://payment-return/order?flag=paid'), 'success');
  });
}
