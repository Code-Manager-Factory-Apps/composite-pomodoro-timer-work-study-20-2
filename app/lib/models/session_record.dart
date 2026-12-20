import 'timer_kind.dart';

class SessionRecord {
  const SessionRecord({
    required this.id,
    required this.kind,
    required this.completedAtEpochMs,
    required this.durationSeconds,
  });

  final String id;
  final TimerKind kind;
  final int completedAtEpochMs;
  final int durationSeconds;

  Map<String, Object> toJson() => {
    'id': id,
    'kind': kind.name,
    'completedAtEpochMs': completedAtEpochMs,
    'durationSeconds': durationSeconds,
  };

  factory SessionRecord.fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('Invalid session object');
    }
    final map = Map<String, dynamic>.from(value);
    final id = map['id'];
    final completed = map['completedAtEpochMs'];
    final duration = map['durationSeconds'];
    if (id is! String || id.isEmpty || id.length > 200) {
      throw const FormatException('Invalid session id');
    }
    if (completed is! int || completed < 0) {
      throw const FormatException('Invalid completedAtEpochMs');
    }
    if (duration is! int || duration < 0 || duration > 86400) {
      throw const FormatException('Invalid durationSeconds');
    }
    return SessionRecord(
      id: id,
      kind: TimerKind.fromJson(map['kind']),
      completedAtEpochMs: completed,
      durationSeconds: duration,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SessionRecord &&
      id == other.id &&
      kind == other.kind &&
      completedAtEpochMs == other.completedAtEpochMs &&
      durationSeconds == other.durationSeconds;

  @override
  int get hashCode =>
      Object.hash(id, kind, completedAtEpochMs, durationSeconds);
}
