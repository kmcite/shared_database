import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/pigeon/shared_database_api.g.dart',
    kotlinOut: 'shared_database_android/android/src/main/kotlin/dev/loner/shared_database/SharedDatabaseApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'dev.loner.shared_database',
    ),
    cppHeaderOut: 'shared_database_windows/windows/shared_database_api.g.h',
    cppSourceOut: 'shared_database_windows/windows/shared_database_api.g.cpp',
    cppOptions: CppOptions(
      namespace: 'shared_database_windows_pigeon',
    ),
  ),
)
@HostApi()
abstract class SharedDatabaseApi {
  /// Prepares storage access and opens the shared database.
  ///
  /// Android: ensures runtime storage / all-files access for the shared
  /// Documents path (may prompt), then opens the database.
  /// Windows: opens the database (no permission step).
  ///
  /// Throws when access is denied or the database cannot be opened.
  @async
  void open();

  // — Collections (Console UI & Setup) —
  //
  // Collections are created implicitly: every record operation ensures its
  // collection exists before running.

  /// All collections with metadata (name, creation info, record count).
  List<SharedCollection> getCollections();

  void renameCollection(String from, String to);

  void removeCollection(String name);

  // — Records —
  //
  // [SharedRecord] is the single DTO crossing the channel in both directions.
  // On writes only [SharedRecord.id] (optional), [SharedRecord.collection] and
  // [SharedRecord.dataJson] are read; the metadata fields are ignored. On
  // reads every field is populated.

  /// Upserts a record (creates or updates if [SharedRecord.id] exists).
  /// Returns the record id — the supplied id, or a generated one when null.
  String put(SharedRecord record);

  /// Batch upserts in a single native transaction per collection.
  /// Returns ids in the same order as [records].
  List<String> putMany(List<SharedRecord> records);

  /// Partially updates an existing record: top-level keys of
  /// [SharedRecord.dataJson] are merged into the stored JSON (patch values
  /// win). [SharedRecord.id] must be non-null. Returns the record id.
  String patch(SharedRecord record);

  SharedRecord? getById(String collection, String id);

  /// Retrieves records for a collection with optional pagination
  /// ([limit] / [offset], pass null for no pagination).
  List<SharedRecord> getAll(String collection, int? limit, int? offset);

  void removeById(String collection, String id);

  /// Clears all records in [collection] without deleting the collection itself.
  void removeAll(String collection);

  // — Preferences Store —
  //
  // [SharedPreference] is the single DTO crossing the channel in both
  // directions. On writes only [SharedPreference.key] and
  // [SharedPreference.value] are read; the metadata fields are ignored. On
  // reads every field is populated.

  /// The stored preference for [key], or null when unset.
  SharedPreference? getPreference(String key);

  /// Creates or updates a preference. [SharedPreference.key] and
  /// [SharedPreference.value] are required; metadata is set natively.
  void setPreference(SharedPreference preference);

  void removePreference(String key);

  /// All stored preferences ordered by key.
  List<SharedPreference> getPreferences();
}

/// Wire DTO for a single record. See [SharedDatabaseApi] for field semantics.
class SharedRecord {
  SharedRecord({
    this.id,
    required this.collection,
    required this.dataJson,
    this.createdAt,
    this.updatedAt,
    this.createdBy,
    this.updatedBy,
  });

  /// Record id. Null on write → native generates one; always set on reads.
  String? id;

  String collection;

  /// JSON document body (the stored fields, without the reserved `id` key).
  String dataJson;

  /// Read-only metadata — populated by reads, ignored on writes.
  int? createdAt;
  int? updatedAt;
  String? createdBy;
  String? updatedBy;
}

/// Wire DTO for a single preference entry. See [SharedDatabaseApi] for field
/// semantics.
class SharedPreference {
  SharedPreference({
    required this.key,
    required this.value,
    this.updatedAt,
    this.updatedBy,
  });

  String key;
  String value;

  /// Read-only metadata — populated by reads, ignored on writes.
  int? updatedAt;
  String? updatedBy;
}

class SharedCollection {
  SharedCollection({
    required this.name,
    required this.createdAt,
    required this.createdByPackage,
    required this.recordCount,
  });

  String name;
  int createdAt;
  String createdByPackage;
  int recordCount;
}
