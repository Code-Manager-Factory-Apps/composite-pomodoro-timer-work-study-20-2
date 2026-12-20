import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

// SQLite result codes
const int _sqliteOk = 0;
const int _sqliteRow = 100;
const int _sqliteDone = 101;
const int _sqliteNull = 5;

// SQLite open flags
const int _sqliteOpenReadWrite = 0x00000002;
const int _sqliteOpenCreate = 0x00000004;
const int _sqliteOpenFullMutex = 0x00010000;

typedef _SqliteMallocNative = Pointer<Void> Function(Int32);
typedef _SqliteMallocDart = Pointer<Void> Function(int);

typedef _SqliteFreeNative = Void Function(Pointer<Void>);
typedef _SqliteFreeDart = void Function(Pointer<Void>);

typedef _SqliteOpenV2Native =
    Int32 Function(
      Pointer<Uint8> filename,
      Pointer<Pointer<Void>> ppDb,
      Int32 flags,
      Pointer<Uint8> zVfs,
    );
typedef _SqliteOpenV2Dart =
    int Function(
      Pointer<Uint8> filename,
      Pointer<Pointer<Void>> ppDb,
      int flags,
      Pointer<Uint8> zVfs,
    );

typedef _SqliteCloseV2Native = Int32 Function(Pointer<Void> db);
typedef _SqliteCloseV2Dart = int Function(Pointer<Void> db);

typedef _SqliteErrmsgNative = Pointer<Uint8> Function(Pointer<Void> db);
typedef _SqliteErrmsgDart = Pointer<Uint8> Function(Pointer<Void> db);

typedef _SqliteChangesNative = Int32 Function(Pointer<Void> db);
typedef _SqliteChangesDart = int Function(Pointer<Void> db);

typedef _SqlitePrepareV2Native =
    Int32 Function(
      Pointer<Void> db,
      Pointer<Uint8> zSql,
      Int32 nByte,
      Pointer<Pointer<Void>> ppStmt,
      Pointer<Pointer<Uint8>> pzTail,
    );
typedef _SqlitePrepareV2Dart =
    int Function(
      Pointer<Void> db,
      Pointer<Uint8> zSql,
      int nByte,
      Pointer<Pointer<Void>> ppStmt,
      Pointer<Pointer<Uint8>> pzTail,
    );

typedef _SqliteStepNative = Int32 Function(Pointer<Void> stmt);
typedef _SqliteStepDart = int Function(Pointer<Void> stmt);

typedef _SqliteFinalizeNative = Int32 Function(Pointer<Void> stmt);
typedef _SqliteFinalizeDart = int Function(Pointer<Void> stmt);

typedef _SqliteBindNullNative = Int32 Function(Pointer<Void> stmt, Int32 idx);
typedef _SqliteBindNullDart = int Function(Pointer<Void> stmt, int idx);

typedef _SqliteBindInt64Native =
    Int32 Function(Pointer<Void> stmt, Int32 idx, Int64 value);
typedef _SqliteBindInt64Dart =
    int Function(Pointer<Void> stmt, int idx, int value);

typedef _SqliteBindTextNative =
    Int32 Function(
      Pointer<Void> stmt,
      Int32 idx,
      Pointer<Uint8> value,
      Int32 nBytes,
      Pointer<Void> destructor,
    );
typedef _SqliteBindTextDart =
    int Function(
      Pointer<Void> stmt,
      int idx,
      Pointer<Uint8> value,
      int nBytes,
      Pointer<Void> destructor,
    );

typedef _SqliteColumnCountNative = Int32 Function(Pointer<Void> stmt);
typedef _SqliteColumnCountDart = int Function(Pointer<Void> stmt);

typedef _SqliteColumnTypeNative = Int32 Function(Pointer<Void> stmt, Int32 col);
typedef _SqliteColumnTypeDart = int Function(Pointer<Void> stmt, int col);

typedef _SqliteColumnInt64Native =
    Int64 Function(Pointer<Void> stmt, Int32 col);
typedef _SqliteColumnInt64Dart = int Function(Pointer<Void> stmt, int col);

typedef _SqliteColumnTextNative =
    Pointer<Uint8> Function(Pointer<Void> stmt, Int32 col);
