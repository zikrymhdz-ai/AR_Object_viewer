import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Result of the pre-flight check performed before the AR screen mounts a
/// camera view.
enum ArSupportStatus {
  /// AR is ready to use on this device.
  supported,

  /// The device supports AR, but Google Play Services for AR (ARCore) needs to
  /// be installed or updated from the Play Store first.
  needsInstall,

  /// This device cannot run AR at all.
  unsupported,
}

/// Answers whether the current device can run the AR experience.
///
/// On Android the answer comes from a small platform channel in `MainActivity`
/// that asks ARCore (`ArCoreApk.checkAvailability`). On iOS, world tracking is
/// available on every device that can run iOS 15, so the platform check is
/// enough. If the native check is unavailable for any reason, Android falls
/// back to [ArSupportStatus.supported] and lets the AR plugin surface its own
/// error, which avoids falsely blocking a supported phone.
class ArSupportService {
  const ArSupportService();

  static const MethodChannel _channel = MethodChannel(
    'com.arviewer.ar_object_viewer/ar_support',
  );

  /// Checks whether AR can run and whether ARCore is installed.
  Future<ArSupportStatus> check() async {
    if (kIsWeb) {
      return ArSupportStatus.unsupported;
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        try {
          final value = await _channel.invokeMethod<String>('checkArSupport');
          switch (value) {
            case 'supported':
              return ArSupportStatus.supported;
            case 'needsInstall':
              return ArSupportStatus.needsInstall;
            case 'unsupported':
              return ArSupportStatus.unsupported;
            default:
              return ArSupportStatus.supported;
          }
        } on MissingPluginException {
          return ArSupportStatus.supported;
        } on PlatformException {
          return ArSupportStatus.supported;
        }
      case TargetPlatform.iOS:
        return ArSupportStatus.supported;
      default:
        return ArSupportStatus.unsupported;
    }
  }

  /// Opens the Play Store listing for Google Play Services for AR (ARCore).
  ///
  /// Returns `true` when a Play Store or browser screen was opened. Always
  /// returns `false` on platforms other than Android.
  Future<bool> openArCoreInstall() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('openArCoreInstall') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
