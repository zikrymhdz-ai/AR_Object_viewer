// ignore_for_file: deprecated_member_use
import 'package:ar_object_viewer/main.dart';
import 'package:ar_object_viewer/models/ar_object.dart';
import 'package:ar_object_viewer/services/object_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Repository stub so widget tests do not depend on the bundled catalog.
class _FakeRepository extends ObjectRepository {
  _FakeRepository(this._objects, {this.error});

  final List<ARObject> _objects;
  final ObjectLoadingException? error;
  int calls = 0;

  @override
  Future<List<ARObject>> loadObjects({bool forceReload = false}) async {
    calls++;
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    return _objects;
  }
}

const ARObject _duck = ARObject(
  id: 'duck',
  name: 'Rubber Duck',
  category: 'Classic',
  model: 'assets/models/duck.glb',
  thumbnail: 'assets/thumbnails/duck.jpg',
  description: 'A friendly bathroom icon.',
  parts: <ARObjectPart>[
    ARObjectPart(
      id: 'bill',
      label: 'Orange bill',
      info: ARObjectPartInfo(
        title: 'Orange bill',
        description: 'Short and rounded.',
      ),
    ),
  ],
  video: 'assets/videos/duck_showcase.mp4',
  output: ARObjectOutput(type: 'fact', content: 'First sold in 1890.'),
);

const ARObject _fox = ARObject(
  id: 'fox',
  name: 'Low-Poly Fox',
  category: 'Wildlife',
  model: 'assets/models/fox.glb',
  thumbnail: 'assets/thumbnails/fox.jpg',
  description: 'A faceted fox caught mid-step.',
  parts: <ARObjectPart>[
    ARObjectPart(
      id: 'ears',
      label: 'Pointed ears',
      info: ARObjectPartInfo(
        title: 'Pointed ears',
        description: 'Tall and triangular.',
      ),
    ),
  ],
  video: 'assets/videos/fox_showcase.mp4',
  output: ARObjectOutput(
    type: 'detail',
    content: <String>['Uses vertex colours.', 'Has three clips.'],
  ),
);

Future<void> _pumpApp(WidgetTester tester, ObjectRepository repository) async {
  // A phone-sized surface keeps the library layout close to a real device.
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(ArObjectViewerApp(repository: repository));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('library lists objects with name and category', (tester) async {
    await _pumpApp(tester, _FakeRepository(const <ARObject>[_duck, _fox]));

    expect(find.text('Rubber Duck'), findsOneWidget);
    expect(find.text('Low-Poly Fox'), findsOneWidget);
    expect(find.textContaining('Bring objects'), findsOneWidget);
    // Category filters: All plus each distinct category.
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Wildlife'), findsOneWidget);
  });

  testWidgets('search filters the library and clearing restores it', (
    tester,
  ) async {
    await _pumpApp(tester, _FakeRepository(const <ARObject>[_duck, _fox]));

    await tester.enterText(find.byType(TextField), 'fox');
    await tester.pumpAndSettle();

    expect(find.text('Low-Poly Fox'), findsOneWidget);
    expect(find.text('Rubber Duck'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    expect(find.text('Rubber Duck'), findsOneWidget);
    expect(find.text('Low-Poly Fox'), findsOneWidget);
  });

  testWidgets('search with no matches shows the empty state', (tester) async {
    await _pumpApp(tester, _FakeRepository(const <ARObject>[_duck, _fox]));

    await tester.enterText(find.byType(TextField), 'spaceship');
    await tester.pumpAndSettle();

    expect(find.text('Nothing matches that search'), findsOneWidget);

    await tester.ensureVisible(find.text('Clear filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();

    expect(find.text('Rubber Duck'), findsOneWidget);
  });

  testWidgets('a failing catalog shows an error state with retry', (
    tester,
  ) async {
    final repository = _FakeRepository(
      const <ARObject>[],
      error: const ObjectLoadingException('Catalog file is missing.'),
    );
    await _pumpApp(tester, repository);

    expect(find.text('Library couldn’t load'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(repository.calls, 1);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(repository.calls, 2);
  });
}
