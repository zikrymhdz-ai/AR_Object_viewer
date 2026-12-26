import 'package:ar_object_viewer/models/ar_object.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _validJson() => <String, dynamic>{
  'id': 'duck',
  'name': 'Rubber Duck',
  'category': 'Classic',
  'model': 'assets/models/duck.glb',
  'thumbnail': 'assets/thumbnails/duck.jpg',
  'description': 'A friendly bathroom icon.',
  'parts': <Map<String, dynamic>>[
    <String, dynamic>{'label': 'Orange bill', 'info': 'Short and rounded.'},
    <String, dynamic>{'label': 'Rounded body', 'info': 'Plump and stable.'},
  ],
  'video': 'assets/videos/duck_showcase.mp4',
  'output': <String, dynamic>{'type': 'fact', 'content': 'First sold in 1890.'},
};

void main() {
  group('ARObject.fromJson', () {
    test('parses every field of a valid object', () {
      final object = ARObject.fromJson(_validJson());

      expect(object.id, 'duck');
      expect(object.name, 'Rubber Duck');
      expect(object.category, 'Classic');
      expect(object.model, 'assets/models/duck.glb');
      expect(object.thumbnail, 'assets/thumbnails/duck.jpg');
      expect(object.description, 'A friendly bathroom icon.');
      expect(object.parts, hasLength(2));
      expect(object.parts.first.label, 'Orange bill');
      expect(object.parts.first.info.description, 'Short and rounded.');
      expect(object.video, 'assets/videos/duck_showcase.mp4');
      expect(object.output.type, 'fact');
      expect(object.output.content, 'First sold in 1890.');
    });

    test('trims surrounding whitespace from strings', () {
      final json = _validJson();
      json['name'] = '  Rubber Duck  ';
      json['parts'] = <Map<String, dynamic>>[
        <String, dynamic>{'label': ' Bill ', 'info': ' Soft. '},
      ];

      final object = ARObject.fromJson(json);

      expect(object.name, 'Rubber Duck');
      expect(object.parts.single.label, 'Bill');
      expect(object.parts.single.info.description, 'Soft.');
    });

    test('keeps list and map output payloads intact', () {
      final listJson = _validJson()
        ..['output'] = <String, dynamic>{
          'type': 'detail',
          'content': <String>['One', 'Two', 'Three'],
        };
      final mapJson = _validJson()
        ..['output'] = <String, dynamic>{
          'type': 'spec',
          'content': <String, dynamic>{
            'vertices': 1200,
            'animated': false,
          },
        };

      expect(
        ARObject.fromJson(listJson).output.content,
        <String>['One', 'Two', 'Three'],
      );
      expect(
        ARObject.fromJson(mapJson).output.content,
        <String, dynamic>{'vertices': 1200, 'animated': false},
      );
    });

    test('throws a FormatException naming the missing field', () {
      for (final field in <String>[
        'id',
        'name',
        'category',
        'model',
        'thumbnail',
        'description',
        'video',
      ]) {
        final json = _validJson()..remove(field);

        expect(
          () => ARObject.fromJson(json),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              contains('"$field"'),
            ),
          ),
          reason: 'missing "$field" should be rejected',
        );
      }
    });

    test('rejects empty strings', () {
      final json = _validJson()..['name'] = '   ';

      expect(
        () => ARObject.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('"name"'),
          ),
        ),
      );
    });

    test('rejects non-string values', () {
      final json = _validJson()..['model'] = 42;

      expect(() => ARObject.fromJson(json), throwsFormatException);
    });

    test('requires at least one part', () {
      final json = _validJson()..['parts'] = <Object>[];

      expect(
        () => ARObject.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('"parts"'),
          ),
        ),
      );
    });

    test('validates each part', () {
      final json = _validJson()
        ..['parts'] = <Map<String, dynamic>>[
          <String, dynamic>{'label': 'Body'},
        ];

      expect(
        () => ARObject.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('parts[].info'),
          ),
        ),
      );
    });

    test('validates output type and content', () {
      final missingType = _validJson()
        ..['output'] = <String, dynamic>{'content': 'Something'};
      final missingContent = _validJson()
        ..['output'] = <String, dynamic>{'type': 'fact'};
      final missingOutput = _validJson()..remove('output');

      expect(() => ARObject.fromJson(missingType), throwsFormatException);
      expect(() => ARObject.fromJson(missingContent), throwsFormatException);
      expect(() => ARObject.fromJson(missingOutput), throwsFormatException);
    });

    test('parses the new durr_cr35ndt object with extended fields', () {
      final object = ARObject.fromJson(<String, dynamic>{
        'id': 'durr_cr35ndt',
        'name': 'DÜRR NDT CR 35 NDT',
        'category': 'Computed Radiography',
        'model': 'assets/models/cr35ndt.glb',
        'thumbnail': 'assets/thumbnails/cr35ndt.jpg',
        'description': 'Computed Radiography (CR): digital radiography.',
        'officialUrl': 'https://www.duerr-ndt.com/products/computed-radiography/cr-35-ndt.html',
        'parts': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'intro',
            'label': 'Introduction to CR',
            'icon': 'assets/icons/cr35ndt_intro.png',
            'info': <String, dynamic>{
              'title': 'Introduction to CR',
              'description': 'CR replaces film with a phosphor imaging plate.',
            },
            'media': <String, dynamic>{
              'title': 'Introduction to CR',
              'thumbnail': 'assets/thumbnails/cr35ndt_intro.jpg',
              'video': 'assets/videos/cr35ndt_intro.mp4',
              'loopInline': true,
            },
            'details': <Map<String, dynamic>>[
              <String, dynamic>{
                'type': 'bullets',
                'heading': 'What is CR?',
                'items': <String>['CR replaces film.'],
              },
            ],
          },
        ],
        'video': 'assets/videos/cr35ndt_showcase.mp4',
        'output': <String, dynamic>{'type': 'fact', 'content': 'CR fact.'},
      });

      expect(object.id, 'durr_cr35ndt');
      expect(object.name, 'DÜRR NDT CR 35 NDT');
      expect(object.officialUrl,
          'https://www.duerr-ndt.com/products/computed-radiography/cr-35-ndt.html');
      expect(object.parts, hasLength(1));
      final part = object.parts.first;
      expect(part.id, 'intro');
      expect(part.label, 'Introduction to CR');
      expect(part.icon, 'assets/icons/cr35ndt_intro.png');
      expect(part.info.title, 'Introduction to CR');
      expect(part.info.description, 'CR replaces film with a phosphor imaging plate.');
      expect(part.media, isNotNull);
      expect(part.media!.loopInline, isTrue);
      expect(part.media!.video, 'assets/videos/cr35ndt_intro.mp4');
      expect(part.details, hasLength(1));
      expect(part.details!.first.type, 'bullets');
      expect(part.details!.first.heading, 'What is CR?');
      expect(part.details!.first.items, hasLength(1));
    });

    test('parses legacy part format without optional fields', () {
      final object = ARObject.fromJson(_validJson());
      final part = object.parts.first;
      expect(part.id, 'Orange bill');
      expect(part.icon, isNull);
      expect(part.media, isNull);
      expect(part.panelOffset, isNull);
      expect(part.details, isNull);
      expect(part.group, isNull);
      expect(part.shortLabel, isNull);
      expect(part.info.title, 'Orange bill');
      expect(part.info.description, 'Short and rounded.');
      expect(part.info.image, isNull);
    });

    test('parses object with groups', () {
      final json = _validJson()
        ..['groups'] = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'basics',
            'title': 'How CR Works',
          },
          <String, dynamic>{
            'id': 'manuals',
            'title': 'ISee! Manuals',
            'color': '#FFFFC36B',
          },
        ];

      final object = ARObject.fromJson(json);

      expect(object.groups, hasLength(2));
      expect(object.groups!.first.id, 'basics');
      expect(object.groups!.first.title, 'How CR Works');
      expect(object.groups!.first.color, isNull);
      expect(object.groups!.last.id, 'manuals');
      expect(object.groups!.last.title, 'ISee! Manuals');
      expect(object.groups!.last.color, '#FFFFC36B');
    });

    test('parses parts with group and shortLabel', () {
      final json = _validJson()
        ..['parts'] = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'intro',
            'label': 'Introduction to CR',
            'shortLabel': 'Intro',
            'group': 'basics',
            'info': <String, dynamic>{
              'title': 'Introduction to CR',
              'description': 'CR replaces film.',
            },
          },
        ];

      final object = ARObject.fromJson(json);
      final part = object.parts.first;

      expect(part.group, 'basics');
      expect(part.shortLabel, 'Intro');
    });

    test('parses image detail section type', () {
      final json = _validJson()
        ..['parts'] = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'calibration',
            'label': 'Calibration',
            'shortLabel': 'Calibration',
            'group': 'manuals',
            'info': <String, dynamic>{
              'title': 'Calibration',
              'description': 'Calibration description.',
            },
            'details': <Map<String, dynamic>>[
              <String, dynamic>{
                'type': 'image',
                'heading': 'Screenshots',
                'image': 'assets/images/cr35ndt_calibration.jpg',
                'caption': 'Calibration workflow screenshots.',
              },
            ],
          },
        ];

      final object = ARObject.fromJson(json);
      final part = object.parts.first;

      expect(part.details, hasLength(1));
      final section = part.details!.first;
      expect(section.type, 'image');
      expect(section.heading, 'Screenshots');
      expect(section.image, 'assets/images/cr35ndt_calibration.jpg');
      expect(section.caption, 'Calibration workflow screenshots.');
      expect(section.items, isNull);
      expect(section.columns, isNull);
      expect(section.rows, isNull);
    });

    test('image section with missing asset path still parses', () {
      final json = _validJson()
        ..['parts'] = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'calibration',
            'label': 'Calibration',
            'info': <String, dynamic>{
              'title': 'Calibration',
              'description': 'Calibration description.',
            },
            'details': <Map<String, dynamic>>[
              <String, dynamic>{
                'type': 'image',
                'heading': 'Screenshots',
              },
            ],
          },
        ];

      final object = ARObject.fromJson(json);
      final section = object.parts.first.details!.first;

      expect(section.type, 'image');
      expect(section.image, isNull);
      expect(section.caption, isNull);
    });

    test('parses media with type image', () {
      final json = _validJson()
        ..['parts'] = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'calibration',
            'label': 'Calibration',
            'info': <String, dynamic>{
              'title': 'Calibration',
              'description': 'Calibration description.',
            },
            'media': <String, dynamic>{
              'type': 'image',
              'title': 'Calibration manual',
              'image': 'assets/images/calibration.jpeg',
              'label': 'Manual · tap to open',
            },
          },
        ];

      final object = ARObject.fromJson(json);
      final part = object.parts.first;
      final media = part.media;

      expect(media, isNotNull);
      expect(media!.type, 'image');
      expect(media.title, 'Calibration manual');
      expect(media.image, 'assets/images/calibration.jpeg');
      expect(media.label, 'Manual · tap to open');
      expect(media.video, isNull);
      expect(media.thumbnail, isNull);
      expect(media.loopInline, isFalse);
    });

    test('defaults media type to video when type is missing', () {
      final json = _validJson()
        ..['parts'] = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'intro',
            'label': 'Introduction',
            'info': <String, dynamic>{
              'title': 'Introduction',
              'description': 'Intro description.',
            },
            'media': <String, dynamic>{
              'title': 'Intro video',
              'thumbnail': 'assets/thumbnails/duck.jpg',
              'video': 'assets/videos/duck_showcase.mp4',
            },
          },
        ];

      final object = ARObject.fromJson(json);
      final media = object.parts.first.media;

      expect(media, isNotNull);
      expect(media!.type, 'video');
      expect(media.video, 'assets/videos/duck_showcase.mp4');
      expect(media.thumbnail, 'assets/thumbnails/duck.jpg');
    });

    test('parses arScale and arYOffset with defaults', () {
      final object = ARObject.fromJson(_validJson());

      expect(object.arScale, 1.0);
      expect(object.arYOffset, 0.0);
    });

    test('parses arScale and arYOffset from JSON', () {
      final json = _validJson()
        ..['arScale'] = 0.75
        ..['arYOffset'] = -0.15;

      final object = ARObject.fromJson(json);

      expect(object.arScale, 0.75);
      expect(object.arYOffset, -0.15);
    });

    test('parses isee_workflow with 4 parts and no groups', () {
      final object = ARObject.fromJson(<String, dynamic>{
        'id': 'isee_workflow',
        'name': 'ISee! Workflow',
        'category': 'Image Analysis',
        'model': 'assets/models/duck.glb',
        'thumbnail': 'assets/thumbnails/duck.jpg',
        'description': 'Step-by-step ISee! software procedures.',
        'parts': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'overview',
            'label': 'Overview',
            'icon': 'assets/icons/isee_overview.png',
            'info': <String, dynamic>{
              'title': 'ISee! Workflow',
              'description': 'Three ISee! procedures.',
            },
            'media': <String, dynamic>{
              'title': 'ISee! Workflow',
              'thumbnail': 'assets/thumbnails/duck.jpg',
              'video': 'assets/videos/duck_showcase.mp4',
              'loopInline': true,
            },
          },
          <String, dynamic>{
            'id': 'calibration',
            'label': 'Calibration',
            'shortLabel': 'Calibration',
            'group': 'manuals',
            'info': <String, dynamic>{
              'title': 'Calibration',
              'description': 'Calibration description.',
            },
            'media': <String, dynamic>{
              'type': 'image',
              'title': 'Calibration manual',
              'image': 'assets/images/calibration.jpeg',
              'label': 'Manual · tap to open',
            },
          },
          <String, dynamic>{
            'id': 'grey_value',
            'label': 'Grey Value',
            'shortLabel': 'Grey Value',
            'group': 'manuals',
            'info': <String, dynamic>{
              'title': 'Grey Value',
              'description': 'Grey Value description.',
            },
            'media': <String, dynamic>{
              'type': 'image',
              'title': 'Grey Value manual',
              'image': 'assets/images/grayscale.jpeg',
              'label': 'Manual · tap to open',
            },
          },
          <String, dynamic>{
            'id': 'srb_snr',
            'label': 'SRB & SNR',
            'shortLabel': 'SRB & SNR',
            'group': 'manuals',
            'info': <String, dynamic>{
              'title': 'SRB & SNR',
              'description': 'SRB & SNR description.',
            },
            'media': <String, dynamic>{
              'type': 'image',
              'title': 'SRB & SNR manual',
              'image': 'assets/images/srbsnr.jpeg',
              'label': 'Manual · tap to open',
            },
          },
        ],
        'video': 'assets/videos/duck_showcase.mp4',
        'output': <String, dynamic>{'type': 'fact', 'content': 'ISee! workflow.'},
        'arScale': 1.0,
        'arYOffset': 0.0,
      });

      expect(object.id, 'isee_workflow');
      expect(object.name, 'ISee! Workflow');
      expect(object.category, 'Image Analysis');
      expect(object.groups, isNull);
      expect(object.parts, hasLength(4));
      expect(object.parts.map((p) => p.id).toList(),
          <String>['overview', 'calibration', 'grey_value', 'srb_snr']);
      expect(object.arScale, 1.0);
      expect(object.arYOffset, 0.0);

      // overview part uses video media
      final overview = object.parts.first;
      expect(overview.id, 'overview');
      expect(overview.media, isNotNull);
      expect(overview.media!.type, 'video');
      expect(overview.media!.loopInline, isTrue);

      // moved parts use image media
      final cal = object.parts[1];
      expect(cal.id, 'calibration');
      expect(cal.media, isNotNull);
      expect(cal.media!.type, 'image');
      expect(cal.media!.image, 'assets/images/calibration.jpeg');
    });

    test('parses panelMode fixed by default and staticImage for manual parts', () {
      final object = ARObject.fromJson(<String, dynamic>{
        'id': 'isee_workflow',
        'name': 'ISee! Workflow',
        'category': 'Image Analysis',
        'model': 'assets/models/HDCR2.glb',
        'thumbnail': 'assets/thumbnails/HDCR_thumbnails.png',
        'description': 'Step-by-step ISee! software procedures.',
        'parts': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'overview',
            'label': 'Overview',
            'info': <String, dynamic>{
              'title': 'ISee! Workflow',
              'description': 'Three ISee! procedures.',
            },
            'media': <String, dynamic>{
              'type': 'video',
              'title': 'ISee! Workflow',
              'thumbnail': 'assets/thumbnails/duck.jpg',
              'video': 'assets/videos/duck_showcase.mp4',
            },
          },
          <String, dynamic>{
            'id': 'calibration',
            'label': 'Calibration',
            'info': <String, dynamic>{
              'title': 'Calibration',
              'description': 'Calibration description.',
            },
            'media': <String, dynamic>{
              'type': 'image',
              'title': 'Calibration manual',
              'image': 'assets/images/calibration.jpeg',
            },
            'panelMode': 'staticImage',
          },
          <String, dynamic>{
            'id': 'grey_value',
            'label': 'Grey Value',
            'info': <String, dynamic>{
              'title': 'Grey Value',
              'description': 'Grey Value description.',
            },
            'media': <String, dynamic>{
              'type': 'image',
              'title': 'Grey Value manual',
              'image': 'assets/images/grayscale.jpeg',
            },
            'panelMode': 'staticImage',
          },
          <String, dynamic>{
            'id': 'srb_snr',
            'label': 'SRB & SNR',
            'info': <String, dynamic>{
              'title': 'SRB & SNR',
              'description': 'SRB & SNR description.',
            },
            'media': <String, dynamic>{
              'type': 'image',
              'title': 'SRB & SNR manual',
              'image': 'assets/images/srbsnr.jpeg',
            },
            'panelMode': 'staticImage',
          },
        ],
        'video': 'assets/videos/duck_showcase.mp4',
        'output': <String, dynamic>{'type': 'fact', 'content': 'ISee! workflow.'},
      });

      expect(object.parts, hasLength(4));
      final cal = object.parts.firstWhere((p) => p.id == 'calibration');
      final grey = object.parts.firstWhere((p) => p.id == 'grey_value');
      final srb = object.parts.firstWhere((p) => p.id == 'srb_snr');
      final overview = object.parts.firstWhere((p) => p.id == 'overview');

      // Manual parts use staticImage mode; everything else defaults to fixed.
      expect(cal.panelMode, 'staticImage');
      expect(grey.panelMode, 'staticImage');
      expect(srb.panelMode, 'staticImage');
      expect(overview.panelMode, 'fixed');

      // StaticImage parts carry image media only.
      expect(cal.media, isNotNull);
      expect(cal.media!.type, 'image');
      expect(cal.media!.image, 'assets/images/calibration.jpeg');
    });

    test('rejects invalid panelMode values', () {
      final json = <String, dynamic>{
        'id': 'test',
        'name': 'Test',
        'category': 'Cat',
        'model': 'assets/models/test.glb',
        'thumbnail': 'assets/thumbnails/test.jpg',
        'description': 'Test description.',
        'parts': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'p1',
            'label': 'Part 1',
            'info': <String, dynamic>{
              'title': 'Part 1',
              'description': 'Desc.',
            },
            'panelMode': 'invalid',
          },
        ],
        'video': 'assets/videos/test.mp4',
        'output': <String, dynamic>{'type': 'fact', 'content': 'Test.'},
      };

      expect(
        () => ARObject.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('panelMode'),
          ),
        ),
      );
    });

    test('parses media.images for staticImage parts', () {
      final object = ARObject.fromJson(<String, dynamic>{
        'id': 'isee_workflow',
        'name': 'ISee! Workflow',
        'category': 'Image Analysis',
        'model': 'assets/models/HDCR2.glb',
        'thumbnail': 'assets/thumbnails/HDCR_thumbnails.png',
        'description': 'Step-by-step ISee! software procedures.',
        'parts': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'overview',
            'label': 'Overview',
            'info': <String, dynamic>{
              'title': 'ISee! Workflow',
              'description': 'Three ISee! procedures.',
            },
            'media': <String, dynamic>{
              'type': 'image',
              'title': 'ISee! Workflow',
              'images': <String>[
                'assets/images/calibration.jpeg',
                'assets/images/grayscale.jpeg',
                'assets/images/srbsnr.jpeg',
              ],
            },
            'panelMode': 'staticImage',
          },
        ],
        'video': 'assets/videos/duck_showcase.mp4',
        'output': <String, dynamic>{'type': 'fact', 'content': 'ISee! workflow.'},
      });

      expect(object.parts, hasLength(1));
      final overview = object.parts.first;
      expect(overview.panelMode, 'staticImage');
      expect(overview.media, isNotNull);
      expect(overview.media!.type, 'image');
      expect(overview.media!.images, hasLength(3));
      expect(overview.media!.images![0], 'assets/images/calibration.jpeg');
      expect(overview.media!.images![1], 'assets/images/grayscale.jpeg');
      expect(overview.media!.images![2], 'assets/images/srbsnr.jpeg');
      // image defaults to the first item of images
      expect(overview.media!.image, 'assets/images/calibration.jpeg');
    });

    test('parses glbAnimation show/hide clip names', () {
      final object = ARObject.fromJson(<String, dynamic>{
        'id': 'isee_workflow',
        'name': 'ISee! Workflow',
        'category': 'Image Analysis',
        'model': 'assets/models/HDCR2.glb',
        'thumbnail': 'assets/thumbnails/HDCR_thumbnails.png',
        'description': 'Step-by-step ISee! software procedures.',
        'parts': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'calibration',
            'label': 'Calibration',
            'info': <String, dynamic>{
              'title': 'Calibration',
              'description': 'Calibration description.',
            },
            'media': <String, dynamic>{
              'type': 'image',
              'title': 'Calibration manual',
              'image': 'assets/images/calibration.jpeg',
            },
            'panelMode': 'staticImage',
            'glbAnimation': <String, dynamic>{
              'show': 'calibration_show',
              'hide': 'calibration_hide',
            },
          },
          <String, dynamic>{
            'id': 'grey_value',
            'label': 'Grey Value',
            'info': <String, dynamic>{
              'title': 'Grey Value',
              'description': 'Grey Value description.',
            },
            'media': <String, dynamic>{
              'type': 'image',
              'title': 'Grey Value manual',
              'image': 'assets/images/grayscale.jpeg',
            },
            'panelMode': 'staticImage',
            'glbAnimation': <String, dynamic>{
              'show': 'grayscale_show',
              'hide': 'grayscale_hide',
            },
          },
        ],
        'video': 'assets/videos/duck_showcase.mp4',
        'output': <String, dynamic>{'type': 'fact', 'content': 'ISee! workflow.'},
      });

      expect(object.parts, hasLength(2));
      final cal = object.parts.firstWhere((p) => p.id == 'calibration');
      final grey = object.parts.firstWhere((p) => p.id == 'grey_value');

      expect(cal.glbAnimation, isNotNull);
      expect(cal.glbAnimation!['show'], 'calibration_show');
      expect(cal.glbAnimation!['hide'], 'calibration_hide');

      expect(grey.glbAnimation, isNotNull);
      expect(grey.glbAnimation!['show'], 'grayscale_show');
      expect(grey.glbAnimation!['hide'], 'grayscale_hide');
    });

    test('durr_cr35ndt no longer has officialUrl, manuals group, or moved parts', () {
      final object = ARObject.fromJson(<String, dynamic>{
        'id': 'durr_cr35ndt',
        'name': 'DÜRR NDT CR 35 NDT',
        'category': 'Computed Radiography',
        'model': 'assets/models/HDCR.glb',
        'thumbnail': 'assets/thumbnails/HDCR-thumbnails.jpeg',
        'description': 'Computed Radiography (CR): digital radiography.',
        'groups': <Map<String, dynamic>>[
          <String, dynamic>{'id': 'basics', 'title': 'How CR Works'},
          <String, dynamic>{'id': 'equipment', 'title': 'Equipment'},
          <String, dynamic>{'id': 'quality', 'title': 'Quality & QA'},
        ],
        'parts': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'intro',
            'label': 'Introduction to CR',
            'shortLabel': 'Intro',
            'group': 'basics',
            'info': <String, dynamic>{
              'title': 'Introduction to CR',
              'description': 'CR replaces film.',
            },
          },
          <String, dynamic>{
            'id': 'imaging_plate',
            'label': 'Imaging Plate',
            'shortLabel': 'Plate',
            'group': 'basics',
            'info': <String, dynamic>{
              'title': 'Imaging Plate',
              'description': 'IP description.',
            },
          },
          <String, dynamic>{
            'id': 'image_formation',
            'label': 'Image Formation',
            'shortLabel': 'PSL',
            'group': 'basics',
            'info': <String, dynamic>{
              'title': 'Image Formation',
              'description': 'PSL description.',
            },
          },
          <String, dynamic>{
            'id': 'reader',
            'label': 'CR Reader',
            'shortLabel': 'Reader',
            'group': 'equipment',
            'info': <String, dynamic>{
              'title': 'CR Reader',
              'description': 'Reader description.',
            },
          },
          <String, dynamic>{
            'id': 'dark_decay',
            'label': 'Dark Decay',
            'shortLabel': 'Decay',
            'group': 'equipment',
            'info': <String, dynamic>{
              'title': 'Dark Decay',
              'description': 'Dark decay description.',
            },
          },
          <String, dynamic>{
            'id': 'metallic_screens',
            'label': 'Metallic Screens',
            'shortLabel': 'Screens',
            'group': 'equipment',
            'info': <String, dynamic>{
              'title': 'Metallic Screens',
              'description': 'Screens description.',
            },
          },
          <String, dynamic>{
            'id': 'image_quality',
            'label': 'Image Quality',
            'shortLabel': 'Quality',
            'group': 'quality',
            'info': <String, dynamic>{
              'title': 'Image Quality',
              'description': 'Image quality description.',
            },
          },
          <String, dynamic>{
            'id': 'qa',
            'label': 'Quality Assurance',
            'shortLabel': 'QA',
            'group': 'quality',
            'info': <String, dynamic>{
              'title': 'Quality Assurance',
              'description': 'QA description.',
            },
          },
        ],
        'video': 'assets/videos/duck_showcase.mp4',
        'output': <String, dynamic>{'type': 'fact', 'content': 'CR fact.'},
        'arScale': 1.0,
        'arYOffset': 0.0,
      });

      expect(object.id, 'durr_cr35ndt');
      expect(object.officialUrl, isNull);
      expect(object.groups, hasLength(3));
      expect(object.groups!.map((g) => g.id).toList(),
          <String>['basics', 'equipment', 'quality']);
      expect(object.parts, hasLength(8));
      final partIds = object.parts.map((p) => p.id).toList();
      expect(partIds, isNot(contains('calibration')));
      expect(partIds, isNot(contains('grey_value')));
      expect(partIds, isNot(contains('srb_snr')));
    });
  });
}
