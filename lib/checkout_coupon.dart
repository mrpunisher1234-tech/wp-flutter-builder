import 'dart:convert';
import 'dart:io';

class CheckoutCoupon {
  const CheckoutCoupon({
    required this.code,
    required this.discountAmount,
    required this.message,
  });

  final String code;
  final int discountAmount;
  final String message;
}

class CouponRejected implements Exception {
  const CouponRejected(this.message);

  final String message;
}

Future<CheckoutCoupon> validateCheckoutCoupon({
  required String apiBaseUrl,
  required String code,
  required int subtotal,
  required List<Map<String, dynamic>> items,
}) async {
  const Duration timeout = Duration(seconds: 15);
  final HttpClient client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8);
  try {
    final HttpClientRequest request = await client
        .postUrl(Uri.parse('${apiBaseUrl}checkout/apply-coupon'))
        .timeout(timeout);
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    request.write(jsonEncode(<String, dynamic>{
      'coupon_code': code,
      'subtotal': subtotal,
      'items': items,
    }));
    final HttpClientResponse response = await request.close().timeout(timeout);
    final String raw = await response.transform(utf8.decoder).join().timeout(
      timeout,
    );
    final dynamic decoded = jsonDecode(raw);
    final String? message = decoded is Map && decoded['message'] is String
        ? decoded['message'] as String
        : null;
    if (response.statusCode != HttpStatus.ok ||
        decoded is! Map<String, dynamic> ||
        decoded['valid'] != true) {
      throw CouponRejected(message ?? 'کد تخفیف نامعتبر است');
    }
    final Object? amount = decoded['discount_amount'];
    if (amount is! int || amount < 0 || amount > subtotal) {
      throw const FormatException('Invalid coupon discount');
    }
    return CheckoutCoupon(
      code: code,
      discountAmount: amount,
      message: message ?? 'کد تخفیف اعمال شد',
    );
  } finally {
    client.close(force: true);
  }
}
