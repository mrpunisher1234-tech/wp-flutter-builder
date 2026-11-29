import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wp_flutter_app/main.dart';
import 'package:wp_flutter_app/native_mode.dart';

void main() {
  for (final bool hasCategoryApi in <bool>[true, false]) {
    testWidgets(
      hasCategoryApi
          ? 'Home category opens its server-filtered products and can go back'
          : 'Home category without a slug opens matching local products',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final _CategoryClient client = _CategoryClient(hasCategoryApi);
        await HttpOverrides.runZoned(() async {
          await tester.pumpWidget(
            const MaterialApp(
              home: NativeHomeScreen(
                config: AppConfig(
                  appName: 'Category navigation test',
                  siteUrl: 'https://shop.example/',
                  apiBaseUrl: 'https://shop.example/api/',
                  primaryColor: Colors.blue,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Headphones'));
          await tester.pumpAndSettle();

          expect(find.widgetWithText(AppBar, 'Headphones'), findsOneWidget);
          expect(find.text('Unrelated product'), findsNothing);
          expect(
            find.text(hasCategoryApi ? 'Server result' : 'Local result'),
            findsOneWidget,
          );
          expect(
            client.categoryQueries,
            hasCategoryApi ? <String?>['audio-headphones'] : isEmpty,
          );

          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.byType(NativeHomeScreen), findsOneWidget);
          expect(find.text('Headphones'), findsOneWidget);
        }, createHttpClient: (_) => client);
      },
    );
  }
}

class _CategoryClient extends Fake implements HttpClient {
  _CategoryClient(this.hasCategoryApi);

  final bool hasCategoryApi;
  final List<String?> categoryQueries = <String?>[];

  @override
  set connectionTimeout(Duration? timeout) {}

  @override
  Future<HttpClientRequest> getUrl(Uri uri) async {
    if (uri.path.endsWith('/config')) return _Response('{}');
    if (uri.path.endsWith('/categories')) {
      return _Response(
        hasCategoryApi
            ? '[{"name":"Headphones","slug":"audio-headphones"}]'
            : '[]',
      );
    }
    expect(uri.path, endsWith('/posts'));
    if (uri.queryParameters['type'] == 'product') {
      categoryQueries.add(uri.queryParameters['category']);
      return _Response('[{"id":3,"type":"product","title":"Server result"}]');
    }
    return _Response('''[
      {"id":1,"type":"product","title":"Local result",
        "categories":[{"name":"Headphones"}]},
      {"id":2,"type":"product","title":"Unrelated product"}
    ]''');
  }

  @override
  void close({bool force = false}) {}
}

class _Response extends Stream<List<int>>
    implements HttpClientRequest, HttpClientResponse {
  _Response(this.body);

  final String body;

  @override
  Future<HttpClientResponse> close() async => this;

  @override
  int get statusCode => HttpStatus.ok;

  @override
  HttpHeaders get headers => _Headers();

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

class _Headers extends Fake implements HttpHeaders {
  @override
  String? value(String name) => null;
}
