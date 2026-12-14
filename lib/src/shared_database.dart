import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import 'pigeon/shared_database_api.g.dart';
import 'shared_database_admin.dart';
import 'shared_database_exception.dart';

/// Single API for the on-device shared SQLite database (Android & Windows).
///
/// All operations are static. The database opens on the first call — you do
/// not need [open] unless you want to warm up during startup (e.g. before UI).
class SharedDatabase {
  SharedDatabase._();

  static final SharedDatabaseApi _api = SharedDatabaseApi();
  static const _uuid = Uuid();

  static bool _initialized = false;
  static Future<void>? _initFuture;

  /// Writes stay serialized; reads may run concurrently (WAL-safe).
  static Future<void> _writeChain = Future<void>.value();

  static Future<T?> _invokeWrite<T>(Future<T?> Function() call) {
    final completer = Completer<T?>();
    _writeChain = _writeChain.then((_) async {
      try {
        completer.complete(await call());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  // — Setup —

  /// Eagerly connects to the shared database (optional).
  ///
  /// If you skip this, the first [put], [getAll], or any other API call runs
  /// the same initialization.
  ///
  /// Throws [SharedDatabaseException] when the native plugin is not linked.
  static Future<void> open() => _ensureReady();

  /// Waits until [prepareStorageAccess] and native [initialize] have completed.
  static Future<void> _ensureReady() async {
    if (_initialized) return;
    try {
      await (_initFuture ??= _initialize());
    } catch (error) {
      _initFuture = null;
      rethrow;
    }
  }

  static Future<void> _initialize() async {
    try {
      final allowed = await _api.prepareStorageAccess();
      if (!allowed) {
        throw SharedDatabaseException(
          'Storage access was denied. Allow storage (and “all files” on Android 11+) '
          'so the app can use Documents/dev.loner.shared_database/shared.db.',
        );
      }
      await _invokeWrite<void>(() => _api.initialize());
    } on MissingPluginException catch (e) {
      throw SharedDatabaseException(
        'Native plugin not linked (pigeon channel '
        'dev.flutter.pigeon.shared_database.SharedDatabaseApi). '
        'Add shared_database to pubspec, run flutter pub get, then rebuild '
        'for your platform (apk / windows).',
        cause: e,
      );
    } on PlatformException catch (e) {
      throw SharedDatabaseException(
        e.message ?? 'Native storage setup failed.',
        cause: e,
      );
    }
    _initialized = true;
  }

  // — Collections —

  static Future<void> ensureCollection(String name) async {
    await _ensureReady();
    await _invokeWrite<void>(() => _api.ensureCollection(name));
  }

  /// Rename a collection and move its records.
  static Future<void> renameCollection(String from, String to) async {
    await _ensureReady();
    await _invokeWrite<void>(
      () => _api.renameCollection(from: from, to: to),
    );
  }

  /// Delete a collection and all of its records.
  static Future<void> removeCollection(String name) async {
    await _ensureReady();
    await _invokeWrite<void>(() => _api.removeCollection(name));
  }

  // — Records (ObjectBox-style: put / putMany / get / getAll / remove) —

  /// Upserts a document. Returns its [String] id.
  ///
  /// Id resolution: explicit [id] → `data['id']` if a [String] → new UUID.
  /// The `id` key is not stored inside the JSON body (it is re-added on [get]).
  static Future<String> put(
    String collection,
    Map<String, dynamic> data, {
    String? id,
  }) async {
    await _ensureReady();
    final recordId = _resolveId(id, data);
    final payload = _payloadForStorage(data);
    await _invokeWrite<String>(
      () => _api.put(
        collection: collection,
        id: recordId,
        dataJson: jsonEncode(payload),
      ),
    );
    return recordId;
  }

  /// Batch upserts in one native transaction. Returns ids in the same order.
  ///
  /// For each map, id comes from `data['id']` when it is a [String];
  /// otherwise a new UUID is generated. The `id` key is not stored in JSON.
  static Future<List<String>> putMany(
    String collection,
    List<Map<String, dynamic>> records,
  ) async {
    await _ensureReady();
    final resolvedIds = <String>[];
    final requests = <RecordPutRequest>[];
    for (final data in records) {
      final recordId = _resolveId(null, data);
      resolvedIds.add(recordId);
      requests.add(
        RecordPutRequest(
          id: recordId,
          dataJson: jsonEncode(_payloadForStorage(data)),
        ),
      );
    }
    final ids = (await _invokeWrite<List<String>>(
          () => _api.putMany(collection: collection, records: requests),
        )) ??
        resolvedIds;
    return ids;
  }

  /// Partially updates an existing record: top-level keys of [data] are
  /// merged into the stored JSON (patch values win). Returns the record id.
  ///
  /// `id` inside [data] is ignored for the body merge.
  static Future<String> patch(
    String collection,
    String id,
    Map<String, dynamic> data,
  ) async {
    await _ensureReady();
    await _invokeWrite<String>(
      () => _api.patch(
        collection: collection,
        id: id,
        dataJson: jsonEncode(_payloadForStorage(data)),
      ),
    );
    return id;
  }

  /// Removes the record with [id] from [collection].
  static Future<void> remove(String collection, String id) async {
    await _ensureReady();
    await _invokeWrite<void>(() => _api.removeById(collection, id));
  }

  /// Removes every record in [collection]; the collection itself is kept.
  static Future<void> removeAll(String collection) async {
    await _ensureReady();
    await _invokeWrite<void>(() => _api.removeAll(collection));
  }

  // — Preferences —

  /// Returns the stored value for [key], or null when unset.
  static Future<String?> getPreference(String key) async {
    await _ensureReady();
    return _api.getPreferenceValue(key);
  }

  static Future<void> setPreference(String key, String value) async {
    await _ensureReady();
    await _invokeWrite<void>(
      () => _api.setPreferenceValue(key: key, value: value),
    );
  }

  static Future<void> removePreference(String key) async {
    await _ensureReady();
    await _invokeWrite<void>(() => _api.removePreference(key));
  }

  /// All preference keys currently stored.
  static Future<List<String>> getPreferenceKeys() async {
    await _ensureReady();
    return _api.getPreferences();
  }

  // — Reads —

  static Future<List<String>> listCollections() async {
    await _ensureReady();
    return _api.getCollections();
  }

  /// All documents in [collection] as JSON maps.
  ///
  /// Each map is the stored document plus an `id` field (the record id).
  static Future<List<Map<String, dynamic>>> getAll(
    String collection, {
    int? limit,
    int? offset,
  }) async {
    await _ensureReady();
    return (await _api.getAll(
      collection: collection,
      limit: limit,
      offset: offset,
    ))
        .map(_mapFromDto)
        .toList();
  }

  /// One document by [id], or null if missing.
  ///
  /// The map is the stored JSON plus an `id` field (same as [id]).
  static Future<Map<String, dynamic>?> get(
    String collection,
    String id,
  ) async {
    await _ensureReady();
    final dto = await _api.getById(collection, id);
    return dto == null ? null : _mapFromDto(dto);
  }

  // — Collections detail (console UI) —

  static Future<List<CollectionInfo>> collectionsDetailed() async {
    await _ensureReady();
    final dtos = await _api.getCollectionsDetailed();
    return dtos.map(_collectionInfoFromDto).toList();
  }

  static String _resolveId(String? id, Map<String, dynamic> data) {
    if (id != null) return id;
    final fromData = data['id'];
    if (fromData is String && fromData.isNotEmpty) return fromData;
    return _uuid.v4();
  }

  /// JSON body without the reserved `id` key (id lives on the row).
  static Map<String, dynamic> _payloadForStorage(Map<String, dynamic> data) {
    if (!data.containsKey('id')) return data;
    final copy = Map<String, dynamic>.from(data);
    copy.remove('id');
    return copy;
  }

  /// Stored JSON fields plus authoritative `id`.
  static Map<String, dynamic> _mapFromDto(RecordData dto) {
    final data = jsonDecode(dto.dataJson);
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : <String, dynamic>{};
    map['id'] = dto.id;
    return map;
  }

  static CollectionInfo _collectionInfoFromDto(CollectionData dto) {
    return CollectionInfo(
      name: dto.name,
      createdAt: dto.createdAt,
      createdByPackage: dto.createdByPackage,
      recordCount: dto.recordCount,
    );
  }
}
