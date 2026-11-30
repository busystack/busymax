import '../dav_errors.dart';
import '../ical/ical_attachments.dart';
import '../ical/ical_document.dart';
import '../ical/ical_semantics.dart';
import 'dav_mutation_patch.dart';

enum DavConflictOutcome { remoteUnchanged, autoMerged, conflict }

final class DavConflictAnalysis {
  const DavConflictAnalysis({
    required this.outcome,
    required this.localChangedProperties,
    required this.remoteChangedProperties,
    required this.mergedRawIcs,
    required this.conflictCode,
    this.rebasedPatch,
  });

  final DavConflictOutcome outcome;
  final Set<String> localChangedProperties;
  final Set<String> remoteChangedProperties;
  final String? mergedRawIcs;
  final String? conflictCode;
  final DavMutationPatch? rebasedPatch;

  bool get canRetryWithRemoteEtag =>
      outcome == DavConflictOutcome.remoteUnchanged ||
      outcome == DavConflictOutcome.autoMerged;
}

final class DavConflictAnalyzer {
  const DavConflictAnalyzer();

  DavConflictAnalysis analyzeUpdate({
    required String baselineRawIcs,
    required String currentRemoteRawIcs,
    required DavMutationPatch localPatch,
    required DateTime nowUtc,
  }) {
    final baseline = IcalSemanticDocument.parse(baselineRawIcs);
    final current = IcalSemanticDocument.parse(currentRemoteRawIcs);
    final localChanges = localPatch.changedProperties;
    {
      final before = _findTarget(baseline, localPatch.target);
      final after = _findTarget(current, localPatch.target);
      if (before != null && after != null) {
        final reordered = <String>{
          for (final operation in localPatch.operations)
            if (operation.type == DavPatchOperationType.replaceRepeatedRaw &&
                (operation.propertyName == 'ATTACH'
                    ? baseline.semanticHash == current.semanticHash
                    : localPatch.target.componentType == 'VJOURNAL') &&
                !_samePropertyOrder(
                  before.documentComponent,
                  after.documentComponent,
                  operation.propertyName,
                ))
              operation.propertyName,
        };
        if (reordered.isNotEmpty) {
          return _conflict(
            localChanges,
            reordered,
            'DavConflictOverlappingProperties',
          );
        }
      }
    }
    if (baseline.semanticHash == current.semanticHash) {
      return DavConflictAnalysis(
        outcome: DavConflictOutcome.remoteUnchanged,
        localChangedProperties: Set.unmodifiable(localChanges),
        remoteChangedProperties: const {},
        mergedRawIcs: localPatch.applyTo(currentRemoteRawIcs, nowUtc: nowUtc),
        conflictCode: null,
      );
    }

    final baselineKeys = _componentKeys(baseline);
    final currentKeys = _componentKeys(current);
    if (!_sameSet(baselineKeys, currentKeys)) {
      return _conflict(localChanges, const {
        'RECURRENCE-SET',
      }, 'DavConflictRecurrenceSetChanged');
    }
    // Adding or deleting a component changes the resource/recurrence set as a
    // whole. It is safe only when the remote resource is byte-semantically at
    // the baseline (handled above); any concurrent semantic edit is manual.
    if (localChanges.contains('COMPONENT-SET')) {
      return _conflict(localChanges, const {
        'RESOURCE',
      }, 'DavConflictBroadRecurrenceChange');
    }
    final baselineTarget = _requireTarget(baseline, localPatch.target);
    final currentTarget = _requireTarget(current, localPatch.target);
    final remoteChanges = changedIcalProperties(
      baselineTarget.documentComponent,
      currentTarget.documentComponent,
    );
    String nested(IcalSemanticComponent component, bool participants) =>
        component.documentComponent.components
            .where((child) => (child.name == 'PARTICIPANT') == participants)
            .map(semanticComponentHash)
            .join('\n');
    if (nested(baselineTarget, false) != nested(currentTarget, false)) {
      remoteChanges.add('VALARM');
    }
    if (nested(baselineTarget, true) != nested(currentTarget, true)) {
      remoteChanges.add('PARTICIPANT');
    }
    if (_timeZoneHash(baseline) != _timeZoneHash(current)) {
      remoteChanges.add('VTIMEZONE');
    }
    final broadRemote = remoteChanges.any(
      const {
        'UID',
        'DTSTART',
        'RRULE',
        'RDATE',
        'EXDATE',
        'RECURRENCE-ID',
        'RECURRENCE-SET',
        'VTIMEZONE',
      }.contains,
    );
    final overlap = localChanges.intersection(remoteChanges);
    final broadChange =
        (localPatch.isBroadRecurrenceMutation && remoteChanges.isNotEmpty) ||
        (broadRemote && localChanges.isNotEmpty);
    final rebased =
        !broadChange && overlap.length == 1 && overlap.contains('ATTACH')
        ? _rebaseAttachments(
            baselineTarget.documentComponent,
            currentTarget.documentComponent,
            localPatch,
            preferLocal: false,
          )
        : null;
    if ((overlap.isNotEmpty && rebased == null) || broadChange) {
      return _conflict(
        localChanges,
        remoteChanges,
        overlap.isNotEmpty
            ? 'DavConflictOverlappingProperties'
            : 'DavConflictBroadRecurrenceChange',
      );
    }
    final merged = (rebased ?? localPatch).applyTo(
      currentRemoteRawIcs,
      nowUtc: nowUtc,
    );
    return DavConflictAnalysis(
      outcome: DavConflictOutcome.autoMerged,
      localChangedProperties: Set.unmodifiable(localChanges),
      remoteChangedProperties: Set.unmodifiable(remoteChanges),
      mergedRawIcs: merged,
      rebasedPatch: rebased,
      conflictCode: null,
    );
  }

