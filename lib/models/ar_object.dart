library;

import 'package:vector_math/vector_math_64.dart' show Vector3;

// ignore_for_file: deprecated_member_use
// Flutter 3.50 moved Material into package:material_ui, but
// ar_flutter_plugin_plus still depends on package:flutter/material.dart for
// its ARView and ScaffoldMessenger. Using the same library keeps the AR
// plugin's theme, snack bars and overlays fully compatible with this app.

/// Typed data models for the local object library.
///
/// Every class in this file is immutable and parses itself from JSON produced
// by `assets/data/objects.json`. Validation errors throw a [FormatException]
// with a message that names the offending field, so malformed catalog data is
// easy to trace.

/// A single 3D object shown in the library, detail screen and AR screen.
class ARObject {
  ARObject({
    required this.id,
    required this.name,
    required this.category,
    required this.model,
    required this.thumbnail,
    required this.description,
    required this.parts,
    required this.video,
    required this.output,
    this.officialUrl,
    this.groups,
    this.arScale = 1.0,
    this.arYOffset = 0.0,
    Vector3? arCenterOffset,
  }) : arCenterOffset = arCenterOffset ?? Vector3.zero();

  factory ARObject.fromJson(Map<String, dynamic> json) {
    final rawParts = _requiredList(json['parts'], 'parts');
    if (rawParts.isEmpty) {
      throw const FormatException(
        'Field "parts" must contain at least one part.',
      );
    }

    List<ARObjectGroup>? groups;
    if (json['groups'] != null) {
      final rawGroups = _requiredList(json['groups'], 'groups');
      groups = <ARObjectGroup>[];
      for (final raw in rawGroups) {
        groups.add(ARObjectGroup.fromJson(_requiredMap(raw, 'groups[]')));
      }
    }

    return ARObject(
      id: _requiredString(json, 'id'),
      name: _requiredString(json, 'name'),
      category: _requiredString(json, 'category'),
      model: _requiredString(json, 'model'),
      thumbnail: _requiredString(json, 'thumbnail'),
      description: _requiredString(json, 'description'),
      parts: List<ARObjectPart>.unmodifiable(
        rawParts.map(
          (part) => ARObjectPart.fromJson(_requiredMap(part, 'parts[]')),
        ),
      ),
      video: _requiredString(json, 'video'),
      output: ARObjectOutput.fromJson(_requiredMap(json['output'], 'output')),
      officialUrl: _optionalString(json, 'officialUrl'),
      groups: groups,
      arScale: _optionalDouble(json, 'arScale') ?? 1.0,
      arYOffset: _optionalDouble(json, 'arYOffset') ?? 0.0,
      arCenterOffset: _parseArCenterOffset(json),
    );
  }

  /// Stable, unique identifier used for keys and lookups.
  final String id;

  /// Display name shown on cards and screens.
  final String name;

  /// Category used by the library filter, e.g. "Wildlife".
  final String category;

  /// Flutter asset path of the `.glb` model.
  final String model;

  /// Flutter asset path of the thumbnail image.
  final String thumbnail;

  /// Short description shown on the detail and info screens.
  final String description;

  /// Interactive breakdown shown in the detail and AR info sheets.
  final List<ARObjectPart> parts;

  /// Flutter asset path of the local showcase clip.
  final String video;

  /// Extra output rendered by the AR Output sheet.
  final ARObjectOutput output;

  /// Optional official product page URL, shown as a link button on the detail
  /// screen and opened in the external browser.
  final String? officialUrl;

  /// Optional named groups of parts for objects with many parts.
  /// When null, the object uses a flat list (legacy behaviour).
  final List<ARObjectGroup>? groups;

  /// Initial scale applied to the model when placed in AR (default 1.0).
  /// Applied as the node scale at placement time; the on-screen zoom
  // stepper acts as a multiplier on top of this value.
  final double arScale;

  /// Vertical offset in metres applied to the anchor at placement time
  // (default 0.0). Positive values lift the model above the surface.
  final double arYOffset;

