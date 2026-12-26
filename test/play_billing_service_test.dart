import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mpsc_combine_ai/services/play_billing_service.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/utils/enrollment_notice.dart';
import 'package:mpsc_combine_ai/widgets/play_course_offer.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Store implements PlayStore {
  final updates = StreamController<List<PurchaseDetails>>.broadcast();
  bool available = true;
  bool found = true;
  bool buyStarted = true;
  int completed = 0;
  int restored = 0;
  PurchaseParam? lastBuy;

  @override
  Stream<List<PurchaseDetails>> get purchases => updates.stream;
  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async {
    expect(ids, {kPlayCourseProductId});
    return ProductDetailsResponse(
      productDetails: found
          ? [
              ProductDetails(
                id: kPlayCourseProductId,
                title: 'Course',
                description: '',
                price: '₹99.00',
                rawPrice: 99,
                currencyCode: 'INR',
              ),
            ]
          : [],
      notFoundIDs: found ? [] : [kPlayCourseProductId],
    );
  }

  @override
  Future<bool> buy(PurchaseParam param) async {
    lastBuy = param;
    return buyStarted;
  }

  @override
  Future<void> restore(String accountId) async => restored++;
  @override
  Future<void> complete(PurchaseDetails purchase) async => completed++;
}

class _HangingStore extends _Store {
  @override
  Future<bool> isAvailable() => Completer<bool>().future;
}

