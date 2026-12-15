#include "shared_database_windows_plugin.h"

#include <any>
#include <chrono>
#include <map>
#include <random>
#include <string>
#include <utility>
#include <vector>

#include "shared_database_helper.h"

namespace shared_database_windows {
namespace {

using shared_database_windows_pigeon::ErrorOr;
using shared_database_windows_pigeon::FlutterError;
using shared_database_windows_pigeon::SharedCollection;
using shared_database_windows_pigeon::SharedPreference;
using shared_database_windows_pigeon::SharedRecord;

SharedRecord ToSharedRecord(const RecordRow& row) {
  return SharedRecord(&row.id, row.collection, row.data, &row.created_at,
                      &row.updated_at, &row.created_by_package,
                      &row.updated_by_package);
}

flutter::EncodableList ToSharedRecordList(const std::vector<RecordRow>& rows) {
  flutter::EncodableList list;
  for (const auto& row : rows) {
    list.push_back(flutter::EncodableValue(
        flutter::CustomEncodableValue(ToSharedRecord(row))));
  }
  return list;
}

SharedCollection ToSharedCollection(const CollectionDetail& c) {
  return SharedCollection(c.name, c.created_at, c.created_by_package,
                          c.record_count);
}

SharedPreference ToSharedPreference(const PreferenceRow& row) {
  return SharedPreference(row.key, row.value, &row.updated_at,
                          &row.updated_by_package);
}

flutter::EncodableList ToSharedPreferenceList(
    const std::vector<PreferenceRow>& rows) {
  flutter::EncodableList list;
  for (const auto& row : rows) {
    list.push_back(flutter::EncodableValue(
        flutter::CustomEncodableValue(ToSharedPreference(row))));
  }
  return list;
}

std::string GenerateRecordId() {
  // The Dart layer always supplies an id; generate one defensively.
  static std::mt19937_64 rng(std::random_device{}());
  const auto nanos = std::chrono::duration_cast<std::chrono::nanoseconds>(
                         std::chrono::steady_clock::now().time_since_epoch())
                         .count();
  return "rec-" + std::to_string(nanos) + "-" + std::to_string(rng());
}

}  // namespace

void SharedDatabaseWindowsPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrarWindows *registrar) {
  auto plugin = std::make_unique<SharedDatabaseWindowsPlugin>();
  shared_database_windows_pigeon::SharedDatabaseApi::SetUp(
      registrar->messenger(), plugin.get());
  registrar->AddPlugin(std::move(plugin));
}

SharedDatabaseWindowsPlugin::SharedDatabaseWindowsPlugin() {}

SharedDatabaseWindowsPlugin::~SharedDatabaseWindowsPlugin() {}

void SharedDatabaseWindowsPlugin::Open(
    std::function<void(std::optional<FlutterError> reply)> result) {
  try {
    SharedDatabaseHelper::Instance().Initialize("dev.loner.shared_database",
                                         /*is_host=*/true, "");
    result(std::nullopt);
  } catch (const std::exception &e) {
    result(FlutterError("OPEN_FAILED", e.what()));
  }
}

ErrorOr<flutter::EncodableList> SharedDatabaseWindowsPlugin::GetCollections() {
  flutter::EncodableList list;
  for (const auto &c :
       SharedDatabaseHelper::Instance().ListCollectionsDetailed()) {
    list.push_back(flutter::EncodableValue(
        flutter::CustomEncodableValue(ToSharedCollection(c))));
  }
  return ErrorOr<flutter::EncodableList>(list);
}

std::optional<FlutterError> SharedDatabaseWindowsPlugin::RenameCollection(
    const std::string &from, const std::string &to) {
  SharedDatabaseHelper::Instance().RenameCollection(from, to);
  return std::nullopt;
}

std::optional<FlutterError> SharedDatabaseWindowsPlugin::RemoveCollection(
    const std::string &name) {
  SharedDatabaseHelper::Instance().DeleteCollection(name);
  return std::nullopt;
}

ErrorOr<std::string> SharedDatabaseWindowsPlugin::Put(
    const SharedRecord &record) {
  auto &store = SharedDatabaseHelper::Instance();
  const std::string *id = record.id();
  const std::string record_id =
      (id == nullptr || id->empty()) ? GenerateRecordId() : *id;
  return ErrorOr<std::string>(
      store.UpsertRecord(record.collection(), record_id, record.data_json()));
}

