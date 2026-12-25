import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sixam_mart/features/order/domain/models/order_model.dart';
import 'package:sixam_mart/features/order/helper/order_tracking_snapshot.dart';
import 'package:sixam_mart/features/order/widgets/tracking_stepper_widget.dart';

OrderModel order(int id, String status) => OrderModel(id: id, orderStatus: status);

void main() {
  test('wrong order, including a delivered order, cannot replace active preparing order', () async {
    final tracking = OrderTrackingSnapshot('51');
    expect(await tracking.refresh(() async => order(51, 'processing')), isTrue);
    expect(await tracking.refresh(() async => order(50, 'delivered')), isFalse);
    expect(tracking.order?.id, 51);
    expect(tracking.order?.orderStatus, 'processing');
    expect(await tracking.refresh(() async => order(51, 'picked_up')), isTrue);
    expect(tracking.order?.orderStatus, 'picked_up');
    expect(await tracking.refresh(() async => order(51, 'delivered')), isTrue);
    expect(tracking.order?.orderStatus, 'delivered');
  });

  test('two concurrent screens never share status or order data', () async {
    final first = OrderTrackingSnapshot('50');
    final second = OrderTrackingSnapshot('51');
    final lateFirst = Completer<OrderModel?>();
    final firstRequest = first.refresh(() => lateFirst.future);
    expect(await second.refresh(() async => order(51, 'processing')), isTrue);
    lateFirst.complete(order(50, 'delivered'));
    expect(await firstRequest, isTrue);
    expect(first.order?.orderStatus, 'delivered');
    expect(second.order?.id, 51);
    expect(second.order?.orderStatus, 'processing');
  });

  test('older responses for the same route are ignored after a newer request', () async {
    final tracking = OrderTrackingSnapshot('51');
    final late = Completer<OrderModel?>();
    final first = tracking.refresh(() => late.future);
    expect(await tracking.refresh(() async => order(51, 'processing')), isTrue);
    late.complete(order(51, 'delivered'));
    expect(await first, isFalse);
    expect(tracking.order?.orderStatus, 'processing');
  });

  test('malformed, failed, disposed or missing-ID requests cannot set a new status', () async {
    final tracking = OrderTrackingSnapshot('51');
    await tracking.refresh(() async => order(51, 'processing'));
    expect(await tracking.refresh(() async => null), isFalse);
    expect(await tracking.refresh(() async => OrderModel(orderStatus: 'delivered')), isFalse);
    expect(await tracking.refresh(() async => throw StateError('offline')), isFalse);
    expect(tracking.order?.orderStatus, 'processing');
    final late = Completer<OrderModel?>();
    final pending = tracking.refresh(() => late.future);
    tracking.dispose();
    late.complete(order(51, 'delivered'));
    expect(await pending, isFalse);
    expect(tracking.order?.orderStatus, 'processing');
    expect(await OrderTrackingSnapshot(null).refresh(() async => order(51, 'delivered')), isFalse);
  });
  testWidgets('actual stepper never checks delivered for a mismatched order', (tester) async {
    final tracking = OrderTrackingSnapshot('51');
    await tracking.refresh(() async => order(51, 'processing'));
    Future<void> render() => tester.pumpWidget(MaterialApp(
      home: Scaffold(body: TrackingStepperWidget(
        status: tracking.order?.orderStatus, takeAway: false,
      )),
    ));
    await render();
    expect(find.byIcon(Icons.check_circle), findsNWidgets(3));
    expect(await tracking.refresh(() async => order(50, 'delivered')), isFalse);
    await render();
    expect(find.byIcon(Icons.check_circle), findsNWidgets(3));
    expect(await tracking.refresh(() async => order(51, 'delivered')), isTrue);
    await render();
    expect(find.byIcon(Icons.check_circle), findsNWidgets(5));
  });

}