  /// Offset from the model's origin to its visual center, in metres, in the
  /// model's local space. Applied scaled and rotated like the model. Used to
  /// position fly-out cards and connector lines at the model's visual center
  /// rather than its origin (which may be at the base).
  final Vector3 arCenterOffset;
}

/// A labelled part of an object (for example "Sweeping tail").
///
/// Backward compatible: the legacy catalog format
/// `{"label": "...", "info": "description string"}` is still accepted. In that
/// case [info] is built from the label and the description string, with no
/// icon, media or panel offset.
class ARObjectPart {
  const ARObjectPart({
    required this.id,
    required this.label,
    this.icon,
    required this.info,
    this.media,
    this.panelOffset,
    this.details,
    this.group,
    this.shortLabel,
    this.panelMode = 'fixed',
    this.glbAnimation,
  });

  factory ARObjectPart.fromJson(Map<String, dynamic> json) {
    final rawInfo = json['info'];
    ARObjectPartInfo infoData;
    if (rawInfo is String) {
      // Backward compatibility: old format {"label": "...", "info": "string"}
      infoData = ARObjectPartInfo(
        title: _requiredString(json, 'label', context: 'parts[]'),
        description: rawInfo.trim(),
        image: null,
      );
    } else if (rawInfo is Map) {
      infoData = ARObjectPartInfo.fromJson(rawInfo as Map<String, dynamic>);
    } else {
      throw const FormatException(
        'Field "parts[].info" must be a string or an object.',
      );
    }

    List<ARObjectPartDetailSection>? sections;
    if (json['details'] != null) {
      final rawSections = _requiredList(json['details'], 'parts[].details');
      sections = <ARObjectPartDetailSection>[
        for (final raw in rawSections)
          ARObjectPartDetailSection.fromJson(
            _requiredMap(raw, 'parts[].details[]'),
          ),
      ];
    }

    Map<String, String>? glbAnimation;
    if (json['glbAnimation'] != null) {
      final rawAnim = json['glbAnimation'];
      if (rawAnim is Map) {
        glbAnimation = {};
        rawAnim.forEach((key, value) {
          if (value is String) {
            glbAnimation![key] = value;
          }
        });
      }
    }

    return ARObjectPart(
      id:
          _optionalString(json, 'id') ??
          _requiredString(json, 'label', context: 'parts[]'),
      label: _requiredString(json, 'label', context: 'parts[]'),
      icon: _optionalString(json, 'icon'),
      info: infoData,
      media: json['media'] != null
          ? ARObjectPartMedia.fromJson(
              _requiredMap(json['media'], 'parts[].media'),
            )
          : null,
      panelOffset: json['panelOffset'] != null
          ? ARObjectPanelOffset.fromJson(
              _requiredMap(json['panelOffset'], 'parts[].panelOffset'),
            )
          : null,
      details: sections,
      group: _optionalString(json, 'group'),
      shortLabel: _optionalString(json, 'shortLabel'),
      panelMode: _parsePanelMode(json),
      glbAnimation: glbAnimation,
    );
  }

  /// Stable, unique identifier for the part. Defaults to [label] when absent.
  final String id;

  /// Short name of the part.
  final String label;

  /// Flutter asset path of the part's icon image, if any.
  final String? icon;

  /// Info card content: title, description and optional image.
  final ARObjectPartInfo info;

  /// Media card content: title, thumbnail and video, if any.
  final ARObjectPartMedia? media;

  /// Position of the floating panels relative to the model, in metres.
  /// Reserved for future 3D projection when the AR plugin exposes a
  /// projection matrix; currently unused because panels are screen-fixed.
  final ARObjectPanelOffset? panelOffset;

  /// Optional detailed sections shown on the [PartDetailScreen]. When null or
  /// empty, the part has no extended details.
  final List<ARObjectPartDetailSection>? details;

