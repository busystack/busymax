import 'dart:convert';

import 'package:collection/collection.dart';

import '../../../dav/ical/ical_document.dart';
import '../../../dav/ical/ical_semantics.dart';
import '../../../dav/mutation/dav_conditional_mutation_service.dart';
import '../../../dav/mutation/dav_mutation_patch.dart';
import '../../../dav/mutation/dav_projection_mutations.dart';
import '../../../db/app_database.dart';

String duplicateDavTaskResource(
  String sourceRawIcs, {
  required String sourceUid,
  required String newUid,
  required String? parentUid,
  required DateTime nowUtc,
}) {
  final semantic = IcalSemanticDocument.parse(sourceRawIcs);
  final sourceComponents = semantic.components
      .where(
        (component) =>
            component.componentType == 'VTODO' && component.uid == sourceUid,
      )
      .toList(growable: false);
  if (sourceComponents.isEmpty ||
      sourceComponents
              .where((component) => component.recurrenceIdKey == null)
              .length !=
          1) {
    throw StateError('The DAV task recurrence set is unavailable.');
  }

  // RFC 5545 requires every component in a recurrence set to share its UID.
  // Nextcloud changes the duplicated task's UID; update detached instances as
  // well so a recurring duplicate remains one valid calendar object resource.
  final patcher = IcalDocumentPatcher(semantic.document);
  for (final component in sourceComponents) {
    patcher.replaceSingletonRaw(
      IcalComponentKey(
        componentType: 'VTODO',
        uid: sourceUid,
        recurrenceIdKey: component.recurrenceIdKey,
      ),
      'UID',
      newUid,
    );
  }

  final timestamp = _utcIcalTimestamp(nowUtc);
  final duplicated = DavMutationPatch(
    target: IcalComponentKey(componentType: 'VTODO', uid: newUid),
    scope: DavMutationScope.recurrenceMaster,
    operations: [
      DavPatchOperation.setRaw('CREATED', timestamp),
      DavPatchOperation.setRaw('LAST-MODIFIED', timestamp),
      DavPatchOperation.setRaw('DTSTAMP', timestamp),
      DavPatchOperation.setTaskParent(parentUid),
    ],
  ).applyTo(semantic.document.serialize(), nowUtc: nowUtc.toUtc());
  final result = IcalSemanticDocument.parse(duplicated);
  if (result.primaryUid != newUid ||
      result.components.any(
        (component) =>
            component.componentType == 'VTODO' && component.uid != newUid,
      )) {
    throw StateError('The duplicated DAV task is invalid.');
  }
  return duplicated;
}

String _utcIcalTimestamp(DateTime value) {
  final utc = value.toUtc();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}'
      '${two(utc.month)}${two(utc.day)}T'
      '${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
}

bool wouldCreateDavCycle(
  List<Task> tasks,
  String childTaskId,
  Task proposedParent,
) {
  final byId = {for (final task in tasks) task.id: task};
  final byUid = {
    for (final task in tasks)
      if (task.icalUid != null) task.icalUid!: task,
  };
  final seen = <String>{};
  Task? cursor = proposedParent;
  while (cursor != null && seen.add(cursor.id)) {
    if (cursor.id == childTaskId) return true;
    final parentKey = cursor.parentUid ?? cursor.parent;
    cursor = parentKey == null ? null : byId[parentKey] ?? byUid[parentKey];
  }
  return false;
}

