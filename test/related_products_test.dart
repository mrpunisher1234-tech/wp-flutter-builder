import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wp_flutter_app/cart_screen.dart';
import 'package:wp_flutter_app/favorites_screen.dart';
import 'package:wp_flutter_app/main.dart';
import 'package:wp_flutter_app/native_mode.dart';
import 'package:wp_flutter_app/skeleton.dart';

const AppConfig _config = AppConfig(
  appName: 'Related products test',
  siteUrl: 'https://related.example/',
  apiBaseUrl: 'https://related.example/api/',
  renderMode: 'native',
  primaryColor: Colors.black,
  relatedProductsEnabled: true,
  favoritesEnabled: true,
  shareProductEnabled: true,
);

const MethodChannel _browser = MethodChannel('plugins.flutter.io/url_launcher');

AppConfig _inquiryConfig({
  String whatsapp = '15550100000',
  String telegram = '',
}) => AppConfig(
  appName: _config.appName,
  siteUrl: _config.siteUrl,
  apiBaseUrl: _config.apiBaseUrl,
  primaryColor: _config.primaryColor,
  relatedProductsEnabled: true,
  quickInquiryEnabled: true,
  quickInquiryWhatsapp: whatsapp,
  quickInquiryTelegram: telegram,
);

List<Uri> _holdContactLaunch(WidgetTester tester, Completer<bool> result) {
  final List<Uri> launches = <Uri>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_browser, (MethodCall call) async {
    if (call.method != 'launch') return false;
    launches.add(Uri.parse(call.arguments['url'] as String));
    return result.future;
  });
  addTearDown(() {
    if (!result.isCompleted) result.complete(false);
    messenger.setMockMethodCallHandler(_browser, null);
  });
  return launches;
}

const String _relatedJson = '''
[{"id":22,"type":"product","title":"Related item","product":{"price":"120"}}]
''';

const String _fullRelatedJson = '''
[{"id":22,"type":"product","title":"Related item","excerpt":"",
  "content":"<p>Full product details</p>","product":{"price":"120",
  "regular_price":"120","sale_price":"","in_stock":true,"purchasable":true,
  "on_sale":false,"sku":"","stock_quantity":null,"rating":0,"reviews_count":0,
  "gallery_images":[],"attributes":[],"related_products":[]}}]
''';

Future<void> _runDetailTest(
  WidgetTester tester,
  Completer<HttpClientResponse> relatedResponse,
  Future<void> Function() verify, {
  List<Map<String, dynamic>> bundled = const <Map<String, dynamic>>[],
  Map<String, dynamic> productFields = const <String, dynamic>{},
  Future<HttpClientResponse> Function()? fetchDetail,
  AppConfig config = _config,
}) => HttpOverrides.runZoned(() async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        primaryColor: Colors.black,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
        ),
      ),
      home: NativeDetailScreen(
        config: config,
        item: WpItem.fromMap(<String, dynamic>{
          'id': 21,
          'type': 'product',
          'title': 'Detail item',
          'product': <String, dynamic>{
            'price': '150',
            'related_products': bundled,
            ...productFields,
          },
          'categories': <Map<String, String>>[
            <String, String>{'slug': 'accessories'},
          ],
        }),
      ),
    ),
  );
  await verify();
}, createHttpClient: (_) => _TestClient(relatedResponse.future, fetchDetail));

void _expectWhiteAppBar(WidgetTester tester, String title) {
  final Finder bar = find.ancestor(
    of: find.text(title),
    matching: find.byType(AppBar),
  );
  final AppBar appBar = tester.widget<AppBar>(bar);
  expect(appBar.backgroundColor, Colors.white);
  expect(appBar.foregroundColor, Dk.text1);
  expect(appBar.elevation, 0.5);
}

