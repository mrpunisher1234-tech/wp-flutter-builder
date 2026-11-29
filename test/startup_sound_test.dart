import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_flutter_app/main.dart';
import 'package:wp_flutter_app/startup_sound.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('startup sound defaults off and accepts live boolean overrides', () {
    final defaults = AppConfig.fromMap(const <String, dynamic>{});
    final enabled = AppConfig.fromMap(const <String, dynamic>{
      'startup_sound_enabled': true,
    });

    expect(defaults.startupSoundEnabled, isFalse);
    expect(enabled.startupSoundEnabled, isTrue);
    expect(enabled.withSplash(const {}).startupSoundEnabled, isTrue);
    expect(
      enabled.withSplash(const {
        'startup_sound_enabled': false,
      }).startupSoundEnabled,
      isFalse,
    );
    expect(
      defaults.withSplash(const {
        'startup_sound_enabled': 'true',
      }).startupSoundEnabled,
      isFalse,
    );
  });

  test('only the enabled Android native app requests playback', () async {
    const channel = MethodChannel('wptf_startup_sound');
    final calls = <String>[];
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await playStartupSound(enabled: false, isNative: true);
    await playStartupSound(enabled: true, isNative: false);
    await playStartupSound(enabled: true, isNative: true);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await playStartupSound(enabled: true, isNative: true);

    expect(calls, ['play']);
  });
}
