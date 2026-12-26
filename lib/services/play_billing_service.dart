import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/services/ai_backend_base.dart';
import 'package:mpsc_combine_ai/services/backend_request_headers.dart';
import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';

const kPlayCourseProductId = 'mpsc_group_c_prelims_2027';
const kPlayUnavailableMessage =
    'Google Play वर हा कोर्स सध्या उपलब्ध नाही. कृपया नंतर पुन्हा प्रयत्न करा.';
const kPlayPendingMessage =
    'खरेदी प्रलंबित आहे. स्थिती तपासण्यासाठी रिस्टोअर करा.';
const kPlayNoCallbackMessage =
    'खरेदीची स्थिती मिळाली नाही. रिस्टोअर करा किंवा पुन्हा प्रयत्न करा.';

abstract class PlayStore {
  Stream<List<PurchaseDetails>> get purchases;
  Future<bool> isAvailable();
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids);
  Future<bool> buy(PurchaseParam param);
  Future<void> restore(String accountId);
  Future<void> complete(PurchaseDetails purchase);
}

class _GooglePlayStore implements PlayStore {
  final InAppPurchase _iap = InAppPurchase.instance;

  @override
  Stream<List<PurchaseDetails>> get purchases => _iap.purchaseStream;
  @override
  Future<bool> isAvailable() => _iap.isAvailable();
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) =>
      _iap.queryProductDetails(ids);
  @override
  Future<bool> buy(PurchaseParam param) =>
      _iap.buyNonConsumable(purchaseParam: param);
  @override
  Future<void> restore(String accountId) =>
      _iap.restorePurchases(applicationUserName: accountId);
  @override
  Future<void> complete(PurchaseDetails purchase) =>
      _iap.completePurchase(purchase);
}

class PlayBillingService extends ChangeNotifier {
  PlayBillingService({
    PlayStore? store,
    http.Client? client,
    IdTokenProvider? idToken,
    Future<void> Function(String uid)? refreshEntitlements,
    this._androidForTesting,
  }) : _storeOverride = store,
       _client = client ?? http.Client(),
       _idToken = idToken ?? defaultBackendIdToken,
       _refreshEntitlements = refreshEntitlements ?? _syncEntitlements;

  final PlayStore? _storeOverride;
  final http.Client _client;
  final IdTokenProvider _idToken;
  final Future<void> Function(String uid) _refreshEntitlements;
  final bool? _androidForTesting;
  late final PlayStore _store = _storeOverride ?? _GooglePlayStore();
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  Timer? _purchaseFlowTimer;
  final Map<String, PurchaseDetails> _waiting = {};
  final Set<String> _inFlight = {};
  String? _uid;
  int _session = 0;
  bool _disposed = false;
  bool _purchaseRecoveryStarted = false;
  bool _purchaseCallbackReceived = false;
  bool _awaitingPurchase = false;
  int _purchaseEventSequence = 0;
  bool loading = false;
  bool busy = false;
  bool purchasePending = false;
  ProductDetails? product;
  String? message;
  int verifiedCount = 0;

  bool get supported =>
      _androidForTesting ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  static Future<void> _syncEntitlements(String uid) async {
    final db = FirebaseFirestore.instance;
    final documents = await Future.wait([
      db
          .collection('entitlements')
          .doc('${uid}_$kMissionBatchId')
          .get(const GetOptions(source: Source.server)),
      db
          .collection('students')
          .doc(uid)
          .collection('revisionCourses')
          .doc(kGroupCRevisionCourseId)
          .get(const GetOptions(source: Source.server)),
    ]).timeout(const Duration(seconds: 20));
    final enrollment = documents[1].data();
    final startedAt = enrollment?['startedAt'];
    if (!isMissionPaidEntitlement(uid, documents[0].data()) ||
        !hasPaidOrLegacyStatus(enrollment) ||
        documents.any((document) => document.metadata.hasPendingWrites) ||
        startedAt is! String ||
        DateTime.tryParse(startedAt) == null) {
      throw StateError('Verified purchase entitlement is not synchronized.');
    }
  }

