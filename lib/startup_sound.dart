import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('wptf_startup_sound');

Future<void> playStartupSound({
  required bool enabled,
  required bool isNative,
}) async {
  if (!enabled ||
      !isNative ||
      kIsWeb ||
      defaultTargetPlatform != TargetPlatform.android) {
    return;
  }
  try {
    await _channel.invokeMethod<void>('play');
  } on MissingPluginException {
    return;
  } on PlatformException {
    return;
  }
}
