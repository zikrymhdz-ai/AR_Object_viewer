import 'dart:convert';

import 'package:ar_object_viewer/services/object_repository.dart';
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Minimal in-memory asset bundle for repository tests.
class _MemoryBundle extends CachingAssetBundle {
  _MemoryBundle(this.files);

  final Map<String, List<int>> files;
  int loadCount = 0;

  @override
  Future<ByteData> load(String key) async {
    loadCount++;
    final bytes = files[key];
    if (bytes == null) {
      throw FlutterError('Unable to load asset: "$key".');
    }
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

/// A valid 12-byte binary glTF header with a dummy body.
List<int> _glbBytes() => <int>[
  ...ascii.encode('glTF'),
  2, 0, 0, 0, // version 2 (little-endian)
  12, 0, 0, 0, // total length
];

Map<String, dynamic> _objectJson({
  String id = 'duck',
  String model = 'assets/models/duck.glb',
}) => <String, dynamic>{
  'id': id,
  'name': 'Rubber Duck',
  'category': 'Classic',
  'model': model,
  'thumbnail': 'assets/thumbnails/duck.jpg',
  'description': 'A friendly bathroom icon.',
  'parts': <Map<String, dynamic>>[
    <String, dynamic>{'label': 'Orange bill', 'info': 'Short and rounded.'},
  ],
  'video': 'assets/videos/duck_showcase.mp4',
  'output': <String, dynamic>{'type': 'fact', 'content': 'First sold in 1890.'},
};

_MemoryBundle _bundleWith(
  Object? catalog, {
  Map<String, List<int>> extraFiles = const <String, List<int>>{},
}) {
  final files = <String, List<int>>{
    'assets/models/duck.glb': _glbBytes(),
    ...extraFiles,
  };
  if (catalog != null) {
    files['assets/data/objects.json'] = utf8.encode(
      catalog is String ? catalog : jsonEncode(catalog),
    );
  }
  return _MemoryBundle(files);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ObjectRepository with the bundled catalog', () {
    test('loads and validates the real assets shipped with the app', () async {
      final objects = await ObjectRepository().loadObjects();

      expect(objects.length, greaterThanOrEqualTo(1));
      expect(objects.length, lessThanOrEqualTo(2));
      final ids = objects.map((object) => object.id).toSet();
      expect(ids.length, objects.length, reason: 'ids must be unique');
      for (final object in objects) {
        expect(object.model, startsWith('assets/models/'));
        expect(object.model, endsWith('.glb'));
        expect(object.thumbnail, startsWith('assets/thumbnails/'));
        expect(object.video, startsWith('assets/videos/'));
        expect(object.parts, isNotEmpty);
        expect(object.output.type, isNotEmpty);
      }
    });
  });