  DavMutationPatch reapplyLocal({
    required String? baselineRawIcs,
    required String remoteRawIcs,
    required DavMutationPatch localPatch,
  }) {
    if (!localPatch.changedProperties.contains('ATTACH')) return localPatch;
    if (baselineRawIcs == null) throw _attachmentReapplyUnavailable;
    final baseline = _findTarget(
      IcalSemanticDocument.parse(baselineRawIcs),
      localPatch.target,
    );
    final current = _findTarget(
      IcalSemanticDocument.parse(remoteRawIcs),
      localPatch.target,
    );
    if (baseline == null || current == null) {
      throw _attachmentReapplyUnavailable;
    }
    if (_samePropertyOrder(
      baseline.documentComponent,
      current.documentComponent,
      'ATTACH',
    )) {
      return localPatch;
    }
    return _rebaseAttachments(
          baseline.documentComponent,
          current.documentComponent,
          localPatch,
          preferLocal: true,
        ) ??
        (throw _attachmentReapplyUnavailable);
  }

  DavConflictAnalysis analyzeDelete({
    required String baselineRawIcs,
    required String currentRemoteRawIcs,
  }) {
    final baseline = IcalSemanticDocument.parse(baselineRawIcs);
    final current = IcalSemanticDocument.parse(currentRemoteRawIcs);
    if (baseline.semanticHash == current.semanticHash) {
      return const DavConflictAnalysis(
        outcome: DavConflictOutcome.remoteUnchanged,
        localChangedProperties: {'DELETE'},
        remoteChangedProperties: {},
        mergedRawIcs: null,
        conflictCode: null,
      );
    }
    return const DavConflictAnalysis(
      outcome: DavConflictOutcome.conflict,
      localChangedProperties: {'DELETE'},
      remoteChangedProperties: {'RESOURCE'},
      mergedRawIcs: null,
      conflictCode: 'DavConflictStaleDelete',
    );
  }
}

const _attachmentReapplyUnavailable = DavException(
  kind: DavErrorKind.conflict,
  code: 'DavConflictAmbiguousAttachmentEdit',
  safeMessage: 'The attachment changes overlap and could not be separated.',
);

typedef _AttachmentEdit = ({
  int start,
  int end,
  List<IcalProperty> replacements,
});

DavMutationPatch? _rebaseAttachments(
  IcalComponent baseline,
  IcalComponent current,
  DavMutationPatch patch, {
  required bool preferLocal,
}) {
  const name = 'ATTACH';
  final lastChange = patch.operations.lastIndexWhere(
    (operation) => operation.propertyName == name,
  );
  if (lastChange < 0 ||
      patch.operations[lastChange].type !=
          DavPatchOperationType.replaceRepeatedRaw) {
    return null;
  }
  final original = baseline.propertiesNamed(name).toList();
  final remote = current.propertiesNamed(name).toList();
  final local = patch.operations[lastChange].values
      .map((value) => value.toProperty(name))
      .toList();
  if ([
    original,
    remote,
    local,
  ].any((values) => values.length > maximumIcalAttachments)) {
    return null;
  }

  // Identical baseline rows cannot be distinguished on a different server
  // representation. Keep those conflicts explicit.
  if ([original, remote, local].any(
    (values) =>
        values.map(icalAttachmentPropertyFingerprint).toSet().length !=
        values.length,
  )) {
    return null;
  }
  final localEdits = _attachmentEdits(original, local);
  final remoteEdits = _attachmentEdits(original, remote);
  bool overlaps(_AttachmentEdit left, _AttachmentEdit right) =>
      (left.start == left.end &&
          right.start == right.end &&
          left.start == right.start) ||
      (left.start < right.end && right.start < left.end);
  final retainedRemote = <_AttachmentEdit>[];
  for (final edit in remoteEdits) {
    if (localEdits.any((other) => overlaps(edit, other))) {
      if (!preferLocal) return null;
      // A mixed replacement can only be discarded if the local edit covers
      // its entire original range. Otherwise the unmatched replacements
      // cannot be attributed to individual rows safely.
      if (edit.start == edit.end ||
          Iterable<int>.generate(
            edit.end - edit.start,
            (i) => edit.start + i,
          ).any(
            (position) => !localEdits.any(
              (local) => local.start <= position && position < local.end,
            ),
          )) {
        return null;
      }
    } else {
      retainedRemote.add(edit);
    }
  }

  final edits = [...localEdits, ...retainedRemote]
    ..sort((a, b) {
      final start = a.start.compareTo(b.start);
      return start == 0 ? a.end.compareTo(b.end) : start;
    });
  final merged = <DavRawPropertyValue>[];
  var position = 0;
  for (final edit in edits) {
    for (final property in original.getRange(position, edit.start)) {
      merged.add(DavRawPropertyValue.fromProperty(property));
    }
    merged.addAll(edit.replacements.map(DavRawPropertyValue.fromProperty));
    position = edit.end;
  }
  merged.addAll(original.skip(position).map(DavRawPropertyValue.fromProperty));
  if (merged.length > maximumIcalAttachments) return null;
  return DavMutationPatch(
    target: patch.target,
    scope: patch.scope,
    requiresScheduling: patch.requiresScheduling,
    operations: [
      for (final (index, operation) in patch.operations.indexed)
        if (index == lastChange)
          DavPatchOperation.replaceRepeatedRaw(name, merged)
        else if (operation.propertyName != name)
          operation,
    ],
  );
}

