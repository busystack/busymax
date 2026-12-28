import 'dart:async';

import 'package:busymax/src/features/schedule/presentation/schedule_task_route_controller.dart';
import 'package:busymax/src/schedule/schedule_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const first = ScheduleTaskTarget(
    accountId: 'a',
    taskListId: 'list/1',
    taskId: 'x y',
  );
  const second = ScheduleTaskTarget(
    accountId: 'a',
    taskListId: 'list/1',
    taskId: 'second',
  );
  late ScheduleTaskRouteController route;
  late StreamController<ScheduleTaskTarget?> updates;
  late List<String> navigations;
  late Completer<bool> confirm;
  late Completer<void> dismissal;
  Completer<void>? cleanup;
  late int prompts;
  late int presentations;
  setUp(() {
    cleanup = null;
    prompts = 0;
    presentations = 0;
    updates = StreamController<ScheduleTaskTarget?>(
      sync: true,
      onCancel: () => cleanup?.future,
    );
    navigations = [];
    confirm = Completer<bool>();
    dismissal = Completer<void>();
    route = ScheduleTaskRouteController(
      watch: (_) => updates.stream,
      confirmDiscard: () {
        prompts++;
        return confirm.future;
      },
      navigate: navigations.add,
      present: () => presentations++,
      dismiss: () => dismissal.future,
      onChanged: () {},
    );
  });
  tearDown(() {
    route.dispose();
    if (cleanup?.isCompleted == false) cleanup!.complete();
    unawaited(updates.close());
  });

  test('a slow subscription cleanup cannot delay the discard prompt', () async {
    final pending = cleanup = Completer<void>();
    await route.follow(first, ready: Future.value());
    updates.add(first);
    route.dirty = true;
    final replacement = route.follow(second, ready: Future.value());
    await Future<void>.delayed(Duration.zero);

    expect(updates.hasListener, isFalse);
    expect(prompts, 1);
    expect(route.target, first);
    pending.complete();
    confirm.complete(false);
    await replacement;
    expect(route.dirty, isTrue);
    expect(navigations, ['/tasks/a/list%2F1/x%20y']);
  });

  test(
    'declining a replacement restores the escaped URL for the dirty task',
    () async {
      await route.open(first);
      route.dirty = true;
      final follow = route.follow(second, ready: Future.value());
      confirm.complete(false);
      await follow;
      expect(route.target, first);
      expect(route.dirty, isTrue);
      expect(navigations, ['/tasks/a/list%2F1/x%20y']);
    },
  );

  test(
    'a late frame cannot replace a newer route or keep an old subscription',
    () async {
      final frame = Completer<void>();
      final old = route.follow(first, ready: frame.future);
      await route.follow(second, ready: Future.value());
      frame.complete();
      await old;
      updates.add(first);
      expect(route.target, isNull);
      updates.add(second);
      expect(route.target, second);
      route.dispose();
      expect(updates.hasListener, isFalse);
    },
  );

  test(
    'reopening while closing suppresses the stale dismissal and URL change',
    () async {
      await route.follow(first, ready: Future.value());
      updates.add(first);
      final closing = route.close();
      await Future<void>.delayed(Duration.zero);
      await route.open(first);
      dismissal.complete();
      expect(await closing, isFalse);
      expect(route.target, first);
      expect(navigations, isEmpty);
    },
  );

  test('a task returning during automatic dismissal stays open', () async {
    await route.follow(first, ready: Future.value());
    updates.add(first);
    await Future<void>.delayed(Duration.zero);
    updates.add(null);
    await Future<void>.delayed(Duration.zero);
    updates.add(first);
    dismissal.complete();
    await Future<void>.delayed(Duration.zero);
    expect(presentations, 2);
    expect(route.target, first);
    expect(navigations, isEmpty);
  });

  test('availability cannot reverse an explicit close', () async {
    await route.follow(first, ready: Future.value());
    updates.add(first);
    final closing = route.close();
    await Future<void>.delayed(Duration.zero);
    updates.add(null);
    updates.add(first);
    dismissal.complete();
    expect(await closing, isTrue);
    expect(route.target, isNull);
    expect(navigations, ['/tasks/a/list%2F1']);
  });

  test('an explicit close wins when an absence is being confirmed', () async {
    await route.follow(first, ready: Future.value());
    updates.add(first);
    route.dirty = true;
    updates.add(null);
    final closing = route.close();
    expect(prompts, 1);
    confirm.complete(true);
    await Future<void>.delayed(Duration.zero);
    updates.add(first);
    dismissal.complete();
    expect(await closing, isTrue);
    expect(route.target, isNull);
    expect(navigations, ['/tasks/a/list%2F1']);
  });

  test('a new route supersedes an automatic dismissal', () async {
    await route.follow(first, ready: Future.value());
    updates.add(first);
    updates.add(null);
    await Future<void>.delayed(Duration.zero);
    final previous = updates;
    updates = StreamController<ScheduleTaskTarget?>(sync: true);
    final changing = route.follow(second, ready: Future.value());
    previous.add(first);
    await previous.close();
    dismissal.complete();
    await changing;
    updates.add(second);
    expect(route.target, second);
    expect(navigations, isEmpty);
  });

  test(
    'a stale missing row prompt cannot discard a task that returned',
    () async {
      await route.follow(first, ready: Future.value());
      updates.add(first);
      route.dirty = true;
      updates.add(null);
      expect(prompts, 1);
      updates.add(first);
      confirm.complete(true);
      dismissal.complete();
      await Future<void>.delayed(Duration.zero);
      expect(route.target, first);
      expect(route.dirty, isTrue);
      expect(navigations, isEmpty);
    },
  );
}