  group('ObjectRepository validation', () {
    test('parses a valid catalog', () async {
      final repository = ObjectRepository(
        bundle: _bundleWith(<String, dynamic>{
          'objects': <Map<String, dynamic>>[_objectJson()],
        }),
      );

      final objects = await repository.loadObjects();

      expect(objects, hasLength(1));
      expect(objects.single.name, 'Rubber Duck');
    });

    test('accepts a bare JSON list as the catalog', () async {
      final repository = ObjectRepository(
        bundle: _bundleWith(<Map<String, dynamic>>[_objectJson()]),
      );

      final objects = await repository.loadObjects();

      expect(objects, hasLength(1));
    });

    test('reports a missing catalog file', () async {
      final repository = ObjectRepository(bundle: _bundleWith(null));

      await expectLater(
        repository.loadObjects(),
        throwsA(
          isA<ObjectLoadingException>().having(
            (error) => error.message,
            'message',
            contains('could not be found'),
          ),
        ),
      );
    });

    test('reports invalid JSON', () async {
      final repository = ObjectRepository(bundle: _bundleWith('{not json'));

      await expectLater(
        repository.loadObjects(),
        throwsA(
          isA<ObjectLoadingException>().having(
            (error) => error.message,
            'message',
            contains('invalid JSON'),
          ),
        ),
      );
    });

    test('requires an "objects" list in an object catalog', () async {
      final repository = ObjectRepository(
        bundle: _bundleWith(<String, dynamic>{'items': <Object>[]}),
      );

      await expectLater(
        repository.loadObjects(),
        throwsA(
          isA<ObjectLoadingException>().having(
            (error) => error.message,
            'message',
            contains('"objects" list'),
          ),
        ),
      );
    });

    test('rejects non-object entries', () async {
      final repository = ObjectRepository(
        bundle: _bundleWith(<String, dynamic>{
          'objects': <Object>['duck'],
        }),
      );

      await expectLater(
        repository.loadObjects(),
        throwsA(
          isA<ObjectLoadingException>().having(
            (error) => error.message,
            'message',
            contains('index 0'),
          ),
        ),
      );
    });

    test('rejects an empty catalog', () async {
      final repository = ObjectRepository(
        bundle: _bundleWith(<String, dynamic>{'objects': <Object>[]}),
      );

      await expectLater(
        repository.loadObjects(),
        throwsA(
          isA<ObjectLoadingException>().having(
            (error) => error.message,
            'message',
            contains('empty'),
          ),
        ),
      );
    });

    test('rejects duplicate ids', () async {
      final repository = ObjectRepository(
        bundle: _bundleWith(<String, dynamic>{
          'objects': <Map<String, dynamic>>[
            _objectJson(),
            _objectJson(),
          ],
        }),
      );

      await expectLater(
        repository.loadObjects(),
        throwsA(
          isA<ObjectLoadingException>().having(
            (error) => error.message,
            'message',
            contains('Duplicate object id "duck"'),
          ),
        ),
      );
    });

    test('reports an invalid object with its index', () async {
      final broken = _objectJson()..remove('description');
      final repository = ObjectRepository(
        bundle: _bundleWith(<String, dynamic>{
          'objects': <Map<String, dynamic>>[broken],
        }),
      );

      await expectLater(
        repository.loadObjects(),
        throwsA(
          isA<ObjectLoadingException>().having(
            (error) => error.message,
            'message',
            allOf(contains('index 0'), contains('"description"')),
          ),
        ),
      );
    });

    test('reports a model asset that cannot be read', () async {
      final repository = ObjectRepository(
        bundle: _bundleWith(<String, dynamic>{
          'objects': <Map<String, dynamic>>[
            _objectJson(model: 'assets/models/missing.glb'),
          ],
        }),
      );

      await expectLater(
        repository.loadObjects(),
        throwsA(
          isA<ObjectLoadingException>().having(
            (error) => error.message,
            'message',
            contains('assets/models/missing.glb'),
          ),
        ),
      );
    });

    test('rejects a model that is not a valid GLB file', () async {
      final repository = ObjectRepository(
        bundle: _bundleWith(
          <String, dynamic>{
            'objects': <Map<String, dynamic>>[_objectJson()],
          },
          extraFiles: <String, List<int>>{
            'assets/models/duck.glb': utf8.encode('not a glb file'),
          },
        ),
      );

      await expectLater(
        repository.loadObjects(),
        throwsA(
          isA<ObjectLoadingException>().having(
            (error) => error.message,
            'message',
            contains('invalid model'),
          ),
        ),
      );
    });
  });

  group('ObjectRepository caching', () {
    test('serves cached results until forceReload is requested', () async {
      final bundle = _bundleWith(<String, dynamic>{
        'objects': <Map<String, dynamic>>[_objectJson()],
      });
      final repository = ObjectRepository(bundle: bundle);

      final first = await repository.loadObjects();
      final loadsAfterFirst = bundle.loadCount;
      final second = await repository.loadObjects();

      expect(identical(first, second), isTrue);
      expect(bundle.loadCount, loadsAfterFirst);

      final reloaded = await repository.loadObjects(forceReload: true);

      expect(identical(first, reloaded), isFalse);
      expect(bundle.loadCount, greaterThan(loadsAfterFirst));
    });
  });
}