PurchaseDetails _purchase([PurchaseStatus status = PurchaseStatus.purchased]) =>
    PurchaseDetails(
      purchaseID: 'GPA.order',
      productID: kPlayCourseProductId,
      verificationData: PurchaseVerificationData(
        localVerificationData: '',
        serverVerificationData: 'purchase-token',
        source: 'google_play',
      ),
      transactionDate: null,
      status: status,
    )..pendingCompletePurchase = true;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'verifies the one product before completing and deduplicates events',
    () async {
      final store = _Store();
      final response = Completer<http.Response>();
      final requested = Completer<void>();
      var requests = 0;
      final service = PlayBillingService(
        store: store,
        androidForTesting: true,
        idToken: () async => 'firebase-token',
        refreshEntitlements: (_) async {},
        client: MockClient((request) {
          requests++;
          expect(
            request.url.toString(),
            'https://mpscaisaarthi.com/verify-play-purchase',
          );
          expect(request.headers['authorization'], 'Bearer firebase-token');
          expect(jsonDecode(request.body), {
            'productId': kPlayCourseProductId,
            'purchaseToken': 'purchase-token',
            'orderId': 'GPA.order',
          });
          requested.complete();
          return response.future;
        }),
      );
      service.start();
      service.setUser('student');
      await service.loadProduct();
      await service.buy();
      expect(store.lastBuy?.productDetails.id, kPlayCourseProductId);
      final purchase = _purchase();
      store.updates.add([purchase, purchase]);
      await requested.future;
      expect(store.completed, 0);
      expect(requests, 1);
      response.complete(
        http.Response('{"status":"PAID","unlocked":true}', 200),
      );
      await Future<void>.delayed(Duration.zero);
      expect(store.completed, 1);
      expect(service.verifiedCount, 1);
      service.dispose();
      await store.updates.close();
    },
  );

  test('failed verification never completes and restore can retry', () async {
    final store = _Store();
    var calls = 0;
    final service = PlayBillingService(
      store: store,
      androidForTesting: true,
      idToken: () async => 'token',
      refreshEntitlements: (_) async {},
      client: MockClient((_) async {
        calls++;
        return calls == 1
            ? http.Response('{"error":"unavailable"}', 503)
            : http.Response('{"status":"PAID","unlocked":true}', 200);
      }),
    );
    service.start();
    service.setUser('student');
    store.updates.add([_purchase()]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(store.completed, 0);
    expect(service.message, contains('पडताळणी'));
    await service.restore();
    expect(store.restored, 1);
    store.updates.add([_purchase(PurchaseStatus.restored)]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(store.completed, 1);
    service.dispose();
    await store.updates.close();
  });

  testWidgets('unavailable product shows Marathi message and no Cashfree', (
    tester,
  ) async {
    final store = _Store()..found = false;
    final service = PlayBillingService(store: store, androidForTesting: true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PlayCourseOffer(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(kPlayUnavailableMessage), findsOneWidget);
    expect(find.textContaining('Cashfree'), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(find.text('पुन्हा प्रयत्न करा'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    service.dispose();
    await store.updates.close();
  });

  testWidgets('Play price and controls recover when no callback arrives', (
    tester,
  ) async {
    await courseLanguageController.select(CourseLanguage.marathi);
    addTearDown(() => courseLanguageController.select(CourseLanguage.marathi));
    final store = _Store();
    final service = PlayBillingService(store: store, androidForTesting: true)
      ..setUser('student');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PlayCourseOffer(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('आत्ताच जॉईन करा · ₹99'), findsOneWidget);
    expect(find.text('आधी खरेदी केली? रिस्टोअर करा'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    await courseLanguageController.select(CourseLanguage.english);
    await tester.pump();
    expect(find.text('Enroll Now · ₹99'), findsOneWidget);
    expect(find.text('Restore purchase'), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(service.busy, isTrue);
    await tester.pump(const Duration(seconds: 21));
    await tester.pump();
    expect(service.busy, isFalse);
    expect(
      find.text('No purchase update received. Restore or try again.'),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    expect(
      tester.widget<TextButton>(find.byType(TextButton).first).onPressed,
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    service.dispose();
    await store.updates.close();
  });

  testWidgets('pending purchase permits restore but not another purchase', (
    tester,
  ) async {
    await courseLanguageController.select(CourseLanguage.marathi);
    final store = _Store();
    final service = PlayBillingService(store: store, androidForTesting: true)
      ..setUser('student');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PlayCourseOffer(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    store.updates.add([_purchase(PurchaseStatus.pending)]);
    await tester.pumpAndSettle();
    expect(find.text(kPlayPendingMessage), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(
      tester.widget<TextButton>(find.byType(TextButton).first).onPressed,
      isNotNull,
    );
    await tester.tap(find.text('आधी खरेदी केली? रिस्टोअर करा'));
    await tester.pump();
    expect(store.restored, 1);
    expect(find.text(kPlayPendingMessage), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    service.dispose();
    await store.updates.close();
  });

  testWidgets('an unresponsive store stops loading and reports unavailable', (
    tester,
  ) async {
    final store = _HangingStore();
    final service = PlayBillingService(store: store, androidForTesting: true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PlayCourseOffer(service: service)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(find.text(kPlayUnavailableMessage), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    service.dispose();
    await store.updates.close();
  });

  test(
    'account switch does not show another user a successful purchase',
    () async {
      final store = _Store();
      final response = Completer<http.Response>();
      final requested = Completer<void>();
      final service = PlayBillingService(
        store: store,
        androidForTesting: true,
        idToken: () async => 'token',
        refreshEntitlements: (_) async {},
        client: MockClient((_) {
          requested.complete();
          return response.future;
        }),
      );
      service.start();
      service.setUser('first');
      store.updates.add([_purchase()]);
      await requested.future;
      service.setUser('second');
      response.complete(
        http.Response('{"status":"PAID","unlocked":true}', 200),
      );
      await Future<void>.delayed(Duration.zero);
      expect(store.completed, 0);
      expect(service.verifiedCount, 0);
      expect(service.message, isNull);
      service.dispose();
      await store.updates.close();
    },
  );

  test('failed launch restores and verifies the owned purchase', () async {
    final store = _Store()..buyStarted = false;
    final synced = <String>[];
    final service = PlayBillingService(
      store: store,
      androidForTesting: true,
      idToken: () async => 'token',
      refreshEntitlements: (uid) async => synced.add(uid),
      client: MockClient(
        (_) async => http.Response('{"status":"PAID","unlocked":true}', 200),
      ),
    )..setUser('student');
    await service.loadProduct();
    await service.buy();
    expect(store.restored, 1);
    store.updates.add([_purchase(PurchaseStatus.restored)]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(synced, ['student']);
    expect(store.completed, 1);
    expect(service.verifiedCount, 1);
    service.dispose();
    await store.updates.close();
  });

  test('empty-product already-owned callback restores only once', () async {
    final store = _Store();
    final service = PlayBillingService(store: store, androidForTesting: true)
      ..setUser('student');
    await service.loadProduct();
    await service.buy();
    final error =
        PurchaseDetails(
            productID: '',
            verificationData: PurchaseVerificationData(
              localVerificationData: '',
              serverVerificationData: '',
              source: 'google_play',
            ),
            transactionDate: null,
            status: PurchaseStatus.error,
          )
          ..error = IAPError(
            source: 'google_play',
            code: 'purchase_error',
            message: 'BillingResponse.itemAlreadyOwned',
          );
    store.updates.add([error, error]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(store.restored, 1);
    service.dispose();
    await store.updates.close();
  });

  test(
    'failed entitlement synchronization does not report an unlock',
    () async {
      final store = _Store();
      final service = PlayBillingService(
        store: store,
        androidForTesting: true,
        idToken: () async => 'token',
        refreshEntitlements: (_) async => throw StateError('offline'),
        client: MockClient(
          (_) async => http.Response('{"status":"PAID","unlocked":true}', 200),
        ),
      )..setUser('student');
      service.start();
      store.updates.add([_purchase()]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(service.verifiedCount, 0);
      expect(store.completed, 0);
      expect(service.message, contains('पडताळणी'));
      service.dispose();
      await store.updates.close();
    },
  );

  testWidgets('locked enrollment button opens the purchase offer', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: EnrollmentOpensButton())),
    );
    await tester.tap(find.byType(EnrollmentOpensButton));
    await tester.pumpAndSettle();
    expect(find.byType(PlayCourseOffer), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