  /// Optional group id this part belongs to. When the object has groups,
  /// the AR selector shows group pills and part buttons filtered by group.
  final String? group;

  /// Short text shown under the part icon in the selector bar.
  /// Falls back to a truncated [info.title] when absent.
  final String? shortLabel;

  /// Panel mode: `"fixed"` (static stacked cards on the phone screen),
  /// `"floating"` (image-only callout card anchored beside the model in AR),
  /// or `"staticImage"` (manual image shown directly on the phone screen,
  /// not anchored in AR). Defaults to `"fixed"` for backward compatibility.
  final String panelMode;

  /// Optional glTF animation clip names keyed by "show"/"hide".
  /// When set, the part's animation clips are played on the placed model
  /// instead of showing the Flutter floating info card.
  final Map<String, String>? glbAnimation;
}

/// Info card content for a single part.
class ARObjectPartInfo {
  const ARObjectPartInfo({
    required this.title,
    required this.description,
    this.image,
  });

  factory ARObjectPartInfo.fromJson(Map<String, dynamic> json) {
    return ARObjectPartInfo(
      title: _requiredString(json, 'title', context: 'parts[].info'),
      description: _requiredString(
        json,
        'description',
        context: 'parts[].info',
      ),
      image: _optionalString(json, 'image'),
    );
  }

  /// Card heading shown at the top of the info panel.
  final String title;

  /// Body text shown below the title.
  final String description;

  /// Flutter asset path of an illustration image, if any.
  final String? image;
}

/// Media card content for a single part.
///
/// `type` is `"video"` (default) or `"image"`. When `"image"`, [image] is the
/// asset to display and [label] is the optional short text shown under it.
/// [video] and [thumbnail] are only used when `type` is `"video"`.
///
/// When `images` is present and non-empty (image type only), those images are
/// shown as callout cards around the placed model; otherwise [image] is used
/// for a single image. [image] defaults to the first item of [images] when
/// [images] is provided and [image] is absent.
class ARObjectPartMedia {
  const ARObjectPartMedia({
    required this.title,
    this.type = 'video',
    this.thumbnail,
    this.video,
    this.image,
    this.images,
    this.loopInline = false,
    this.label,
  });

  factory ARObjectPartMedia.fromJson(Map<String, dynamic> json) {
    final type = _optionalString(json, 'type') ?? 'video';
    if (type == 'image') {
      final image = _optionalString(json, 'image');
      List<String>? images;
      final imagesRaw = json['images'];
      if (imagesRaw is List) {
        images = <String>[];
        for (final raw in imagesRaw) {
          if (raw is String && raw.trim().isNotEmpty) {
            images.add(raw.trim());
          }
        }
      }
      // Backward compat: if only `images` is given, use its first item as [image].
      // If only `image` is given, promote it to a single-item [images].
      if ((images == null || images.isEmpty) && image == null) {
        throw const FormatException(
          'Field "parts[].media.image" (or "parts[].media.images") must be a non-empty string when type is "image".',
        );
      }
      if (images == null || images.isEmpty) {
        images = [image!.trim()];
      }
      final resolvedImage = image?.trim() ?? images.first;
      return ARObjectPartMedia(
        title: _requiredString(json, 'title', context: 'parts[].media'),
        type: 'image',
        thumbnail: _optionalString(json, 'thumbnail'),
        video: _optionalString(json, 'video'),
        image: resolvedImage,
        images: images,
        loopInline: json['loopInline'] == true,
        label: _optionalString(json, 'label'),
      );
    }
    return ARObjectPartMedia(
      title: _requiredString(json, 'title', context: 'parts[].media'),
      type: 'video',
      thumbnail: _requiredString(json, 'thumbnail', context: 'parts[].media'),
      video: _requiredString(json, 'video', context: 'parts[].media'),
      image: _optionalString(json, 'image'),
      loopInline: json['loopInline'] == true,
      label: _optionalString(json, 'label'),
    );
  }