Future<void> _openRelatedCard(WidgetTester tester) async {
  final Finder card = find.byType(ProductGridCard);
  await tester.ensureVisible(card);
  await tester.pump();
  await tester.tap(
    find.descendant(of: card, matching: find.text('Related item')),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  final Finder loadedDetail = find.byWidgetPredicate(
    (widget) =>
        widget is NativeDetailScreen &&
        widget.item.id == 22 &&
        widget.item.content == '<p>Full product details</p>',
  );
  final Finder cards = find.byType(SkeletonProductCard);
  final Finder heading = find.text('محصولات مرتبط');
  final Finder inquiryCard = find.text('سوال یا مشاوره قبل از خرید؟');
  final Finder inquirySkeleton = find.byKey(
    const ValueKey<String>('quick-inquiry-card-placeholder'),
  );
  final Finder titleSkeleton = find.byWidgetPredicate(
    (widget) => widget is SkeletonBox && widget.width == 96,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wptf_favorites_v1': '[{"id":22}]',
    });
    FavoritesManager.instance.setUiEnabled(true);
  });
  tearDown(() => FavoritesManager.instance.setUiEnabled(false));

  testWidgets('home beside back clears ten detail routes and selects Home', (
    tester,
  ) async {
    final detailResponse = Completer<HttpClientResponse>();
    final bundled = jsonDecode(_relatedJson) as List<dynamic>;
    await HttpOverrides.runZoned(
      () async {
        await tester.pumpWidget(
          const MaterialApp(home: NativeHomeScreen(config: _config)),
        );
        await tester.pumpAndSettle();
        final Finder tabs = find.byType(BottomNavigationBar);
        tester.widget<BottomNavigationBar>(tabs).onTap!(2);
        await tester.pump();
        expect(tester.widget<BottomNavigationBar>(tabs).currentIndex, 2);

        final NavigatorState navigator = tester.state<NavigatorState>(
          find.byType(Navigator),
        );
        for (int depth = 1; depth <= 9; depth++) {
          final WpItem item = WpItem.fromMap(<String, dynamic>{
            'id': depth,
            'type': 'product',
            'title': 'Product $depth',
            'product': <String, dynamic>{
              if (depth == 9) 'related_products': bundled,
            },
          });
          unawaited(
            navigator.push<void>(
              MaterialPageRoute<void>(
                builder: (context) =>
                    NativeDetailScreen(item: item, config: _config),
              ),
            ),
          );
        }
        await tester.pumpAndSettle();
        await _openRelatedCard(tester);

        final Finder home = find.byTooltip('بازگشت به خانه').hitTestable();
        final Finder back = find.byType(BackButton).hitTestable();
        expect(tester.getCenter(home).dx, lessThan(tester.getCenter(back).dx));
        await tester.tap(home);
        detailResponse.complete(_TestResponse(_fullRelatedJson));
        await tester.pumpAndSettle();

        expect(navigator.canPop(), isFalse);
        expect(
          find.byType(NativeDetailScreen, skipOffstage: false),
          findsNothing,
        );
        expect(tester.widget<BottomNavigationBar>(tabs).currentIndex, 0);
      },
      createHttpClient: (_) => _TestClient(
        Future<HttpClientResponse>.value(_TestResponse('[]')),
        () => detailResponse.future,
      ),
    );
  });

  testWidgets('open color menu aligns Persian options to the right', (
    tester,
  ) async {
    final response = Completer<HttpClientResponse>()
      ..complete(_TestResponse('[]'));
    await _runDetailTest(
      tester,
      response,
      () async {
        await tester.tap(find.byType(DropdownButton<String>));
        await tester.pumpAndSettle();

        final Finder option = find.text('آبی').hitTestable();
        final Finder row = find.ancestor(
          of: option,
          matching: find.byType(DropdownMenuItem<String>),
        );
        expect(option, findsOneWidget);
        expect(
          tester.getRect(option).right,
          closeTo(tester.getRect(row).right, 1),
        );
        expect(tester.widget<Text>(option).textDirection, TextDirection.rtl);
      },
      productFields: <String, dynamic>{
        'product_type': 'variable',
        'attributes': <Map<String, dynamic>>[
          <String, dynamic>{
            'slug': 'pa_color',
            'name': 'رنگ',
            'variation': true,
            'options': <Map<String, String>>[
              <String, String>{'name': 'آبی', 'value': 'blue'},
              <String, String>{'name': 'قرمز', 'value': 'red'},
            ],
          },
        ],
      },
    );
  });

  testWidgets('a related summary opens with a white title and detail shimmer', (
    tester,
  ) async {
    final firstResponse = Completer<HttpClientResponse>();
    final retryResponse = Completer<HttpClientResponse>();
    final bundled = (jsonDecode(_relatedJson) as List<dynamic>)
        .cast<Map<String, dynamic>>();
    int detailRequests = 0;

    await _runDetailTest(
      tester,
      Completer<HttpClientResponse>(),
      () async {
        await _openRelatedCard(tester);
        _expectWhiteAppBar(tester, 'Related item');
        final Finder header = find.ancestor(
          of: find.text('Related item'),
          matching: find.byType(AppBar),
        );
        final Finder gallery = find.byWidgetPredicate(
          (widget) => widget is SkeletonBox && widget.height == 280,
        );
        final Finder actionShimmer = find.descendant(
          of: header,
          matching: find.byType(SkeletonCircle),
        );
        const List<String> actionLabels = <String>[
          'اشتراک‌گذاری',
          'علاقه‌مندی',
          'سبد خرید',
        ];
        expect(actionShimmer, findsNWidgets(actionLabels.length));
        List<Color?> actionColors() => tester
            .widgetList<Container>(
              find.descendant(
                of: actionShimmer,
                matching: find.byType(Container),
              ),
            )
            .map(
              (placeholder) => (placeholder.decoration as BoxDecoration).color,
            )
            .toList();
        final List<Color?> initialColors = actionColors();
        expect(initialColors, hasLength(actionLabels.length));
        await tester.pump(const Duration(milliseconds: 500));
        final List<Color?> pulsedColors = actionColors();
        for (int index = 0; index < actionLabels.length; index++) {
          expect(pulsedColors[index], isNot(initialColors[index]));
        }
        expect(find.byType(BackButton).hitTestable(), findsOneWidget);
        expect(find.byTooltip('بازگشت به خانه').hitTestable(), findsOneWidget);
        final List<double> actionCenters = <double>[
          for (int index = 0; index < actionLabels.length; index++)
            tester.getCenter(actionShimmer.at(index)).dx,
        ];
        for (final String label in actionLabels) {
          expect(
            find.descendant(of: header, matching: find.byTooltip(label)),
            findsNothing,
          );
        }
        expect(tester.getSize(gallery).height, 280);
        expect(find.byType(SkeletonBox), findsNWidgets(5));
        expect(find.byType(CircularProgressIndicator), findsNothing);

        firstResponse.complete(_TestResponse('[]'));
        await tester.pump();
        _expectWhiteAppBar(tester, 'Related item');
        expect(gallery, findsNothing);
        expect(actionShimmer, findsNothing);
        final Finder retry = find.text('تلاش مجدد');
        expect(retry, findsOneWidget);
        await tester.tap(retry);
        await tester.pump();
        expect(gallery, findsOneWidget);
        expect(actionShimmer, findsNWidgets(actionLabels.length));

        retryResponse.complete(_TestResponse(_fullRelatedJson));
        await tester.pump();
        _expectWhiteAppBar(tester, 'Related item');
        expect(gallery, findsNothing);
        expect(actionShimmer, findsNothing);
        for (int index = 0; index < actionLabels.length; index++) {
          final Finder action = find.descendant(
            of: header,
            matching: find.byTooltip(actionLabels[index]),
          );
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.getCenter(action).dx, closeTo(actionCenters[index], 1));
        }
        expect(loadedDetail, findsOneWidget);
        expect(detailRequests, 2);
      },
      bundled: bundled,
      fetchDetail: () =>
          (detailRequests++ == 0 ? firstResponse : retryResponse).future,
    );
  });

  testWidgets('the inquiry card shimmers during detail load and direct launch', (
    tester,
  ) async {
    final details = Completer<HttpClientResponse>();
    final launch = Completer<bool>();
    final List<Uri> launches = _holdContactLaunch(tester, launch);
    await _runDetailTest(
      tester,
      Completer<HttpClientResponse>(),
      () async {
        await _openRelatedCard(tester);
        expect(inquirySkeleton, findsOneWidget);

        details.complete(_TestResponse(_fullRelatedJson));
        await tester.pumpAndSettle();
        expect(inquirySkeleton, findsNothing);
        final Finder card = find.descendant(
          of: loadedDetail,
          matching: inquiryCard,
        );
        await tester.ensureVisible(card);
        await tester.pump();
        await tester.tap(card);
        await tester.pump();

        expect(inquirySkeleton, findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        expect(launches.single.host, 'wa.me');
        expect(launches.single.queryParameters['text'], contains('Related item'));

        launch.complete(false);
        await tester.pumpAndSettle();
        expect(inquirySkeleton, findsNothing);
        expect(card.hitTestable(), findsOneWidget);
        expect(
          find.text('باز نشد | با شمارهٔ فروشگاه تماس بگیرید'),
          findsOneWidget,
        );
      },
      config: _inquiryConfig(),
      bundled: (jsonDecode(_relatedJson) as List<dynamic>)
          .cast<Map<String, dynamic>>(),
      fetchDetail: () => details.future,
    );
  });

  testWidgets('the inquiry picker shimmers only while opening a channel', (
    tester,
  ) async {
    final launch = Completer<bool>();
    final List<Uri> launches = _holdContactLaunch(tester, launch);
    await _runDetailTest(
      tester,
      Completer<HttpClientResponse>()..complete(_TestResponse('[]')),
      () async {
        await tester.ensureVisible(inquiryCard);
        await tester.pump();
        await tester.tap(inquiryCard);
        await tester.pumpAndSettle();

        final Finder sheet = find.byType(BottomSheet);
        final Finder shimmer = find.descendant(
          of: sheet,
          matching: find.byType(SkeletonBox),
        );
        expect(shimmer, findsNothing);
        await tester.tap(find.text('تلگرام'));
        await tester.pump();

        expect(shimmer, findsOneWidget);
        expect(find.text('واتساپ'), findsOneWidget);
        expect(find.text('تلگرام'), findsNothing);
        await tester.tap(find.text('واتساپ'));
        await tester.pump();
        expect(launches, <Uri>[Uri.parse('https://t.me/example_store')]);

        launch.complete(true);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(inquiryCard.hitTestable(), findsOneWidget);
      },
      config: _inquiryConfig(telegram: 'example_store'),
    );
  });

  testWidgets('the inquiry card stays hidden with no configured channels', (
    tester,
  ) async {
    final details = Completer<HttpClientResponse>();
    await _runDetailTest(
      tester,
      Completer<HttpClientResponse>(),
      () async {
        expect(inquiryCard, findsNothing);
        await _openRelatedCard(tester);
        expect(inquirySkeleton, findsNothing);
        details.complete(_TestResponse(_fullRelatedJson));
        await tester.pumpAndSettle();
        expect(loadedDetail, findsOneWidget);
        expect(inquiryCard, findsNothing);
      },
      config: _inquiryConfig(whatsapp: ''),
      bundled: (jsonDecode(_relatedJson) as List<dynamic>)
          .cast<Map<String, dynamic>>(),
      fetchDetail: () => details.future,
    );
  });

  testWidgets('a complete fallback card opens without another product fetch', (
    tester,
  ) async {
    final response = Completer<HttpClientResponse>()
      ..complete(_TestResponse(_fullRelatedJson));
    int detailRequests = 0;
    await _runDetailTest(
      tester,
      response,
      () async {
        await tester.pump();
        await _openRelatedCard(tester);
        _expectWhiteAppBar(tester, 'Related item');
        expect(loadedDetail, findsOneWidget);
        expect(detailRequests, 0);
      },
      fetchDetail: () async {
        detailRequests++;
        return _TestResponse('[]');
      },
    );
  });

  testWidgets('out of stock disables buying and shows one registered check', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wptf_stock_waitlist_ids': <String>['21'],
    });
    await _runDetailTest(
      tester,
      Completer<HttpClientResponse>()..complete(_TestResponse('[]')),
      () async {
        await tester.pumpAndSettle();
        final Finder footer = find.widgetWithText(ElevatedButton, 'ناموجود');
        expect(tester.widget<ElevatedButton>(footer).onPressed, isNull);
        expect(find.text('افزودن به سبد خرید'), findsNothing);
        final Finder registered = find.widgetWithText(
          OutlinedButton,
          'در لیست اطلاع‌رسانی ثبت شد',
        );
        expect(registered, findsOneWidget);
        expect(
          find.descendant(
            of: registered,
            matching: find.byIcon(Icons.check_circle_outline_rounded),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('✓'), findsNothing);
      },
      config: const AppConfig(
        appName: 'Stock waitlist test',
        siteUrl: 'https://related.example/',
        primaryColor: Colors.black,
        stockNotifyEnabled: true,
      ),
      productFields: <String, dynamic>{
        'in_stock': false,
        'purchasable': true,
      },
    );
  });

  testWidgets('the product shopping bag opens a white cart AppBar', (
    tester,
  ) async {
    final response = Completer<HttpClientResponse>()
      ..complete(_TestResponse('[]'));
    await _runDetailTest(tester, response, () async {
      await tester.tap(find.byTooltip('سبد خرید'));
      await tester.pumpAndSettle();
      expect(find.byType(CartView), findsOneWidget);
      _expectWhiteAppBar(tester, 'سبد خرید');
    });
  });

  testWidgets('shimmer matches the loaded cards and their first-frame hearts', (
    tester,
  ) async {
    final response = Completer<HttpClientResponse>();
    await _runDetailTest(tester, response, () async {
      expect(titleSkeleton, findsOneWidget);
      expect(cards, findsNWidgets(3));
      expect(find.byType(ProductGridCard), findsNothing);
      final Rect skeletonRect = tester.getRect(cards.first);
      expect(skeletonRect.size, const Size(165, 266));

      final Finder titleFill = find.descendant(
        of: titleSkeleton,
        matching: find.byType(Container),
      );
      final Decoration? initial = tester
          .widget<Container>(titleFill)
          .decoration;
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.widget<Container>(titleFill).decoration, isNot(initial));

      response.complete(_TestResponse(_relatedJson));
      await tester.pump();

      final Finder product = find.byType(ProductGridCard);
      expect(titleSkeleton, findsNothing);
      expect(cards, findsNothing);
      expect(heading, findsOneWidget);
      expect(tester.getRect(product), skeletonRect);
      expect(
        find.descendant(
          of: product,
          matching: find.byIcon(Icons.favorite_rounded),
        ),
        findsOneWidget,
      );
    });
  });

  for (final bool networkError in <bool>[false, true]) {
    final String outcome = networkError ? 'fails' : 'returns no products';
    testWidgets('related section disappears when fallback $outcome', (
      tester,
    ) async {
      final response = Completer<HttpClientResponse>();
      await _runDetailTest(tester, response, () async {
        expect(titleSkeleton, findsOneWidget);
        expect(cards, findsWidgets);
        if (networkError) {
          response.completeError(const SocketException('disconnected'));
        } else {
          response.complete(_TestResponse('[]'));
        }
        await tester.pump();
        expect(titleSkeleton, findsNothing);
        expect(cards, findsNothing);
        expect(heading, findsNothing);
        expect(find.byType(ProductGridCard), findsNothing);
      });
    });
  }
}