ErrorOr<flutter::EncodableList> SharedDatabaseWindowsPlugin::PutMany(
    const flutter::EncodableList &records) {
  std::vector<const SharedRecord *> parsed;
  parsed.reserve(records.size());
  for (const auto &item : records) {
    const auto *custom = std::get_if<flutter::CustomEncodableValue>(&item);
    if (custom == nullptr || custom->type() != typeid(SharedRecord)) {
      return ErrorOr<flutter::EncodableList>(
          FlutterError("BAD_ARGS", "Invalid record entry in putMany"));
    }
    parsed.push_back(&std::any_cast<const SharedRecord &>(*custom));
  }

  // One native transaction per collection; ids are returned in input order.
  std::map<std::string, std::vector<size_t>> by_collection;
  for (size_t i = 0; i < parsed.size(); ++i) {
    by_collection[parsed[i]->collection()].push_back(i);
  }

  std::vector<std::optional<std::string>> ids(records.size());
  auto &store = SharedDatabaseHelper::Instance();
  for (const auto &[collection, indices] : by_collection) {
    std::vector<std::pair<std::string, std::string>> items;
    items.reserve(indices.size());
    for (size_t i : indices) {
      const SharedRecord *record = parsed[i];
      const std::string *record_id = record->id();
      items.emplace_back(
          (record_id == nullptr || record_id->empty()) ? GenerateRecordId()
                                                      : *record_id,
          record->data_json());
    }
    const auto collection_ids = store.UpsertRecords(collection, items);
    for (size_t j = 0; j < indices.size(); ++j) {
      ids[indices[j]] = collection_ids[j];
    }
  }

  flutter::EncodableList out;
  out.reserve(ids.size());
  for (const auto &id : ids) {
    out.push_back(flutter::EncodableValue(id.value_or("")));
  }
  return ErrorOr<flutter::EncodableList>(out);
}

ErrorOr<std::string> SharedDatabaseWindowsPlugin::Patch(
    const SharedRecord &record) {
  const std::string *id = record.id();
  if (id == nullptr || id->empty()) {
    return ErrorOr<std::string>(
        FlutterError("MISSING_ID", "patch requires SharedRecord.id"));
  }
  try {
    return ErrorOr<std::string>(
        SharedDatabaseHelper::Instance().PatchRecord(record.collection(), *id,
                                                     record.data_json()));
  } catch (const std::exception &e) {
    return ErrorOr<std::string>(FlutterError("PATCH_FAILED", e.what()));
  }
}

ErrorOr<std::optional<SharedRecord>> SharedDatabaseWindowsPlugin::GetById(
    const std::string &collection, const std::string &id) {
  const auto row = SharedDatabaseHelper::Instance().GetRecord(collection, id);
  if (!row.has_value()) {
    return ErrorOr<std::optional<SharedRecord>>(std::nullopt);
  }
  return ErrorOr<std::optional<SharedRecord>>(ToSharedRecord(*row));
}

ErrorOr<flutter::EncodableList> SharedDatabaseWindowsPlugin::GetAll(
    const std::string &collection, const int64_t *limit,
    const int64_t *offset) {
  return ErrorOr<flutter::EncodableList>(ToSharedRecordList(
      SharedDatabaseHelper::Instance().GetRecords(
          collection, limit != nullptr ? std::optional<int64_t>(*limit)
                                       : std::nullopt,
          offset != nullptr ? std::optional<int64_t>(*offset)
                            : std::nullopt)));
}

std::optional<FlutterError> SharedDatabaseWindowsPlugin::RemoveById(
    const std::string &collection, const std::string &id) {
  SharedDatabaseHelper::Instance().DeleteRecord(collection, id);
  return std::nullopt;
}

std::optional<FlutterError> SharedDatabaseWindowsPlugin::RemoveAll(
    const std::string &collection) {
  SharedDatabaseHelper::Instance().DeleteAllRecords(collection);
  return std::nullopt;
}

ErrorOr<std::optional<SharedPreference>>
SharedDatabaseWindowsPlugin::GetPreference(const std::string &key) {
  const auto row = SharedDatabaseHelper::Instance().GetPreference(key);
  if (!row.has_value()) {
    return ErrorOr<std::optional<SharedPreference>>(std::nullopt);
  }
  return ErrorOr<std::optional<SharedPreference>>(ToSharedPreference(*row));
}

std::optional<FlutterError> SharedDatabaseWindowsPlugin::SetPreference(
    const SharedPreference &preference) {
  SharedDatabaseHelper::Instance().SetPreference(preference.key(),
                                                 preference.value());
  return std::nullopt;
}

std::optional<FlutterError> SharedDatabaseWindowsPlugin::RemovePreference(
    const std::string &key) {
  SharedDatabaseHelper::Instance().RemovePreference(key);
  return std::nullopt;
}

ErrorOr<flutter::EncodableList> SharedDatabaseWindowsPlugin::GetPreferences() {
  return ErrorOr<flutter::EncodableList>(ToSharedPreferenceList(
      SharedDatabaseHelper::Instance().ListPreferences()));
}

}  // namespace shared_database_windows
