import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/common/widgets/custom_button.dart';
import 'package:sixam_mart/common/widgets/custom_snackbar.dart';
import 'package:sixam_mart/features/checkout/widgets/payment_failed_dialog.dart';
import 'package:sixam_mart/features/location/domain/models/zone_response_model.dart';
import 'package:sixam_mart/features/order/domain/models/order_model.dart';
import 'package:sixam_mart/features/payment/domain/models/keepz_payment_intent.dart';
import 'package:sixam_mart/features/payment/domain/models/keepz_payment_option.dart';
import 'package:sixam_mart/features/payment/services/keepz_order_payment_service.dart';
import 'package:sixam_mart/features/payment/services/keepz_payment_lifecycle.dart';
import 'package:sixam_mart/features/splash/controllers/splash_controller.dart';
import 'package:sixam_mart/helper/address_helper.dart';
import 'package:sixam_mart/helper/auth_helper.dart';
import 'package:sixam_mart/helper/route_helper.dart';
import 'package:sixam_mart/util/app_constants.dart';
import 'package:sixam_mart/util/dimensions.dart';
import 'package:sixam_mart/util/styles.dart';
import 'package:url_launcher/url_launcher.dart';

class KeepzNativePaymentScreen extends StatefulWidget {
  final OrderModel orderModel;
  final bool isCashOnDelivery;
  final String paymentMethod;
  final String guestId;
  final String contactNumber;
  final bool createAccount;
  final int? createUserId;
  final String? keepzMethodKey;

  const KeepzNativePaymentScreen({
    super.key,
    required this.orderModel,
    required this.isCashOnDelivery,
    required this.paymentMethod,
    required this.guestId,
    required this.contactNumber,
    this.createAccount = false,
    this.createUserId,
    this.keepzMethodKey,
  });

  @override
  State<KeepzNativePaymentScreen> createState() =>
      _KeepzNativePaymentScreenState();
}

class KeepzPaymentLauncher {
  /// Reuses the checkout WebView sheet without order navigation or order IDs.
  /// A wallet's own authenticated status reader remains authoritative.
  static Future<String?> showHosted({
    required String initialUrl,
    required Future<String?> Function() resolvePaymentStatus,
    @visibleForTesting WidgetBuilder? paymentContentBuilder,
  }) {
    final BuildContext context = Get.overlayContext ?? Get.context!;
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 320),
        reverseDuration: Duration(milliseconds: 220),
      ),
      builder: paymentContentBuilder ?? (BuildContext context) => _KeepzWebViewSheet(
        initialUrl: initialUrl,
        resolvePaymentStatus: resolvePaymentStatus,
      ),
    );
  }

  static Future<String?> show({
    required OrderModel orderModel,
    required bool isCashOnDelivery,
    required String paymentMethod,
    required String guestId,
    required String contactNumber,
    required bool createAccount,
    int? createUserId,
    String? keepzMethodKey,
    Future<void> Function()? onPaymentSuccess,
    @visibleForTesting WidgetBuilder? paymentContentBuilder,
  }) async {
    final BuildContext context = Get.overlayContext ?? Get.context!;
    final String? status = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 320),
        reverseDuration: Duration(milliseconds: 220),
      ),
      builder: paymentContentBuilder ?? (BuildContext context) => _KeepzBottomSheetFlow(
        orderModel: orderModel,
        isCashOnDelivery: isCashOnDelivery,
        paymentMethod: paymentMethod,
        guestId: guestId,
        contactNumber: contactNumber,
        createAccount: createAccount,
        createUserId: createUserId,
        keepzMethodKey: keepzMethodKey,
      ),
    );

    if (status == null ||
        status == 'superseded' ||
        status == 'cancel' ||
        status == 'dismissed') {
      return null;
    }

    if (status != 'success' && status != 'fail') {
      return null;
    }

    if (status == 'fail') {
      showCustomSnackBar(
        'გადახდა ვერ შესრულდა. შეგიძლიათ სცადოთ სხვა გადახდის მეთოდი.',
      );
      return status;
    }

    if (onPaymentSuccess != null) {
      await onPaymentSuccess();
    }
    _navigateOrderPaymentResult(
      status: status,
      orderId: orderModel.id.toString(),
      contactNumber: contactNumber,
      createAccount: createAccount,
      guestId: guestId,
    );
    return status;
  }

  static Future<String?> _readClosedOrderPaymentStatus({
    required String orderId,
    required String guestId,
    bool confirmedFailureOnly = false,
    bool singleCheck = false,
    bool includeHostedRecoveryState = false,
  }) async {
    final ApiClient apiClient = Get.find<ApiClient>();
    final String guestQuery = guestId.isNotEmpty
        ? '?guest_id=${Uri.encodeQueryComponent(guestId)}'
        : '';
    final List<int> retryDelaysMs = singleCheck ? const <int>[0] : const <int>[0, 500, 900, 1400];

    for (final int delayMs in retryDelaysMs) {
      if (delayMs > 0) {
        await Future<void>.delayed(Duration(milliseconds: delayMs));
      }

      final response = await apiClient.getData(
        '/api/v1/customer/order-payment/$orderId/status$guestQuery',
        handleError: false,
      );
      final String? status = KeepzPaymentLifecycle.backendStatus(
        statusCode: response.statusCode,
        body: response.body,
        confirmedFailureOnly: confirmedFailureOnly,
        includeHostedRecoveryState: includeHostedRecoveryState,
      );
      if (status != null) {
        return status;
      }
    }

    return null;
  }

  static void _navigateOrderPaymentResult({
    required String status,
    required String orderId,
    required String contactNumber,
    required bool createAccount,
    required String guestId,
  }) {
    if (status != 'success') {
      return;
    }

    // The awaited modal has already closed itself with its own context. Never
    // pop an unrelated overlay that may have opened while awaiting the result.
    Get.offNamed(
      RouteHelper.getOrderSuccessRoute(
        orderId,
        contactNumber,
        createAccount: createAccount,
        guestId: guestId,
      ),
    );
  }
}

class _KeepzBottomSheetFlow extends StatefulWidget {
  final OrderModel orderModel;
  final bool isCashOnDelivery;
  final String paymentMethod;
  final String guestId;
  final String contactNumber;
  final bool createAccount;
  final int? createUserId;
  final String? keepzMethodKey;

