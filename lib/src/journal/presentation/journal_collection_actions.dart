import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app/app_bootstrap.dart';
import '../../dav/dav_errors.dart';
import '../../dav/mutation/dav_collection_administration.dart';
import '../../dav/nextcloud/nextcloud_collection_service.dart';
import '../../dav/nextcloud/nextcloud_dav_context.dart';
import '../../dav/storage/dav_collection_capabilities.dart';
import '../../dav/storage/dav_settings_repository.dart';
import '../../dav/xml/dav_xml.dart';
import '../../l10n/nextcloud_collection_error_description.dart';
import '../../providers/busy_provider.dart';
import '../journal_repository.dart';

const journalCollectionNameProperty = DavPropertyName(
  davNamespace,
  'displayname',
);
const journalCollectionColorProperty = DavPropertyName(
  appleIcalNamespace,
  'calendar-color',
);
const journalCollectionDescriptionProperty = DavPropertyName(
  caldavNamespace,
  'calendar-description',
);

final journalCollectionActionsProvider = Provider.autoDispose.family(
  (ref, DavCollectionSettingsEntity source) => JournalCollectionActions(
    source,
    JournalRepository(ref.read(databaseProvider)),
    source.provider == BusyProvider.nextcloud
        ? null
        : ref.read(davCollectionAdministrationProvider(source.accountId)),
    source.provider == BusyProvider.nextcloud
        ? ref.read(nextcloudCollectionServiceProvider(source.accountId))
        : null,
  ),
);

class JournalCollectionActions {
  JournalCollectionActions(
    this.source,
    this._journals,
    this._dav,
    this._nextcloud,
  );

  final DavCollectionSettingsEntity source;
  final JournalRepository _journals;
  final DavCollectionAdministration? _dav;
  final NextcloudCollectionService? _nextcloud;

  Future<void> update(Map<DavPropertyName, String> changes) async {
    if (_nextcloud case final nextcloud?) {
      final outcome = await nextcloud.update(source.id, changes);
      if (outcome == NextcloudMutationOutcome.refreshPending) {
        throw const NextcloudRefreshPending();
      }
    } else {
      _checkDavOutcome(await _dav!.update(source.id, changes));
    }
  }

  Future<void> remove() async {
    if (await _journals.hasDrafts(source.id)) {
      throw DavException(
        kind: DavErrorKind.conflict,
        code: 'DavJournalDraftsRemain',
        safeMessage: 'This collection contains retained journal drafts.',
      );
    }
    if (_nextcloud case final nextcloud?) {
      final outcome = await nextcloud.remove(
        source.id,
        expectedRole: source.shared
            ? NextcloudCollectionRole.shared
            : NextcloudCollectionRole.owned,
      );
      if (outcome == NextcloudMutationOutcome.refreshPending) {
        throw const NextcloudRefreshPending();
      }
    } else {
      _checkDavOutcome(await _dav!.remove(source.id));
    }
  }

  void _checkDavOutcome(DavCollectionAdministrationOutcome outcome) {
    if (outcome == DavCollectionAdministrationOutcome.refreshPending ||
        outcome ==
            DavCollectionAdministrationOutcome.reconciledRefreshPending) {
      throw const DavRefreshPending();
    }
  }
}

bool canRemoveJournalCollection(DavCollectionSettingsEntity source) =>
    source.canRemoveCollection &&
    (source.shared
        ? source.provider == BusyProvider.nextcloud
        : source.ownership == DavCollectionOwnership.owned);

Future<void> runJournalCollectionAction(
  BuildContext context,
  Future<void> Function() action,
  void Function(String) showMessage,
) async {
  final l10n = AppLocalizations.of(context);
  try {
    await action();
  } on Object catch (error) {
    if (!context.mounted) return;
    showMessage(switch (error) {
      DavException(code: 'DavJournalDraftsRemain') =>
        l10n.journalCollectionHasDrafts,
      DavException(code: 'DavCollectionHasPendingChanges') =>
        l10n.calendarPendingChangesPreventRemoval,
      _ => localizedNextcloudCollectionError(l10n, error),
    });
  }
}
