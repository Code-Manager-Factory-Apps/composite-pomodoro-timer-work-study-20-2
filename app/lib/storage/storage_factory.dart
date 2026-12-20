import 'portable_data.dart';
import 'portable_file_port_stub.dart'
    if (dart.library.io) 'portable_file_port_native.dart'
    if (dart.library.js_interop) 'portable_file_port_web.dart';
import 'storage_factory_stub.dart'
    if (dart.library.io) 'storage_factory_native.dart'
    if (dart.library.js_interop) 'storage_factory_web.dart';
import 'tier1_storage_adapter.dart';

/// Creates the platform-appropriate [Tier1StorageAdapter]:
/// - SQLite on native platforms (Android, iOS, Linux, macOS, Windows)
/// - IndexedDB in the browser
Future<Tier1StorageAdapter> createLocalStorageAdapter({
  String? databasePath,
  String databaseName = 'composite_pomodoro.db',
}) => createPlatformStorageAdapter(
  databasePath: databasePath,
  databaseName: databaseName,
);

/// Creates the platform-appropriate [PortableFilePort] for OS share-sheet /
/// file-picker on native platforms or Blob download / file input in browsers.
PortableFilePort createPortableFilePort() => createPlatformPortableFilePort();
