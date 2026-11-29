import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wp_flutter_app/main.dart';
import 'package:wp_flutter_app/product_reviews.dart';
import 'package:wp_flutter_app/profile_screen.dart';

const _profile = MaterialApp(
  home: Scaffold(
    body: Directionality(
      textDirection: TextDirection.rtl,
      child: ProfileScreen(
        config: AppConfig(
          appName: 'Shop',
          siteUrl: 'https://orders.example/',
          apiBaseUrl: 'https://orders.example/api/',
          primaryColor: Colors.black,
        ),
      ),
    ),
  ),
);

Finder _orderBadge(String text) => find.descendant(
  of: find.widgetWithText(ListTile, 'سفارش‌های من'),
  matching: find.text(text),
);

void _resume(WidgetTester tester) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wptf_auth_token': 'fixture-token',
      'wptf_user_name': 'Test customer',
    });
    await SharedPreferences.getInstance();
  });

  tearDown(() {
    UserSession.isLoggedIn = false;
    UserSession.displayName = '';
  });

  testWidgets('orders badge refreshes on return from payment', (tester) async {
    final client = _OrdersClient(Future<int>.value(0));
    await HttpOverrides.runZoned(() async {
      await tester.pumpWidget(_profile);
      await tester.pumpAndSettle();
      expect(find.text('سفارش‌های من'), findsOneWidget);
      expect(_orderBadge('۰'), findsNothing);

      client.total = Future<int>.value(3);
      _resume(tester);
      await tester.pumpAndSettle();

      expect(_orderBadge('۳'), findsOneWidget);
      expect(client.requests, 2);
    }, createHttpClient: (_) => client);
  });

  testWidgets('a late count is ignored after sign-out', (tester) async {
    final client = _OrdersClient(Future<int>.value(2));
    await HttpOverrides.runZoned(() async {
      await tester.pumpWidget(_profile);
      await tester.pumpAndSettle();
      expect(_orderBadge('۲'), findsOneWidget);

      final pending = Completer<int>();
      client.total = pending.future;
      _resume(tester);
      await tester.pump();
      expect(client.requests, 2);

      await tester.tap(find.text('خروج از حساب کاربری'));
      await tester.pumpAndSettle();
      pending.complete(9);
      await tester.pump();
      expect(find.text('سفارش‌های من'), findsNothing);
      expect(tester.takeException(), isNull);

      _resume(tester);
      await tester.pumpAndSettle();
      expect(client.requests, 2);
    }, createHttpClient: (_) => client);
  });
}

class _OrdersClient extends Fake implements HttpClient {
  _OrdersClient(this.total);

  Future<int> total;
  int requests = 0;

  @override
  set connectionTimeout(Duration? timeout) {}

  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    expectSync(url.path, '/api/orders');
    requests++;
    return _OrdersRequest(total);
  }

  @override
  void close({bool force = false}) {}
}

class _OrdersRequest extends Fake implements HttpClientRequest {
  _OrdersRequest(this.total);

  final Future<int> total;

  @override
  final HttpHeaders headers = _OrdersHeaders();

  @override
  void write(Object? object) {
    expectSync(jsonDecode(object as String), <String, dynamic>{
      'auth_token': 'fixture-token',
      'page': 1,
      'per_page': 1,
    });
  }

  @override
  Future<HttpClientResponse> close() async => _OrdersResponse(await total);
}

class _OrdersHeaders extends Fake implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _OrdersResponse extends Stream<List<int>> implements HttpClientResponse {
  _OrdersResponse(this.total);

  final int total;

  @override
  int get statusCode => HttpStatus.ok;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(utf8.encode('{"total":$total}')).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
