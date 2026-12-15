package dev.loner.shared_database

import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import java.util.UUID

class SharedDatabasePlugin :
    FlutterPlugin,
    ActivityAware,
    SharedDatabaseApi {

    private lateinit var appContext: Context
    private val permissionCoordinator = SharedDatabasePermissionCoordinator()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        SharedDatabaseApi.setUp(binding.binaryMessenger, this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        SharedDatabaseApi.setUp(binding.binaryMessenger, null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        permissionCoordinator.onAttach(binding)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        // Activity is reattached immediately; keep coordinator state for in-flight prompts.
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        permissionCoordinator.onAttach(binding)
    }

    override fun onDetachedFromActivity() {
        permissionCoordinator.onDetach(fullTeardown = true)
    }

    private fun callerPackage(): String = appContext.packageName

    private fun helper(): SharedDatabaseHelper = SharedDatabaseStore.open(appContext)

    override suspend fun open() {
        if (!permissionCoordinator.ensureAccess(appContext)) {
            throw FlutterError(
                code = "STORAGE_PERMISSION",
                message =
                    "Shared database path is not accessible. Grant storage access " +
                    "(and “all files” on Android 11+) so the app can use " +
                    "Documents/dev.loner.shared_database/shared.db.",
                details = mapOf(
                    "path" to SharedDatabasePathIo.databaseFile(appContext).absolutePath,
                ),
            )
        }
        helper()
    }

    override fun getCollections(): List<SharedCollection> =
        helper().listCollectionsDetailed().map { it.toSharedCollection() }

    override fun renameCollection(from: String, to: String) {
        helper().renameCollection(from, to, callerPackage())
    }

    override fun removeCollection(name: String) {
        helper().deleteCollection(name, callerPackage())
    }

    override fun put(record: SharedRecord): String {
        val recordId = record.id ?: UUID.randomUUID().toString()
        helper().upsertRecord(record.collection, recordId, record.dataJson, callerPackage())
        return recordId
    }

    override fun putMany(records: List<SharedRecord>): List<String> {
        val ids = arrayOfNulls<String>(records.size)
        records.withIndex()
            .groupBy({ it.value.collection }, { it })
            .forEach { (collection, entries) ->
                val items = entries.map { indexed ->
                    (indexed.value.id ?: UUID.randomUUID().toString()) to
                        indexed.value.dataJson
                }
                val collectionIds =
                    helper().putManyRecords(collection, items, callerPackage())
                entries.forEachIndexed { i, indexed ->
                    ids[indexed.index] = collectionIds[i]
                }
            }
        return ids.map { it!! }
    }

    override fun patch(record: SharedRecord): String {
        val id = record.id
            ?: throw FlutterError(
                code = "MISSING_ID",
                message = "patch requires SharedRecord.id to be non-null.",
                details = null,
            )
        return helper().patchRecord(record.collection, id, record.dataJson, callerPackage())
    }

    override fun getById(collection: String, id: String): SharedRecord? =
        helper().getRecord(collection, id, callerPackage())?.let { row ->
            row.toSharedRecord(collection)
        }

    override fun getAll(
        collection: String,
        limit: Long?,
        offset: Long?,
    ): List<SharedRecord> =
        helper()
            .getRecords(collection, limit?.toInt(), offset?.toInt(), callerPackage())
            .map { it.toSharedRecord(collection) }

    override fun removeById(collection: String, id: String) {
        helper().deleteRecord(collection, id, callerPackage())
    }

    override fun removeAll(collection: String) {
        helper().deleteAllRecords(collection, callerPackage())
    }

    override fun getPreference(key: String): SharedPreference? =
        helper().getPreference(key)?.toSharedPreference()

    override fun setPreference(preference: SharedPreference) {
        helper().setPreference(preference.key, preference.value, callerPackage())
    }

    override fun removePreference(key: String) {
        helper().removePreference(key, callerPackage())
    }

    override fun getPreferences(): List<SharedPreference> =
        helper().listPreferences().map { it.toSharedPreference() }
}
