import 'package:drift/drift.dart';

import '../dav/dav_errors.dart';
import '../dav/ical/ical_document.dart';
import '../dav/ical/ical_semantics.dart';
import '../db/app_database.dart';
import 'journal_component.dart';

final class JournalSubscriptionEntry {
  const JournalSubscriptionEntry(
    this.source,
    this.subscription,
    this.journal,
    this.recurrenceSet,
  );

  final CalendarSource source;
  final WebCalSubscription subscription;
  final JournalComponent journal;

  final IcalDocument recurrenceSet;

  String resource() => recurrenceSet.serialize();

  JournalSubscriptionEntry withJournal(JournalComponent component) =>
      JournalSubscriptionEntry(source, subscription, component, recurrenceSet);
}

/// Projects journal notes from the existing, sanitized WebCal snapshot. The
/// subscription fetch and its calendar-source visibility remain authoritative.
Future<List<JournalSubscriptionEntry>> listJournalSubscriptions(
  AppDatabase database, {
  Set<String>? sourceIds,
}) async {
  final subscriptions = database.webCalSubscriptions;
  final sources = database.calendarSources;
  final query = database.select(subscriptions).join([
    innerJoin(sources, sources.id.equalsExp(subscriptions.calendarSourceId)),
  ])..where(sources.selected & sources.hidden.not() & sources.isDeleted.not());
  if (sourceIds != null) query.where(sources.id.isIn(sourceIds));
  final entries = <JournalSubscriptionEntry>[];
  for (final row in await query.get()) {
    final subscription = row.readTable(subscriptions);
    final source = row.readTable(sources);
    IcalDocument document;
    try {
      document = IcalDocument.parse(subscription.snapshotIcsBody);
    } on DavException {
      continue;
    }
    final shared = <IcalNode>[];
    final groups = <String?, List<IcalComponent>>{};
    for (final node in document.root.children) {
      if (node is IcalProperty ||
          node is IcalComponent && node.name == 'VTIMEZONE') {
        shared.add(node);
      } else if (node is IcalComponent && node.name == 'VJOURNAL') {
        final uid = node.firstProperty('UID')?.rawValue;
        groups.putIfAbsent(uid, () => []).add(node);
      }
    }
    for (final components in groups.values) {
      final set = document.componentView([...shared, ...components]);
      for (final component in components) {
        if (_canRead(component)) {
          entries.add(
            JournalSubscriptionEntry(
              source,
              subscription,
              JournalComponent(component),
              set,
            ),
          );
        }
      }
    }
  }
  return entries;
}

bool _canRead(IcalComponent component) {
  try {
    parseIcalTemporal(component.firstProperty('DTSTART'));
    return true;
  } on DavException {
    return false;
  }
}
