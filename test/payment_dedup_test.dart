import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wp_flutter_app/bank_payment.dart';
import 'package:wp_flutter_app/main.dart';
import 'package:wp_flutter_app/payment_result_screen.dart';

const String _apiBase = 'https://payment-dedup.example/api/';
const AppConfig _config = AppConfig(
  appName: 'Payment dedup test',
  siteUrl: 'https://payment-dedup.example/',
  apiBaseUrl: _apiBase,
  renderMode: 'native',
  primaryColor: Colors.blue,
  splashShowLogo: false,
);
const MethodChannel _linkMethods = MethodChannel(
  'com.llfbandit.app_links/messages',
);
const MethodChannel _linkEvents = MethodChannel(
  'com.llfbandit.app_links/events',
);
const MethodChannel _browser = MethodChannel('plugins.flutter.io/url_launcher');

/// یک چرخهٔ واقعی async + فریم | برای عبور از awaitهای SharedPreferences و
/// دیپ‌لینک اولیه که با pump سادهٔ زمان‌دار کامل نمی‌شوند.
Future<void> _pumpAsync(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 80)),
  );
  await tester.pump();
}

Future<void> _launch(WidgetTester tester) async {
  await tester.pumpWidget(const WpToFlutterApp(config: _config));
  await tester.pump();
  await _pumpAsync(tester);
  await _pumpAsync(tester);
}

Future<void> _restart(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await _launch(tester);
}

void main() {
  testWidgets(
    'handled payment return never reopens after restart, new order still opens',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      BankPayments.instance.checkoutBusy = false;
      final messenger = tester.binding.defaultBinaryMessenger;
      const String staleLink =
          'wptoflutter://payment-result?status=success&order_id=901&ref_id=bank-ref';
      String initialLink = staleLink;
      messenger.setMockMethodCallHandler(_linkMethods, (MethodCall call) async {
        if (call.method == 'getInitialLink') return initialLink;
        return null;
      });
      messenger.setMockMethodCallHandler(_linkEvents, (MethodCall call) async {
        return null;
      });
      messenger.setMockMethodCallHandler(_browser, (MethodCall call) async {
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(_linkMethods, null);
        messenger.setMockMethodCallHandler(_linkEvents, null);
        messenger.setMockMethodCallHandler(_browser, null);
      });

      // اولین اجرا | Intent کهنهٔ اندروید یک‌بار واقعاً نمایش داده می‌شود.
      await _launch(tester);
      expect(find.byType(PaymentResultScreen), findsOneWidget);
      expect(find.text('سفارش شما دریافت شد'), findsOneWidget);

      // فرصت برای ذخیرهٔ شناسهٔ پرداخت‌شده در SharedPreferences.
      await _pumpAsync(tester);

      // Hot Restart | همان Intent کهنه دوباره تحویل می‌شود و نباید باز شود.
      await _restart(tester);
      expect(find.byType(PaymentResultScreen), findsNothing);

      // سفارش تازه با order_id تازه باید عادی باز شود.
      initialLink =
          'wptoflutter://payment-result?status=success&order_id=902&ref_id=new-ref';
      await _restart(tester);
      expect(find.byType(PaymentResultScreen), findsOneWidget);
      expect(find.text('سفارش شما دریافت شد'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 8));
    },
  );
}