typedef _SqliteColumnTextDart =
    Pointer<Uint8> Function(Pointer<Void> stmt, int col);

typedef _SqliteColumnBytesNative =
    Int32 Function(Pointer<Void> stmt, Int32 col);
typedef _SqliteColumnBytesDart = int Function(Pointer<Void> stmt, int col);

typedef _SqliteColumnNameNative =
    Pointer<Uint8> Function(Pointer<Void> stmt, Int32 col);
typedef _SqliteColumnNameDart =
    Pointer<Uint8> Function(Pointer<Void> stmt, int col);

class SqliteException implements Exception {
  SqliteException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() =>
      code == null ? 'SqliteException: $message' : 'SqliteException($code): $message';
}

/// Minimal, parameterized-only `dart:ffi` wrapper around `libsqlite3`.
class SqliteDatabase {
  SqliteDatabase._(this._bindings, this._db);

  final _SqliteBindings _bindings;
  final Pointer<Void> _db;
  bool _closed = false;
  int _transactionDepth = 0;

  /// Opens (or creates) a SQLite database at [path] (`:memory:` supported).
  factory SqliteDatabase.open(String path) {
    final bindings = _SqliteBindings.load();
    final ppDb = bindings.malloc(sizeOf<Pointer<Void>>()).cast<Pointer<Void>>();
    final pathPtr = _allocUtf8(bindings, path);
    try {
      final rc = bindings.openV2(
        pathPtr,
        ppDb,
        _sqliteOpenReadWrite | _sqliteOpenCreate | _sqliteOpenFullMutex,
        nullptr,
      );
      final db = ppDb.value;
      if (rc != _sqliteOk || db == nullptr) {
        final msg = db != nullptr
            ? _readCString(bindings.errmsg(db))
            : 'Failed to open SQLite database at $path';
        if (db != nullptr) {
          bindings.closeV2(db);
        }
        throw SqliteException(msg, code: rc);
      }
      final database = SqliteDatabase._(bindings, db);
      database.execute('PRAGMA busy_timeout = 5000;');
      if (path != ':memory:') {
        database.execute('PRAGMA journal_mode = WAL;');
      }
      database.execute('PRAGMA synchronous = NORMAL;');
      database.execute('PRAGMA foreign_keys = ON;');
      return database;
    } finally {
      bindings.free(pathPtr.cast());
      bindings.free(ppDb.cast());
    }
  }

  /// Executes a static SQL statement with no bound parameters (e.g. DDL).
  void execute(String sql) {
    _ensureOpen();
    query(sql);
  }

  /// Executes a parameterized SQL statement and returns any resulting rows.
  List<Map<String, Object?>> query(
    String sql, [
    List<Object?> params = const [],
  ]) {
    _ensureOpen();
    final sqlBytes = utf8.encode(sql);
    final sqlPtr = _allocBytes(_bindings, sqlBytes);
    final ppStmt = _bindings
        .malloc(sizeOf<Pointer<Void>>())
        .cast<Pointer<Void>>();
    final allocations = <Pointer<Void>>[sqlPtr.cast(), ppStmt.cast()];

    Pointer<Void> stmt = nullptr;
    try {
      final prepRc = _bindings.prepareV2(
        _db,
        sqlPtr,
        sqlBytes.length,
        ppStmt,
        nullptr,
      );
      stmt = ppStmt.value;
      if (prepRc != _sqliteOk) {
        throw SqliteException(
          _readCString(_bindings.errmsg(_db)),
          code: prepRc,
        );
      }

      for (var i = 0; i < params.length; i++) {
        final param = params[i];
        final bindIdx = i + 1;
        final int rc;
        if (param == null) {
          rc = _bindings.bindNull(stmt, bindIdx);
        } else if (param is int) {
          rc = _bindings.bindInt64(stmt, bindIdx, param);
        } else if (param is bool) {
          rc = _bindings.bindInt64(stmt, bindIdx, param ? 1 : 0);
        } else if (param is String) {
          final bytes = utf8.encode(param);
          final ptr = _allocBytes(_bindings, bytes);
          allocations.add(ptr.cast());
          rc = _bindings.bindText(stmt, bindIdx, ptr, bytes.length, nullptr);
        } else {
          throw ArgumentError(
            'Unsupported SQLite parameter type: ${param.runtimeType}',
          );
        }
        if (rc != _sqliteOk) {
          throw SqliteException(
            _readCString(_bindings.errmsg(_db)),
            code: rc,
          );
        }
      }

      final colCount = _bindings.columnCount(stmt);
      final colNames = [
        for (var c = 0; c < colCount; c++)
          _readCString(_bindings.columnName(stmt, c)),
      ];

      final rows = <Map<String, Object?>>[];
      while (true) {
        final stepRc = _bindings.step(stmt);
        if (stepRc == _sqliteDone) {
          break;
        }
        if (stepRc != _sqliteRow) {
          throw SqliteException(
            _readCString(_bindings.errmsg(_db)),
            code: stepRc,
          );
        }
        final row = <String, Object?>{};
        for (var c = 0; c < colCount; c++) {
          final colType = _bindings.columnType(stmt, c);
          if (colType == _sqliteNull) {
            row[colNames[c]] = null;
          } else if (colType == 1 /* SQLITE_INTEGER */ ) {
            row[colNames[c]] = _bindings.columnInt64(stmt, c);
          } else {
            final textPtr = _bindings.columnText(stmt, c);
            final byteLen = _bindings.columnBytes(stmt, c);
            row[colNames[c]] = textPtr == nullptr || byteLen == 0
                ? ''
                : utf8.decode(textPtr.asTypedList(byteLen));
          }
        }
        rows.add(row);
      }
      return rows;
    } finally {
      if (stmt != nullptr) {
        _bindings.finalize(stmt);
      }
      for (final ptr in allocations) {
        _bindings.free(ptr);
      }
    }
  }

