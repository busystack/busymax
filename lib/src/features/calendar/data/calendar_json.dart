import 'dart:convert';

Map<String, Object?> calendarJsonMap(String? value) {
  if (value == null || value.isEmpty) return const {};
  try {
    final decoded = jsonDecode(value);
    return decoded is Map ? Map<String, Object?>.from(decoded) : const {};
  } on FormatException {
    return const {};
  }
}

Map<String, Object?> calendarJsonObject(Object? value) {
  return value is Map ? Map<String, Object?>.from(value) : const {};
}
