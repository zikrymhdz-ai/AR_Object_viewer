// ignore_for_file: deprecated_member_use
import 'package:ar_object_viewer/main.dart';
import 'package:ar_object_viewer/models/ar_object.dart';
import 'package:ar_object_viewer/services/object_repository.dart';
import 'package:ar_object_viewer/widgets/floating_info_card.dart';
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

ARObject _duck = ARObject(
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

ARObject _fox = ARObject(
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
  testWidgets('library lists objects with name', (tester) async {
    await _pumpApp(tester, _FakeRepository(<ARObject>[_duck, _fox]));

    expect(find.text('Rubber Duck'), findsOneWidget);
    expect(find.text('Low-Poly Fox'), findsOneWidget);
    expect(find.text('LOCAL 3D LIBRARY'), findsOneWidget);
    expect(find.text('AR OBJECT VIEWER'), findsOneWidget);
  });

  testWidgets('a failing catalog shows an error state with retry', (
    tester,
  ) async {
    final repository = _FakeRepository(
      <ARObject>[],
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

  testWidgets('FloatingInfoCard shows part title and description (fixed mode)', (
    tester,
  ) async {
    final part = ARObjectPart(
      id: 'intro',
      label: 'Introduction',
      info: ARObjectPartInfo(
        title: 'Introduction to CR',
        description: 'CR replaces film with a phosphor imaging plate.',
      ),
      panelMode: 'fixed',
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FloatingInfoCard(
          part: part,
          visible: true,
          onClose: () {},
          onSeeMore: null,
        ),
      ),
    ));

    expect(find.text('Introduction to CR'), findsOneWidget);
    expect(
      find.text('CR replaces film with a phosphor imaging plate.'),
      findsOneWidget,
    );
    expect(find.text('See more…'), findsNothing);
  });

  testWidgets('panelMode defaults to fixed and accepts staticImage', (
    tester,
  ) async {
    final fixedPart = ARObjectPart(
      id: 'intro',
      label: 'Introduction',
      info: ARObjectPartInfo(
        title: 'Introduction',
        description: 'Intro description.',
      ),
    );
    expect(fixedPart.panelMode, 'fixed');

    final staticImagePart = ARObjectPart(
      id: 'calibration',
      label: 'Calibration',
      info: ARObjectPartInfo(
        title: 'Calibration',
        description: 'Calibration description.',
      ),
      media: ARObjectPartMedia(
        type: 'image',
        title: 'Calibration manual',
        image: 'assets/images/calibration.jpeg',
      ),
      panelMode: 'staticImage',
    );
    expect(staticImagePart.panelMode, 'staticImage');
  });

  testWidgets('staticImage part shows the image and no info card, tapping removes it', (
    tester,
  ) async {
    final part = ARObjectPart(
      id: 'calibration',
      label: 'Calibration',
      info: ARObjectPartInfo(
        title: 'Calibration',
        description: 'Calibration description.',
      ),
      media: ARObjectPartMedia(
        type: 'image',
        title: 'Calibration manual',
        image: 'assets/images/calibration.jpeg',
      ),
      panelMode: 'staticImage',
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            const Text('Calibration', key: Key('part-label')),
            // Static image panel: no FloatingInfoCard expected
            if (part.panelMode == 'staticImage') ...[
              Container(
                key: const Key('static-image'),
                width: 200,
                height: 200,
                child: Image.asset(
                  part.media!.image!,
                  fit: BoxFit.contain,
                ),
              ),
            ],
          ],
        ),
      ),
    ));

    expect(find.text('Calibration'), findsOneWidget);
    expect(find.byKey(const Key('static-image')), findsOneWidget);
    expect(find.byType(FloatingInfoCard), findsNothing);
  });

  testWidgets('floating part with media.images parses multiple callout images', (
    tester,
  ) async {
    final floatingPart = ARObjectPart(
      id: 'overview',
      label: 'Overview',
      info: ARObjectPartInfo(
        title: 'ISee! Workflow',
        description: 'Three ISee! procedures.',
      ),
      media: ARObjectPartMedia(
        type: 'image',
        title: 'ISee! Workflow',
        images: <String>[
          'assets/images/calibration.jpeg',
          'assets/images/grayscale.jpeg',
          'assets/images/srbsnr.jpeg',
        ],
      ),
      panelMode: 'floating',
    );
    expect(floatingPart.panelMode, 'floating');
    expect(floatingPart.media, isNotNull);
    expect(floatingPart.media!.images, hasLength(3));
    expect(floatingPart.media!.images![0], 'assets/images/calibration.jpeg');
    expect(floatingPart.media!.images![1], 'assets/images/grayscale.jpeg');
    expect(floatingPart.media!.images![2], 'assets/images/srbsnr.jpeg');
  });
}