  void _update() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    if (!supported || _subscription != null) return;
    _subscription = _store.purchases.listen(
      _onPurchases,
      onError: (Object _) {
        _purchaseFlowTimer?.cancel();
        _awaitingPurchase = false;
        _purchaseCallbackReceived = true;
        busy = _inFlight.isNotEmpty;
        message = 'Google Play शी संपर्क झाला नाही. कृपया पुन्हा प्रयत्न करा.';
        _update();
      },
    );
  }

  void setUser(String? uid) {
    if (_uid == uid) return;
    _session++;
    _purchaseFlowTimer?.cancel();
    _awaitingPurchase = false;
    if (_uid != null) _waiting.clear();
    busy = false;
    purchasePending = false;
    message = null;
    _uid = uid;
    if (uid != null && uid.isNotEmpty) {
      for (final purchase in _waiting.values.toList()) {
        unawaited(_verify(purchase));
      }
    }
  }

  Future<void> loadProduct() async {
    if (!supported || loading) return;
    loading = true;
    if (!busy && !purchasePending) message = null;
    _update();
    try {
      start();
      if (!await _store.isAvailable().timeout(const Duration(seconds: 10))) {
        product = null;
        message = kPlayUnavailableMessage;
      } else {
        final response = await _store
            .queryProductDetails({kPlayCourseProductId})
            .timeout(const Duration(seconds: 10));
        final matches = response.productDetails.where(
          (item) => item.id == kPlayCourseProductId,
        );
        if (response.error != null || matches.isEmpty) {
          product = null;
          message = kPlayUnavailableMessage;
        } else {
          product = matches.first;
        }
      }
    } catch (_) {
      product = null;
      message = kPlayUnavailableMessage;
    } finally {
      loading = false;
      _update();
    }
  }

  String _accountId(String uid) => sha256.convert(utf8.encode(uid)).toString();

  Future<void> buy() async {
    final uid = _uid;
    final session = _session;
    final item = product;
    if (!supported || busy) return;
    if (purchasePending) {
      message = kPlayPendingMessage;
      _update();
      return;
    }
    if (uid == null || uid.isEmpty) {
      message = 'खरेदी करण्यापूर्वी लॉगिन करा.';
      _update();
      return;
    }
    if (item == null) {
      message = kPlayUnavailableMessage;
      _update();
      return;
    }
    busy = true;
    _purchaseRecoveryStarted = false;
    _purchaseCallbackReceived = false;
    _awaitingPurchase = true;
    message = 'खरेदी सुरू करत आहोत…';
    _update();
    try {
      final started = await _store
          .buy(
            PurchaseParam(
              productDetails: item,
              applicationUserName: _accountId(uid),
            ),
          )
          .timeout(const Duration(seconds: 20));
      if (_disposed || _session != session || _purchaseCallbackReceived) return;
      if (!started) {
        _awaitingPurchase = false;
        busy = _inFlight.isNotEmpty;
        await _recoverPurchase(failedLaunch: true);
      } else if (busy && _inFlight.isEmpty && !purchasePending) {
        message = 'खरेदीची स्थिती तपासत आहोत…';
        _purchaseFlowTimer?.cancel();
        _purchaseFlowTimer = Timer(const Duration(seconds: 20), () {
          _awaitingPurchase = false;
          busy = _inFlight.isNotEmpty;
          if (!busy && !purchasePending) {
            message = kPlayNoCallbackMessage;
          }
          _update();
        });
      }
    } catch (_) {
      if (_disposed || _session != session || _purchaseCallbackReceived) return;
      _awaitingPurchase = false;
      busy = _inFlight.isNotEmpty;
      message = kPlayNoCallbackMessage;
    }
    _update();
  }

  Future<void> _recoverPurchase({bool failedLaunch = false}) async {
    if (_purchaseRecoveryStarted || _uid == null || _uid!.isEmpty) return;
    _purchaseRecoveryStarted = true;
    busy = false;
    await restore(afterFailedLaunch: failedLaunch);
  }

  Future<void> restore({bool afterFailedLaunch = false}) async {
    final uid = _uid;
    final session = _session;
    final eventSequence = _purchaseEventSequence;
    if (!supported || busy) return;
    if (uid == null || uid.isEmpty) {
      message = 'खरेदी पुनर्संचयित करण्यापूर्वी लॉगिन करा.';
      _update();
      return;
    }
    busy = true;
    message = 'पूर्वीची खरेदी तपासत आहोत…';
    _update();
    try {
      await _store
          .restore(_accountId(uid))
          .timeout(const Duration(seconds: 20));
      if (!_disposed &&
          _session == session &&
          _inFlight.isEmpty &&
          _purchaseEventSequence == eventSequence) {
        message = purchasePending
            ? kPlayPendingMessage
            : afterFailedLaunch
            ? 'खरेदी सुरू झाली नाही. Google Play तपासा किंवा पुन्हा प्रयत्न करा.'
            : 'पूर्वीची खरेदी असल्यास तिची पडताळणी केली जाईल.';
      }
    } catch (_) {
      if (!_disposed && _session == session) {
        message = 'खरेदी पुनर्संचयित करता आली नाही. कृपया पुन्हा प्रयत्न करा.';
      }
    } finally {
      if (!_disposed && _session == session) {
        busy = _inFlight.isNotEmpty;
        _update();
      }
    }
  }

  void _onPurchases(List<PurchaseDetails> purchases) {
    for (final purchase in purchases) {
      final alreadyOwned =
          purchase.status == PurchaseStatus.error &&
          purchase.error?.message == 'BillingResponse.itemAlreadyOwned';
      if (alreadyOwned &&
          (purchase.productID == kPlayCourseProductId ||
              (purchase.productID.isEmpty && _awaitingPurchase))) {
        _purchaseEventSequence++;
        _awaitingPurchase = false;
        _purchaseCallbackReceived = true;
        _purchaseFlowTimer?.cancel();
        unawaited(_recoverPurchase());
        continue;
      }
      if (purchase.productID != kPlayCourseProductId &&
          !(purchase.productID.isEmpty &&
              _awaitingPurchase &&
              (purchase.status == PurchaseStatus.error ||
                  purchase.status == PurchaseStatus.canceled))) {
        continue;
      }
      _purchaseEventSequence++;
      _purchaseCallbackReceived = true;
      _awaitingPurchase = false;
      _purchaseFlowTimer?.cancel();
      switch (purchase.status) {
        case PurchaseStatus.pending:
          purchasePending = true;
          busy = _inFlight.isNotEmpty;
          message = kPlayPendingMessage;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          purchasePending = false;
          final token = purchase.verificationData.serverVerificationData.trim();
          if (token.isEmpty) {
            busy = _inFlight.isNotEmpty;
            message = 'खरेदीची पडताळणी करता आली नाही. खरेदी पुनर्संचयित करा.';
          } else {
            _waiting[token] = purchase;
            if (_uid == null || _uid!.isEmpty) {
              busy = _inFlight.isNotEmpty;
              message = 'खरेदी पडताळण्यासाठी लॉगिन करा.';
            } else {
              unawaited(_verify(purchase));
            }
          }
        case PurchaseStatus.canceled:
          purchasePending = false;
          busy = _inFlight.isNotEmpty;
          message = 'खरेदी रद्द झाली.';
        case PurchaseStatus.error:
          purchasePending = false;
          busy = _inFlight.isNotEmpty;
          message = 'खरेदी पूर्ण झाली नाही. कृपया पुन्हा प्रयत्न करा.';
      }
    }
    _update();
  }

  Future<void> _verify(PurchaseDetails purchase) async {
    final uid = _uid;
    final session = _session;
    final token = purchase.verificationData.serverVerificationData.trim();
    if (uid == null || uid.isEmpty || token.isEmpty || !_inFlight.add(token)) {
      return;
    }
    busy = true;
    message = 'खरेदीची पडताळणी सुरू आहे…';
    _update();
    try {
      final idToken = (await _idToken().timeout(const Duration(seconds: 15)))
          ?.trim();
      if (_session != session || idToken == null || idToken.isEmpty) {
        throw StateError('Sign in before verifying the purchase.');
      }
      final response = await _client
          .post(
            Uri.parse('$kProductionAiBackendOrigin/verify-play-purchase'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $idToken',
            },
            body: jsonEncode({
              'productId': kPlayCourseProductId,
              'purchaseToken': token,
              'orderId': purchase.purchaseID ?? '',
            }),
          )
          .timeout(const Duration(seconds: 45));
      final body = jsonDecode(response.body);
      if (response.statusCode != 200 ||
          body is! Map ||
          body['unlocked'] != true ||
          body['status'] != 'PAID') {
        if (_session == session) {
          if (response.statusCode == 409 || response.statusCode == 403) {
            message = 'ही खरेदी दुसऱ्या खात्याशी संबंधित आहे किंवा पूर्ण झालेली नाही.';
          } else {
            message =
                'पडताळणी झाली नाही. खरेदी पुनर्संचयित करून पुन्हा प्रयत्न करा.';
          }
        }
        return;
      }
      if (_session != session) return;
      await _refreshEntitlements(uid);
      if (_session != session) return;
      if (purchase.pendingCompletePurchase) {
        await _store.complete(purchase).timeout(const Duration(seconds: 15));
      }
      _waiting.remove(token);
      if (_session == session) {
        verifiedCount++;
        message = 'खरेदी पडताळली आहे. कोर्स उपलब्ध आहे.';
      }
    } catch (_) {
      if (_session == session) {
        message =
            'पडताळणी झाली नाही. खरेदी पुनर्संचयित करून पुन्हा प्रयत्न करा.';
      }
    } finally {
      _inFlight.remove(token);
      if (!_disposed && _session == session) {
        busy = _inFlight.isNotEmpty;
        _update();
      } else if (!_disposed && _waiting.containsKey(token)) {
        unawaited(_verify(_waiting[token]!));
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _purchaseFlowTimer?.cancel();
    _subscription?.cancel();
    _client.close();
    super.dispose();
  }
}

final playBillingService = PlayBillingService();
