import 'package:ar_object_viewer/services/ar_support_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.arviewer.ar_object_viewer/ar_support');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  void mockChannel(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(channel, handler);
  }

  group('ArSupportService.check', () {
    test('maps supported to ArSupportStatus.supported', () async {
      mockChannel((call) async {
        expect(call.method, 'checkArSupport');
        return 'supported';
      });

      expect(await const ArSupportService().check(), ArSupportStatus.supported);
    });

    test('maps needsInstall to ArSupportStatus.needsInstall', () async {
      mockChannel((call) async => 'needsInstall');

      expect(
        await const ArSupportService().check(),
        ArSupportStatus.needsInstall,
      );
    });

    test('maps unsupported to ArSupportStatus.unsupported', () async {
      mockChannel((call) async => 'unsupported');

      expect(
        await const ArSupportService().check(),
        ArSupportStatus.unsupported,
      );
    });

    test('falls back to supported for unknown answers', () async {
      mockChannel((call) async => 'something-new');

      expect(await const ArSupportService().check(), ArSupportStatus.supported);
    });

    test('falls back to supported when the native check fails', () async {
      mockChannel((call) async {
        throw PlatformException(code: 'error');
      });

      expect(await const ArSupportService().check(), ArSupportStatus.supported);
    });

    test('falls back to supported when the channel is missing', () async {
      // No handler registered: the channel throws MissingPluginException.
      expect(await const ArSupportService().check(), ArSupportStatus.supported);
    });
  });

  group('ArSupportService.openArCoreInstall', () {
    test('returns the native result', () async {
      mockChannel((call) async {
        expect(call.method, 'openArCoreInstall');
        return true;
      });

      expect(await const ArSupportService().openArCoreInstall(), isTrue);
    });

    test('returns false when the native side reports failure', () async {
      mockChannel((call) async => false);

      expect(await const ArSupportService().openArCoreInstall(), isFalse);
    });

    test('returns false when the channel is missing', () async {
      expect(await const ArSupportService().openArCoreInstall(), isFalse);
    });
  });
}
