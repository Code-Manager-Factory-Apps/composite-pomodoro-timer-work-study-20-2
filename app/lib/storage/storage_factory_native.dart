import 'dart:io';

import 'sqlite_storage_adapter.dart';
import 'tier1_storage_adapter.dart';

Future<Tier1StorageAdapter> createPlatformStorageAdapter({
  String? databasePath,
  String databaseName = 'composite_pomodoro.db',
}) async {
  final resolvedPath = databasePath ?? _defaultDatabasePath(databaseName);
  return SqliteStorageAdapter.open(databasePath: resolvedPath);
}

String _defaultDatabasePath(String databaseName) {
  final home =
      Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'] ??
      Directory.systemTemp.path;
  final sep = Platform.pathSeparator;
  return '$home$sep.composite_pomodoro_timer$sep$databaseName';
}
