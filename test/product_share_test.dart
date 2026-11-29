import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wp_flutter_app/main.dart';
import 'package:wp_flutter_app/native_mode.dart';

const MethodChannel _shareChannel = MethodChannel('wptf_share');
const String _site = 'https://shop.example';
const String _productLink = '$_site/product/42/';
const String _productTitle = 'کفش ورزشی';

Future<void> _openProductShare(
  WidgetTester tester, {
  String url = _productLink,
  String title = _productTitle,
  TextScaler textScaler = TextScaler.noScaling,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        bottomSheetTheme: const BottomSheetThemeData(
          constraints: BoxConstraints(maxWidth: 360),
        ),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: MediaQuery.withNoTextScaling(
        child: NativeDetailScreen(
          config: const AppConfig(
            appName: 'Product share test',
            siteUrl: '$_site/',
            primaryColor: Colors.black,
            shareProductEnabled: true,
          ),
          item: WpItem.fromMap(<String, dynamic>{
            'id': 42,
            'type': 'product',
            'title': title,
            'url': url,
            'product': <String, dynamic>{
              'price': '95000',
              'on_sale': true,
              'sale_price': '80000.00',
            },
          }),
        ),
      ),
    ),
  );
  await tester.tap(find.byTooltip('اشتراک‌گذاری'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> shareCalls;
  late List<String> copiedText;
  late bool chooserOpened;
  late bool clipboardAvailable;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    shareCalls = <MethodCall>[];
    copiedText = <String>[];
    chooserOpened = true;
    clipboardAvailable = true;
    messenger.setMockMethodCallHandler(_shareChannel, (MethodCall call) async {
      shareCalls.add(call);
      return chooserOpened;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (
      MethodCall call,
    ) async {
      if (call.method == 'Clipboard.setData') {
        if (!clipboardAvailable) throw PlatformException(code: 'copy-failed');
        copiedText.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(_shareChannel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('the sheet is RTL and Copy Link copies only the product URL', (
    tester,
  ) async {
    await _openProductShare(tester);

    final Finder sheet = find.byType(BottomSheet);
    final Finder copy = find.text('کپی لینک');
    final Finder share = find.text('اشتراک‌گذاری');
    for (final String label in <String>[
      'اشتراک‌گذاری محصول',
      _productTitle,
      'کپی لینک',
      'اشتراک‌گذاری',
    ]) {
      final Finder text = find.descendant(
        of: sheet,
        matching: find.text(label),
      );
      expect(Directionality.of(tester.element(text)), TextDirection.rtl);
    }
    expect(
      tester.getCenter(find.byIcon(Icons.link_rounded)).dx,
      greaterThan(tester.getCenter(copy).dx),
    );
    expect(find.text(_productLink), findsNothing);
    expect(tester.getCenter(share).dy, lessThan(tester.getCenter(copy).dy));
    expect(
      find.ancestor(
        of: share,
        matching: find.byWidgetPredicate((widget) => widget is FilledButton),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: copy,
        matching: find.byWidgetPredicate((widget) => widget is TextButton),
      ),
      findsOneWidget,
    );
    await tester.tap(copy);
    await tester.pumpAndSettle();

    expect(sheet, findsNothing);
    expect(copiedText, <String>[_productLink]);
    expect(shareCalls, isEmpty);
    expect(find.text('لینک محصول کپی شد'), findsOneWidget);
  });

  testWidgets('long titles and large text leave both actions reachable', (
    tester,
  ) async {
    const String longTitle =
        'هدفون بی‌سیم بلوتوثی مدل Q86 CYXG به همراه محفظه شارژ و کابل اتصال';
    await _openProductShare(
      tester,
      title: longTitle,
      textScaler: const TextScaler.linear(1.8),
    );

    final Finder sheet = find.byType(BottomSheet);
    final Finder title = find.descendant(
      of: sheet,
      matching: find.text(longTitle),
    );
    final Finder primary = find.descendant(
      of: sheet,
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    expect(tester.widget<Text>(title).maxLines, 2);
    expect(tester.getSize(primary).width, 320);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    expect(find.text('اشتراک‌گذاری').hitTestable(), findsOneWidget);
    expect(find.text('کپی لینک').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Share sends the sale price and product link to the chooser', (
    tester,
  ) async {
    await _openProductShare(tester);
    await tester.tap(find.text('اشتراک‌گذاری'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(shareCalls.single.method, 'shareText');
    expect(shareCalls.single.arguments, <String, String>{
      'title': _productTitle,
      'text': '$_productTitle\n۸۰,۰۰۰ تومان\n$_productLink',
    });
    expect(copiedText, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a failed chooser offers to copy the fallback URL', (
    tester,
  ) async {
    chooserOpened = false;
    await _openProductShare(tester, url: '');
    await tester.tap(find.text('اشتراک‌گذاری'));
    await tester.pumpAndSettle();

    expect(shareCalls, hasLength(1));
    expect(copiedText, isEmpty);
    expect(find.text('اشتراک‌گذاری باز نشد'), findsOneWidget);
    await tester.tap(find.text('کپی لینک'));
    await tester.pumpAndSettle();

    expect(copiedText, <String>['$_site/?p=42']);
    expect(find.text('لینک محصول کپی شد'), findsOneWidget);
  });

  testWidgets('a clipboard error does not report a successful copy', (
    tester,
  ) async {
    clipboardAvailable = false;
    await _openProductShare(tester);
    await tester.tap(find.text('کپی لینک'));
    await tester.pumpAndSettle();

    expect(copiedText, isEmpty);
    expect(find.text('کپی لینک محصول انجام نشد'), findsOneWidget);
    expect(find.text('لینک محصول کپی شد'), findsNothing);
  });
}
