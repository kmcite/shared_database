# shared_database

One SQLite database on the device, shared across your Flutter apps on **Android** and **Windows**.

Add the package → call the API (e.g. `SharedDatabase.put`). The database opens on first use. No companion app, no host election, **no storage code or manifest edits in your app** — Android permissions live in `shared_database_android` and merge into your APK automatically.

**Checklist**

1. `shared_database` in `pubspec.yaml` (path or [GitHub](#1-dependency)).
2. `WidgetsFlutterBinding.ensureInitialized()` in `main()` (required for Flutter plugins).
3. `flutter run` — accept the Android storage prompt once if shown on the first API call.

### Upgrading from 1.x

**2.0** is a breaking Dart API release:

| 1.x | 2.0 |
|-----|-----|
| `await SharedDatabase.open()` then `SharedDatabase.instance.put(...)` | `await SharedDatabase.put(...)` (or `await SharedDatabase.open()` optional warm-up) |
| `db.getAll(...)` | `SharedDatabase.getAll(...)` |
| `SharedDatabase.openHost()` | removed — use `open()` or lazy init |

Native Pigeon contract and on-disk schema are unchanged.

---

## Add to any Flutter project

### Requirements

| Requirement | Value |
|-------------|--------|
| Flutter | **3.44+** |
| Dart | **^3.13.7** (or compatible) |
| Platforms | **Android**, **Windows** (full support) |

### 1. Dependency

**Local path** (monorepo / sibling folder):

```yaml
dependencies:
  shared_database:
    path: ../shared_database
```

**GitHub** (any Flutter project with Git installed):

```yaml
dependencies:
  shared_database:
    git:
      url: https://github.com/kmcite/shared_database.git
```

```bash
flutter pub get
```

`pub get` pulls the repo and resolves embedded platform packages (`shared_database_android`, `shared_database_windows`) from that checkout — no extra steps.

### 2. Initialize

```dart
import 'package:flutter/material.dart';
import 'package:shared_database/shared_database.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}
```

The first `SharedDatabase.*` call opens the native database and runs Android storage prep if needed. Optional warm-up in `main()`:

```dart
await SharedDatabase.open(); // same as waiting for the first put/get
```

```dart
import 'dart:convert';
import 'package:shared_database/shared_database.dart';

final id = await SharedDatabase.put(
  SharedRecord('orders', jsonEncode({'total': 99})),
);
```

### 3. Run

```bash
flutter run -d android
flutter run -d windows
```

Rebuild natively after plugin Kotlin/C++ changes (not hot reload only).

---

## Several apps, one database, concurrent access

Every app that should share data:

1. Depends on `shared_database`.
2. Uses `SharedDatabase` static methods (or optional `await SharedDatabase.open()` to warm up early).
3. Is installed on the **same device**.

There is **no** special host app and **no** “open app X first” rule. Uninstalling one app does **not** delete the database (it lives on shared storage / ProgramData, not inside a single app’s private data).

| Platform | Where the file lives | How apps share |
|----------|----------------------|----------------|
| **Android** | `…/Documents/dev.loner.shared_database/shared.db` on primary storage | Every app opens **the same path** with SQLite (WAL + `busy_timeout` for multi-process access). |
| **Windows** | `%ProgramData%\dev.loner.shared_database\shared.db` | Same file, all desktop processes. |

**Concurrency**

- SQLite **WAL** on Android and Windows.
- Android: `PRAGMA busy_timeout = 5000` so parallel writers wait instead of failing instantly.
- Dart: writes in a single app are serialized (`_invokeWrite`); reads can overlap.
- Across apps: multiple processes hit the same file — normal SQLite locking applies (many readers, writes serialized at the database).

**Host app: nothing extra**

| Skip in your app | Why |
|------------------|-----|
| Storage permissions in `AndroidManifest.xml` | Declared in **`shared_database_android`** and merged by Gradle |
| `permission_handler` / custom storage UI | Plugin runs `open()` (storage access + DB open) on the first call |
| ContentProvider wiring | Not used — direct file on shared storage |
| Companion / host APK | Any app with this dependency shares the same file |

### Android storage (all in the library)

| What | Where |
|------|--------|
| Manifest permissions | `shared_database_android/android/src/main/AndroidManifest.xml` (merged into host app) |
| Runtime prompts | `SharedDatabaseStorageAccess` + `SharedDatabasePlugin` (`ActivityAware`) |
| Trigger | First `SharedDatabase` API call while the app has a foreground `Activity` |

**Flow on the first API call** (including optional `SharedDatabase.open()`)

1. **Dart** — `open()` (storage access + database open in one call).
2. **Android ≤ 10** — system dialog for **Read/Write storage** if still needed.
3. **Android 11+** — if the shared Documents path is not usable yet, the plugin opens system **All files access** for your app (`MANAGE_EXTERNAL_STORAGE`); grant it once per app that uses this package.
4. **Direct file** — `Documents/dev.loner.shared_database/shared.db` (same path in Shop, Companion, or any other dependent).

Install every app that should share data on the **same device**. Each app must pass the prompt once; after that they all read/write the same file (SQLite WAL + `busy_timeout`).

**Play Store note:** “All files access” is a restricted permission for public store listings; fine for sideloaded or internal apps on your own devices.

---

## Data API (summary)

Document API built on two exported DTOs — **`SharedRecord`** (one document) and **`SharedCollection`** (collection metadata).

```dart
import 'dart:convert';
import 'package:shared_database/shared_database.dart';

// put — returns the record id (generated when id is null)
final id = await SharedDatabase.put(
  SharedRecord('orders', jsonEncode({'total': 99})),
);
// upsert: pass the same id again
await SharedDatabase.put(SharedRecord('orders', '{"total":120}', id));

// putMany — records may span collections; ids come back in order
await SharedDatabase.putMany([
  SharedRecord('orders', '{"total":10}'),
  SharedRecord('orders', '{"total":120}', id),
]);

// get / getAll — SharedRecord with metadata populated; decode dataJson yourself
final SharedRecord? order =
    await SharedDatabase.getById(SharedRecord.byId('orders', id));
final List<SharedRecord> rows =
    await SharedDatabase.getAll('orders', 50, 0);

await SharedDatabase.patch(SharedRecord('orders', '{"status":"paid"}', id));
await SharedDatabase.removeById(SharedRecord.byId('orders', id));

await SharedDatabase.setPreference(SharedPreference('theme', 'dark'));

// collections — created implicitly on first record access
final List<SharedCollection> all = await SharedDatabase.getCollections();
```

The record id lives on `SharedRecord.id` — it is not stored inside `dataJson`. On reads, `createdAt` / `updatedAt` / `createdBy` / `updatedBy` are populated. All DTOs have `copyWith`; use `SharedRecord.byId(collection, id)` for id-only operations like `getById`/`removeById`. See `lib/src/shared_database.dart` for preferences and collection management.

---

## Windows notes

- Enable desktop: `flutter config --enable-windows-desktop` if needed.
- Visual Studio with **C++ desktop workload**.
- First CMake configure may download SQLite (network once).
- If native plugin is not linked: `flutter clean` → `flutter pub get` → full rebuild.

---

## Troubleshooting

| Symptom | Action |
|---------|--------|
| `STORAGE_UNAVAILABLE` / `STORAGE_PERMISSION` (Android) | Run `open()` while the UI is visible (needs `Activity`). Accept storage / **All files access** when the plugin prompts — do not add permissions in the host app. Delete `Documents/dev.loner.shared_database` and retry if the file was left half-deleted. |
| `Native plugin not linked` | `flutter pub get`, clean rebuild. |
| Storage prompt never appears (Android) | First DB use should happen when an `Activity` is visible; call `await SharedDatabase.open()` from `main()` after the first frame if needed. |

---

## Architecture

- **Dart** — Pigeon `SharedDatabaseApi` (`pigeons/shared_database_api.dart`).
- **Android** — `SharedDatabasePathIo`, `SharedDatabaseStorageAccess`, `SharedDatabasePermissionCoordinator`, `SharedDatabasePaths` / `SharedDatabaseFiles` / `SharedDatabaseStore` / `SharedDatabaseHelper`.
- **Windows** — `DatabaseStore` under ProgramData.

Schema **v3**: `collections`, `records`, `preferences`.