  const _KeepzBottomSheetFlow({
    required this.orderModel,
    required this.isCashOnDelivery,
    required this.paymentMethod,
    required this.guestId,
    required this.contactNumber,
    required this.createAccount,
    required this.createUserId,
    required this.keepzMethodKey,
  });

  @override
  State<_KeepzBottomSheetFlow> createState() => _KeepzBottomSheetFlowState();
}

class _KeepzBottomSheetFlowState extends State<_KeepzBottomSheetFlow>
    with WidgetsBindingObserver {
  String? _hostedUrl;
  String? _statusMessage;
  bool _isLoading = true;
  bool _awaitingExternalPayment = false;
  bool _checkingStatus = false;
  bool _startingAttempt = false;
  bool _replaceVerifiedFailure = false;
  bool _savedCardPending = false;
  bool _removingCard = false;
  Map<String, dynamic>? _cardChoices;
  final KeepzHostedDeclineReopen _declineReopen = KeepzHostedDeclineReopen();

  KeepzPaymentOption get _selectedOption =>
      KeepzPaymentOption.fromKey(widget.keepzMethodKey) ??
      KeepzPaymentOption.defaultOption;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadCardChoices());
    });
  }

  Future<void> _loadCardChoices() async {
    if (!mounted) return;
    if (AuthHelper.isLoggedIn() && widget.orderModel.userId != 0 &&
        !widget.createAccount && ['hosted', 'card'].contains(_selectedOption.flow)) {
      Map<String, dynamic>? choices;
      try {
        choices = await KeepzOrderPaymentService.savedCards(widget.orderModel.id.toString())
            .timeout(const Duration(seconds: 4));
      } catch (_) {
        // The existing one-time payment is still available.
      }
      if (!mounted) return;
      if (choices != null && (choices['amount'] as num) > 0) {
        setState(() => _cardChoices = choices);
        return;
      }
    }
    await _startSelectedPayment();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingExternalPayment) {
      unawaited(_resolveExternalPayment());
    }
  }

  Future<void> _startSelectedPayment({bool saveCard = false, String? savedCardId}) async {
    if (!mounted || _startingAttempt || _checkingStatus) {
      return;
    }
    if (_savedCardPending) {
      await _resolveExternalPayment();
      return;
    }
    _startingAttempt = true;
    final choices = _cardChoices;
    if (choices != null) setState(() => _cardChoices = null);
    final bool replaceFailedAttempt = _replaceVerifiedFailure;
    final KeepzPaymentOption option = replaceFailedAttempt ? KeepzPaymentOption.card : _selectedOption;

    try {
      final KeepzOrderActionResult preparation =
          await KeepzOrderPaymentService.prepareRetry(
            orderId: widget.orderModel.id.toString(),
            guestId: widget.guestId,
            resumeActive: !replaceFailedAttempt && option.flow == 'hosted',
          );
      if (preparation.isPaid) {
        if (mounted) {
          Navigator.of(context).pop('success');
        }
        return;
      }
      if (!mounted) {
        return;
      }
      if (!preparation.isReady ||
          (replaceFailedAttempt && preparation.state != 'ready')) {
        throw preparation.message;
      }

      final KeepzPaymentIntent intent;
      if (saveCard || savedCardId != null) {
        final result = await KeepzOrderPaymentService.cardIntent(
          orderId: widget.orderModel.id.toString(), save: saveCard,
          cardId: savedCardId, amount: choices?['amount'] as num?,
          currency: choices?['currency'] as String?,
        );
        if (!mounted) return;
        if (result['state'] == 'paid') {
          Navigator.of(context).pop('success');
          return;
        }
        if (result['state'] == 'pending') {
          setState(() {
            _savedCardPending = true;
            _awaitingExternalPayment = true;
            _isLoading = false;
            _statusMessage = 'გადახდა მოწმდება. შეგიძლია გადაამოწმო სტატუსი.';
          });
          return;
        }
        intent = KeepzPaymentIntent.fromJson(result);
      } else {
        intent = await _fetchIntent(flow: option.flow, provider: option.provider);
      }

      if (!mounted) {
        return;
      }
      _replaceVerifiedFailure = false;
      final bool shouldTryExternal = intent.shouldOpenBankApp(
        externalFirst: option.externalFirst,
      );
      if (shouldTryExternal && await _openExternalBankApp(intent.url)) {
        if (!mounted) {
          return;
        }
        setState(() {
          _isLoading = false;
          _awaitingExternalPayment = true;
          _statusMessage =
              'გადახდის დასრულების შემდეგ დაბრუნდი აპში და სტატუსი გადამოწმდება.';
        });
        return;
      }

      if (mounted) {
        setState(() {
          _isLoading = false;
          _hostedUrl = intent.url;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _statusMessage = _readableError(error);
        });
      }
    } finally {
      _startingAttempt = false;
      if (mounted && _savedCardPending) unawaited(_resolveExternalPayment());
    }
  }

  void _showVerifiedFailure([String status = 'fail']) {
    if (!mounted) {
      return;
    }
    final bool reopen = _declineReopen.claim(status);
    setState(() {
      _hostedUrl = null;
      _replaceVerifiedFailure = true;
      _savedCardPending = false;
      _awaitingExternalPayment = false;
      _checkingStatus = false;
      _isLoading = reopen;
      _statusMessage = reopen
          ? null
          : 'გადახდა ვერ შესრულდა. შეგიძლია იმავე შეკვეთაზე ხელახლა სცადო.';
    });
    if (reopen) {
      // Replace only the hosted session, never the sheet or the MILI order.
      unawaited(_startSelectedPayment());
    }
  }

  Future<KeepzPaymentIntent> _fetchIntent({
    required String flow,
    required String provider,
  }) async {
    final String customerId = widget.orderModel.userId == 0
        ? widget.guestId
        : widget.orderModel.userId.toString();

    final Map<String, String> queryParameters = <String, String>{
      'customer_id': customerId,
      'order_id': widget.orderModel.id.toString(),
      'payment_method': widget.paymentMethod,
      'payment_platform': 'app',
      'keepz_flow': flow,
    };

    if (provider.isNotEmpty) {
      queryParameters['keepz_provider'] = provider;
    }

    if (GetPlatform.isIOS) {
      queryParameters['callback'] = _buildIosPaymentReturnUrl();
    }

    final Uri uri = Uri.parse(
      '${AppConstants.baseUrl}/payment-mobile/keepz-intent',
    ).replace(queryParameters: queryParameters);

    final http.Response response = await http.get(uri).timeout(
      const Duration(seconds: 35),
      onTimeout: () => throw 'გადახდის გვერდი დროულად ვერ გაიხსნა. გადაამოწმეთ სტატუსი.',
    );
    dynamic decodedBody;
    try {
      decodedBody = jsonDecode(response.body);
    } catch (_) {
      decodedBody = null;
    }

    if (response.statusCode != 200 || decodedBody is! Map<String, dynamic>) {
      throw _extractBackendMessage(decodedBody);
    }

    return KeepzPaymentIntent.fromJson(decodedBody);
  }

  Future<bool> _openExternalBankApp(String url) async {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null) {
      return false;
    }

    try {
      return await launchUrl(
        uri,
        mode: LaunchMode.externalNonBrowserApplication,
      );
    } catch (_) {
      return false;
    }
  }

  String _buildIosPaymentReturnUrl() {
    return Uri(
      scheme: AppConstants.customerPaymentReturnScheme,
      host: 'payment-return',
      path: '/order',
      queryParameters: <String, String>{
        'id': widget.orderModel.id.toString(),
        'contact_number': widget.contactNumber,
        'create_account': widget.createAccount.toString(),
        'guest_id': widget.createAccount
            ? (widget.createUserId?.toString() ?? widget.guestId)
            : widget.guestId,
      },
    ).toString();
  }

  Future<void> _resolveExternalPayment() async {
    if (_checkingStatus || _startingAttempt) {
      return;
    }

    setState(() {
      _checkingStatus = true;
    });

    final String? status =
        await KeepzPaymentLauncher._readClosedOrderPaymentStatus(
          orderId: widget.orderModel.id.toString(),
          guestId: widget.guestId,
          confirmedFailureOnly: true,
        );

    if (!mounted) {
      return;
    }

    if (KeepzPaymentLifecycle.keepFailureInSheet(status, _showVerifiedFailure)) {
      return;
    }
    if (status != null) {
      Navigator.of(context).pop(status);
      return;
    }

    showCustomSnackBar(
      'გადახდა ჯერ არ დადასტურებულა. სტატუსი მოგვიანებით გადაამოწმე.',
    );

    if (mounted) {
      setState(() {
        _checkingStatus = false;
      });
    }
  }

  String _extractBackendMessage(dynamic decodedBody) {
    if (decodedBody is Map<String, dynamic>) {
      if ((decodedBody['message'] as String?)?.isNotEmpty ?? false) {
        final message = decodedBody['message'] as String;
        if (message.toLowerCase().contains('not.found') ||
            message == 'order-payment' ||
            message == 'Data not found') {
          return 'Keepz payment could not be initialized';
        }
        return message;
      }

      final dynamic errors = decodedBody['errors'];
      if (errors is Map && (errors['message'] as String?)?.isNotEmpty == true) {
        final message = errors['message'] as String;
        if (message.toLowerCase().contains('not.found')) {
          return 'Keepz payment could not be initialized';
        }
        return message;
      }
      if (errors is List && errors.isNotEmpty) {
        final dynamic firstError = errors.first;
        if (firstError is Map<String, dynamic> &&
            ((firstError['message'] as String?)?.isNotEmpty ?? false)) {
          return firstError['message'] as String;
        }
      }
    }

    return 'Keepz გადახდის ინიციალიზაცია ვერ მოხერხდა';
  }

  String _readableError(dynamic error) {
    if (error is String && error.isNotEmpty) {
      return error;
    }

    return 'გადახდა ვერ შესრულდა';
  }

  Future<void> _forgetSavedCard(String id) async {
    if (_removingCard) return;
    setState(() => _removingCard = true);
    try {
      final removed = await KeepzOrderPaymentService.forgetCard(id);
      if (!mounted) return;
      if (!removed) {
        showCustomSnackBar('ბარათის წაშლა ვერ მოხერხდა');
        return;
      }
      final choices = _cardChoices;
      if (choices != null) {
        setState(() => _cardChoices = {
          ...choices,
          'cards': (choices['cards'] as List)
              .where((card) => card is Map && card['id'] != id).toList(),
        });
      }
    } catch (_) {
      if (mounted) showCustomSnackBar('ბარათის წაშლა ვერ მოხერხდა');
    } finally {
      if (mounted) setState(() => _removingCard = false);
    }
  }

  Widget _buildCardChoices(Map<String, dynamic> choices) {
    final amount = '${(choices['amount'] as num).toStringAsFixed(2)} ${choices['currency']}';
    final cards = (choices['cards'] as List).whereType<Map<String, dynamic>>();
    return SafeArea(child: SingleChildScrollView(
      padding: const EdgeInsets.all(Dimensions.paddingSizeLarge),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('გადახდა · $amount', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: Dimensions.paddingSizeDefault),
        for (final card in cards)
          if (card['id'] is String && card['last_four'] is String)
            ListTile(
              leading: const Icon(Icons.credit_card),
              title: Text('${card['brand'] ?? 'ბარათი'} •••• ${card['last_four']}'),
              subtitle: Text('გადახდა · $amount'),
              onTap: _removingCard ? null : () => _startSelectedPayment(savedCardId: card['id'] as String),
              trailing: IconButton(
                tooltip: 'ბარათის წაშლა', icon: const Icon(Icons.delete_outline),
                onPressed: _removingCard ? null : () => _forgetSavedCard(card['id'] as String),
              ),
            ),
        FilledButton(
          onPressed: _removingCard ? null : () => _startSelectedPayment(),
          child: const Text('გაგრძელება Keepz-ით'),
        ),
        OutlinedButton(
          onPressed: _removingCard ? null : () => _startSelectedPayment(saveCard: true),
          child: const Text('ახალი ბარათით გადახდა და დამახსოვრება'),
        ),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    // Only the content changes; the opaque modal surface stays mounted.
    final choices = _cardChoices;
    if (choices != null) return _keepzSheetSurface(context, child: _buildCardChoices(choices));
    return _keepzSheetSurface(context,
      child: _hostedUrl != null
          ? _KeepzWebViewSheet(
              key: const ValueKey<String>('keepz-webview'),
              initialUrl: _hostedUrl!,
              onVerifiedFailure: _showVerifiedFailure,
              embeddedInOrderSheet: true,
              resolvePaymentStatus: () =>
                  KeepzPaymentLauncher._readClosedOrderPaymentStatus(
                    orderId: widget.orderModel.id.toString(),
                    guestId: widget.guestId,
                    confirmedFailureOnly: true,
                    singleCheck: true,
                    includeHostedRecoveryState: true,
                  ),
            )
          : _KeepzLoadingSheet(
              key: const ValueKey<String>('keepz-loading'),
              option: _selectedOption,
              embeddedInOrderSheet: true,
              isRecovery: _replaceVerifiedFailure,
              isLoading: _isLoading || _checkingStatus,
              statusMessage: _statusMessage,
              onRetry: () {
                if (_startingAttempt || _checkingStatus) {
                  return;
                }
                setState(() {
                  _isLoading = true;
                  _statusMessage = null;
                });
                _declineReopen.armAfterUserRetry();
                unawaited(_startSelectedPayment());
              },
              onCheckStatus: _resolveExternalPayment,
            ),
    );
  }
}

class _KeepzNativePaymentScreenState extends State<KeepzNativePaymentScreen>
    with WidgetsBindingObserver {
  String? _loadingKey;
  String? _statusMessage;
  bool _awaitingExternalPayment = false;
  bool _checkingStatus = false;
  bool _autoStarted = false;
  bool _preparingSheetOpen = false;
  double? _maximumCodOrderAmount;

  KeepzPaymentOption get _selectedOption =>
      KeepzPaymentOption.fromKey(widget.keepzMethodKey) ??
      KeepzPaymentOption.defaultOption;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_startSelectedPayment());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingExternalPayment) {
      unawaited(_resolveClosedOrderPayment());
    }
  }

  void _initData() {
    for (final ZoneData zData
        in AddressHelper.getUserAddressFromSharedPref()?.zoneData ??
            <ZoneData>[]) {
      for (final Modules module in zData.modules ?? <Modules>[]) {
        if (module.id == Get.find<SplashController>().module?.id) {
          _maximumCodOrderAmount = module.pivot?.maximumCodOrderAmount;
          break;
        }
      }
    }
  }

  Future<void> _startSelectedPayment() async {
    if (_autoStarted || !mounted) {
      return;
    }

    _autoStarted = true;
    final KeepzPaymentOption option = _selectedOption;

    if (option.requiresPersonalNumber) {
      final String? personalNumber = await _requestInstallmentPersonalNumber();
      if (!mounted) {
        return;
      }
      if (personalNumber == null || personalNumber.isEmpty) {
        setState(() {
          _statusMessage =
              'გადახდა არ დაწყებულა. გასაგრძელებლად გახსენი გადახდა ხელახლა.';
        });
        return;
      }

      await _runPaymentAction(
        loadingKey: option.key,
        flow: option.flow,
        provider: option.provider,
        personalNumber: personalNumber,
        externalFirst: option.externalFirst,
      );
      return;
    }

    await _runPaymentAction(
      loadingKey: option.key,
      flow: option.flow,
      provider: option.provider,
      externalFirst: option.externalFirst,
    );
  }

  Future<void> _retrySelectedPayment() async {
    _autoStarted = false;
    await _startSelectedPayment();
  }

  Future<void> _runPaymentAction({
    required String loadingKey,
    required String flow,
    required String provider,
    required bool externalFirst,
    String? personalNumber,
  }) async {
    if (_loadingKey != null) {
      return;
    }

    setState(() {
      _loadingKey = loadingKey;
      _statusMessage = null;
    });

    await _openPreparingBottomSheet();

    try {
      final KeepzOrderActionResult preparation =
          await KeepzOrderPaymentService.prepareRetry(
            orderId: widget.orderModel.id.toString(),
            guestId: widget.guestId,
            resumeActive: flow == 'hosted',
          );
      if (preparation.isPaid) {
        await _closePreparingBottomSheet();
        _navigateOrderPaymentResult('success');
        return;
      }
      if (!preparation.isReady) {
        throw preparation.message;
      }

      final KeepzPaymentIntent intent = await _fetchIntent(
        flow: flow,
        provider: provider,
        personalNumber: personalNumber,
      );

      final bool shouldTryExternal = intent.shouldOpenBankApp(
        externalFirst: externalFirst,
      );
      if (shouldTryExternal && await _openExternalBankApp(intent.url)) {
        await _closePreparingBottomSheet();
        if (!mounted) {
          return;
        }
        setState(() {
          _awaitingExternalPayment = true;
          _statusMessage =
              'გადახდის დასრულების შემდეგ დაბრუნდი აპში და სტატუსი გადამოწმდება.';
        });
        return;
      }

      await _closePreparingBottomSheet();
      await _openHostedBottomSheet(intent.url);
    } catch (error) {
      await _closePreparingBottomSheet();
      showCustomSnackBar(_readableError(error));
    } finally {
      if (mounted) {
        setState(() {
          _loadingKey = null;
        });
      }
    }
  }

  Future<void> _openPreparingBottomSheet() async {
    if (_preparingSheetOpen || !mounted) {
      return;
    }

    _preparingSheetOpen = true;
    unawaited(
      Get.bottomSheet<void>(
        _KeepzPreparingSheet(option: _selectedOption),
        backgroundColor: Colors.transparent,
        isDismissible: false,
        enableDrag: false,
        isScrollControlled: true,
      ).whenComplete(() {
        _preparingSheetOpen = false;
      }),
    );

    await Future<void>.delayed(const Duration(milliseconds: 120));
  }

  Future<void> _closePreparingBottomSheet() async {
    if (_preparingSheetOpen && Get.isBottomSheetOpen == true) {
      Get.back();
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  }

  Future<KeepzPaymentIntent> _fetchIntent({
    required String flow,
    required String provider,
    String? personalNumber,
  }) async {
    final String customerId = widget.orderModel.userId == 0
        ? widget.guestId
        : widget.orderModel.userId.toString();

    final Map<String, String> queryParameters = <String, String>{
      'customer_id': customerId,
      'order_id': widget.orderModel.id.toString(),
      'payment_method': widget.paymentMethod,
      'payment_platform': 'app',
      'keepz_flow': flow,
      'keepz_provider': provider,
    };

    if (personalNumber != null && personalNumber.isNotEmpty) {
      queryParameters['personal_number'] = personalNumber;
      queryParameters['is_foreign'] = 'false';
    }

    if (GetPlatform.isIOS) {
      queryParameters['callback'] = _buildIosPaymentReturnUrl();
    }

    final Uri uri = Uri.parse(
      '${AppConstants.baseUrl}/payment-mobile/keepz-intent',
    ).replace(queryParameters: queryParameters);

    final http.Response response = await http.get(uri).timeout(
      const Duration(seconds: 35),
      onTimeout: () => throw 'გადახდის გვერდი დროულად ვერ გაიხსნა. გადაამოწმეთ სტატუსი.',
    );
    dynamic decodedBody;
    try {
      decodedBody = jsonDecode(response.body);
    } catch (_) {
      decodedBody = null;
    }

    if (response.statusCode != 200 || decodedBody is! Map<String, dynamic>) {
      throw _extractBackendMessage(decodedBody);
    }

    return KeepzPaymentIntent.fromJson(decodedBody);
  }

  Future<bool> _openExternalBankApp(String url) async {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null) {
      return false;
    }

    try {
      return await launchUrl(
        uri,
        mode: LaunchMode.externalNonBrowserApplication,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> _openHostedBottomSheet(String url) async {
    if (!mounted) {
      return;
    }

    final String? status = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      isDismissible: false,
      enableDrag: false,
      builder: (BuildContext context) {
        return _KeepzWebViewSheet(
          initialUrl: url,
          resolvePaymentStatus: () =>
              KeepzPaymentLauncher._readClosedOrderPaymentStatus(
                orderId: widget.orderModel.id.toString(),
                guestId: widget.guestId,
              ),
        );
      },
    );

    if (!mounted) {
      return;
    }

    if (status == 'success' || status == 'fail') {
      _navigateOrderPaymentResult(status!);
    } else {
      // Compatibility routes must not reveal an empty Scaffold after X/back.
      // New checkout/parcel callers open the launcher directly; for a legacy
      // caller, close only this still-current owned route, never global backs.
      final NavigatorState navigator = Navigator.of(context);
      if (ModalRoute.of(context)?.isCurrent == true && navigator.canPop()) {
        navigator.pop();
      } else {
        setState(() {
          _statusMessage = 'გადახდა არ დასრულებულა. შეგიძლიათ კვლავ გახსნათ გადახდა.';
        });
      }
    }
  }

  Future<String?> _requestInstallmentPersonalNumber() {
    final TextEditingController controller = TextEditingController();

    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            final String value = controller.text.trim();
            final bool isValid = value.length == 9 || value.length == 11;

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(Dimensions.radiusLarge),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Center(
                        child: Container(
                          width: 42,
                          height: 5,
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).disabledColor.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'დაყავი 4 ნაწილად',
                        style: robotoBold.copyWith(
                          fontSize: Dimensions.fontSizeLarge,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'გაგრძელებისთვის შეიყვანე პირადი ნომერი.',
                        style: robotoRegular.copyWith(
                          color: Theme.of(context).hintColor,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: controller,
                        keyboardType: TextInputType.number,
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(11),
                        ],
                        decoration: InputDecoration(
                          labelText: 'პირადი ნომერი',
                          hintText: '9 ან 11 ციფრი',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              Dimensions.radiusSmall,
                            ),
                          ),
                        ),
                        onChanged: (_) => setSheetState(() {}),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('დახურვა'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: CustomButton(
                              buttonText: 'გაგრძელება',
                              onPressed: isValid
                                  ? () => Navigator.of(context).pop(value)
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(controller.dispose);
  }

  String _buildIosPaymentReturnUrl() {
    return Uri(
      scheme: AppConstants.customerPaymentReturnScheme,
      host: 'payment-return',
      path: '/order',
      queryParameters: <String, String>{
        'id': widget.orderModel.id.toString(),
        'contact_number': widget.contactNumber,
        'create_account': widget.createAccount.toString(),
        'guest_id': widget.createAccount
            ? (widget.createUserId?.toString() ?? widget.guestId)
            : widget.guestId,
      },
    ).toString();
  }

  Future<void> _resolveClosedOrderPayment() async {
    if (_checkingStatus || !Get.currentRoute.startsWith(RouteHelper.payment)) {
      return;
    }

    setState(() {
      _checkingStatus = true;
    });

    final String? status =
        await KeepzPaymentLauncher._readClosedOrderPaymentStatus(
          orderId: widget.orderModel.id.toString(),
          guestId: widget.guestId,
        );

    if (!mounted) {
      return;
    }

    if (status == 'success' || status == 'fail') {
      _navigateOrderPaymentResult(status!);
      return;
    }

    if (status == 'superseded') {
      setState(() {
        _checkingStatus = false;
        _statusMessage =
            'გადახდის მეთოდი შეიცვალა. წინა საბანკო გადახდა აღარ არის აქტიური.';
      });
      return;
    }

    setState(() {
      _checkingStatus = false;
      _statusMessage =
          'გადახდა ჯერ არ დადასტურებულა. საჭიროების შემთხვევაში სტატუსი ხელახლა გადაამოწმე.';
    });
  }

  void _navigateOrderPaymentResult(String status) {
    if (!Get.currentRoute.startsWith(RouteHelper.payment)) {
      return;
    }

    if (status == 'superseded') {
      if (mounted) {
        setState(() {
          _checkingStatus = false;
          _statusMessage =
              'გადახდის მეთოდი შეიცვალა. წინა საბანკო გადახდა აღარ არის აქტიური.';
        });
      }
      return;
    }

    if (status == 'success') {
      Get.offNamed(
        RouteHelper.getOrderSuccessRoute(
          widget.orderModel.id.toString(),
          widget.contactNumber,
          createAccount: widget.createAccount,
          guestId: widget.guestId,
        ),
      );
      return;
    }

    if (status != 'fail') {
      return;
    }

    Get.offNamed(
      RouteHelper.getDigitalPaymentFailedScreen(
        widget.orderModel.id.toString(),
        createAccount: widget.createAccount,
      ),
    );
  }

  String _extractBackendMessage(dynamic decodedBody) {
    if (decodedBody is Map<String, dynamic>) {
      if ((decodedBody['message'] as String?)?.isNotEmpty ?? false) {
        return decodedBody['message'] as String;
      }

      final dynamic errors = decodedBody['errors'];
      if (errors is List && errors.isNotEmpty) {
        final dynamic firstError = errors.first;
        if (firstError is Map<String, dynamic> &&
            ((firstError['message'] as String?)?.isNotEmpty ?? false)) {
          return firstError['message'] as String;
        }
      }
    }

    return 'Keepz გადახდის ინიციალიზაცია ვერ მოხერხდა';
  }

  String _readableError(dynamic error) {
    if (error is String && error.isNotEmpty) {
      return error;
    }

    return 'გადახდა ვერ შესრულდა';
  }

  Future<bool?> _exitApp() {
    return Get.dialog(
      PaymentFailedDialog(
        orderID: widget.orderModel.id.toString(),
        orderAmount: widget.orderModel.orderAmount,
        maxCodOrderAmount: _maximumCodOrderAmount,
        orderType: widget.orderModel.orderType,
        isCashOnDelivery: widget.isCashOnDelivery,
        guestId: widget.createAccount
            ? widget.createUserId.toString()
            : widget.guestId,
        paymentMethod: 'keepz',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        await _exitApp();
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).cardColor,
        body: SafeArea(
          child: Center(
            child: _statusMessage == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.all(Dimensions.paddingSizeLarge),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _StatusCard(
                          message: _statusMessage!,
                          checkingStatus: _checkingStatus,
                          onCheckStatus: _resolveClosedOrderPayment,
                        ),
                        const SizedBox(height: Dimensions.paddingSizeDefault),
                        CustomButton(
                          buttonText: 'გადახდის გახსნა',
                          isLoading: _loadingKey != null,
                          onPressed: _loadingKey == null
                              ? _retrySelectedPayment
                              : null,
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _KeepzPreparingSheet extends StatelessWidget {
  final KeepzPaymentOption option;

  const _KeepzPreparingSheet({required this.option});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Dimensions.radiusLarge),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                color: Theme.of(context).disabledColor.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).primaryColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Image.asset(
                    option.iconAsset,
                    width: 34,
                    height: 34,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'გადახდის მეთოდი',
                        style: robotoRegular.copyWith(
                          color: Theme.of(context).hintColor,
                          fontSize: Dimensions.fontSizeSmall,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        option.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: robotoSemiBold.copyWith(
                          fontSize: Dimensions.fontSizeDefault,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Theme.of(context).primaryColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Widget _keepzSheetSurface(BuildContext context, {required Widget child, bool embedded = false}) {
  if (embedded) return child;
  return FractionallySizedBox(
    heightFactor: 0.96,
    child: Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Dimensions.radiusLarge)),
      ),
      child: child,
    ),
  );
}

class _KeepzLoadingSheet extends StatelessWidget {
  final KeepzPaymentOption option;
  final bool isLoading;
  final bool embeddedInOrderSheet;
  final bool isRecovery;
  final String? statusMessage;
  final VoidCallback onRetry;
  final VoidCallback onCheckStatus;

  const _KeepzLoadingSheet({
    super.key,
    required this.option,
    required this.isLoading,
    this.embeddedInOrderSheet = false,
    this.isRecovery = false,
    required this.statusMessage,
    required this.onRetry,
    required this.onCheckStatus,
  });

  @override
  Widget build(BuildContext context) {
    return _keepzSheetSurface(context,
        embedded: embeddedInOrderSheet,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 6, 8),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 20,
                    color: Theme.of(context).primaryColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'გადახდა',
                      style: robotoBold.copyWith(
                        fontSize: Dimensions.fontSizeDefault,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'დახურვა',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              color: Theme.of(context).disabledColor.withValues(alpha: 0.18),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Container(
                      width: 72,
                      height: 72,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Theme.of(
                          context,
                        ).primaryColor.withValues(alpha: 0.08),
                      ),
                      child: Icon(
                        isRecovery ? Icons.error_outline_rounded : Icons.credit_card_rounded,
                        size: 34,
                        color: Theme.of(context).primaryColor,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      option.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: robotoSemiBold.copyWith(
                        fontSize: Dimensions.fontSizeLarge,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (isLoading) ...<Widget>[
                      SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Theme.of(context).primaryColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'გადახდის უსაფრთხო გვერდი იტვირთება',
                        textAlign: TextAlign.center,
                        style: robotoRegular.copyWith(
                          color: Theme.of(context).hintColor,
                        ),
                      ),
                    ],
                    if (statusMessage != null) ...<Widget>[
                      Text(
                        statusMessage!,
                        textAlign: TextAlign.center,
                        style: robotoRegular.copyWith(
                          color: Theme.of(context).textTheme.bodyLarge!.color,
                        ),
                      ),
                      const SizedBox(height: Dimensions.paddingSizeLarge),
                      Row(
                        children: <Widget>[
                          if (!isRecovery) ...<Widget>[
                            Expanded(
                              child: OutlinedButton(
                                onPressed: isLoading ? null : onCheckStatus,
                                child: const Text('სტატუსის შემოწმება'),
                              ),
                            ),
                            const SizedBox(width: Dimensions.paddingSizeSmall),
                          ],
                          Expanded(
                            child: CustomButton(
                              buttonText: 'ხელახლა გახსნა',
                              isLoading: isLoading,
                              onPressed: isLoading ? null : onRetry,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
    );
  }
}

class _KeepzWebViewSheet extends StatefulWidget {
  final String initialUrl;
  final Future<String?> Function()? resolvePaymentStatus;
  final ValueChanged<String>? onVerifiedFailure;
  final bool embeddedInOrderSheet;

  const _KeepzWebViewSheet({
    super.key,
    required this.initialUrl,
    this.resolvePaymentStatus,
    this.onVerifiedFailure,
    this.embeddedInOrderSheet = false,
  });

  @override
  State<_KeepzWebViewSheet> createState() => _KeepzWebViewSheetState();
}

class _KeepzWebViewSheetState extends State<_KeepzWebViewSheet>
    with WidgetsBindingObserver {
  final GlobalKey _webViewKey = GlobalKey();
  InAppWebViewController? _controller;
  PullToRefreshController? _pullToRefreshController;
  bool _isLoading = true;
  bool _handledTerminalUrl = false;
  bool _externalAppOpened = false;
  bool _checkingReturnStatus = false;
  bool _awaitingVerifiedPayment = false;
  Timer? _statusMonitor;
  int _statusChecks = 0;
  late final KeepzPaymentLifecycle _paymentLifecycle;
  String? _loadError;
  String? _deferredRouteResult;
  bool _needsReview = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _paymentLifecycle = KeepzPaymentLifecycle(
      readPaymentStatus: () async => widget.resolvePaymentStatus?.call(),
      verifyCancelHint: widget.embeddedInOrderSheet,
    );
    _pullToRefreshController =
        GetPlatform.isWeb ||
            !<TargetPlatform>{
              TargetPlatform.iOS,
              TargetPlatform.android,
            }.contains(defaultTargetPlatform)
        ? null
        : PullToRefreshController(
            onRefresh: () async {
              try {
                if (widget.embeddedInOrderSheet) {
                  await _retryPageLoad();
                } else if (defaultTargetPlatform == TargetPlatform.android) {
                  await _controller?.reload();
                } else {
                  await _controller?.loadUrl(
                    urlRequest: URLRequest(url: await _controller?.getUrl()),
                  );
                }
              } finally {
                if (mounted) await _pullToRefreshController?.endRefreshing();
              }
            },
          );
  }

  @override
  void dispose() {
    _statusMonitor?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _monitorOrderPayment();
    if (state == AppLifecycleState.resumed && _externalAppOpened) {
      unawaited(_resolvePaymentAfterExternalReturn());
    }
  }

  // Observe authoritative status even if the hosted decline has no callback URL.
  void _monitorOrderPayment() {
    if (!widget.embeddedInOrderSheet || _handledTerminalUrl || (_statusMonitor?.isActive ?? false)) return;
    _statusChecks = 0;
    _statusMonitor = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted || _handledTerminalUrl || _statusChecks >= 12) {
        timer.cancel();
        return;
      }
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          ModalRoute.of(context)?.isCurrent != true || _checkingReturnStatus) return;
      _statusChecks++;
      unawaited(_resolvePaymentStatus(showPendingMessage: false));
    });
  }

  @override
  Widget build(BuildContext context) {
    // A status answer may arrive while a different route covers this sheet.
    // Listen to route ownership and deliver the result only once ours is current.
    final bool ownRouteIsCurrent = ModalRoute.of(context)?.isCurrent == true;
    if (ownRouteIsCurrent && _deferredRouteResult != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _popOwnSheetWithResult());
    }
    return _keepzSheetSurface(context,
        embedded: widget.embeddedInOrderSheet,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 6, 8),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 20,
                    color: Theme.of(context).primaryColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'გადახდა',
                      style: robotoBold.copyWith(
                        fontSize: Dimensions.fontSizeDefault,
                      ),
                    ),
                  ),
                  if (_checkingReturnStatus)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'დახურვა',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            if (_needsReview)
              const Expanded(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'გადახდას გადამოწმება სჭირდება. ხელახლა ნუ გადაიხდით; ნახეთ შეკვეთის სტატუსი.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            if (!_needsReview && _awaitingVerifiedPayment)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: _StatusCard(
                  message:
                      'გადახდა ჯერ არ დადასტურებულა. შეგიძლია გააგრძელო ან სტატუსი გადაამოწმო.',
                  checkingStatus: _checkingReturnStatus,
                  onCheckStatus: () => unawaited(_resolvePaymentStatus()),
                ),
              ),
            if (!_needsReview) Expanded(
              child: Stack(
                children: <Widget>[
                  InAppWebView(
                    key: _webViewKey,
                    initialUrlRequest: URLRequest(
                      url: WebUri(widget.initialUrl),
                    ),
                    initialUserScripts: UnmodifiableListView<UserScript>([]),
                    pullToRefreshController: _pullToRefreshController,
                    initialSettings: InAppWebViewSettings(
                      isInspectable: kDebugMode,
                      useShouldOverrideUrlLoading: true,
                      mediaPlaybackRequiresUserGesture: false,
                      allowsInlineMediaPlayback: true,
                      useWideViewPort: true,
                      verticalScrollBarEnabled: true,
                      horizontalScrollBarEnabled: false,
                      supportZoom: false,
                      iframeAllow: 'camera; microphone',
                      iframeAllowFullscreen: true,
                    ),
                    onWebViewCreated: (InAppWebViewController controller) {
                      _controller = controller;
                    },
                    onLoadStart: (_, WebUri? url) {
                      _handleUrl(url?.toString());
                      if (mounted) {
                        setState(() {
                          _isLoading = true;
                          _loadError = null;
                        });
                      }
                    },
                    onLoadStop: (_, WebUri? url) {
                      _monitorOrderPayment();
                      _pullToRefreshController?.endRefreshing();
                      _handleUrl(url?.toString());
                      if (mounted) {
                        setState(() {
                          _isLoading = false;
                        });
                      }
                    },
                    shouldOverrideUrlLoading:
                        (
                          InAppWebViewController controller,
                          NavigationAction navigationAction,
                        ) async {
                          final WebUri? webUri = navigationAction.request.url;
                          final String? terminalStatus = _terminalStatus(
                            webUri?.toString(),
                          );
                          if (terminalStatus != null &&
                               (!widget.embeddedInOrderSheet || navigationAction.isForMainFrame == true)) {
                            unawaited(
                              _resolvePaymentStatus(
                                terminalHint: terminalStatus,
                              ),
                            );
                            return NavigationActionPolicy.CANCEL;
                          }

                          final Uri? uri = Uri.tryParse(
                            webUri?.toString() ?? '',
                          );
                          if (uri != null &&
                              !<String>{
                                'http',
                                'https',
                                'file',
                                'chrome',
                                'data',
                                'javascript',
                                'about',
                              }.contains(uri.scheme)) {
                            bool launched = false;
                            try {
                              launched = await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              );
                              if (launched) {
                                _externalAppOpened = true;
                              }
                            } catch (_) {}

                            if (!launched) {
                              final Uri? fallback = _intentBrowserFallback(uri);
                              if (fallback != null) {
                                await controller.loadUrl(
                                  urlRequest: URLRequest(
                                    url: WebUri(fallback.toString()),
                                  ),
                                );
                              } else if (mounted) {
                                showCustomSnackBar(
                                  'შესაბამისი აპლიკაცია ვერ გაიხსნა',
                                );
                              }
                            }

                            return NavigationActionPolicy.CANCEL;
                          }

                          return NavigationActionPolicy.ALLOW;
                        },
                    onUpdateVisitedHistory: (_, WebUri? url, _) {
                      _handleUrl(url?.toString());
                      _monitorOrderPayment();
                    },
                    onReceivedError: (_, request, error) {
                      if (request.isForMainFrame == true) {
                        _setLoadError('გადახდის გვერდი ვერ ჩაიტვირთა');
                      }
                    },
                    onReceivedHttpError: (_, request, errorResponse) {
                      if (request.isForMainFrame == true) {
                        _setLoadError(
                          'გადახდის გვერდმა დააბრუნა შეცდომა (${errorResponse.statusCode})',
                        );
                      }
                    },
                    onProgressChanged: (_, int progress) {
                      if (progress == 100) {
                        _pullToRefreshController?.endRefreshing();
                      }
                    },
                  ),
                  if (_isLoading && _loadError == null)
                    Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Theme.of(context).primaryColor,
                        ),
                      ),
                    ),
                  if (_loadError != null)
                    Positioned.fill(
                      child: ColoredBox(
                        color: Theme.of(context).cardColor,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(
                              Dimensions.paddingSizeLarge,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.cloud_off_outlined,
                                  size: 38,
                                  color: Theme.of(context).hintColor,
                                ),
                                const SizedBox(
                                  height: Dimensions.paddingSizeSmall,
                                ),
                                Text(
                                  _loadError!,
                                  textAlign: TextAlign.center,
                                  style: robotoMedium,
                                ),
                                const SizedBox(
                                  height: Dimensions.paddingSizeDefault,
                                ),
                                OutlinedButton.icon(
                                  onPressed: _retryPageLoad,
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('ხელახლა ცდა'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
    );
  }

  void _handleUrl(String? url) {
    final String? status = _terminalStatus(url);
    if (status != null) {
      unawaited(_resolvePaymentStatus(terminalHint: status));
    }
  }

  Future<void> _resolvePaymentAfterExternalReturn() async {
    if (_checkingReturnStatus || _handledTerminalUrl) {
      return;
    }
    _externalAppOpened = false;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) {
      return;
    }
    await _resolvePaymentStatus();
  }

  Uri? _intentBrowserFallback(Uri uri) {
    if (uri.scheme.toLowerCase() != 'intent') {
      return null;
    }

    final RegExpMatch? match = RegExp(
      r'S\.browser_fallback_url=([^;]+)',
    ).firstMatch(uri.toString());
    if (match == null) {
      return null;
    }

    final String fallbackUrl = Uri.decodeComponent(match.group(1)!);
    final Uri? fallback = Uri.tryParse(fallbackUrl);
    if (fallback == null ||
        fallback.scheme.toLowerCase() != 'https' ||
        fallback.host.isEmpty) {
      return null;
    }

    return fallback;
  }

  void _setLoadError(String message) {
    _pullToRefreshController?.endRefreshing();
    if (!mounted) {
      return;
    }

    setState(() {
      _isLoading = false;
      _loadError = message;
    });
  }

  Future<void> _retryPageLoad() async {
    if (!mounted || _checkingReturnStatus || _handledTerminalUrl) {
      return;
    }
    if (widget.embeddedInOrderSheet) {
      // Verify after a user-triggered refresh. Only an INITIAL provider attempt
      // may reload, and only its original hosted GET, never a bank/form URL.
      await _resolvePaymentStatus();
      if (!mounted || _handledTerminalUrl) return;
      final InAppWebViewController? controller = _controller;
      final String? currentUrl = (await controller?.getUrl())?.toString();
      if (!mounted || _handledTerminalUrl ||
          !KeepzPaymentLifecycle.canReloadInitialHostedUrl(
            verifiedInitial: _paymentLifecycle.mayReloadHostedPage,
            initialUrl: widget.initialUrl, currentUrl: currentUrl,
          )) return;
      setState(() {
        _isLoading = true;
        _loadError = null;
        _awaitingVerifiedPayment = false;
      });
      await controller?.loadUrl(
        urlRequest: URLRequest(url: WebUri(widget.initialUrl)),
      );
      return;
    }
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    await _controller?.reload();
  }

  void _popOwnSheetWithResult() {
    final String? status = _deferredRouteResult;
    if (!mounted || status == null || ModalRoute.of(context)?.isCurrent != true) return;
    final NavigatorState navigator = Navigator.of(context);
    if (!navigator.canPop()) return;
    _deferredRouteResult = null;
    navigator.pop(status);
  }

  String? _terminalStatus(String? url) {
    return KeepzPaymentLifecycle.terminalHint(
      url,
      baseUrl: AppConstants.baseUrl,
      returnScheme: AppConstants.customerPaymentReturnScheme,
    );
  }

  Future<void> _resolvePaymentStatus({
    String? terminalHint,
    bool showPendingMessage = true,
  }) async {
    if (!mounted || _handledTerminalUrl || _checkingReturnStatus) {
      return;
    }
    if (showPendingMessage) {
      setState(() => _checkingReturnStatus = true);
    } else {
      _checkingReturnStatus = true;
    }
    final String? status = await _paymentLifecycle.resolve(
      terminalHint: terminalHint,
    );
    if (!mounted) {
      return;
    }
    if (status != null) {
      _handledTerminalUrl = true;
      _statusMonitor?.cancel();
      if (status == 'review') {
        setState(() {
          _checkingReturnStatus = false;
          _needsReview = true;
        });
      } else if (!KeepzPaymentLifecycle.keepFailureInSheet(
        status,
        widget.onVerifiedFailure == null
            ? null
            : () => widget.onVerifiedFailure!(status),
      )) {
        setState(() {
          _checkingReturnStatus = false;
          _deferredRouteResult = status;
        });
        _popOwnSheetWithResult();
      }
      return;
    }
    if (!showPendingMessage) {
      _checkingReturnStatus = false;
      return;
    }
    setState(() {
      _checkingReturnStatus = false;
      _awaitingVerifiedPayment = true;
      _isLoading = false;
      _loadError = null;
    });
  }
}

class _StatusCard extends StatelessWidget {
  final String message;
  final bool checkingStatus;
  final VoidCallback onCheckStatus;

  const _StatusCard({
    required this.message,
    required this.checkingStatus,
    required this.onCheckStatus,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).primaryColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            message,
            style: robotoRegular.copyWith(
              color: Theme.of(context).textTheme.bodyLarge!.color,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: checkingStatus ? null : onCheckStatus,
              child: checkingStatus
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('სტატუსის შემოწმება'),
            ),
          ),
        ],
      ),
    );
  }
}
