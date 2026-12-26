import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/services/mission_payment_client.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';
import 'package:web/web.dart' as web;

const _cashfreeSdkUrl = 'https://sdk.cashfree.com/js/v3/cashfree.js';

String _t(String marathi, String english) =>
    courseText(marathi, english: english);

// ─── Cashfree Checkout JS v3 ─────────────────────────────────────────────────

@JS('Cashfree')
external _CashfreeJs _cashfree(JSObject config);

extension type _CashfreeJs._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> checkout(JSObject options);
}

class _CheckoutException implements Exception {
  const _CheckoutException(this.message);
  final String message;

  @override
  String toString() => message;
}

Future<void> _loadCashfreeSdk() async {
  if (_cashfreeReady) return;
  try {
    await (_sdkLoading ??= _insertCashfreeSdk());
  } finally {
    _sdkLoading = null;
  }
}

bool get _cashfreeReady =>
    globalContext.getProperty<JSAny?>('Cashfree'.toJS).isA<JSFunction>();

Future<void>? _sdkLoading;

Future<void> _insertCashfreeSdk() async {
  final loaded = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = _cashfreeSdkUrl
    ..async = true;
  script.onload = ((web.Event _) {
    if (!loaded.isCompleted) {
      if (_cashfreeReady) {
        loaded.complete();
      } else {
        loaded.completeError(const _CheckoutException('sdk_load_failed'));
      }
    }
  }).toJS;
  script.onerror = ((web.Event _) {
    if (!loaded.isCompleted) {
      loaded.completeError(const _CheckoutException('sdk_load_failed'));
    }
  }).toJS;
  web.document.head!.append(script);
  try {
    await loaded.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () => throw const _CheckoutException('sdk_load_failed'),
    );
  } catch (_) {
    script.remove();
    rethrow;
  } finally {
    script.onload = null;
    script.onerror = null;
  }
}

Future<void> _openCheckout(MissionOrder order) async {
  await _loadCashfreeSdk();
  try {
    final cashfree = _cashfree({'mode': order.mode}.jsify() as JSObject);
    final result = await cashfree
        .checkout(
          {
                'paymentSessionId': order.paymentSessionId,
                'redirectTarget': '_self',
              }.jsify()
              as JSObject,
        )
        .toDart;
    if (result.isA<JSObject>() &&
        (result as JSObject).getProperty<JSAny?>('error'.toJS) != null) {
      throw const _CheckoutException('checkout_failed');
    }
  } catch (_) {
    throw const _CheckoutException('checkout_failed');
  }
}

String? _orderIdFromUrl() {
  final id = Uri.base.queryParameters['order_id']?.trim();
  return id == null || id.isEmpty ? null : id;
}

void _clearOrderIdFromUrl() {
  final loc = web.window.location;
  web.window.history.replaceState(null, '', '${loc.pathname}${loc.hash}');
}

// ─── Access state (server-verified only) ─────────────────────────────────────

class _MissionAccess extends ValueNotifier<bool?> {
  _MissionAccess() : super(null);

  String? _loadedUid;
  String? _loadingUid;

  /// Reads the saved entitlement through verify-order (no order_id), so paid
  /// students stay unlocked on future logins and other devices.
  Future<void> ensureLoaded(MissionPaymentClient client) async {
    final uid = authService.currentUser?.uid;
    if (uid == null) {
      _loadedUid = null;
      _loadingUid = null;
      value = null;
      return;
    }
    if (_loadedUid == uid || _loadingUid == uid) return;
    _loadedUid = null;
    _loadingUid = uid;
    value = null;
    try {
      final status = await client.verify();
      if (_loadingUid != uid || authService.currentUser?.uid != uid) return;
      _loadedUid = uid;
      value = status.unlocked;
    } catch (_) {
      // Leave unknown; the Enroll button stays usable and the server decides.
    } finally {
      if (_loadingUid == uid) _loadingUid = null;
    }
  }

  void markUnlocked() {
    _loadedUid = authService.currentUser?.uid;
    value = true;
  }
}

final _MissionAccess _access = _MissionAccess();
final MissionPaymentClient _client = MissionPaymentClient();

// ─── Offer block (price, dates, Enroll button) ───────────────────────────────

