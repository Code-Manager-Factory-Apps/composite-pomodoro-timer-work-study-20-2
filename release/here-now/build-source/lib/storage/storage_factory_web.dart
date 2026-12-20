import 'indexeddb_storage_adapter.dart';
import 'tier1_storage_adapter.dart';

Future<Tier1StorageAdapter> createPlatformStorageAdapter({
  String? databasePath,
  String databaseName = 'composite_pomodoro_db',
}) => IndexedDbStorageAdapter.open(databaseName: databaseName);
