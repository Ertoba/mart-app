import 'package:flutter_test/flutter_test.dart';
import 'package:sixam_mart/features/payment/services/keepz_payment_lifecycle.dart';

void main() {
  String? read(int statusCode, String state, [String? provider]) =>
      KeepzPaymentLifecycle.backendStatus(
        statusCode: statusCode,
        body: {'state': state, 'provider_status': provider},
        confirmedFailureOnly: true,
        includeHostedRecoveryState: true,
      );

  test('only verified INITIAL permits the original hosted GET', () async {
    final List<String?> replies = [read(200, 'active', 'INITIAL'),
      read(200, 'active', 'PROCESSING'), read(409, 'unknown')];
    final KeepzPaymentLifecycle flow = KeepzPaymentLifecycle(
      readPaymentStatus: () async => replies.removeAt(0),
    );
    const String initial = 'https://app.keepz.me/payment';
    expect(await flow.resolve(), isNull);
    expect(KeepzPaymentLifecycle.canReloadInitialHostedUrl(
        verifiedInitial: flow.mayReloadHostedPage, initialUrl: initial,
        currentUrl: initial), isTrue);
    expect(KeepzPaymentLifecycle.canReloadInitialHostedUrl(
        verifiedInitial: flow.mayReloadHostedPage, initialUrl: initial,
        currentUrl: 'https://bank.example/3ds'), isFalse);
    expect(await flow.resolve(), isNull);
    expect(flow.mayReloadHostedPage, isFalse);
    expect(await flow.resolve(), isNull);
    expect(flow.mayReloadHostedPage, isFalse);
  });

  test('a confirmed retryable decline is handled in the open sheet', () async {
    final KeepzPaymentLifecycle flow = KeepzPaymentLifecycle(
      readPaymentStatus: () async => read(200, 'ready', 'FAILED'),
    );
    final String? status = await flow.resolve(terminalHint: 'fail');
    expect(status, KeepzPaymentLifecycle.hostedDeclined);
    expect(flow.isCompleted, isTrue);
    bool stayedInSheet = false;
    expect(KeepzPaymentLifecycle.keepFailureInSheet(
        status, () => stayedInSheet = true), isTrue);
    expect(stayedInSheet, isTrue);
    expect(await flow.resolve(), isNull);
  });

  test('no automatic reopen for pending, ambiguous, or closed orders', () {
    expect(read(200, 'active', 'PROCESSING'), isNull);
    expect(read(409, 'unknown'), isNull);
    expect(read(200, 'ready', 'CANCELED'), 'fail');
    expect(read(200, 'ready', 'EXPIRED'), 'fail');
    expect(read(200, 'terminal', 'FAILED'), 'fail');
    expect(read(200, 'paid', 'FAILED'), 'success');
  });

  test('automatic reopening is bounded until an explicit retry', () {
    final KeepzHostedDeclineReopen guard = KeepzHostedDeclineReopen();
    expect(guard.claim('fail'), isFalse);
    expect(guard.claim(KeepzPaymentLifecycle.hostedDeclined), isTrue);
    expect(guard.claim(KeepzPaymentLifecycle.hostedDeclined), isFalse);
    guard.armAfterUserRetry();
    expect(guard.claim(KeepzPaymentLifecycle.hostedDeclined), isTrue);
  });

  test('review is not a decline or permission to reload', () async {
    final KeepzPaymentLifecycle flow = KeepzPaymentLifecycle(
      readPaymentStatus: () async => read(409, 'review'),
    );
    expect(await flow.resolve(), 'review');
    expect(flow.isCompleted, isTrue);
    expect(flow.mayReloadHostedPage, isFalse);
  });
}
