#ifndef FLUTTER_PLUGIN_SHARED_DATABASE_WINDOWS_PLUGIN_H_
#define FLUTTER_PLUGIN_SHARED_DATABASE_WINDOWS_PLUGIN_H_

#include <flutter/plugin_registrar_windows.h>

#include <memory>

#include "shared_database_api.g.h"

namespace shared_database_windows {

class SharedDatabaseWindowsPlugin final
    : public flutter::Plugin,
      public shared_database_windows_pigeon::SharedDatabaseApi {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows *registrar);

  SharedDatabaseWindowsPlugin();

  virtual ~SharedDatabaseWindowsPlugin();

  SharedDatabaseWindowsPlugin(const SharedDatabaseWindowsPlugin &) = delete;
  SharedDatabaseWindowsPlugin &operator=(const SharedDatabaseWindowsPlugin &) =
      delete;

  // — shared_database_windows_pigeon::SharedDatabaseApi —

  void Open(std::function<void(std::optional<shared_database_windows_pigeon::FlutterError> reply)> result) override;
  shared_database_windows_pigeon::ErrorOr<flutter::EncodableList>
  GetCollections() override;
  std::optional<shared_database_windows_pigeon::FlutterError> RenameCollection(
      const std::string &from, const std::string &to) override;
  std::optional<shared_database_windows_pigeon::FlutterError> RemoveCollection(
      const std::string &name) override;
  shared_database_windows_pigeon::ErrorOr<std::string> Put(
      const shared_database_windows_pigeon::SharedRecord &record) override;
  shared_database_windows_pigeon::ErrorOr<flutter::EncodableList> PutMany(
      const flutter::EncodableList &records) override;
  shared_database_windows_pigeon::ErrorOr<std::string> Patch(
      const shared_database_windows_pigeon::SharedRecord &record) override;
  shared_database_windows_pigeon::ErrorOr<
      std::optional<shared_database_windows_pigeon::SharedRecord>>
  GetById(const std::string &collection, const std::string &id) override;
  shared_database_windows_pigeon::ErrorOr<flutter::EncodableList> GetAll(
      const std::string &collection, const int64_t *limit,
      const int64_t *offset) override;
  std::optional<shared_database_windows_pigeon::FlutterError> RemoveById(
      const std::string &collection, const std::string &id) override;
  std::optional<shared_database_windows_pigeon::FlutterError> RemoveAll(
      const std::string &collection) override;
  shared_database_windows_pigeon::ErrorOr<
      std::optional<shared_database_windows_pigeon::SharedPreference>>
  GetPreference(const std::string &key) override;
  std::optional<shared_database_windows_pigeon::FlutterError> SetPreference(
      const shared_database_windows_pigeon::SharedPreference &preference)
      override;
  std::optional<shared_database_windows_pigeon::FlutterError> RemovePreference(
      const std::string &key) override;
  shared_database_windows_pigeon::ErrorOr<flutter::EncodableList>
  GetPreferences() override;

 private:
  // Every caller may create the shared store, so the plugin always
  // initializes the store in "host" mode internally.
};

}  // namespace shared_database_windows

#endif  // FLUTTER_PLUGIN_SHARED_DATABASE_WINDOWS_PLUGIN_H_
