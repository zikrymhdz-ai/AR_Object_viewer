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
              'image': 'assets/images/cr35ndt_calibration_steps.png',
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
      expect(media.image, 'assets/images/cr35ndt_calibration_steps.png');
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
  });
}