  /// Label shown above the video thumbnail / below the image thumbnail.
  final String title;

  /// `"video"` (default) or `"image"`.
  final String type;

  /// Flutter asset path of the video thumbnail image (video type only).
  final String? thumbnail;

  /// Flutter asset path of the video clip to play when the card is tapped
  /// (video type only).
  final String? video;

  /// Flutter asset path of the primary image to show (image type only).
  final String? image;

  /// Optional list of image asset paths to show as callout cards around the
  /// model (image type only). When present and non-empty, those images are
  /// shown instead of a single card. Defaults to a single-item list built from
  /// [image].
  final List<String>? images;

  /// When true, the video plays inline (muted, looping, auto-started) inside
  /// the floating media card instead of opening a tap-to-play dialog.
  final bool loopInline;

  /// Optional short text shown under an image-type media card.
  final String? label;
}

/// 3D offset for floating panels relative to the model, in metres.
class ARObjectPanelOffset {
  const ARObjectPanelOffset({
    required this.x,
    required this.y,
    required this.z,
  });

  factory ARObjectPanelOffset.fromJson(Map<String, dynamic> json) {
    return ARObjectPanelOffset(
      x: _requiredDouble(json, 'x', context: 'parts[].panelOffset'),
      y: _requiredDouble(json, 'y', context: 'parts[].panelOffset'),
      z: _requiredDouble(json, 'z', context: 'parts[].panelOffset'),
    );
  }

  /// X offset in metres.
  final double x;

  /// Y offset in metres.
  final double y;

  /// Z offset in metres.
  final double z;
}

/// A named group of parts within an object.
class ARObjectGroup {
  const ARObjectGroup({
    required this.id,
    required this.title,
    this.color,
  });

  factory ARObjectGroup.fromJson(Map<String, dynamic> json) {
    return ARObjectGroup(
      id: _requiredString(json, 'id', context: 'groups[]'),
      title: _requiredString(json, 'title', context: 'groups[]'),
      color: _optionalString(json, 'color'),
    );
  }

  /// Stable, unique identifier for the group.
  final String id;

  /// Display title shown on the group pill.
  final String title;

  /// Optional accent color (hex string, e.g. "#7CE7D8") for the group.
  final String? color;
}

/// A single detail section on the [PartDetailScreen].
///
/// Supported [type] values: `"bullets"`, `"steps"`, `"table"`, `"image"`.
class ARObjectPartDetailSection {
  const ARObjectPartDetailSection({
    required this.type,
    required this.heading,
    this.object,
    this.items,
    this.columns,
    this.rows,
    this.image,
    this.caption,
  });

  factory ARObjectPartDetailSection.fromJson(Map<String, dynamic> json) {
    final type = _requiredString(json, 'type', context: 'parts[].details[]');
    final heading = _requiredString(
      json,
      'heading',
      context: 'parts[].details[]',
    );
    List<String>? items;
    List<String>? columns;
    List<List<String>>? rows;
    String? image;
    String? caption;

    if (type == 'bullets' || type == 'steps') {
      final rawItems = _requiredList(json['items'], 'parts[].details[].items');
      items = <String>[];
      for (final rawItem in rawItems) {
        if (rawItem is! String || rawItem.trim().isEmpty) {
          throw const FormatException(
            'Field "parts[].details[].items[]" must be a non-empty string.',
          );
        }
        items.add(rawItem.trim());
      }
    } else if (type == 'table') {
      final rawColumns = _requiredList(
        json['columns'],
        'parts[].details[].columns',
      );
      columns = List<String>.from(rawColumns.map((e) => e.toString()));
      final rawRows = _requiredList(json['rows'], 'parts[].details[].rows');
      rows = <List<String>>[
        for (final rawRow in rawRows)
          List<String>.from((rawRow as List<dynamic>).map((e) => e.toString())),
      ];
    } else if (type == 'image') {
      image = _optionalString(json, 'image');
      caption = _optionalString(json, 'caption');
    }

    return ARObjectPartDetailSection(
      type: type,
      heading: heading,
      items: items,
      columns: columns,
      rows: rows,
      image: image,
      caption: caption,
    );
  }

