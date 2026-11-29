import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_flutter_app/main.dart';
import 'package:wp_flutter_app/splash_screen.dart';
import 'package:wp_flutter_app/status_bar.dart';

void main() {
  const Map<String, Brightness> iconBrightness = <String, Brightness>{
    '#FAF9F8': Brightness.dark,
    '#14131D': Brightness.light,
    '#FF0000': Brightness.light,
  };

  for (final MapEntry<String, Brightness> entry in iconBrightness.entries) {
    testWidgets('Splash status bar contrasts with ${entry.key}', (
      tester,
    ) async {
      final AppConfig config = AppConfig(
        appName: 'Store',
        siteUrl: 'https://example.com',
        primaryColor: Colors.black,
        splashBackgroundHex: entry.key,
        splashShowLogo: false,
      );

      await tester.pumpWidget(MaterialApp(home: SplashScreen(config: config)));

      final SystemUiOverlayStyle style = tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .value;
      expect(style.statusBarColor, config.splashBackgroundColor);
      expect(style.statusBarIconBrightness, entry.value);
      expect(
        style.statusBarBrightness,
        entry.value == Brightness.light ? Brightness.dark : Brightness.light,
      );
      expect(style.systemStatusBarContrastEnforced, isFalse);
    });
  }

  testWidgets('AppBar uses dark status icons on white with a black brand', (
    tester,
  ) async {
    const WpToFlutterApp app = WpToFlutterApp(
      config: AppConfig(
        appName: 'Store',
        siteUrl: 'https://example.com',
        primaryColor: Colors.black,
      ),
    );
    await tester.pumpWidget(
      Builder(
        builder: (BuildContext context) {
          final MaterialApp materialApp = app.build(context) as MaterialApp;
          return MaterialApp(
            theme: materialApp.theme,
            home: Scaffold(appBar: AppBar()),
          );
        },
      ),
    );

      final AppBarThemeData theme = Theme.of(
      tester.element(find.byType(AppBar)),
    ).appBarTheme;
    expect(theme.backgroundColor, Colors.white);
    expect(theme.systemOverlayStyle, whiteStatusBarStyle);
    expect(theme.systemOverlayStyle?.statusBarColor, Colors.white);
    expect(theme.systemOverlayStyle?.statusBarIconBrightness, Brightness.dark);
    expect(theme.systemOverlayStyle?.statusBarBrightness, Brightness.light);
  });

  testWidgets('White status area reserves the top system inset once', (
    tester,
  ) async {
    const Key contentKey = Key('content');
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    await tester.pumpWidget(
      const MaterialApp(
        home: WhiteStatusBar(child: SizedBox.expand(key: contentKey)),
      ),
    );

    final Finder content = find.byKey(contentKey);
    expect(tester.getTopLeft(content).dy, 24);
    expect(MediaQuery.paddingOf(tester.element(content)).top, 0);
  });
}
