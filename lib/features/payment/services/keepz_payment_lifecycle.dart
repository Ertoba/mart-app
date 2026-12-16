import 'dart:async';

/// Resolves callback hints against the authoritative Backend payment state.
/// Neither a hosted page nor an app-link can declare an order paid.
class KeepzPaymentLifecycle {
  static const String hostedDeclined = 'hosted_declined';

  final Future<String?> Function() readPaymentStatus;
  final bool verifyCancelHint;
  bool _checking = false;
  bool _completed = false;
  bool _mayReloadHostedPage = false;

  KeepzPaymentLifecycle({required this.readPaymentStatus, this.verifyCancelHint = false});

  bool get isChecking => _checking;
  bool get isCompleted => _completed;
  bool get mayReloadHostedPage => _mayReloadHostedPage;

  /// A null hint means an explicit status check or return from a bank app.
  Future<String?> resolve({String? terminalHint}) async {
    if (_completed || _checking) {
      return null;
    }
    if (terminalHint == 'cancel' && !verifyCancelHint) {
      _completed = true;
      return 'cancel';
    }
    if (terminalHint != null &&
        terminalHint != 'success' &&
        terminalHint != 'fail' && terminalHint != 'cancel') {
      return null;
    }

    _checking = true;
    _mayReloadHostedPage = false;
    try {
      final String? status = await readPaymentStatus();
      _mayReloadHostedPage = status == 'hosted_initial';
      if (status == 'success' || status == 'fail' || status == hostedDeclined ||
          status == 'superseded' || status == 'review') {
        _completed = true;
        return status;
      }
      // Unknown/active payments remain in the sheet and can be checked again.
      return null;
    } catch (_) {
      return null;
    } finally {
      _checking = false;
    }
  }

  /// An order checkout can replace the hosted content in its current modal.
  /// Wallet and compatibility callers that do not opt in still receive fail.
  static bool keepFailureInSheet(String? status, void Function()? showRecovery) {
    if ((status != 'fail' && status != hostedDeclined) || showRecovery == null) {
      return false;
    }
    showRecovery();
    return true;
  }

  static String? backendStatus({
    required int? statusCode,
    required dynamic body,
    bool confirmedFailureOnly = false,
    bool includeHostedRecoveryState = false,
  }) {
    if (body is! Map || (statusCode != 200 && statusCode != 409)) {
      return null;
    }
    final String state = body['state']?.toString().toLowerCase() ?? '';
    if (state == 'review') return includeHostedRecoveryState ? 'review' : null;
    if (statusCode != 200) return null;
    final String paymentStatus =
        body['payment_status']?.toString().toLowerCase() ?? '';
    if (state == 'paid' || paymentStatus == 'paid') {
      return 'success';
    }
    if (state == 'superseded') {
      return 'superseded';
    }
    // Order recovery returns ready after all attempts are closed; its verified
    // provider status distinguishes a real decline from a never-started order.
    final String providerStatus = body['provider_status']?.toString().trim().toLowerCase() ?? '';
    if (includeHostedRecoveryState && state == 'active' && providerStatus == 'initial') {
      return 'hosted_initial';
    }
    if (includeHostedRecoveryState && state == 'ready' &&
        (providerStatus == 'failed' || providerStatus == 'failure')) {
      return hostedDeclined;
    }
    final bool verifiedClosedAttempt = state == 'ready' && const <String>{
      'failed', 'failure', 'canceled', 'cancelled', 'expired',
    }.contains(providerStatus);
    if (state == 'terminal' || verifiedClosedAttempt ||
        (!confirmedFailureOnly && (state == 'ready' || state == 'absent'))) {
      return 'fail';
    }
    return null;
  }

  static bool canReloadInitialHostedUrl({required bool verifiedInitial,
    required String initialUrl, required String? currentUrl}) =>
      verifiedInitial && currentUrl == initialUrl;

  static String? terminalHint(
    String? url, {
    required String baseUrl,
    required String returnScheme,
  }) {
    if (url == null || url.isEmpty) {
      return null;
    }
    final Uri? uri = Uri.tryParse(url);
    if (uri != null &&
        uri.scheme == returnScheme &&
        uri.host == 'payment-return') {
      return _normalizeStatus(
        uri.queryParameters['status'] ?? uri.queryParameters['flag'],
      );
    }

    final Uri? baseUri = Uri.tryParse(baseUrl);
    if (uri == null ||
        baseUri == null ||
        uri.scheme.toLowerCase() != baseUri.scheme.toLowerCase() ||
        uri.host.toLowerCase() != baseUri.host.toLowerCase() ||
        uri.port != baseUri.port) {
      return null;
    }
    final String basePath = baseUri.path == '/'
        ? ''
        : baseUri.path.replaceFirst(RegExp(r'/$'), '');
    final String path = uri.path.replaceFirst(RegExp(r'/$'), '');
    for (final String status in <String>['success', 'fail', 'cancel']) {
      if (path == '$basePath/payment-$status') {
        return status;
      }
    }
    return null;
  }

  static String? _normalizeStatus(String? status) {
    switch (status?.toLowerCase()) {
      case 'success':
      case 'paid':
        return 'success';
      case 'fail':
      case 'failed':
      case 'failure':
        return 'fail';
      case 'cancel':
      case 'canceled':
      case 'cancelled':
        return 'cancel';
    }
    return null;
  }
}

/// At most one automatic reopen per user-initiated sequence. A rejected new
/// session must not create an unbounded loop of provider attempts.
class KeepzHostedDeclineReopen {
  bool _used = false;

  bool claim(String status) {
    if (_used || status != KeepzPaymentLifecycle.hostedDeclined) return false;
    _used = true;
    return true;
  }

  void armAfterUserRetry() => _used = false;
}

 
/// A bank/browser return resumes verification; it carries no order or status.
class KeepzOrderReturn {
  static const String url = 'mili-customer://payment-return/checkout-order';
  static final StreamController<void> _events = StreamController<void>.broadcast();
  static Stream<void> get events => _events.stream;

  static bool matches(Uri uri) => uri.toString() == url;
  static bool consume(Uri uri) {
    if (!matches(uri)) return false;
    _events.add(null);
    return true;
  }
}
