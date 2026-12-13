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

  test('review is not a decline or permission to reload', () async {
    final KeepzPaymentLifecycle flow = KeepzPaymentLifecycle(
      readPaymentStatus: () async => read(409, 'review'),
    );
    expect(await flow.resolve(), 'review');
    expect(flow.isCompleted, isTrue);
    expect(flow.mayReloadHostedPage, isFalse);
  });
}