class MissionWebOffer extends StatefulWidget {
  const MissionWebOffer({super.key, this.onDark = false});

  final bool onDark;

  @override
  State<MissionWebOffer> createState() => _MissionWebOfferState();
}

class _MissionWebOfferState extends State<MissionWebOffer> {
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _access.ensureLoaded(_client);
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _error = message);
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: AppColors.navyDark,
          content: Text(message, style: const TextStyle(color: Colors.white)),
        ),
      );
  }

  Future<String?> _askPhone() => showDialog<String>(
    context: context,
    builder: (_) => const _PhoneDialog(),
  );

  Future<void> _enroll() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final user = authService.currentUser;
    try {
      if (user == null) {
        _showError(_t('कृपया आधी लॉगिन करा.', 'Please log in first.'));
        if (mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
        return;
      }

      String? phone = normalizeIndianMobile(user.phoneNumber);
      if (phone == null) {
        try {
          phone = normalizeIndianMobile(
            (await profileRepository.getProfile(user.uid))?.mobile,
          );
        } catch (_) {
          // Profile lookup is optional; the dialog supplies a missing number.
        }
      }
      if (phone == null) {
        phone = await _askPhone();
        if (phone == null) return;
      }

      final order = await _client.createOrder(phone: phone);
      await _openCheckout(order);
    } on MissionPaymentException catch (e) {
      if (e.alreadyEnrolled &&
          user != null &&
          authService.currentUser?.uid == user.uid) {
        _access.markUnlocked();
      } else if (e.code == 'id_token_failed') {
        _showError(
          _t(
            'लॉगिन तपासता आले नाही. इंटरनेट तपासा किंवा पुन्हा लॉगिन करा.',
            'Could not verify your login. Check your connection or log in again.',
          ),
        );
      } else if (e.unauthorized) {
        _showError(
          _t(
            'सेशन संपले आहे. कृपया पुन्हा लॉगिन करा.',
            'Session expired. Please log in again.',
          ),
        );
      } else if (e.badPhone) {
        _showError(
          _t(
            'कृपया वैध १० अंकी मोबाईल नंबर द्या.',
            'Please enter a valid 10-digit mobile number.',
          ),
        );
      } else {
        _showError(_paymentFailureMessage(e));
      }
    } on _CheckoutException catch (e) {
      _showError(
        e.message == 'sdk_load_failed'
            ? _t(
                'Cashfree लोड झाले नाही. इंटरनेट किंवा ब्राउझर ब्लॉकर तपासा आणि पुन्हा प्रयत्न करा.',
                'Cashfree could not load. Check your connection or browser blockers and retry.',
              )
            : _t(
                'Cashfree चेकआउट उघडले नाही. कृपया पुन्हा प्रयत्न करा.',
                'Cashfree checkout could not open. Please retry or contact support.',
              ),
      );
    } on TimeoutException {
      _showError(
        _t(
          'पेमेंट सर्व्हरने वेळेत प्रतिसाद दिला नाही. कृपया पुन्हा प्रयत्न करा.',
          'The payment server timed out. Please try again.',
        ),
      );
    } catch (_) {
      _showError(_failureMessage());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _failureMessage() => _t(
    'पेमेंट सुरू करता आले नाही. कृपया पुन्हा प्रयत्न करा.',
    'Could not start the payment. Please try again.',
  );

  String _paymentFailureMessage(MissionPaymentException error) {
    final detail = switch (error.code) {
      'missing_env' || 'invalid_env' || 'firebase_config_error' => _t(
        'पेमेंट सेवा कॉन्फिगर केलेली नाही. कृपया सपोर्टशी संपर्क करा.',
        'Payment service configuration needs attention. Please contact support.',
      ),
      'cashfree_api_error' => _t(
        'Cashfree ने ऑर्डर स्वीकारली नाही. कृपया सपोर्टशी संपर्क करा.',
        'Cashfree could not create the order. Please contact support.',
      ),
      'cashfree_network_error' => _t(
        'Cashfree शी संपर्क झाला नाही. कृपया पुन्हा प्रयत्न करा.',
        'Could not reach Cashfree. Please try again.',
      ),
      'firebase_auth_unavailable' => _t(
        'लॉगिन तपासणी सध्या उपलब्ध नाही. पुन्हा प्रयत्न करा किंवा सपोर्टशी संपर्क करा.',
        'Login verification is temporarily unavailable. Please retry or contact support.',
      ),
      'invalid_response' || 'invalid_gateway_response' => _t(
        'पेमेंट सर्व्हरचा प्रतिसाद अपूर्ण आहे. कृपया सपोर्टशी संपर्क करा.',
        'The payment server returned an invalid response. Please contact support.',
      ),
      _ => _failureMessage(),
    };
    final status = error.upstreamStatus;
    return '$detail (${error.code.isEmpty ? 'payment_failed' : _safeCode(error.code)}'
        ' · HTTP ${error.statusCode}${status == null ? '' : ' · Cashfree $status'})';
  }

  String _safeCode(String code) =>
      const {
        'missing_env',
        'invalid_env',
        'firebase_config_error',
        'cashfree_api_error',
        'cashfree_network_error',
        'invalid_response',
        'invalid_gateway_response',
        'order_creation_failed',
        'firebase_auth_unavailable',
      }.contains(code)
      ? code
      : 'payment_failed';

  @override
  Widget build(BuildContext context) {
    final onDark = widget.onDark;
    final textColor = onDark
        ? const Color(0xDBFFFFFF)
        : AppColors.textSecondary;
    final accent = onDark ? AppColors.gold : AppColors.navy;
    return ListenableBuilder(
      listenable: Listenable.merge([_access, courseLanguageController]),
      builder: (context, _) {
        final unlocked = _access.value == true;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '₹99',
                  style: TextStyle(
                    color: accent,
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    height: 1,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _t(
                      'एकदाच शुल्क · ३० दिवसांचा स्मार्ट रिव्हिजन',
                      'One-time fee · 30-Day Smart Revision',
                    ),
                    style: TextStyle(color: textColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _t(
                'आजच जॉईन करा आणि पहिल्या दिवसापासून तयारी सुरू करा',
                'Join today and start from Day 1',
              ),
              style: TextStyle(color: textColor, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            if (unlocked)
              Row(
                children: [
                  Icon(Icons.verified_rounded, color: accent),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _t(
                        'नोंदणी पूर्ण झाली · पहिल्या दिवसापासून तयारी सुरू करा',
                        'Enrolled · Start from Day 1',
                      ),
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              )
            else
              FilledButton.icon(
                onPressed: _busy ? null : _enroll,
                style: FilledButton.styleFrom(
                  backgroundColor: onDark ? AppColors.gold : AppColors.navy,
                  foregroundColor: onDark ? AppColors.navyDark : Colors.white,
                  disabledBackgroundColor: onDark
                      ? AppColors.gold
                      : AppColors.navy,
                  disabledForegroundColor: onDark
                      ? AppColors.navyDark
                      : Colors.white,
                  textStyle: const TextStyle(fontWeight: FontWeight.w800),
                  minimumSize: const Size(0, 48),
                ),
                icon: _busy
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: onDark ? AppColors.navyDark : Colors.white,
                        ),
                      )
                    : const Icon(Icons.how_to_reg_rounded),
                label: Text(_t('आता नोंदणी करा · ₹99', 'Enroll Now · ₹99')),
              ),
            if (_error case final error?) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(
                    color: onDark
                        ? Colors.white
                        : Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _PhoneDialog extends StatefulWidget {
  const _PhoneDialog();

  @override
  State<_PhoneDialog> createState() => _PhoneDialogState();
}

class _PhoneDialogState extends State<_PhoneDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final phone = normalizeIndianMobile(_controller.text);
    if (phone == null) {
      setState(
        () => _error = _t(
          'कृपया वैध १० अंकी मोबाईल नंबर द्या.',
          'Please enter a valid 10-digit mobile number.',
        ),
      );
      return;
    }
    Navigator.of(context).pop(phone);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_t('मोबाईल नंबर', 'Mobile number')),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _t(
            'पेमेंटसाठी १० अंकी भारतीय मोबाईल नंबर आवश्यक आहे.',
            'A 10-digit Indian mobile number is required for payment.',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            prefixText: '+91 ',
            counterText: '',
            errorText: _error,
          ),
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(_t('रद्द करा', 'Cancel')),
      ),
      FilledButton(onPressed: _submit, child: Text(_t('पुढे जा', 'Continue'))),
    ],
  );
}

// ─── Return from Cashfree: "Verifying payment..." ────────────────────────────

enum _VerifyState { verifying, unlocked, failed, timedOut }

/// When the page loads with `?order_id=...`, shows a verification screen that
/// polls the server. Access is only granted from the server's answer, never
/// from the URL.
class MissionPaymentReturnGate extends StatefulWidget {
  const MissionPaymentReturnGate({super.key, required this.child});

  final Widget child;

  @override
  State<MissionPaymentReturnGate> createState() =>
      _MissionPaymentReturnGateState();
}

class _MissionPaymentReturnGateState extends State<MissionPaymentReturnGate> {
  static const _maxAttempts = 20;
  static const _interval = Duration(seconds: 3);

  String? _orderId;
  _VerifyState _state = _VerifyState.verifying;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _orderId = _orderIdFromUrl();
    if (_orderId != null) _poll(_orderId!);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _poll(String orderId) async {
    final uid = authService.currentUser?.uid;
    for (var attempt = 0; attempt < _maxAttempts; attempt++) {
      if (_disposed) return;
      try {
        final status = await _client.verify(orderId: orderId);
        if (_disposed || uid == null || authService.currentUser?.uid != uid) {
          return;
        }
        if (status.unlocked) {
          _access.markUnlocked();
          setState(() => _state = _VerifyState.unlocked);
          return;
        }
        if (status.isFinalFailure) {
          setState(() => _state = _VerifyState.failed);
          return;
        }
      } on MissionPaymentException catch (e) {
        if (e.notFound || e.badPhone) {
          if (!_disposed) setState(() => _state = _VerifyState.failed);
          return;
        }
      } catch (_) {
        // Transient network error: keep polling.
      }
      await Future<void>.delayed(_interval);
    }
    if (!_disposed) setState(() => _state = _VerifyState.timedOut);
  }

  void _continue() {
    _clearOrderIdFromUrl();
    setState(() => _orderId = null);
  }

  @override
  Widget build(BuildContext context) {
    final orderId = _orderId;
    if (orderId == null) return widget.child;
    return ListenableBuilder(
      listenable: courseLanguageController,
      builder: (context, _) {
        final (icon, color, title, body) = switch (_state) {
          _VerifyState.verifying => (
            null,
            AppColors.navy,
            _t('पेमेंट तपासत आहे...', 'Verifying payment...'),
            _t('कृपया हे पेज बंद करू नका.', 'Please do not close this page.'),
          ),
          _VerifyState.unlocked => (
            Icons.check_circle_rounded,
            Colors.green,
            _t('पेमेंट यशस्वी!', 'Payment successful!'),
            _t(
              'तुमची नोंदणी पूर्ण झाली. पहिल्या दिवसापासून तयारी सुरू करा.',
              'You are enrolled. Start from Day 1.',
            ),
          ),
          _VerifyState.failed => (
            Icons.error_rounded,
            Colors.red,
            _t('पेमेंट पूर्ण झाले नाही', 'Payment not completed'),
            _t(
              'या ऑर्डरचे पेमेंट झालेले नाही. कृपया पुन्हा प्रयत्न करा.',
              'This order was not paid. Please try again.',
            ),
          ),
          _VerifyState.timedOut => (
            Icons.hourglass_top_rounded,
            AppColors.gold,
            _t('पेमेंटची पुष्टी अजून झाली नाही', 'Payment not confirmed yet'),
            _t(
              'पैसे कापले गेले असल्यास काही मिनिटांत अॅक्सेस आपोआप सुरू होईल.',
              'If money was deducted, access unlocks automatically within a few minutes.',
            ),
          ),
        };
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon == null)
                      const CircularProgressIndicator()
                    else
                      Icon(icon, size: 64, color: color),
                    const SizedBox(height: 20),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(body, textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    if (_state == _VerifyState.timedOut)
                      FilledButton(
                        onPressed: () {
                          setState(() => _state = _VerifyState.verifying);
                          _poll(orderId);
                        },
                        child: Text(_t('पुन्हा तपासा', 'Check again')),
                      ),
                    if (_state != _VerifyState.verifying)
                      TextButton(
                        onPressed: _continue,
                        child: Text(_t('पुढे जा', 'Continue')),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
