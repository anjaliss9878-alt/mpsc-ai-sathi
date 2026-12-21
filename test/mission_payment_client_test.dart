import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mpsc_combine_ai/services/mission_payment_client.dart';

void main() {
  test('normalizeIndianMobile accepts valid and rejects invalid numbers', () {
    expect(normalizeIndianMobile('9876543210'), '9876543210');
    expect(normalizeIndianMobile('+91 98765-43210'), '9876543210');
    expect(normalizeIndianMobile('09876543210'), '9876543210');
    expect(normalizeIndianMobile('1234567890'), isNull);
    expect(normalizeIndianMobile('98765'), isNull);
    expect(normalizeIndianMobile(null), isNull);
  });

  test('createOrder sends bearer token and never an amount or uid', () async {
    late http.Request seen;
    final client = MissionPaymentClient(
      baseUri: Uri.parse('https://example.com'),
      idToken: () async => 'tok',
      client: MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'order_id': 'o1',
            'payment_session_id': 's1',
            'mode': 'sandbox',
          }),
          200,
        );
      }),
    );
    final order = await client.createOrder(phone: '9876543210');
    expect(order.orderId, 'o1');
    expect(order.paymentSessionId, 's1');
    expect(seen.url.path, '/.netlify/functions/create-order');
    expect(seen.headers['Authorization'], 'Bearer tok');
    expect(jsonDecode(seen.body), {'phone': '9876543210'});
  });

  test('verify maps statuses and errors', () async {
    final client = MissionPaymentClient(
      baseUri: Uri.parse('https://example.com'),
      idToken: () async => 'tok',
      client: MockClient((request) async {
        if (request.url.queryParameters['order_id'] == 'missing') {
          return http.Response('{"error":"order not found"}', 404);
        }
        return http.Response('{"status":"PAID","unlocked":true}', 200);
      }),
    );
    final status = await client.verify(orderId: 'o1');
    expect(status.unlocked, isTrue);
    expect(
      client.verify(orderId: 'missing'),
      throwsA(
        isA<MissionPaymentException>().having((e) => e.notFound, 'notFound', true),
      ),
    );
  });
}