  /// Section type: `"bullets"`, `"steps"`, `"table"` or `"image"`.
  final String type;

  /// Section heading.
  final String heading;

  /// Bullet or step items (for `bullets` and `steps` types).
  final List<String>? items;

  /// Table column headers (for `table` type).
  final List<String>? columns;

  /// Table rows (for `table` type).
  final List<List<String>>? rows;

  /// Asset path of an image (for `image` type).
  final String? image;

  /// Optional caption shown below the image (for `image` type).
  final String? caption;

  /// The parent object this section belongs to. Set after construction when
  /// the section is used in a section list; null when parsed from JSON alone.
  final ARObject? object;
}

/// Extensible output payload attached to an object.
///
/// [type] lets the UI choose a presentation (see `ObjectOutputSheet`) and
/// [content] can be a string, a list of strings, a map of key/value pairs or
/// any other JSON value.
class ARObjectOutput {
  const ARObjectOutput({required this.type, required this.content});

  factory ARObjectOutput.fromJson(Map<String, dynamic> json) {
    final content = json['content'];
    if (content == null) {
      throw const FormatException('Field "output.content" is required.');
    }
    return ARObjectOutput(
      type: _requiredString(json, 'type', context: 'output'),
      content: content,
    );
  }

  /// Output kind, e.g. `fact`, `detail` or `spec`.
  final String type;

  /// JSON-compatible payload interpreted by the output sheet.
  final Object? content;
}

String _requiredString(
  Map<String, dynamic> json,
  String key, {
  String? context,
}) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    final prefix = context == null ? '' : '$context.';
    throw FormatException('Field "$prefix$key" must be a non-empty string.');
  }
  return value.trim();
}

String? _optionalString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) {
    return null;
  }
  if (value is! String || value.trim().isEmpty) {
    return null;
  }
  return value.trim();
}

double? _optionalDouble(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) {
    return null;
  }
  if (value is! num) {
    return null;
  }
  return value.toDouble();
}

String _parsePanelMode(Map<String, dynamic> json) {
  final raw = _optionalString(json, 'panelMode') ?? 'fixed';
  if (raw != 'fixed' && raw != 'floating' && raw != 'staticImage') {
    throw const FormatException(
      'Field "parts[].panelMode" must be "fixed", "floating" or "staticImage".',
    );
  }
  return raw;
}

/// Parses the optional `arCenterOffset` field: {x, y, z} in metres, model
/// local space. Defaults to Vector3.zero().
Vector3 _parseArCenterOffset(Map<String, dynamic> json) {
  final raw = json['arCenterOffset'];
  if (raw == null) {
    return Vector3.zero();
  }
  if (raw is! Map<String, dynamic>) {
    throw const FormatException(
      'Field "arCenterOffset" must be an object {x, y, z}.',
    );
  }
  final x = _optionalDouble(raw, 'x') ?? 0.0;
  final y = _optionalDouble(raw, 'y') ?? 0.0;
  final z = _optionalDouble(raw, 'z') ?? 0.0;
  return Vector3(x, y, z);
}

double _requiredDouble(
  Map<String, dynamic> json,
  String key, {
  String? context,
}) {
  final value = json[key];
  if (value is! num) {
    final prefix = context == null ? '' : '$context.';
    throw FormatException('Field "$prefix$key" must be a number.');
  }
  return value.toDouble();
}

List<dynamic> _requiredList(Object? value, String field) {
  if (value is! List) {
    throw FormatException('Field "$field" must be a list.');
  }
  return value;
}

Map<String, dynamic> _requiredMap(Object? value, String field) {
  if (value is! Map) {
    throw FormatException('Field "$field" must be an object.');
  }
  return value.map((key, item) => MapEntry(key.toString(), item));
}
