import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wp_flutter_app/main.dart';
import 'package:wp_flutter_app/skeleton.dart';
import 'package:wp_flutter_app/support_screen.dart';

class _SupportConfig extends AppConfig {
  const _SupportConfig(this.response)
    : super(
        appName: 'Support test',
        siteUrl: 'https://support.example/',
        apiBaseUrl: 'https://support.example/api/',
        primaryColor: Colors.black,
        supportStoreName: 'Test store',
        faqEnabled: true,
        shippingEtaText: 'Previous shipping estimate',
        faqItems: const <Map<String, String>>[
          <String, String>{
            'question': 'Previous question',
            'answer': 'Previous answer',
          },
        ],
      );

  final Future<AppConfig> response;

  @override
  Future<AppConfig> refreshRemoteSettings() => response;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('shimmers until FAQ settings arrive', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 750));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final response = Completer<AppConfig>();
    final config = _SupportConfig(response.future);
    await tester.pumpWidget(MaterialApp(home: SupportScreen(config: config)));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SkeletonBox), findsWidgets);
    expect(find.text('Previous shipping estimate'), findsNothing);
    expect(find.text('Test store'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Draft name');

    response.complete(
      config.withRemoteSettings(<String, dynamic>{
        'faq': <String, dynamic>{
          'enabled': true,
          'shipping_eta': 'Ships tomorrow',
          'items': <Map<String, String>>[
            <String, String>{
              'question': 'How can I track my order?',
              'answer': 'Open your order history.',
            },
          ],
        },
      }),
    );
    await tester.pump();

    expect(find.byType(SkeletonBox), findsNothing);
    expect(find.text('Ships tomorrow'), findsOneWidget);
    expect(find.text('Draft name'), findsOneWidget);
    await tester.tap(find.text('How can I track my order?'));
    await tester.pumpAndSettle();
    expect(find.text('Open your order history.'), findsOneWidget);
  });

  testWidgets('falls back to existing FAQ settings on timeout', (tester) async {
    final response = Completer<AppConfig>();
    final config = _SupportConfig(response.future);
    await tester.pumpWidget(MaterialApp(home: SupportScreen(config: config)));
    expect(find.byType(SkeletonBox), findsWidgets);

    await tester.pump(const Duration(seconds: 5));

    expect(find.byType(SkeletonBox), findsNothing);
    expect(find.text('Previous shipping estimate'), findsOneWidget);
    expect(find.text('Previous question'), findsOneWidget);
  });

  testWidgets('hides FAQ when live settings disable it', (tester) async {
    final response = Completer<AppConfig>();
    final config = _SupportConfig(response.future);
    await tester.pumpWidget(MaterialApp(home: SupportScreen(config: config)));

    response.complete(
      config.withRemoteSettings(<String, dynamic>{
        'faq': <String, dynamic>{'enabled': false},
      }),
    );
    await tester.pump();

    expect(find.byType(SkeletonBox), findsNothing);
    expect(find.text('Previous shipping estimate'), findsNothing);
    expect(find.text('پرسش‌های متداول'), findsNothing);
    expect(find.byType(TextFormField), findsWidgets);
  });
}
