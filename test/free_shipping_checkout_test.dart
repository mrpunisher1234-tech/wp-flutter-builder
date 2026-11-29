import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wp_flutter_app/bank_payment.dart';
import 'package:wp_flutter_app/cart_screen.dart';
import 'package:wp_flutter_app/checkout_screen.dart';
import 'package:wp_flutter_app/main.dart';
import 'package:wp_flutter_app/native_mode.dart';

const _config = AppConfig(
  appName: 'Shipping test',
  siteUrl: 'https://shipping.example/',
  apiBaseUrl: 'https://shipping.example/api/',
  primaryColor: Colors.black,
  defaultShippingCost: 45000,
  freeShippingBarEnabled: true,
  freeShippingThreshold: 500000,
);
const _checkoutTotal = 5070000;
const _promoConfig = AppConfig(
  appName: 'Promo test',
  siteUrl: 'https://shipping.example/',
  apiBaseUrl: 'https://shipping.example/api/',
  primaryColor: Colors.black,
  defaultShippingCost: 45000,
  freeShippingBarEnabled: true,
  freeShippingThreshold: 500000,
  promoBannerEnabled: true,
  promoBannerText: '۱۵٪ تخفیف ویژه',
  promoCouponCode: 'OFF15',
);
const _validCoupon = '{"valid":true,"discount_amount":75000}';

Widget _promoCart() => MaterialApp(
  theme: ThemeData(fontFamily: 'Vazirmatn'),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: CartView(config: _promoConfig, onGoToShop: () {})),
  ),
);

