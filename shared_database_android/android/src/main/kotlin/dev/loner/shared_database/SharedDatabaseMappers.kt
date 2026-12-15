package dev.loner.shared_database

internal fun Map<String, String>.toSharedRecord(collection: String): SharedRecord = SharedRecord(
    id = this[SharedDatabaseContract.Columns.ID] ?: "",
    collection = collection,
    dataJson = this[SharedDatabaseContract.Columns.DATA] ?: "{}",
    createdAt = this[SharedDatabaseContract.Columns.CREATED_AT]?.toLongOrNull(),
    updatedAt = this[SharedDatabaseContract.Columns.UPDATED_AT]?.toLongOrNull(),
    createdBy = this[SharedDatabaseContract.Columns.CREATED_BY],
    updatedBy = this[SharedDatabaseContract.Columns.UPDATED_BY],
)

internal fun Map<String, String>.toSharedPreference(): SharedPreference = SharedPreference(
    key = this[SharedDatabaseContract.Columns.KEY] ?: "",
    value = this[SharedDatabaseContract.Columns.VALUE] ?: "",
    updatedAt = this[SharedDatabaseContract.Columns.UPDATED_AT]?.toLongOrNull(),
    updatedBy = this[SharedDatabaseContract.Columns.UPDATED_BY],
)

internal fun Map<String, Any?>.toSharedCollection(): SharedCollection = SharedCollection(
    name = this["name"] as? String ?: "",
    createdAt = (this["createdAt"] as? Number)?.toLong() ?: 0L,
    createdByPackage = this["createdByPackage"] as? String ?: "",
    recordCount = (this["recordCount"] as? Number)?.toLong() ?: 0L,
)
