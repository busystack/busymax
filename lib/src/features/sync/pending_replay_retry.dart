import 'dart:math';

bool isRetryableReplayStatus(int statusCode) =>
    statusCode == 429 || statusCode >= 500;

/// Exponential backoff with up to 50% jitter. Clamp before shifting so a
/// long-lived operation cannot overflow after repeated offline retries.
DateTime nextReplayAttempt({
  required DateTime nowUtc,
  required int attemptCount,
  required Random random,
  Duration? retryAfter,
}) {
  final seconds = min(1 << attemptCount.clamp(0, 9), 300);
  final delay = Duration(
    seconds: seconds,
    milliseconds: random.nextInt(seconds * 500),
  );
  return nowUtc.add(
    retryAfter != null && retryAfter > delay ? retryAfter : delay,
  );
}