void _addProduct(int price) {
  CartManager.instance.addItem(
    WpItem.fromMap(<String, dynamic>{
      'id': 10,
      'type': 'product',
      'title': 'Test product',
      'product': <String, dynamic>{'price': '$price'},
    }),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final loader = FontLoader('Vazirmatn')
      ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'));
    await loader.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wptf_auth_token': 'fixture',
    });
    await SharedPreferences.getInstance();
    await CartManager.instance.ready;
    CartManager.instance.clearCart();
  });

  tearDown(() => CartManager.instance.clearCart());

  testWidgets('cart promo fits and carries its discount into order creation', (
    tester,
  ) async {
    _addProduct(500000);
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = _CheckoutClient(
      '425000',
      expectedTotal: 425000,
      expectedCoupon: 'OFF15',
      couponResponse: Future<String>.value(_validCoupon),
      changedAtGateway: true,
    );

    await HttpOverrides.runZoned(() async {
      await tester.pumpWidget(_promoCart());
      final banner = find.ancestor(
        of: find.text(_promoConfig.promoBannerText),
        matching: find.byType(DecoratedBox),
      ).first;
      final product = find.ancestor(
        of: find.text('Test product'),
        matching: find.byType(DecoratedBox),
      ).first;
      expect(tester.getRect(banner).left, tester.getRect(product).left);
      expect(tester.getRect(banner).right, tester.getRect(product).right);
      expect(find.byIcon(Icons.confirmation_number_outlined), findsNothing);
      expect(find.text('کپی کد').hitTestable(), findsOneWidget);
      expect(find.text('اعمال').hitTestable(), findsOneWidget);
      final applyButton = find.widgetWithText(ElevatedButton, 'اعمال');
      final checkoutButton = find.widgetWithText(
        ElevatedButton,
        'ادامه فرایند خرید',
      );
      expect(
        tester.widget<ElevatedButton>(applyButton).style!.shape,
        tester.widget<ElevatedButton>(checkoutButton).style!.shape,
      );
      TextStyle? labelStyle(Finder button) => tester.widget<RichText>(
        find.descendant(of: button, matching: find.byType(RichText)),
      ).text.style;
      expect(labelStyle(applyButton), labelStyle(checkoutButton));
      expect(labelStyle(applyButton)?.fontFamily, 'Vazirmatn');

      await tester.tap(find.text('اعمال'));
      await tester.pumpAndSettle();
      expect(client.couponRequests.single['coupon_code'], 'OFF15');
      expect(client.couponRequests.single['subtotal'], 500000);
      expect(client.couponRequests.single['items'], hasLength(1));
      expect(find.text('تخفیف اعمال‌شده'), findsOneWidget);
      expect(find.text('رایگان'), findsOneWidget);
      expect(find.text(formatToman('425000')), findsNWidgets(2));
      final discountLabel = find.text('قیمت بعد از تخفیف');
      expect(discountLabel, findsOneWidget);
      expect(tester.widget<Text>(discountLabel).style?.color, Dk.discount);
      final bottomTotal = find.descendant(
        of: find.ancestor(of: discountLabel, matching: find.byType(Column)).first,
        matching: find.text(formatToman('425000')),
      );
      expect(tester.widget<Text>(bottomTotal).style?.color, Dk.discount);

      await tester.tap(find.text('ادامه فرایند خرید'));
      await tester.pumpAndSettle();
      expect(find.text('کد فعال: OFF15'), findsOneWidget);
      expect(find.text(formatToman('425000')), findsOneWidget);
      final submit = find.text('ثبت و پرداخت آنلاین');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(client.orderRequests, 1);
      expect(client.paymentRequests, 1);
      expect(client.couponRequests, hasLength(1));
    }, createHttpClient: (_) => client);
  });

  testWidgets('a rejected coupon leaves the cart total unchanged', (tester) async {
    _addProduct(500000);
    final client = _CheckoutClient(
      '500000',
      couponResponse: Future<String>.value('{"message":"کد منقضی شده است"}'),
      couponStatusCode: 400,
    );

    await HttpOverrides.runZoned(() async {
      await tester.pumpWidget(_promoCart());
      await tester.tap(find.text('اعمال'));
      await tester.pumpAndSettle();
      expect(find.text('کد منقضی شده است'), findsOneWidget);
      expect(find.text('تخفیف اعمال‌شده'), findsNothing);
      expect(find.text('قیمت بعد از تخفیف'), findsNothing);
      expect(find.text('مبلغ قابل پرداخت'), findsOneWidget);
      expect(find.text('اعمال'), findsOneWidget);
      expect(find.text(formatToman('500000')), findsWidgets);
    }, createHttpClient: (_) => client);
  });

  testWidgets('changing the cart ignores an in-flight coupon response', (
    tester,
  ) async {
    _addProduct(500000);
    final response = Completer<String>();
    final client = _CheckoutClient('500000', couponResponse: response.future);

    await HttpOverrides.runZoned(() async {
      await tester.pumpWidget(_promoCart());
      await tester.tap(find.text('اعمال'));
      await tester.pump();
      expect(find.text('در حال بررسی…'), findsOneWidget);
      _addProduct(500000);
      response.complete(_validCoupon);
      await tester.pumpAndSettle();
      expect(find.text('تخفیف اعمال‌شده'), findsNothing);
      expect(find.text('اعمال'), findsOneWidget);
      expect(find.text(formatToman('1000000')), findsWidgets);
      expect(find.text(formatToman('925000')), findsNothing);
    }, createHttpClient: (_) => client);
  });

  for (final (productPrice, shipping) in [(400000, 45000), (500000, 0)]) {
    testWidgets('cart and checkout agree on shipping at $productPrice', (
      tester,
    ) async {
      _addProduct(productPrice);
      final String shippingValue = shipping == 0
          ? 'رایگان'
          : formatToman('$shipping');
      final String total = formatToman('${productPrice + shipping}');
      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await HttpOverrides.runZoned(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(fontFamily: 'Vazirmatn'),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: CartView(config: _config, onGoToShop: () {}),
              ),
            ),
          ),
        );
        expect(find.text('هزینه ارسال'), findsOneWidget);
        expect(find.text(shippingValue), findsOneWidget);
        expect(find.text(total), findsWidgets);

        await tester.tap(find.text('ادامه فرایند خرید'));
        await tester.pumpAndSettle();
        expect(find.text('هزینه ارسال'), findsOneWidget);
        expect(find.text(shippingValue), findsOneWidget);
        expect(find.text(total), findsWidgets);
      }, createHttpClient: (_) => _CheckoutClient('500000'));
    });
  }

  for (final (name, amount, staleOrder, changedAtGateway) in [
    ('opens only for the displayed amount', '5070000.00', false, false),
    ('blocks the old order amount', '744000', false, false),
    ('blocks a fractional mismatch', '5070000.25', false, false),
    ('replaces a cached unrelated order', '5070000.00', true, false),
    ('blocks a server-side change before payment', '5070000.00', false, true),
  ]) {
    testWidgets(name, (tester) async {
      _addProduct(_checkoutTotal);
      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      if (staleOrder) {
        await BankPayments.instance.save(
          _config.effectiveApiBaseUrl,
          const PendingBankOrder(id: 14152, key: 'fixture-old', total: 744000),
        );
      }
      final client = _CheckoutClient(
        amount,
        changedAtGateway: changedAtGateway,
      );
      final browser = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final List<String> launched = <String>[];
      browser.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'launch') {
          launched.add(call.arguments['url'] as String);
        }
        return true;
      });
      addTearDown(() => browser.setMockMethodCallHandler(channel, null));

      await HttpOverrides.runZoned(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(fontFamily: 'Vazirmatn'),
            home: const NativeCheckoutScreen(config: _config),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Test Customer'), findsOneWidget);
        await tester.tap(find.text('ثبت و پرداخت آنلاین'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(client.orderRequests, 1);
        final matches = num.parse(amount) == _checkoutTotal;
        expect(client.orderStatusRequests, staleOrder ? 1 : 0);
        expect(client.paymentRequests, matches ? 1 : 0);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text(formatToman('$_checkoutTotal')), findsWidgets);
        expect(
          launched,
          matches && !changedAtGateway ? ['https://bank.example/pay'] : isEmpty,
        );
        final pending = await BankPayments.instance.load(
          _config.effectiveApiBaseUrl,
        );
        expect(pending?.id, matches ? 35 : isNull);
      }, createHttpClient: (_) => client);
    });
  }
}

