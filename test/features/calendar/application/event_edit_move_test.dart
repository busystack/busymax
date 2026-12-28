import 'package:busymax/src/features/calendar/application/event_edit_move.dart';
import 'package:busymax/src/features/calendar/data/calendar_source.dart';
import 'package:busymax/src/features/calendar/domain/event_editor_draft.dart';
import 'package:busymax/src/features/calendar/domain/event_move_policy.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CalendarSourceEntity calendar(String account, String id) =>
      CalendarSourceEntity(
        id: id,
        accountId: account,
        provider: BusyProvider.google,
        providerCalendarId: id,
        summary: id,
        selected: true,
        hidden: false,
        readOnly: false,
        isDeleted: false,
      );
  final home = calendar('home', 'primary');
  final work = calendar('work', 'primary');
  final secondary = calendar('home', 'other');
  const original = EventEditorDraft(
    accountId: 'home',
    sourceId: 'primary',
    providerCalendarId: 'primary',
    eventId: 'event',
    title: 'Appointment',
    allDay: false,
  );

  test(
    'a calendar id shared by two accounts still requires copy and delete',
    () {
      final move = eventEditMove(
        initialDraft: original,
        draft: original.copyWith(accountId: work.accountId),
        sources: [work, home],
      )!;
      expect(move.source, same(home));
      expect(move.destination, same(work));
      expect(move.strategy, CalendarEventMoveStrategy.copyThenDelete);
    },
  );

  test('a move within one Google account uses the native operation', () {
    final move = eventEditMove(
      initialDraft: original,
      draft: original.copyWith(
        sourceId: secondary.id,
        providerCalendarId: secondary.providerCalendarId,
      ),
      sources: [home, secondary, work],
    )!;
    expect(move.strategy, CalendarEventMoveStrategy.googleNative);
  });

  test('new and unmoved events do not request a move', () {
    for (final initial in [null, original]) {
      expect(
        eventEditMove(
          initialDraft: initial,
          draft: original,
          sources: [home, work],
        ),
        isNull,
      );
    }
  });
}
