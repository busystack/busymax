import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../dav/dav_errors.dart';
import '../../dav/ical/ical_attachments.dart';
import '../../dav/ical/ical_recurrence.dart';
import '../../dav/ical/ical_document.dart';
import '../../dav/ical/ical_people.dart';
import '../../dav/storage/dav_collection_capabilities.dart';
import '../../l10n/l10n.dart';
import '../../l10n/time_format_scope.dart';
import '../../schedule/schedule_item.dart';
import '../journal_component.dart';
import '../journal_repository.dart';
import 'journal_controls.dart';

/// Effective journal content for the Schedule details presenters.
final class JournalItemDetails {
  const JournalItemDetails({
    this.component,
    this.snapshot,
    this.occurrence,
    this.pendingMessage,
    this.loadError,
    this.canEdit = false,
    this.canDelete = false,
    this.hasConflict = false,
  });

  final JournalComponent? component;
  final JournalSnapshot? snapshot;
  final IcalOccurrence? occurrence;
  final String? pendingMessage;
  final String? loadError;
  final bool canEdit;
  final bool canDelete;
  final bool hasConflict;

  bool get canExport => component != null && snapshot?.pendingRecovery == null;
  bool get canReview => snapshot != null && (!canEdit || hasConflict);

  String? get sourceName => snapshot?.collection.displayName;
  String? get title => occurrence?.summary ?? component?.title;
  String? get url => component?.component.firstProperty('URL')?.rawValue;
  IcalPeople? get people =>
      component == null ? null : IcalPeople.fromComponent(component!.component);

  Iterable<IcalProperty> get _descriptions {
    if (occurrence case final instance?) {
      for (final candidate in [
        instance.override,
        instance.inheritedOverride,
        instance.master,
      ]) {
        final values = candidate?.documentComponent.propertiesNamed(
          'DESCRIPTION',
        );
        if (values?.isNotEmpty == true) return values!;
      }
    }
    return component?.descriptions ?? const [];
  }

  List<String> get descriptions => [
    for (final property in _descriptions)
      if (property.decodedTextValue.trim().isNotEmpty)
        property.decodedTextValue,
  ];

  List<IcalAttachment>? get attachments {
    final properties = component?.component.propertiesNamed('ATTACH').toList();
    if (properties == null) return const [];
    return properties.length <= maximumIcalAttachments
        ? readIcalAttachmentProperties(properties)
        : null;
  }

  String? status(BuildContext context) {
    final l10n = context.l10n;
    final value = switch (component?.status?.toUpperCase()) {
      'DRAFT' => l10n.journalStatusDraft,
      'FINAL' => l10n.journalStatusFinal,
      'CANCELLED' => l10n.taskStatusCancelled,
      _ => null,
    };
    return value == null ? null : '${l10n.journalStatus}: $value';
  }

  Iterable<String> messages(BuildContext context) sync* {
    final l10n = context.l10n;
    if (loadError case final message?) yield message;
    if (snapshot?.pendingRecovery != null) {
      yield l10n.journalPendingRecovery;
    } else if (pendingMessage case final message?) {
      yield message.isEmpty ? l10n.pendingSync : message;
    }
    if (!canEdit &&
        component != null &&
        snapshot?.pendingRecovery == null &&
        !hasConflict) {
      yield canDelete
          ? l10n.journalEditingUnavailable
          : l10n.readOnlySharedCollection;
    }
  }

  static Future<JournalItemDetails> load(
    JournalRepository repository,
    JournalScheduleItem item,
    String unavailable,
  ) async {
    if (item.subscription case final entry?) {
      return JournalItemDetails(component: entry.journal);
    }
    final entry = item.entry;
    if (entry == null) return JournalItemDetails(loadError: unavailable);
    try {
      final snapshot = await repository.read(entry);
      final operation = await repository.watchPending(entry.davObjectId).first;
      final caps = collectionCapabilitiesFromStored(snapshot.collection);
      final unsent =
          operation?.operationType == 'dav.create' &&
          operation?.state == 'pending' &&
          operation?.attemptCount == 0;
      final hasConflict = operation?.state == 'conflict';
      final canMutate =
          !hasConflict &&
          snapshot.pendingRecovery == null &&
          (unsent || snapshot.collection.journalInventoryComplete);
      final occurrence =
          item.occurrence != null && snapshot.pendingRecovery == null
          ? snapshot.resolveOccurrence(item.occurrence!)
          : null;
      final component = occurrence?.effectiveComponent.documentComponent;
      return JournalItemDetails(
        component: component == null
            ? snapshot.component
            : JournalComponent(component),
        snapshot: snapshot,
        occurrence: occurrence,
        pendingMessage: operation == null
            ? null
            : operation.lastErrorMessage ?? '',
        canEdit: canMutate && caps.canAttemptUpdateJournal,
        canDelete: canMutate && caps.canAttemptDeleteJournal,
        hasConflict: hasConflict,
      );
    } on DavException catch (error) {
      return JournalItemDetails(loadError: error.safeMessage);
    } on Object {
      return JournalItemDetails(loadError: unavailable);
    }
  }
}

String journalItemDateLabel(BuildContext context, JournalScheduleItem item) {
  final start = item.start;
  if (start == null) return context.l10n.noDate;
  final date = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag())
      .format(start);
  return item.allDay
      ? '$date · ${context.l10n.allDay}'
      : formatClockDateTime(context, start, date);
}

/// Runs file and queue actions from any platform's Schedule details route.
final class JournalItemDetailsActions {
  const JournalItemDetailsActions(this.repository, this.item, this.files);

  final JournalRepository repository;
  final JournalScheduleItem item;
  final JournalFileActions files;

  Future<void> export() async {
    if (item.subscription case final entry?) {
      await files.export(entry.resource());
      return;
    }
    final snapshot = await repository.read(item.entry!);
    if (snapshot.pendingRecovery != null) {
      throw const DavException(
        kind: DavErrorKind.conflict,
        code: 'DavJournalRecoveryChanged',
        safeMessage:
            'Reopen this journal to review the current pending update.',
      );
    }
    await files.export(snapshot.effectiveRawIcs);
  }

  /// Returns true when the existing draft needs to be reviewed in the editor.
  Future<bool> delete(JournalSnapshot snapshot) =>
      repository.database.transaction(() async {
        if (await repository.readDraft('entry:${snapshot.entry.componentId}') !=
            null) {
          return true;
        }
        await repository.deleteResource(snapshot);
        return false;
      });
}
