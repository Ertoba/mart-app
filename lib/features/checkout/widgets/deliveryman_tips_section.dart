import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:just_the_tooltip/just_the_tooltip.dart';
import 'package:sixam_mart/features/checkout/domain/models/checkout_tip_options.dart';
import 'package:sixam_mart/features/checkout/controllers/checkout_controller.dart';
import 'package:sixam_mart/features/checkout/widgets/tips_widget.dart';
import 'package:sixam_mart/features/checkout/widgets_new/custom_card_checkout.dart';
import 'package:sixam_mart/features/splash/controllers/splash_controller.dart';
import 'package:sixam_mart/helper/price_converter.dart';
import 'package:sixam_mart/util/dimensions.dart';
import 'package:sixam_mart/util/styles.dart';

class DeliveryManTipsSection extends StatelessWidget {
  final bool takeAway;
  final JustTheController tooltipController3;
  final double totalPrice;
  const DeliveryManTipsSection({
    super.key,
    required this.takeAway,
    required this.tooltipController3,
    required this.totalPrice,
  });

  @override
  Widget build(BuildContext context) {
    final bool dmTipsEnabled = Get.find<SplashController>().configModel!.dmTipsStatus == 1;
    if (takeAway || !dmTipsEnabled) {
      return const SizedBox.shrink();
    }

    return GetBuilder<CheckoutController>(builder: (checkoutController) {
      return CustomCardCheckout(
        padding: const EdgeInsets.all(Dimensions.paddingSizeDefault),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

          _TipsHeader(tooltipController: tooltipController3),
          const SizedBox(height: Dimensions.paddingSizeDefault),

          _TipsChipStrip(
            checkoutController: checkoutController,
            totalPrice: totalPrice,
          ),

          const SizedBox(height: Dimensions.paddingSizeDefault),
          _SaveForLaterRow(checkoutController: checkoutController),
        ]),
      );
    });
  }
}

class _TipsHeader extends StatelessWidget {
  final JustTheController tooltipController;

  const _TipsHeader({required this.tooltipController});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(
          'delivery_tips'.tr,
          style: robotoBold.copyWith(fontSize: Dimensions.fontSizeLarge),
        ),
        const SizedBox(width: Dimensions.paddingSizeExtraSmall),

        JustTheTooltip(
          backgroundColor: Colors.black87,
          controller: tooltipController,
          preferredDirection: AxisDirection.right,
          tailLength: 14,
          tailBaseWidth: 20,
          content: Padding(
            padding: const EdgeInsets.all(Dimensions.paddingSizeSmall),
            child: Text(
              'it_s_a_great_way_to_show_your_appreciation_for_their_hard_work'.tr,
              style: robotoRegular.copyWith(color: Colors.white),
            ),
          ),
          child: InkWell(
            onTap: () => tooltipController.showTooltip(),
            child: Icon(Icons.info_outline, size: 18, color: Theme.of(context).disabledColor),
          ),
        ),
      ]),
      const SizedBox(height: 2),

      Text(
        'tips_goes_to_deliveryman'.tr,
        style: robotoRegular.copyWith(
          fontSize: Dimensions.fontSizeSmall,
          color: Theme.of(context).disabledColor,
        ),
      ),
    ]);
  }
}

class _TipsChipStrip extends StatelessWidget {
  final CheckoutController checkoutController;
  final double totalPrice;

  const _TipsChipStrip({
    required this.checkoutController,
    required this.totalPrice,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      runSpacing: Dimensions.paddingSizeSmall,
      children: [
        for (int index = 0; index < CheckoutTipOptions.amounts.length; index++)
          _buildChip(index),
      ],
    );
  }

  Widget _buildChip(int index) {
    final String amount = CheckoutTipOptions.amountAt(index);
    return TipsWidget(
      title: amount == '0'
          ? 'not_now'.tr
          : PriceConverter.convertPrice(double.parse(amount), forDM: true),
      isSelected: checkoutController.selectedTips == index,
      isSuggested: amount != '0' &&
          amount == checkoutController.mostDmTipAmount?.toString(),
      onTap: () {
        final double totalBeforeTip = totalPrice - checkoutController.tips;
        checkoutController.updateTips(index);
        if (checkoutController.isPartialPay ||
            checkoutController.paymentMethodIndex == 1) {
          checkoutController.checkBalanceStatus(
            totalBeforeTip + checkoutController.tips, 0,
          );
        }
      },
    );
  }
}

class _SaveForLaterRow extends StatelessWidget {
  final CheckoutController checkoutController;

  const _SaveForLaterRow({required this.checkoutController});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => checkoutController.toggleDmTipSave(),
        borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Dimensions.paddingSizeDefault,
            vertical: Dimensions.paddingSizeSmall,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
            border: Border.all(
              color: Theme.of(context).disabledColor.withValues(alpha: 0.4),
              width: 0.7,
            ),
          ),
          child: Row(children: [
            Expanded(
              child: Text(
                'save_it_for_later'.tr,
                style: robotoRegular.copyWith(
                  fontSize: Dimensions.fontSizeDefault,
                  color: Theme.of(context).textTheme.bodyLarge?.color,
                ),
              ),
            ),
            SizedBox(
              height: 22, width: 22,
              child: Checkbox(
                visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                activeColor: Theme.of(context).primaryColor,
                value: checkoutController.isDmTipSave,
                onChanged: (_) => checkoutController.toggleDmTipSave(),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