class _CheckoutClient extends Fake implements HttpClient {
  _CheckoutClient(
    this.total, {
    this.changedAtGateway = false,
    this.expectedTotal = _checkoutTotal,
    this.expectedCoupon,
    this.couponResponse,
    this.couponStatusCode = 200,
  });

  final String total;
  final bool changedAtGateway;
  final int expectedTotal;
  final String? expectedCoupon;
  final Future<String>? couponResponse;
  final int couponStatusCode;
  final List<Map<String, dynamic>> couponRequests = [];
  int orderRequests = 0;
  int orderStatusRequests = 0;
  int paymentRequests = 0;

  @override
  set connectionTimeout(Duration? timeout) {}

  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    switch (url.path) {
      case '/api/checkout/apply-coupon':
        return _CheckoutRequest(
          await couponResponse!,
          statusCode: couponStatusCode,
          onBody: couponRequests.add,
        );
      case '/api/addresses':
        return _CheckoutRequest('''
{"provinces":[{"code":"TEH","name":"Tehran"}],"items":[{
  "is_default":true,"first_name":"Test","last_name":"Customer",
  "phone":"09123456789","state":"TEH","city":"Tehran",
  "address_1":"Fixture street, number 10","postcode":"1234567890"
}]}
''');
      case '/api/checkout/create-order':
        orderRequests++;
        return _CheckoutRequest(
          '{"success":true,"order_id":35,"order_key":"fixture","total":"$total"}',
          onBody: (body) {
            expect(body['expected_total'], expectedTotal);
            expect(body['coupon_code'], expectedCoupon);
          },
        );
      case '/api/payment/order-status':
        orderStatusRequests++;
        return _CheckoutRequest(
          '{"success":true,"checkout_order":false,"paid":true,"status":"processing"}',
          onBody: (body) => expect(body['order_id'], 14152),
        );
      case '/api/payment/request':
        paymentRequests++;
        return _CheckoutRequest(
          changedAtGateway
              ? '{"code":"wptf_checkout_total_changed","message":"Amount changed"}'
              : '{"success":true,"payment_url":"https://bank.example/pay"}',
          statusCode: changedAtGateway ? 409 : 200,
          onBody: (body) {
            expect(body['order_id'], 35);
            expect(body['expected_total'], expectedTotal);
          },
        );
      default:
        throw StateError('Unexpected request: $url');
    }
  }

  @override
  void close({bool force = false}) {}
}

class _CheckoutRequest extends Fake implements HttpClientRequest {
  _CheckoutRequest(this.body, {this.statusCode = 200, this.onBody});

  final String body;
  final int statusCode;
  final void Function(Map<String, dynamic>)? onBody;

  @override
  final HttpHeaders headers = _CheckoutHeaders();

  @override
  void write(Object? object) {
    onBody?.call(jsonDecode(object as String) as Map<String, dynamic>);
  }

  @override
  Future<HttpClientResponse> close() async =>
      _CheckoutResponse(body, statusCode);
}

class _CheckoutHeaders extends Fake implements HttpHeaders {
  @override
  set contentType(ContentType? value) {}

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _CheckoutResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _CheckoutResponse(this.body, this.statusCode);

  final String body;

  @override
  final int statusCode;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(utf8.encode(body)).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
