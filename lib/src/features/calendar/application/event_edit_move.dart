import '../data/calendar_source.dart';
import '../domain/event_editor_draft.dart';
import '../domain/event_move_policy.dart';

bool matchesEventSource(CalendarSourceEntity source, EventEditorDraft draft) =>
    source.id == draft.sourceId && source.accountId == draft.accountId;

CalendarSourceEntity? eventEditorSource(
  EventEditorDraft draft,
  List<CalendarSourceEntity> sources,
) => sources.where((source) => matchesEventSource(source, draft)).firstOrNull;

/// Resolve the same source identities for all editors before deciding if a
/// move needs explicit copy-and-delete confirmation.
EventEditMove? eventEditMove({
  required EventEditorDraft? initialDraft,
  required EventEditorDraft draft,
  required List<CalendarSourceEntity> sources,
}) {
  if (initialDraft == null || initialDraft.eventId == null) return null;
  final source = eventEditorSource(initialDraft, sources);
  final destination = eventEditorSource(draft, sources);
  if (source == null || destination == null) return null;
  final strategy = calendarEventMoveStrategy(
    sourceAccountId: source.accountId,
    sourceId: source.id,
    sourceProviderCalendarId: source.providerCalendarId,
    sourceProvider: source.provider,
    sourceDavCollectionId: source.davCollectionId,
    sourceDavSchedulingPrincipal: source.davSchedulingPrincipal,
    destinationAccountId: destination.accountId,
    destinationId: destination.id,
    destinationProviderCalendarId: destination.providerCalendarId,
    destinationProvider: destination.provider,
    destinationDavCollectionId: destination.davCollectionId,
    destinationDavSchedulingPrincipal: destination.davSchedulingPrincipal,
    eventType: initialDraft.eventType,
    recurring: initialDraft.providerRecurringEventId != null,
    recurringScope: draft.recurringMutationScope,
  );
  if (strategy == CalendarEventMoveStrategy.none) return null;
  return EventEditMove(
    source: source,
    destination: destination,
    strategy: strategy,
  );
}

class EventEditMove {
  const EventEditMove({
    required this.source,
    required this.destination,
    required this.strategy,
  });

  final CalendarSourceEntity source;
  final CalendarSourceEntity destination;
  final CalendarEventMoveStrategy strategy;
}
