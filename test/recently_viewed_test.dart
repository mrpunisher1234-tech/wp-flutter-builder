import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wp_flutter_app/cart_screen.dart';
import 'package:wp_flutter_app/favorites_screen.dart';
import 'package:wp_flutter_app/main.dart';
import 'package:wp_flutter_app/native_mode.dart';
import 'package:wp_flutter_app/recently_viewed.dart';
import 'package:wp_flutter_app/skeleton.dart';

const AppConfig _config = AppConfig(
  appName: 'Store',
  siteUrl: 'https://recent.example/',
  primaryColor: Colors.black,
  recentlyViewedEnabled: true,
  favoritesEnabled: true,
);

WpItem _product(int id, {bool variable = false, bool inStock = true}) {
  return WpItem.fromMap(<String, dynamic>{
    'id': id,
    'type': 'product',
    'title': 'محصول شماره ${toPersianDigits('$id')} با عنوان بلند برای ویترین',
    'content': '<p>توضیحات کامل محصول</p>',
    'product': <String, dynamic>{
      'product_type': variable ? 'variable' : 'simple',
      'price': '1490000',
      'regular_price': '1800000',
      'sale_price': '1490000',
      'on_sale': true,
      'in_stock': inStock,
      'purchasable': true,
      if (variable) ...<String, dynamic>{
        'attributes': <dynamic>[
          <String, dynamic>{
            'slug': 'pa_color',
            'name': 'رنگ',
            'variation': true,
            'options': <dynamic>[
              <String, String>{'name': 'قرمز', 'value': 'red'},
              <String, String>{'name': 'آبی', 'value': 'blue'},
            ],
          },
        ],
        'variations': <dynamic>[
          for (final (int variationId, String color) in <(int, String)>[
            (501, 'red'),
            (502, 'blue'),
          ])
            <String, dynamic>{
              'id': variationId,
              'price': '1490000',
              'in_stock': true,
              'purchasable': true,
              'attributes': <String, String>{'pa_color': color},
            },
        ],
      },
    },
  });
}

Future<void> _pumpShelf(
  WidgetTester tester, {
  double width = 360,
  double textScale = 1,
  bool loading = false,
  AppConfig config = _config,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(fontFamily: 'Vazirmatn'),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        backgroundColor: Dk.canvas,
        body: Align(
          alignment: Alignment.topCenter,
          child: RecentlyViewedShelf(config: config, loading: loading),
        ),
      ),
    ),
  );
}

Finder _card(int id) => find.byKey(ValueKey<int>(id));

Finder _inside(Finder parent, Finder child) =>
    find.descendant(of: parent, matching: child);