  /// Number of rows modified by the most recent `INSERT`, `UPDATE`, or `DELETE`.
  int get changes {
    _ensureOpen();
    return _bindings.changes(_db);
  }

  /// Runs [action] inside an immediate SQLite transaction, rolling back on
  /// any thrown error.
  T inTransaction<T>(T Function() action) {
    _ensureOpen();
    final isOutermost = _transactionDepth == 0;
    if (isOutermost) {
      execute('BEGIN IMMEDIATE;');
    }
    _transactionDepth++;
    try {
      final result = action();
      _transactionDepth--;
      if (isOutermost) {
        execute('COMMIT;');
      }
      return result;
    } catch (_) {
      _transactionDepth--;
      if (isOutermost) {
        try {
          execute('ROLLBACK;');
        } catch (_) {
          // Preserve original exception.
        }
      }
      rethrow;
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _bindings.closeV2(_db);
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('SqliteDatabase is closed');
    }
  }
}

Pointer<Uint8> _allocUtf8(_SqliteBindings bindings, String value) {
  final bytes = utf8.encode(value);
  final ptr = bindings.malloc(bytes.length + 1).cast<Uint8>();
  final list = ptr.asTypedList(bytes.length + 1);
  list.setAll(0, bytes);
  list[bytes.length] = 0;
  return ptr;
}

Pointer<Uint8> _allocBytes(_SqliteBindings bindings, List<int> bytes) {
  final ptr = bindings.malloc(bytes.isEmpty ? 1 : bytes.length).cast<Uint8>();
  if (bytes.isNotEmpty) {
    ptr.asTypedList(bytes.length).setAll(0, bytes);
  } else {
    ptr[0] = 0;
  }
  return ptr;
}

String _readCString(Pointer<Uint8> ptr) {
  if (ptr == nullptr) return '';
  var len = 0;
  while (ptr[len] != 0) {
    len++;
  }
  return len == 0 ? '' : utf8.decode(ptr.asTypedList(len));
}