class _TestClient extends Fake implements HttpClient {
  _TestClient(this.relatedResponse, this.fetchDetail);

  final Future<HttpClientResponse> relatedResponse;
  final Future<HttpClientResponse> Function()? fetchDetail;

  @override
  set connectionTimeout(Duration? timeout) {}

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    if (url.path.endsWith('/categories') ||
        url.queryParameters['type'] == 'all') {
      return _TestRequest(
        Future<HttpClientResponse>.value(_TestResponse('[]')),
      );
    }
    if (url.path.endsWith('/config')) {
      return _TestRequest(
        Future<HttpClientResponse>.value(_TestResponse('{}')),
      );
    }
    if (url.path.endsWith('/posts')) {
      if (url.queryParameters.containsKey('id')) {
        expect(url.queryParameters['id'], '22');
        return _TestRequest(fetchDetail!());
      }
      expect(url.queryParameters['category'], 'accessories');
      return _TestRequest(relatedResponse);
    }
    expect(url.path, endsWith('/reviews'));
    return _TestRequest(
      Future<HttpClientResponse>.value(_TestResponse('{"items":[]}')),
    );
  }

  @override
  void close({bool force = false}) {}
}

class _TestRequest extends Fake implements HttpClientRequest {
  _TestRequest(this.response);

  final Future<HttpClientResponse> response;

  @override
  Future<HttpClientResponse> close() => response;
}

class _TestResponse extends Stream<List<int>> implements HttpClientResponse {
  _TestResponse(this.body);

  final String body;

  @override
  int get statusCode => HttpStatus.ok;

  @override
  HttpHeaders get headers => _TestHeaders();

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

class _TestHeaders extends Fake implements HttpHeaders {
  @override
  String? value(String name) => null;
}