Finder _photo(Finder card) =>
    _inside(card, find.byKey(const ValueKey<String>('recent-product-photo')));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  final RecentlyViewedManager history = RecentlyViewedManager.instance;
  final FavoritesManager favorites = FavoritesManager.instance;
  final CartManager cart = CartManager.instance;

  setUpAll(() async {
    final FontLoader loader = FontLoader('Vazirmatn');
    for (final String weight in <String>['Regular', 'Bold', 'ExtraBold']) {
      loader.addFont(rootBundle.load('assets/fonts/Vazirmatn-$weight.ttf'));
    }
    await loader.load();
  });

  setUp(() async {
    await Future.wait(<Future<void>>[
      history.ready,
      favorites.ready,
      cart.ready,
    ]);
    history.clearAll();
    history.setUiEnabled(true);
    favorites.setUiEnabled(true);
    for (final WpItem item in favorites.items) {
      favorites.remove(item.id);
    }
    cart.clearCart();
  });

  for (final double width in <double>[360, 393]) {
    testWidgets('RTL shelf scrolls at $width dp without overflow', (
      tester,
    ) async {
      for (int id = 101; id <= 104; id++) {
        history.recordView(_product(id));
      }
      await _pumpShelf(tester, width: width, textScale: width == 360 ? 2 : 1);

      final Finder shelf = find.byType(RecentlyViewedShelf);
      final Finder list = _inside(shelf, find.byType(ListView));
      final Finder title = find.text('بازدیدهای اخیر');
      final Rect viewport = tester.getRect(list);
      expect(viewport.left, greaterThan(0));
      expect(viewport.right, lessThan(width));
      expect(tester.widget<ListView>(list).scrollDirection, Axis.horizontal);
      expect(Directionality.of(tester.element(title)), TextDirection.rtl);
      expect(find.textContaining('آلبوم چسب‌دار'), findsNothing);
      expect(find.text('جدیدترین محصولات فروشگاه'), findsNothing);
      expect(find.byIcon(Icons.restart_alt_rounded), findsNothing);
      expect(find.byIcon(Icons.history_rounded), findsNothing);
      expect(
        tester.getCenter(title).dx,
        greaterThan(tester.getCenter(find.text('پاک کردن')).dx),
      );
      expect(
        tester.getCenter(_card(104)).dx,
        greaterThan(tester.getCenter(_card(103)).dx),
      );
      expect(tester.getRect(_card(104)).overlaps(viewport), isTrue);
      expect(tester.getRect(_card(103)).overlaps(viewport), isTrue);
      expect(_inside(_card(104), find.text('۱,۴۹۰,۰۰۰ تومان')), findsOneWidget);
      expect(_inside(_card(104), find.text('همین حالا')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.drag(list, const Offset(215, 0));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getRect(_card(101)).overlaps(viewport), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the shelf shimmer pulses in place and swaps to real cards', (
    tester,
  ) async {
    final WpItem product = _product(101);
    history.recordView(product);
    await _pumpShelf(tester, loading: true);

    final Finder shelf = find.byType(RecentlyViewedShelf);
    final Finder list = _inside(shelf, find.byType(ListView));
    final Size shelfSize = tester.getSize(shelf);
    final Size loadingSize = tester.getSize(list);
    final Finder photo = find.byWidgetPredicate(
      (widget) =>
          widget is SkeletonBox && widget.width == null && widget.radius == 0,
    );
    expect(photo, findsOneWidget);
    expect(tester.getSize(photo).height, 106);
    expect(find.byType(SkeletonCircle), findsNWidgets(2));
    expect(find.text('پاک کردن'), findsNothing);
    expect(find.text(product.title), findsNothing);
    final Finder paint = _inside(photo, find.byType(Container));
    final Decoration? initial = tester.widget<Container>(paint).decoration;
    await tester.pump(const Duration(milliseconds: 550));
    expect(tester.widget<Container>(paint).decoration, isNot(initial));

    await _pumpShelf(tester);
    expect(find.byType(SkeletonBox), findsNothing);
    expect(tester.getSize(shelf), shelfSize);
    expect(tester.getSize(list), loadingSize);
    expect(find.text(product.title), findsOneWidget);
    expect(find.byTooltip('افزودن به علاقه‌مندی‌ها'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the shelf stops requesting frames after its entrance', (
    tester,
  ) async {
    for (int id = 101; id <= 106; id++) {
      history.recordView(_product(id));
    }
    await _pumpShelf(tester);
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 5));

    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('known empty or disabled shelves do not flash a skeleton', (
    tester,
  ) async {
    await _pumpShelf(tester, loading: true);
    expect(find.byType(SkeletonBox), findsNothing);

    history.recordView(_product(101));
    history.setUiEnabled(false);
    await tester.pump();
    expect(find.byType(SkeletonBox), findsNothing);
    expect(find.byType(ListView), findsNothing);
  });

  testWidgets('clear button empties and hides the shelf', (tester) async {
    history.recordView(_product(101));
    await _pumpShelf(tester);
    final Finder clear = find.text('پاک کردن');
    expect(clear, findsOneWidget);

    await tester.tap(clear);
    await tester.pump();

    expect(history.count, 0);
    expect(find.text('بازدیدهای اخیر'), findsNothing);
    expect(_card(101), findsNothing);
  });

  testWidgets('heart and manager stay synced without opening a product', (
    tester,
  ) async {
    final WpItem item = _product(101);
    history.recordView(item);
    await _pumpShelf(tester);

    await tester.tap(find.byTooltip('افزودن به علاقه‌مندی‌ها'));
    await tester.pump();
    expect(favorites.isFavorite(item.id), isTrue);
    expect(find.byTooltip('حذف از علاقه‌مندی‌ها'), findsOneWidget);
    expect(find.byType(NativeDetailScreen), findsNothing);

    favorites.remove(item.id);
    await tester.pump();
    expect(find.byTooltip('افزودن به علاقه‌مندی‌ها'), findsOneWidget);
    favorites.setUiEnabled(false);
    await tester.pump();
    expect(find.byTooltip('افزودن به علاقه‌مندی‌ها'), findsNothing);
  });

  testWidgets('disabled favorites config omits hearts on the shelf', (
    tester,
  ) async {
    history.recordView(_product(101));
    await _pumpShelf(
      tester,
      config: const AppConfig(
        appName: 'Store',
        siteUrl: 'https://recent.example/',
        primaryColor: Colors.black,
        recentlyViewedEnabled: true,
        favoritesEnabled: false,
      ),
    );
    expect(_card(101), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);
  });

  testWidgets('a recent card opens full native variable-product details', (
    tester,
  ) async {
    final WpItem item = _product(101, variable: true);
    history.recordView(item);
    await _pumpShelf(tester);

    await tester.tap(_inside(_card(item.id), find.byIcon(Icons.tune_rounded)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final NativeDetailScreen detail = tester.widget<NativeDetailScreen>(
      find.byType(NativeDetailScreen),
    );
    expect(detail.item.id, item.id);
    expect(detail.item.content, item.content);
    expect(detail.item.isVariable, isTrue);
    expect(detail.item.variations.map((variation) => variation.id), <int>[
      501,
      502,
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cart and stepper stay in the footer at large text sizes', (
    tester,
  ) async {
    history.recordView(_product(101));
    await _pumpShelf(tester, textScale: 2);
    final Finder card = _card(101);
    final Finder photo = _photo(card);
    final Finder action = _inside(card, find.byType(ProductCardCartAction));
    final Finder price = _inside(card, find.text('۱,۴۹۰,۰۰۰ تومان'));
    final Finder heart = _inside(
      card,
      find.byTooltip('افزودن به علاقه‌مندی‌ها'),
    );
    expect(tester.getRect(photo).bottom, lessThan(tester.getRect(price).top));
    expect(
      tester.getRect(action).top,
      greaterThan(tester.getRect(price).bottom),
    );
    expect(
      tester.getRect(heart).top,
      greaterThan(tester.getRect(price).bottom),
    );
    expect(_inside(photo, find.byType(ProductCardCartAction)), findsNothing);

    await tester.tap(
      _inside(_card(101), find.byIcon(Icons.shopping_cart_outlined)),
    );
    await tester.pump();
    expect(cart.items.single.quantity, 1);

    await tester.tap(_inside(_card(101), find.byIcon(Icons.add)));
    await tester.pump();
    expect(cart.items.single.quantity, 2);
    expect(
      tester.getRect(action).left,
      greaterThan(tester.getRect(heart).right),
    );
    expect(find.byType(NativeDetailScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('out-of-stock photos carry no badges or purchase controls', (
    tester,
  ) async {
    history.recordView(_product(101, inStock: false));
    await _pumpShelf(tester, textScale: 2);

    final Finder card = _card(101);
    final Finder photo = _photo(card);
    final Finder status = _inside(card, find.text('ناموجود'));
    expect(
      tester.widget<Opacity>(_inside(photo, find.byType(Opacity))).opacity,
      lessThan(1),
    );
    expect(
      tester.getRect(status).top,
      greaterThan(tester.getRect(photo).bottom),
    );
    expect(_inside(photo, find.text('ناموجود')), findsNothing);
    expect(find.byType(ProductCardCartAction), findsNothing);
    expect(find.text('۱,۴۹۰,۰۰۰ تومان'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
