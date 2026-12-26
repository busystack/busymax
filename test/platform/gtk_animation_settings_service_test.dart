import 'package:busymax/src/platform/gtk_animation_settings_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reads the initial GTK animation setting', () async {
    const channel = MethodChannel('busymax_test/gtk_animations');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getGtkAnimationsEnabled');
      return false;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    expect(
      await const GtkAnimationSettingsService(channel: channel)
          .getAnimationsEnabled(),
      isFalse,
    );
  });

  test('animation stream follows GTK setting changes', () async {
    const events = EventChannel('busymax_test/gtk_animation_events');
    MockStreamHandlerEventSink? sink;
    var cancelled = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onCancel: (_) => cancelled = true,
        onListen: (_, eventSink) {
          sink = eventSink;
          eventSink.success(true);
        },
      ),
    );
    addTearDown(() => messenger.setMockStreamHandler(events, null));

    final values = const GtkAnimationSettingsService(events: events)
        .watchAnimationsEnabled()
        .take(2)
        .toList();
    await pumpEventQueue();
    sink!.success(false);

    expect(await values, [isTrue, isFalse]);
    await pumpEventQueue();
    expect(cancelled, isTrue);
  });

  test('provider exposes the preloaded value before native events', () async {
    final container = ProviderContainer(
      overrides: [initialGtkAnimationsEnabledProvider.overrideWithValue(false)],
    );
    addTearDown(container.dispose);

    expect(await container.read(gtkAnimationsEnabledProvider.future), isFalse);
  });

  test('missing GTK integration falls back without disabling motion', () async {
    expect(
      await const GtkAnimationSettingsService(
        channel: MethodChannel('busymax_test/gtk_animations_missing'),
      ).getAnimationsEnabled(),
      isNull,
    );
  });
}
