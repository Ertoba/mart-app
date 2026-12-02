import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/features/item/controllers/item_controller.dart';
import 'package:sixam_mart/features/item/domain/models/item_review_model.dart';
import 'package:sixam_mart/features/item/domain/repositories/item_repository.dart';
import 'package:sixam_mart/features/item/domain/services/item_service_interface.dart';

class _ReviewService implements ItemServiceInterface {
  Future<ItemReviewModel?> Function(int) request = (_) async => null;
  @override
  Future<ItemReviewModel?> getItemReviews({
    required int itemId,
    required int limit,
    required int offset,
  }) => request(itemId);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ReviewClient extends ApiClient {
  _ReviewClient(SharedPreferences prefs)
    : super(appBaseUrl: 'https://example.invalid', sharedPreferences: prefs);
  Response response = const Response(statusCode: 500);
  @override
  Future<Response> getData(
    String uri, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
    bool handleError = true,
    bool moduleScoped = false,
    bool rawBody = false,
  }) async => response;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _ReviewService service;
  late ItemController controller;
  setUp(() {
    service = _ReviewService();
    controller = ItemController(itemServiceInterface: service);
  });

  test(
    'null/non-success result leaves loading and exposes retry state',
    () async {
      await controller.getItemReviews(itemId: 1, reload: true);
      expect(controller.isItemReviewLoading, isFalse);
      expect(controller.itemReviewLoadFailed, isTrue);
      expect(controller.itemReviewModel, isNull);
    },
  );

  test('parse or transport exception cannot leave permanent loading', () async {
    service.request = (_) async =>
        throw const FormatException('mock parse failure');
    await controller.getItemReviews(itemId: 1, reload: true);
    expect(controller.isItemReviewLoading, isFalse);
    expect(controller.itemReviewLoadFailed, isTrue);
  });

  test(
    'retry clears failure; valid zero reviews is not a failed request',
    () async {
      await controller.getItemReviews(itemId: 1);
      service.request = (_) async => ItemReviewModel(totalSize: 0, reviews: []);
      await controller.getItemReviews(itemId: 1, reload: true);
      expect(controller.itemReviewLoadFailed, isFalse);
      expect(controller.itemReviewModel!.reviews, isEmpty);
      expect(controller.isItemReviewLoading, isFalse);
    },
  );

  test(
    'a late response from an earlier item cannot replace the current item',
    () async {
      final first = Completer<ItemReviewModel?>();
      final second = Completer<ItemReviewModel?>();
      service.request = (id) => id == 1 ? first.future : second.future;
      final oldRequest = controller.getItemReviews(itemId: 1, reload: true);
      final currentRequest = controller.getItemReviews(itemId: 2, reload: true);
      second.complete(ItemReviewModel(reviews: [ItemReview(id: 20)]));
      await currentRequest;
      first.complete(ItemReviewModel(reviews: [ItemReview(id: 10)]));
      await oldRequest;
      expect(controller.itemReviewModel!.reviews!.single.id, 20);
      expect(controller.itemReviewLoadFailed, isFalse);
    },
  );

  testWidgets(
    'a stalled review service is bounded and late success is ignored',
    (tester) async {
      final pending = Completer<ItemReviewModel?>();
      service.request = (_) => pending.future;
      final request = controller.getItemReviews(itemId: 1, reload: true);
      expect(controller.isItemReviewLoading, isTrue);
      await tester.pump(const Duration(seconds: 46));
      await request;
      expect(controller.isItemReviewLoading, isFalse);
      expect(controller.itemReviewLoadFailed, isTrue);
      pending.complete(ItemReviewModel(reviews: [ItemReview(id: 99)]));
      await tester.pump();
      expect(controller.itemReviewModel, isNull);
    },
  );

  test(
    'current numeric payload accepts fractional ratings and summary strings',
    () {
      final model = ItemReviewModel.fromJson({
        'rating_summary': {
          'avg_rating': '4.5',
          'total_reviews': '1',
          'breakdown': [
            {'label': 'good', 'star': '4', 'count': '1'},
          ],
        },
        'data': [
          {'id': 7, 'rating': 4.5, 'comment': 'mock comment'},
        ],
        'pagination': {'total': 1, 'per_page': 10, 'current_page': 1},
      });
      expect(model.reviews!.single.rating, 4.5);
      expect(model.ratingSummary!.avgRating, 4.5);
      expect(model.ratingSummary!.breakdown!.single.count, 1);
      expect(model.totalSize, 1);
    },
  );

  test(
    'legacy integer ratings/reviews and numeric-string rating remain supported',
    () {
      final model = ItemReviewModel.fromJson({
        'reviews': [
          {'id': 1, 'rating': '5'},
        ],
        'total_size': 1,
        'limit': 10,
        'offset': 1,
      });
      expect(model.reviews!.single.rating, 5);
      expect(model.totalSize, 1);
    },
  );

  test('invalid review entry does not masquerade as an empty success', () {
    expect(
      () => ItemReviewModel.fromJson({
        'data': ['invalid'],
      }),
      throwsFormatException,
    );
    expect(
      () => ItemReviewModel.fromJson({
        'data': [
          {'rating': 'not-a-number'},
        ],
      }),
      throwsFormatException,
    );
  });

  group('review repository response contract', () {
    late _ReviewClient client;
    late ItemRepository repository;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      client = _ReviewClient(await SharedPreferences.getInstance());
      repository = ItemRepository(apiClient: client);
    });
    test('non-2xx does not return a fake empty model', () async {
      expect(
        await repository.getItemReviews(itemId: 1, limit: 10, offset: 1),
        isNull,
      );
    });
    test(
      'malformed 2xx map is rejected, valid empty data is accepted',
      () async {
        client.response = const Response(
          statusCode: 200,
          body: {'message': 'ok'},
        );
        await expectLater(
          repository.getItemReviews(itemId: 1, limit: 10, offset: 1),
          throwsFormatException,
        );
        client.response = const Response(statusCode: 200, body: {'data': []});
        final model = await repository.getItemReviews(
          itemId: 1,
          limit: 10,
          offset: 1,
        );
        expect(model!.reviews, isEmpty);
      },
    );
  });
}
