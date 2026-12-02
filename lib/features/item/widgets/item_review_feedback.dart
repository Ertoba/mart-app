import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/features/item/domain/models/item_review_model.dart';
import 'package:sixam_mart/util/dimensions.dart';
import 'package:sixam_mart/util/styles.dart';

/// A failed request is different from an item that genuinely has no reviews.
class ItemReviewLoadError extends StatelessWidget {
  final VoidCallback onRetry;
  const ItemReviewLoadError({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('failed_to_load_reviews'.tr, style: robotoRegular),
      TextButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: Text('retry'.tr),
      ),
    ],
  );
}

/// Keeps the same five-star summary while allowing translated labels and system
/// text sizes to use the height they need, instead of a fixed 100px rating box.
class ItemRatingSummary extends StatelessWidget {
  final double average;
  final int totalReviews;
  final List<RatingBreakdown> breakdown;

  const ItemRatingSummary({
    super.key,
    required this.average,
    required this.totalReviews,
    required this.breakdown,
  });

  static String labelFor(RatingBreakdown row) {
    const labels = <String, String>{
      'excellent': 'rating_excellent',
      'good': 'rating_good',
      'average': 'rating_average',
      'below': 'rating_below',
      'poor': 'rating_poor',
    };
    const stars = <int, String>{
      5: 'rating_excellent',
      4: 'rating_good',
      3: 'rating_average',
      2: 'rating_below',
      1: 'rating_poor',
    };
    return (stars[row.star] ??
            labels[row.label?.toLowerCase()] ??
            row.label ??
            '')
        .tr;
  }

  @override
  Widget build(BuildContext context) {
    final Widget averageCard = Container(
      padding: const EdgeInsets.all(Dimensions.paddingSizeSmall),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
        border: Border.all(
          color: Theme.of(context).disabledColor.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.star, color: Colors.amber, size: 18),
              const SizedBox(width: Dimensions.paddingSizeExtraSmall),
              Text(
                average.toStringAsFixed(1),
                style: robotoBold.copyWith(
                  fontSize: Dimensions.fontSizeOverLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: Dimensions.paddingSizeExtraSmall),
          Text(
            '$totalReviews ${'reviews'.tr}',
            textAlign: TextAlign.center,
            style: robotoRegular.copyWith(fontSize: Dimensions.fontSizeSmall),
          ),
        ],
      ),
    );
    final Widget distribution = Column(
      mainAxisSize: MainAxisSize.min,
      children: breakdown.map((row) {
        final int count = row.count ?? 0;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Expanded(
                flex: 4,
                child: Text(
                  labelFor(row),
                  style: robotoMedium.copyWith(
                    fontSize: Dimensions.fontSizeSmall,
                  ),
                ),
              ),
              const SizedBox(width: Dimensions.paddingSizeSmall),
              Expanded(
                flex: 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: totalReviews <= 0
                        ? 0
                        : (count / totalReviews).clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: Theme.of(
                      context,
                    ).disabledColor.withValues(alpha: 0.2),
                    valueColor: AlwaysStoppedAnimation(
                      Theme.of(context).primaryColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Dimensions.paddingSizeSmall),
              Flexible(
                child: Text(
                  '$count',
                  style: robotoSemiBold.copyWith(
                    fontSize: Dimensions.fontSizeSmall,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).disabledColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(Dimensions.radiusLarge),
      ),
      padding: const EdgeInsets.all(Dimensions.paddingSizeSmall),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 480 ||
              MediaQuery.textScalerOf(context).scale(14) > 21) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                averageCard,
                const SizedBox(height: Dimensions.paddingSizeSmall),
                distribution,
              ],
            );
          }
          return Row(
            children: [
              Flexible(flex: 2, child: averageCard),
              const SizedBox(width: Dimensions.paddingSizeDefault),
              Expanded(flex: 3, child: distribution),
            ],
          );
        },
      ),
    );
  }
}
