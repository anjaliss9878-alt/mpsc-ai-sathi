import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mpsc_combine_ai/services/backend_request_headers.dart';

/// Normalizes an Indian mobile number to 10 digits (accepts +91 / 91 / 0
/// prefixes). Returns null when it is not a valid 10-digit Indian mobile.
String? normalizeIndianMobile(String? raw) {
  var digits = (raw ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.length == 12 && digits.startsWith('91')) {
    digits = digits.substring(2);
  } else if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  return RegExp(r'^[6-9]\d{9}$').hasMatch(digits) ? digits : null;
}

class MissionOrder {
  const MissionOrder({
    required this.orderId,
    required this.paymentSessionId,
    required this.mode,
  });

  final String orderId;
  final String paymentSessionId;
  final String mode;
}

class MissionPaymentStatus {
  const MissionPaymentStatus({required this.status, required this.unlocked});

  final String status;
  final bool unlocked;

  /// Cashfree order states that will never become PAID.
  bool get isFinalFailure =>
      !unlocked &&
      const {
        'EXPIRED',
        'TERMINATED',
        'TERMINATION_REQUESTED',
        'AMOUNT_MISMATCH',
        'INVALID_PAYMENT',
      }.contains(status);
}

class MissionPaymentException implements Exception {
  const MissionPaymentException(this.statusCode, [this.message = '']);

  final int statusCode;
  final String message;

  bool get alreadyEnrolled => statusCode == 409;
  bool get unauthorized => statusCode == 401;
  bool get badPhone => statusCode == 400 && message.contains('phone');
  bool get notFound => statusCode == 404;

  @override
  String toString() => 'MissionPaymentException($statusCode): $message';
}

/// Talks to the Netlify payment functions. The server hardcodes the ₹99
/// amount and derives the uid from the ID token; nothing sensitive is sent.
class MissionPaymentClient {
  MissionPaymentClient({
    http.Client? client,
    Uri? baseUri,
    this._idToken,
  }) : _client = client ?? http.Client(),
       _baseUri = baseUri ?? Uri.base;

  final http.Client _client;
  final Uri _baseUri;
  final IdTokenProvider? _idToken;

  Uri _function(String name, [Map<String, String>? query]) => Uri(
    scheme: _baseUri.scheme,
    host: _baseUri.host,
    port: _baseUri.hasPort ? _baseUri.port : null,
    path: '/.netlify/functions/$name',
    queryParameters: query,
  );

  Future<Map<String, dynamic>> _decode(http.Response res) async {
    Map<String, dynamic> body = const {};
    try {
      final parsed = jsonDecode(res.body);
      if (parsed is Map<String, dynamic>) body = parsed;
    } catch (_) {}
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw MissionPaymentException(res.statusCode, '${body['error'] ?? ''}');
    }
    return body;
  }

  Future<MissionOrder> createOrder({String? phone}) async {
    final res = await _client.post(
      _function('create-order'),
      headers: await backendJsonHeaders(idToken: _idToken),
      body: jsonEncode({'phone': ?phone}),
    );
    final body = await _decode(res);
    final orderId = '${body['order_id'] ?? ''}';
    final session = '${body['payment_session_id'] ?? ''}';
    if (orderId.isEmpty || session.isEmpty) {
      throw const MissionPaymentException(502, 'incomplete order response');
    }
    return MissionOrder(
      orderId: orderId,
      paymentSessionId: session,
      mode: '${body['mode'] ?? 'sandbox'}',
    );
  }

  /// With [orderId] verifies that order; without it, reads the signed-in
  /// student's saved entitlement (works on any device after payment).
  Future<MissionPaymentStatus> verify({String? orderId}) async {
    final res = await _client.get(
      _function('verify-order', {
        if (orderId != null && orderId.isNotEmpty) 'order_id': orderId,
      }),
      headers: await backendJsonHeaders(idToken: _idToken),
    );
    final body = await _decode(res);
    return MissionPaymentStatus(
      status: '${body['status'] ?? ''}',
      unlocked: body['unlocked'] == true,
    );
  }
}
