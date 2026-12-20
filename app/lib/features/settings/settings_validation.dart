import 'package:flutter/foundation.dart';

import '../../bootstrap/contracts.dart';

enum SettingsField {
  focusMinutes,
  shortBreakMinutes,
  longBreakMinutes,
  workTarget,
  studyTarget,
}

sealed class SettingsValidationResult {
  const SettingsValidationResult();
}

@immutable
class SettingsValidationSuccess extends SettingsValidationResult {
  const SettingsValidationSuccess(this.settings);

  final TimerSettings settings;
}

@immutable
class SettingsValidationFailure extends SettingsValidationResult {
  const SettingsValidationFailure(this.fieldErrors);

  final Map<SettingsField, String> fieldErrors;
}

/// Validates numeric settings inputs before persisting to [StorageAdapter].
abstract final class SettingsValidator {
  static const int minValue = 1;
  static const int maxValue = 240;

  static String? validateField(String raw, String label) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Enter a whole number from $minValue to $maxValue for $label.';
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < minValue || parsed > maxValue) {
      return 'Enter a whole number from $minValue to $maxValue for $label.';
    }
    return null;
  }

  static SettingsValidationResult validateAll({
    required String focus,
    required String shortBreak,
    required String longBreak,
    required String workTarget,
    required String studyTarget,
  }) {
    final errors = <SettingsField, String>{};
    final fields = [
      (SettingsField.focusMinutes, focus, 'Focus length'),
      (SettingsField.shortBreakMinutes, shortBreak, 'Short break'),
      (SettingsField.longBreakMinutes, longBreak, 'Long break'),
      (SettingsField.workTarget, workTarget, 'Work target'),
      (SettingsField.studyTarget, studyTarget, 'Study target'),
    ];

    final parsed = <SettingsField, int>{};
    for (final (field, raw, label) in fields) {
      final error = validateField(raw, label);
      if (error != null) {
        errors[field] = error;
      } else {
        parsed[field] = int.parse(raw.trim());
      }
    }

    if (errors.isNotEmpty) {
      return SettingsValidationFailure(Map.unmodifiable(errors));
    }

    return SettingsValidationSuccess(
      TimerSettings(
        focusMinutes: parsed[SettingsField.focusMinutes]!,
        shortBreakMinutes: parsed[SettingsField.shortBreakMinutes]!,
        longBreakMinutes: parsed[SettingsField.longBreakMinutes]!,
        workTarget: parsed[SettingsField.workTarget]!,
        studyTarget: parsed[SettingsField.studyTarget]!,
      ),
    );
  }
}