class _SqliteBindings {
  _SqliteBindings._(DynamicLibrary lib)
    : malloc = lib.lookupFunction<_SqliteMallocNative, _SqliteMallocDart>(
        'sqlite3_malloc',
      ),
      free = lib.lookupFunction<_SqliteFreeNative, _SqliteFreeDart>(
        'sqlite3_free',
      ),
      openV2 = lib.lookupFunction<_SqliteOpenV2Native, _SqliteOpenV2Dart>(
        'sqlite3_open_v2',
      ),
      closeV2 = lib.lookupFunction<_SqliteCloseV2Native, _SqliteCloseV2Dart>(
        'sqlite3_close_v2',
      ),
      errmsg = lib.lookupFunction<_SqliteErrmsgNative, _SqliteErrmsgDart>(
        'sqlite3_errmsg',
      ),
      changes = lib.lookupFunction<_SqliteChangesNative, _SqliteChangesDart>(
        'sqlite3_changes',
      ),
      prepareV2 = lib.lookupFunction<_SqlitePrepareV2Native, _SqlitePrepareV2Dart>(
        'sqlite3_prepare_v2',
      ),
      step = lib.lookupFunction<_SqliteStepNative, _SqliteStepDart>(
        'sqlite3_step',
      ),
      finalize = lib.lookupFunction<_SqliteFinalizeNative, _SqliteFinalizeDart>(
        'sqlite3_finalize',
      ),
      bindNull = lib.lookupFunction<_SqliteBindNullNative, _SqliteBindNullDart>(
        'sqlite3_bind_null',
      ),
      bindInt64 = lib.lookupFunction<_SqliteBindInt64Native, _SqliteBindInt64Dart>(
        'sqlite3_bind_int64',
      ),
      bindText = lib.lookupFunction<_SqliteBindTextNative, _SqliteBindTextDart>(
        'sqlite3_bind_text',
      ),
      columnCount = lib
          .lookupFunction<_SqliteColumnCountNative, _SqliteColumnCountDart>(
            'sqlite3_column_count',
          ),
      columnType = lib
          .lookupFunction<_SqliteColumnTypeNative, _SqliteColumnTypeDart>(
            'sqlite3_column_type',
          ),
      columnInt64 = lib
          .lookupFunction<_SqliteColumnInt64Native, _SqliteColumnInt64Dart>(
            'sqlite3_column_int64',
          ),
      columnText = lib
          .lookupFunction<_SqliteColumnTextNative, _SqliteColumnTextDart>(
            'sqlite3_column_text',
          ),
      columnBytes = lib
          .lookupFunction<_SqliteColumnBytesNative, _SqliteColumnBytesDart>(
            'sqlite3_column_bytes',
          ),
      columnName = lib
          .lookupFunction<_SqliteColumnNameNative, _SqliteColumnNameDart>(
            'sqlite3_column_name',
          );

  static _SqliteBindings? _cached;

  factory _SqliteBindings.load() => _cached ??= _SqliteBindings._(_openLibrary());

  static DynamicLibrary _openLibrary() {
    if (Platform.isLinux) {
      for (final name in const ['libsqlite3.so.0', 'libsqlite3.so']) {
        try {
          return DynamicLibrary.open(name);
        } on ArgumentError {
          // Try next candidate.
        }
      }
    } else if (Platform.isAndroid) {
      return DynamicLibrary.open('libsqlite3.so');
    } else if (Platform.isMacOS || Platform.isIOS) {
      for (final name in const [
        '/usr/lib/libsqlite3.dylib',
        'libsqlite3.dylib',
      ]) {
        try {
          return DynamicLibrary.open(name);
        } on ArgumentError {
          // Try next candidate.
        }
      }
      return DynamicLibrary.process();
    } else if (Platform.isWindows) {
      return DynamicLibrary.open('sqlite3.dll');
    }
    throw UnsupportedError('SQLite FFI is not supported on this platform');
  }

  final _SqliteMallocDart malloc;
  final _SqliteFreeDart free;
  final _SqliteOpenV2Dart openV2;
  final _SqliteCloseV2Dart closeV2;
  final _SqliteErrmsgDart errmsg;
  final _SqliteChangesDart changes;
  final _SqlitePrepareV2Dart prepareV2;
  final _SqliteStepDart step;
  final _SqliteFinalizeDart finalize;
  final _SqliteBindNullDart bindNull;
  final _SqliteBindInt64Dart bindInt64;
  final _SqliteBindTextDart bindText;
  final _SqliteColumnCountDart columnCount;
  final _SqliteColumnTypeDart columnType;
  final _SqliteColumnInt64Dart columnInt64;
  final _SqliteColumnTextDart columnText;
  final _SqliteColumnBytesDart columnBytes;
  final _SqliteColumnNameDart columnName;
}
