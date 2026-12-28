import 'dart:math';

import 'package:busymax/src/features/sync/pending_replay_retry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 25);
  Duration delay(int attempts, {Duration? retryAfter}) => nextReplayAttempt(
    nowUtc: now,
    attemptCount: attempts,
    random: Random(42),
    retryAfter: retryAfter,
  ).difference(now);

  test('retries back off and apply bounded jitter even for old operations', () {
    expect(delay(0).inMilliseconds, inInclusiveRange(1000, 1499));
    expect(delay(4).inMilliseconds, inInclusiveRange(16000, 23999));
    expect(delay(10000).inMilliseconds, inInclusiveRange(300000, 449999));
    expect(delay(10000), delay(9));
  });

  test('a server delay can extend but never shorten the local backoff', () {
    const hour = Duration(hours: 1);
    expect(delay(9, retryAfter: hour), hour);
    expect(delay(9, retryAfter: const Duration(seconds: 30)), delay(9));
  });
}