List<_AttachmentEdit> _attachmentEdits(
  List<IcalProperty> original,
  List<IcalProperty> updated,
) {
  final before = original.map(icalAttachmentPropertyFingerprint).toList();
  final after = updated.map(icalAttachmentPropertyFingerprint).toList();
  // Attachment counts are capped. Match retained rows in order so each edit
  // can be compared with the original rows it touches.
  final common = List.generate(
    before.length + 1,
    (_) => List.filled(after.length + 1, 0),
  );
  for (var i = before.length - 1; i >= 0; i--) {
    for (var j = after.length - 1; j >= 0; j--) {
      final skipBefore = common[i + 1][j];
      final skipAfter = common[i][j + 1];
      common[i][j] = before[i] == after[j]
          ? common[i + 1][j + 1] + 1
          : (skipBefore >= skipAfter ? skipBefore : skipAfter);
    }
  }
  final matches = <(int, int)>[];
  var i = 0;
  var j = 0;
  while (i < before.length && j < after.length) {
    if (before[i] == after[j]) {
      matches.add((i++, j++));
    } else if (common[i + 1][j] >= common[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  matches.add((before.length, after.length));

  final edits = <_AttachmentEdit>[];
  var start = 0;
  var previous = 0;
  for (final (originalIndex, updatedIndex) in matches) {
    final removed = originalIndex - start;
    final added = updatedIndex - previous;
    if (removed > 1 && (added == 0 || removed == added)) {
      for (var offset = 0; offset < removed; offset++) {
        edits.add((
          start: start + offset,
          end: start + offset + 1,
          replacements: added == 0 ? const [] : [updated[previous + offset]],
        ));
      }
    } else if (removed > 0 || added > 0) {
      edits.add((
        start: start,
        end: originalIndex,
        replacements: updated.sublist(previous, updatedIndex),
      ));
    }
    start = originalIndex + 1;
    previous = updatedIndex + 1;
  }
  return edits;
}

DavConflictAnalysis _conflict(
  Set<String> local,
  Set<String> remote,
  String code,
) => DavConflictAnalysis(
  outcome: DavConflictOutcome.conflict,
  localChangedProperties: Set.unmodifiable(local),
  remoteChangedProperties: Set.unmodifiable(remote),
  mergedRawIcs: null,
  conflictCode: code,
);

bool _samePropertyOrder(
  IcalComponent first,
  IcalComponent second,
  String name,
) {
  final left = first
      .propertiesNamed(name)
      .map((p) => p.serializeLogicalLine())
      .toList();
  final right = second
      .propertiesNamed(name)
      .map((p) => p.serializeLogicalLine())
      .toList();
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

IcalSemanticComponent? _findTarget(
  IcalSemanticDocument document,
  IcalComponentKey target,
) => document.components
    .where(
      (component) =>
          component.componentType == target.componentType.toUpperCase() &&
          component.uid == target.uid &&
          component.recurrenceIdKey == target.recurrenceIdKey,
    )
    .firstOrNull;

IcalSemanticComponent _requireTarget(
  IcalSemanticDocument document,
  IcalComponentKey target,
) {
  final matches = document.components.where(
    (component) =>
        component.componentType == target.componentType.toUpperCase() &&
        component.uid == target.uid &&
        component.recurrenceIdKey == target.recurrenceIdKey,
  );
  if (matches.length != 1) {
    throw const DavException(
      kind: DavErrorKind.conflict,
      code: 'DavConflictTargetComponentChanged',
      safeMessage: 'The edited calendar component changed on the server.',
    );
  }
  return matches.single;
}

Set<String> _componentKeys(IcalSemanticDocument document) => {
  for (final component in document.components)
    '${component.componentType}\u0000${component.uid}\u0000'
        '${component.recurrenceIdKey ?? ''}',
};

bool _sameSet(Set<String> left, Set<String> right) =>
    left.length == right.length && left.containsAll(right);

String _timeZoneHash(IcalSemanticDocument document) =>
    document.timeZones.map(semanticComponentHash).join('\n');
