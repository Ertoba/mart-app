import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sixam_mart/common/widgets/store_header_banner_widget.dart';
import 'package:sixam_mart/features/store/domain/models/store_banner_model.dart';

void main() {
  for (final dpr in [1.0, 2.0, 3.0]) {
    testWidgets('store banner decodes painted physical size at DPR $dpr', (
      tester,
    ) async {
      tester.view.physicalSize = Size(360 * dpr, 800 * dpr);
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 180,
              child: StoreHeaderBanner(
                height: 180,
                banners: [StoreBannerModel(imageFullUrl: '')],
              ),
            ),
          ),
        ),
      );
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage).first,
      );
      expect(
        image.memCacheWidth,
        (360 * dpr).round(),
        reason:
            '100px default thumbnails become pixelated across the store header',
      );
      expect(image.memCacheHeight, (180 * dpr).round());
      expect(
        image.fit,
        BoxFit.fill,
        reason: 'existing official aspect presentation stays unchanged',
      );
      await tester.pumpWidget(const SizedBox());
    });
  }
}
