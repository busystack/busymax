import 'dart:convert';

import '../../db/app_database.dart';

extension CalendarReplayOperation on PendingOp {
  String get calendarOperationType {
    final type = operationType;
    if (type != null && type.isNotEmpty) {
      return type;
    }
    if (entityType == 'event' || entityType == 'calendar') {
      return '$entityType.$operation';
    }
    return operation;
  }

  Map<String, Object?> get calendarRequest {
    return (jsonDecode(requestJson) as Map).cast<String, Object?>();
  }
}

String requireCalendarValue(String? value, String name) {
  if (value == null || value.isEmpty) {
    throw StateError('Missing $name for calendar pending operation.');
  }
  return value;
}

/// A terminal failure the coordinator records against the queued revision.
final class CalendarOperationRejected implements Exception {
  const CalendarOperationRejected(this.code, this.message);
  const CalendarOperationRejected.conflict(this.message) : code = 'conflict';

  final String code;
  final String message;
}
