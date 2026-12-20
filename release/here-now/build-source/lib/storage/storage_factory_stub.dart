import 'tier1_storage_adapter.dart';

Future<Tier1StorageAdapter> createPlatformStorageAdapter({
  String? databasePath,
  String databaseName = 'composite_pomodoro.db',
}) => throw UnsupportedError('Unsupported platform for Tier1StorageAdapter');