String? davHrefPath(String? source) {
  final value = source?.trim();
  if (value == null || value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (uri == null) return null;
  var path = uri.path;
  while (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return path;
}

bool davTaskCompleted(Task task) =>
    task.providerStatus?.toUpperCase() == 'COMPLETED' ||
    task.completedUtc != null;

bool davTaskClosed(Task task) =>
    davTaskCompleted(task) || task.providerStatus?.toUpperCase() == 'CANCELLED';

DavMutationPatch? buildDavTaskMutationPatch({
  required IcalComponentKey target,
  required String baselineRawIcs,
  required Map<String, Object?> fields,
  required DateTime mutationNowUtc,
  String? parentUid,
  String? assignmentOrganizer,
}) {
  DavMutationPatch? regular(Map<String, Object?> values) =>
      buildDavTaskUpdatePatch(
        target: target,
        baselineRawIcs: baselineRawIcs,
        fields: values,
        parentUid: parentUid,
        assignmentOrganizer: assignmentOrganizer,
        nowUtc: () => mutationNowUtc,
      );

  if (!requestsDavTaskCompletion(fields)) return regular(fields);
  final nonCompletionFields = Map<String, Object?>.from(fields)
    ..remove('status')
    ..remove('taskStatus')
    ..remove('percentComplete')
    ..remove('completedAtUtc')
    ..remove('completed');
  final preceding = regular(nonCompletionFields);
  final preparedRawIcs = preceding == null
      ? baselineRawIcs
      : preceding.applyTo(baselineRawIcs, nowUtc: mutationNowUtc);
  final prepared = IcalSemanticDocument.parse(preparedRawIcs);
  final master = prepared.components.firstWhereOrNull(
    (component) =>
        component.componentType == 'VTODO' &&
        component.uid == target.uid &&
        component.recurrenceIdKey == null,
  );
  final completedHistory = master == null
      ? null
      : completedDavTaskCurrentInstance(prepared, master);
  final completedAt = _requestedDavCompletionDate(fields);
  if (completedHistory != null && completedAt == null) {
    return preceding;
  }
  if (master == null ||
      master.recurrenceRules.isEmpty ||
      (master.taskUiState == IcalTaskUiState.completed &&
          completedHistory == null)) {
    return regular(fields);
  }
  final completion = buildDavRecurringTaskCompletionPatch(
    target: target,
    baselineRawIcs: preparedRawIcs,
    completedAtUtc: completedAt,
    nowUtc: () => mutationNowUtc,
  );
  if (preceding == null) return completion;
  return DavMutationPatch(
    target: target,
    scope: DavMutationScope.recurrenceMaster,
    requiresScheduling: preceding.requiresScheduling,
    operations: [...preceding.operations, ...completion.operations],
  );
}

bool requestsDavTaskCompletion(Map<String, Object?> fields) {
  if (fields['completedAtUtc'] != null || fields['completed'] != null) {
    return true;
  }
  if (fields['percentComplete'] == 100) return true;
  final value = fields.containsKey('taskStatus')
      ? fields['taskStatus']
      : fields['status'];
  return switch (value?.toString().trim().toUpperCase()) {
    'COMPLETED' => true,
    _ => false,
  };
}

DateTime? _requestedDavCompletionDate(Map<String, Object?> fields) {
  final value = fields['completedAtUtc'] ?? fields['completed'];
  if (value == null) return null;
  final parsed = value is DateTime
      ? value
      : DateTime.tryParse(value.toString());
  if (parsed == null) throw ArgumentError.value(value, 'completedAtUtc');
  return parsed.toUtc();
}

String pendingDavCreateRawIcs(PendingOp operation) {
  return pendingDavCreateObject(operation).rawIcs;
}

DavNewObject pendingDavCreateObject(PendingOp operation) {
  try {
    final decoded = jsonDecode(operation.requestJson);
    if (decoded is Map &&
        decoded['uid'] is String &&
        decoded['initialMemberName'] is String &&
        decoded['rawIcs'] is String &&
        decoded['componentType'] is String) {
      return DavNewObject(
        uid: decoded['uid']! as String,
        initialMemberName: decoded['initialMemberName']! as String,
        rawIcs: decoded['rawIcs']! as String,
        componentType: decoded['componentType']! as String,
      );
    }
  } on FormatException {
    // Invalid pending payloads use the same local-state error.
  }
  throw StateError('The pending DAV task body is invalid.');
}

int? davPriority(Object? importance) => switch (importance?.toString()) {
  'high' => 1,
  'low' => 9,
  'normal' || null => null,
  _ => null,
};

int? exactDavPriority(Object? value) {
  if (value == null) return null;
  if (value is! int || value < 0 || value > 9) {
    throw ArgumentError.value(value, 'icalPriority');
  }
  return value == 0 ? null : value;
}

({
  String status,
  String? providerStatus,
  int? percentComplete,
  String? completedUtc,
})?
localDavTaskState(Task current, Map<String, Object?> fields, String now) {
  final hasStatus =
      fields.containsKey('taskStatus') || fields.containsKey('status');
  final hasPercent = fields.containsKey('percentComplete');
  final hasCompleted = fields.containsKey('completedAtUtc');
  if (!hasStatus && !hasPercent && !hasCompleted) return null;

  final currentPercent = current.percentComplete ?? 0;
  final completedValue = fields['completedAtUtc'];
  if (hasCompleted && completedValue != null) {
    final parsed = DateTime.tryParse(completedValue.toString());
    if (parsed == null) throw ArgumentError.value(completedValue);
    return (
      status: 'completed',
      providerStatus: 'COMPLETED',
      percentComplete: 100,
      completedUtc: parsed.toUtc().toIso8601String(),
    );
  }
  if (hasPercent) {
    final percent = fields['percentComplete'];
    if (percent is! int || percent < 0 || percent > 100) {
      throw ArgumentError.value(percent, 'percentComplete');
    }
    if (percent == 100) {
      return (
        status: 'completed',
        providerStatus: 'COMPLETED',
        percentComplete: 100,
        completedUtc: current.completedUtc ?? now,
      );
    }
    if (percent == 0) {
      return (
        status: 'needsAction',
        providerStatus: 'NEEDS-ACTION',
        percentComplete: null,
        completedUtc: null,
      );
    }
    return (
      status: 'inProcess',
      providerStatus: 'IN-PROCESS',
      percentComplete: percent,
      completedUtc: null,
    );
  }
  if (hasStatus) {
    final raw = fields.containsKey('taskStatus')
        ? fields['taskStatus']
        : fields['status'];
    final providerStatus = davProviderStatus(raw);
    return switch (providerStatus) {
      'COMPLETED' => (
        status: 'completed',
        providerStatus: 'COMPLETED',
        percentComplete: 100,
        completedUtc: current.completedUtc ?? now,
      ),
      'IN-PROCESS' => (
        status: 'inProcess',
        providerStatus: 'IN-PROCESS',
        percentComplete: currentPercent == 100
            ? 99
            : currentPercent == 0
            ? 1
            : currentPercent,
        completedUtc: null,
      ),
      'CANCELLED' => (
        status: 'cancelled',
        providerStatus: 'CANCELLED',
        percentComplete: current.percentComplete,
        completedUtc: current.completedUtc,
      ),
      'NEEDS-ACTION' || null => (
        status: 'needsAction',
        providerStatus: providerStatus,
        percentComplete: currentPercent == 100 ? 99 : current.percentComplete,
        completedUtc: null,
      ),
      _ => throw ArgumentError.value(raw, 'taskStatus'),
    };
  }
  if (currentPercent == 100) {
    return (
      status: 'inProcess',
      providerStatus: 'IN-PROCESS',
      percentComplete: 99,
      completedUtc: null,
    );
  }
  return (
    status: current.status ?? 'needsAction',
    providerStatus: current.providerStatus,
    percentComplete: current.percentComplete,
    completedUtc: null,
  );
}

String? trimmedOrNull(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

String? davClassification(Object? value) =>
    switch (value?.toString().toUpperCase()) {
      'PUBLIC' => 'PUBLIC',
      'PRIVATE' => 'PRIVATE',
      'CONFIDENTIAL' => 'CONFIDENTIAL',
      null || '' => null,
      _ => throw ArgumentError.value(value, 'taskClassification'),
    };

int davPercentComplete(Map<String, Object?> fields) {
  final explicit = fields['percentComplete'];
  if (explicit is int) return explicit.clamp(0, 100);
  return switch (fields['status']?.toString().toLowerCase()) {
    'completed' => 100,
    'inprocess' || 'in-process' => 50,
    _ => 0,
  };
}

String? davProviderStatus(Object? status) =>
    switch (status?.toString().toLowerCase()) {
      'completed' => 'COMPLETED',
      'inprocess' || 'in-process' => 'IN-PROCESS',
      'needsaction' || 'needs-action' => 'NEEDS-ACTION',
      null => null,
      final value => value.toUpperCase(),
    };
