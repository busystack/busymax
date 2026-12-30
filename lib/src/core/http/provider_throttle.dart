import 'dart:convert';

enum GoogleLimit { rate, daily, operational }

GoogleLimit? googleLimit(int statusCode, String body) {
  if (statusCode != 403 && statusCode != 429) return null;
  final fallback = statusCode == 429 ? GoogleLimit.rate : null;
  try {
    final value = jsonDecode(body);
    if (value is! Map || value['error'] is! Map) return fallback;
    final details = value['error']['errors'];
    if (details is! List) return fallback;
    final reasons = details.whereType<Map>().map((e) => e['reason']).toSet();
    if (reasons.contains('dailyLimitExceeded')) return GoogleLimit.daily;
    if (reasons.contains('quotaExceeded')) return GoogleLimit.operational;
    if (reasons.contains('rateLimitExceeded') ||
        reasons.contains('userRateLimitExceeded')) {
      return GoogleLimit.rate;
    }
  } on FormatException {
    return fallback;
  }
  return fallback;
}

/// Conservative local delays. Google does not guarantee a reset at these times.
Duration? googleRetryDelay(GoogleLimit? limit, Duration? hint) {
  final minimum = switch (limit) {
    GoogleLimit.daily => const Duration(days: 1),
    GoogleLimit.operational => const Duration(hours: 1),
    _ => null,
  };
  return minimum != null && (hint == null || hint < minimum) ? minimum : hint;
}
