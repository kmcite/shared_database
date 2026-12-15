import 'dart:async';

import 'package:flutter/services.dart';

import 'pigeon/shared_database_api.g.dart' as pigeon;
import 'shared_database_exception.dart';
import 'shared_types.dart';

/// Single API for the on-device shared SQLite database (Android & Windows).
///
/// Mirrors the pigeon contract: every method is static, positional, and
/// takes/returns [SharedRecord] / [SharedCollection] / [SharedPreference].
/// The database opens on the first call — you do not need [open] unless you
/// want to warm up during startup.
///
/// ```dart
/// final id = await SharedDatabase.put(
///   SharedRecord('orders', jsonEncode({'total': 99})),
/// );
/// ```
class SharedDatabase {
  SharedDatabase._();

  static final pigeon.SharedDatabaseApi _api = pigeon.SharedDatabaseApi();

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

  /// Waits until native [pigeon.SharedDatabaseApi.open] has completed.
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
      await _invokeWrite<void>(() => _api.open());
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
  //
  // Collections are created implicitly by record operations; there is no
  // explicit "create collection" call.

  /// All collections with metadata (name, creation info, record count).
  static Future<List<SharedCollection>> getCollections() async {
    await _ensureReady();
    return (await _api.getCollections())
        .map(SharedCollection.fromPigeon)
        .toList();
  }

  /// Rename a collection and move its records.
  static Future<void> renameCollection(
    SharedCollection collection,
    String to,
  ) async {
    await _ensureReady();
    await _invokeWrite<void>(
      () => _api.renameCollection(collection.name, to),
    );
  }

  /// Delete a collection and all of its records.
  static Future<void> removeCollection(SharedCollection collection) async {
    await _ensureReady();
    await _invokeWrite<void>(() => _api.removeCollection(collection.name));
  }

  // — Records —

  /// Upserts a record. Returns its id — [SharedRecord.id] when supplied,
  /// otherwise a generated one.
  ///
  /// The record id lives on [SharedRecord.id]; it is not part of
  /// [SharedRecord.dataJson].
  static Future<String> put(SharedRecord record) async {
    await _ensureReady();
    return (await _invokeWrite<String>(() => _api.put(record.toPigeon())))!;
  }

  /// Batch upserts in one native transaction per collection.
  /// Returns ids in the same order as [records].
  static Future<List<String>> putMany(List<SharedRecord> records) async {
    await _ensureReady();
    return (await _invokeWrite<List<String>>(
      () => _api.putMany(records.map((r) => r.toPigeon()).toList()),
    ))!;
  }

  /// Partially updates an existing record: top-level keys of
  /// [SharedRecord.dataJson] are merged into the stored JSON (patch values
  /// win). [SharedRecord.id] and [SharedRecord.collection] must be set.
  /// Returns the record id.
  static Future<String> patch(SharedRecord record) async {
    await _ensureReady();
    return (await _invokeWrite<String>(() => _api.patch(record.toPigeon())))!;
  }

  /// One record by id, or null if missing. Metadata fields are populated.
  /// Only [SharedRecord.collection] and [SharedRecord.id] are used — build
  /// the argument with [SharedRecord.byId].
  static Future<SharedRecord?> getById(SharedRecord record) async {
    final id = _requireId(record);
    await _ensureReady();
    final dto = await _api.getById(record.collection, id);
    return dto == null ? null : SharedRecord.fromPigeon(dto);
  }

  /// Records for a collection with optional pagination, newest first.
  static Future<List<SharedRecord>> getAll(
    String collection, [
    int? limit,
    int? offset,
  ]) async {
    await _ensureReady();
    return (await _api.getAll(collection, limit, offset))
        .map(SharedRecord.fromPigeon)
        .toList();
  }

  /// Removes the record — only [SharedRecord.collection] and
  /// [SharedRecord.id] are used (use [SharedRecord.byId] to build one).
  static Future<void> removeById(SharedRecord record) async {
    final id = _requireId(record);
    await _ensureReady();
    await _invokeWrite<void>(() => _api.removeById(record.collection, id));
  }

  /// Removes every record in [collection]; the collection itself is kept.
  static Future<void> removeAll(String collection) async {
    await _ensureReady();
    await _invokeWrite<void>(() => _api.removeAll(collection));
  }

  // — Preferences —

  /// The stored preference for [key], or null when unset.
  static Future<SharedPreference?> getPreference(String key) async {
    await _ensureReady();
    final dto = await _api.getPreference(key);
    return dto == null ? null : SharedPreference.fromPigeon(dto);
  }

  /// Creates or updates a preference ([SharedPreference.key] and
  /// [SharedPreference.value] are used; metadata is set natively).
  static Future<void> setPreference(SharedPreference preference) async {
    await _ensureReady();
    await _invokeWrite<void>(() => _api.setPreference(preference.toPigeon()));
  }

  static Future<void> removePreference(String key) async {
    await _ensureReady();
    await _invokeWrite<void>(() => _api.removePreference(key));
  }

  /// All stored preferences ordered by key.
  static Future<List<SharedPreference>> getPreferences() async {
    await _ensureReady();
    return (await _api.getPreferences())
        .map(SharedPreference.fromPigeon)
        .toList();
  }

  static String _requireId(SharedRecord record) {
    final id = record.id;
    if (id == null) {
      throw ArgumentError('record operation requires SharedRecord.id');
    }
    return id;
  }
}
