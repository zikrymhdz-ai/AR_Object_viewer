import 'dart:convert';
import 'dart:typed_data' show Endian;

import 'package:flutter/services.dart';

import '../models/ar_object.dart';

/// Thrown when the local catalog cannot be read, parsed or validated.
class ObjectLoadingException implements Exception {
  const ObjectLoadingException(this.message);

  /// User-presentable explanation of what went wrong.
  final String message;

  @override
  String toString() => 'ObjectLoadingException: $message';
}

/// Loads and validates the local object catalog from a bundled JSON asset.
///
/// The repository only reads files packaged with the app; it does not use a
/// network, database or backend. Results are cached until [forceReload] is
/// requested, and every referenced model, thumbnail and video path is checked
/// against the asset manifest before the library is shown.
class ObjectRepository {
  ObjectRepository({
    AssetBundle? bundle,
    this.catalogPath = 'assets/data/objects.json',
  }) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  /// Asset path of the JSON catalog.
  final String catalogPath;

  List<ARObject>? _cached;

  /// Loads the catalog, throwing [ObjectLoadingException] on any problem.
  Future<List<ARObject>> loadObjects({bool forceReload = false}) async {
    final cached = _cached;
    if (cached != null && !forceReload) {
      return cached;
    }

    final String source;
    try {
      source = await _bundle.loadString(catalogPath);
    } catch (_) {
      throw ObjectLoadingException(
        'The object catalog could not be found at "$catalogPath". '
        'Make sure the file is listed under "assets" in pubspec.yaml.',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw ObjectLoadingException(
        'The object catalog contains invalid JSON: ${error.message}',
      );
    }

    final Object? rawObjects = decoded is Map
        ? decoded['objects']
        : decoded;
    if (rawObjects is! List) {
      throw const ObjectLoadingException(
        'The object catalog must contain an "objects" list.',
      );
    }

    final objects = <ARObject>[];
    final seenIds = <String>{};
    for (var index = 0; index < rawObjects.length; index++) {
      final raw = rawObjects[index];
      if (raw is! Map) {
        throw ObjectLoadingException(
          'Object at index $index is not a JSON object.',
        );
      }
      try {
        final object = ARObject.fromJson(
          raw.map((key, value) => MapEntry(key.toString(), value)),
        );
        if (!seenIds.add(object.id)) {
          throw ObjectLoadingException(
            'Duplicate object id "${object.id}" in the catalog.',
          );
        }
        objects.add(object);
      } on FormatException catch (error) {
        throw ObjectLoadingException(
          'Object at index $index is invalid: ${error.message}',
        );
      }
    }

    if (objects.isEmpty) {
      throw ObjectLoadingException(
        'The object catalog is empty. Add at least one object to '
        '"$catalogPath".',
      );
    }

    await _validateAssetPaths(objects);

    final result = List<ARObject>.unmodifiable(objects);
    _cached = result;
    return result;
  }

  Future<void> _validateAssetPaths(List<ARObject> objects) async {
    // When the bundle ships an asset manifest (the real app always does), make
    // sure every referenced model, thumbnail and video is packaged. Custom
    // bundles used in tests may not have a manifest; the GLB check below still
    // runs for them.
    Set<String>? available;
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(_bundle);
      available = manifest.listAssets().toSet();
    } catch (_) {
      available = null;
    }

    if (available != null) {
      final Set<String> packagedAssets = available;
      for (final object in objects) {
        final missingPaths = <String>[
          object.model,
          object.thumbnail,
          object.video,
        ].where((path) => !packagedAssets.contains(path)).toList(growable: false);
        if (missingPaths.isNotEmpty) {
          throw ObjectLoadingException(
            'Object "${object.name}" references missing asset'
            '${missingPaths.length == 1 ? '' : 's'}: '
            '${missingPaths.join(', ')}. Check the file names and the asset '
            'entries in pubspec.yaml.',
          );
        }
      }
    }

    // A model can exist and still be truncated or not a GLB at all. The 3D
    // preview and the AR plugin would only fail later, so check the binary
    // glTF header up front and fail with a message that names the object.
    for (final object in objects) {
      final ByteData bytes;
      try {
        bytes = await _bundle.load(object.model);
      } catch (_) {
        throw ObjectLoadingException(
          'Object "${object.name}" has a model that could not be read: '
          '${object.model}.',
        );
      }
      if (!_hasGlbHeader(bytes)) {
        throw ObjectLoadingException(
          'Object "${object.name}" has an invalid model at "${object.model}". '
          'Replace it with a valid binary glTF (.glb) file.',
        );
      }
    }
  }

  /// Binary glTF files start with the four ASCII bytes `glTF` followed by a
  /// little-endian version (2) and total length.
  bool _hasGlbHeader(ByteData data) {
    if (data.lengthInBytes < 12) {
      return false;
    }
    const magic = <int>[0x67, 0x6C, 0x54, 0x46]; // g l T F
    for (var index = 0; index < magic.length; index++) {
      if (data.getUint8(index) != magic[index]) {
        return false;
      }
    }
    return data.getUint32(4, Endian.little) == 2;
  }
}
