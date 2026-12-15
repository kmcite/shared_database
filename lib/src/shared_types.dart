import 'pigeon/shared_database_api.g.dart' as pigeon;

const Object _unset = Object();

/// Public document type — one record in a collection.
///
/// [collection] and [dataJson] are required; the rest are optional positional
/// fields. [id] is null on write (native generates one) and always set on
/// reads, together with the read-only metadata.
class SharedRecord {
  const SharedRecord(
    this.collection,
    this.dataJson, [
    this.id,
    this.createdAt,
    this.updatedAt,
    this.createdBy,
    this.updatedBy,
  ]);

  /// Record id. Null on write → native generates one; always set on reads.
  final String? id;

  final String collection;

  /// JSON document body (the stored fields; the id is not part of it).
  /// Unused by id-based operations ([SharedDatabase.remove], [SharedDatabase.get]).
  final String dataJson;

  /// Read-only metadata — populated by reads, ignored on writes.
  final int? createdAt;
  final int? updatedAt;
  final String? createdBy;
  final String? updatedBy;

  /// Reference to an existing record by [collection] and [id] — for
  /// id-based operations like [SharedDatabase.remove]. [dataJson] is empty.
  factory SharedRecord.byId(String collection, String id) =>
      SharedRecord(collection, '', id);

  SharedRecord copyWith({
    String? collection,
    String? dataJson,
    Object? id = _unset,
    Object? createdAt = _unset,
    Object? updatedAt = _unset,
    Object? createdBy = _unset,
    Object? updatedBy = _unset,
  }) =>
      SharedRecord(
        collection ?? this.collection,
        dataJson ?? this.dataJson,
        identical(id, _unset) ? this.id : id as String?,
        identical(createdAt, _unset) ? this.createdAt : createdAt as int?,
        identical(updatedAt, _unset) ? this.updatedAt : updatedAt as int?,
        identical(createdBy, _unset) ? this.createdBy : createdBy as String?,
        identical(updatedBy, _unset) ? this.updatedBy : updatedBy as String?,
      );

  pigeon.SharedRecord toPigeon() => pigeon.SharedRecord(
        id: id,
        collection: collection,
        dataJson: dataJson,
        createdAt: createdAt,
        updatedAt: updatedAt,
        createdBy: createdBy,
        updatedBy: updatedBy,
      );

  factory SharedRecord.fromPigeon(pigeon.SharedRecord r) => SharedRecord(
        r.collection,
        r.dataJson,
        r.id,
        r.createdAt,
        r.updatedAt,
        r.createdBy,
        r.updatedBy,
      );
}

/// Public preference-entry type. [key] and [value] are required; metadata is
/// read-only and populated on reads.
class SharedPreference {
  const SharedPreference(this.key, this.value, [this.updatedAt, this.updatedBy]);

  final String key;
  final String value;

  /// Read-only metadata — populated by reads, ignored on writes.
  final int? updatedAt;
  final String? updatedBy;

  SharedPreference copyWith({
    String? key,
    String? value,
    Object? updatedAt = _unset,
    Object? updatedBy = _unset,
  }) =>
      SharedPreference(
        key ?? this.key,
        value ?? this.value,
        identical(updatedAt, _unset) ? this.updatedAt : updatedAt as int?,
        identical(updatedBy, _unset) ? this.updatedBy : updatedBy as String?,
      );

  pigeon.SharedPreference toPigeon() => pigeon.SharedPreference(
        key: key,
        value: value,
        updatedAt: updatedAt,
        updatedBy: updatedBy,
      );

  factory SharedPreference.fromPigeon(pigeon.SharedPreference p) =>
      SharedPreference(p.key, p.value, p.updatedAt, p.updatedBy);
}

/// Public collection-metadata type returned by [SharedDatabase.collections].
class SharedCollection {
  const SharedCollection(
    this.name,
    this.createdAt,
    this.createdByPackage,
    this.recordCount,
  );

  final String name;
  final int createdAt;
  final String createdByPackage;
  final int recordCount;

  SharedCollection copyWith({
    String? name,
    int? createdAt,
    String? createdByPackage,
    int? recordCount,
  }) =>
      SharedCollection(
        name ?? this.name,
        createdAt ?? this.createdAt,
        createdByPackage ?? this.createdByPackage,
        recordCount ?? this.recordCount,
      );

  factory SharedCollection.fromPigeon(pigeon.SharedCollection c) =>
      SharedCollection(c.name, c.createdAt, c.createdByPackage, c.recordCount);
}
