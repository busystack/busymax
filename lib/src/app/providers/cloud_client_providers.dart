import 'dart:async';

import 'package:busymax/src/providers/busy_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../calendar_providers/cloud_calendar_client.dart';
import '../../core/auth/account_token_broker.dart';
import '../../core/http/page_guard.dart';
import '../../features/accounts/data/accounts_repository.dart';
import '../../features/schedule/application/attachment_upload_coordinator.dart';
import '../../features/tasks/domain/task_remote_client.dart';
import '../../features/tasks/domain/task_source_links.dart';
import '../../google_calendar/google_calendar_api_client.dart';
import '../../google_calendar/google_calendar_models.dart';
import '../../google_tasks/api/google_tasks_api_client.dart';
import '../../microsoft_calendar/microsoft_calendar_api_client.dart';
import '../../microsoft_calendar/microsoft_calendar_models.dart';
import '../../microsoft_calendar/microsoft_event_attachment.dart';
import '../../microsoft_todo/api/microsoft_todo_api_client.dart';
import '../../microsoft_todo/api/microsoft_todo_api_models.dart';
import '../../microsoft_todo/api/microsoft_todo_task_remote_client.dart';
import '../../microsoft_todo/oauth/microsoft_oauth_service.dart';
import 'account_providers.dart';
import 'runtime_providers.dart';

final googleTasksApiClientForAccountProvider =
    Provider.family<TaskRemoteClient, String>((ref, accountId) {
      final config = ref.watch(buildConfigProvider);
      if (!config.googleSetupAvailable) {
        throw UnsupportedError('Google Tasks is unavailable on Android.');
      }
      return GoogleTasksRestApiClient(
        httpClient: ref.watch(retryingHttpClientProvider),
        baseUri: Uri.parse(config.googleApiBaseUrl),
        authorizationHeaderProvider: () => ref
            .read(accountTokenBrokerProvider)
            .authorizationHeader(BusyProvider.google, accountId),
        unauthorizedRefreshProvider: () => ref
            .read(accountTokenBrokerProvider)
            .recoverUnauthorized(BusyProvider.google, accountId),
      );
    });

final googleCalendarApiClientForAccountProvider =
    Provider.family<GoogleCalendarApiClient, String>((ref, accountId) {
      final config = ref.watch(buildConfigProvider);
      if (!config.googleSetupAvailable) {
        throw UnsupportedError('Google Calendar is unavailable on Android.');
      }
      return GoogleCalendarApiClient(
        httpClient: ref.watch(retryingHttpClientProvider),
        baseUri: Uri.parse(config.googleApiBaseUrl),
        authorizationHeaderProvider: () => ref
            .read(accountTokenBrokerProvider)
            .authorizationHeader(BusyProvider.google, accountId),
        unauthorizedRefreshProvider: () => ref
            .read(accountTokenBrokerProvider)
            .recoverUnauthorized(BusyProvider.google, accountId),
      );
    });

final googleEventLabelsForCalendarProvider =
    FutureProvider.family<
      List<GoogleEventLabel>,
      ({String accountId, String calendarId})
    >(
      (ref, key) async => ref
          .watch(googleCalendarApiClientForAccountProvider(key.accountId))
          .getEventLabels(key.calendarId),
    );

final microsoftTodoApiClientForAccountProvider =
    Provider.family<MicrosoftTodoApiClient, String>((ref, accountId) {
      final config = ref.watch(buildConfigProvider);
      final broker = ref.watch(accountTokenBrokerProvider);
      return MicrosoftTodoRestApiClient(
        httpClient: ref.watch(baseHttpClientProvider),
        baseUri: Uri.parse(config.microsoftGraphBaseUrl),
        authorizationHeaderWithClaimsProvider: (claims) =>
            broker is MicrosoftGraphAuthorizationBroker
            ? (broker as MicrosoftGraphAuthorizationBroker)
                  .microsoftGraphAuthorizationHeader(
                    accountId,
                    MicrosoftGraphAuthorizationKind.ordinary,
                    claims: claims,
                  )
            : claims == null
            ? broker.authorizationHeader(BusyProvider.microsoft, accountId)
            : throw StateError('Claims authorization is unavailable.'),
        unauthorizedRefreshProvider: () => ref
            .read(accountTokenBrokerProvider)
            .recoverUnauthorized(BusyProvider.microsoft, accountId),
      );
    });

final microsoftTaskLinkedResourcesProvider =
    FutureProvider.family<
      List<TaskSourceLink>,
      ({String accountId, String taskListId, String taskId})
    >((ref, key) async {
      final client = ref.read(
        microsoftTodoApiClientForAccountProvider(key.accountId),
      );
      if (client is! MicrosoftTodoLinkedResourcesApiClient) {
        throw StateError('Microsoft task linked resources are unavailable.');
      }
      final links = <TaskSourceLink>[];
      final seenUrls = <String>{};
      final pages = PageGuard();
      String? nextLink;
      do {
        pages.visit(nextLink);
        final page = await (client as MicrosoftTodoLinkedResourcesApiClient)
            .listLinkedResourcesPage(
              taskListId: key.taskListId,
              taskId: key.taskId,
              nextLink: nextLink,
            );
        for (final resource in page.resources) {
          final uri = Uri.tryParse(resource.webUrl?.trim() ?? '');
          if (uri == null ||
              (uri.scheme != 'https' && uri.scheme != 'http') ||
              uri.host.isEmpty ||
              uri.userInfo.isNotEmpty ||
              !seenUrls.add(uri.toString())) {
            continue;
          }
          final displayName = resource.displayName?.trim();
          final applicationName = resource.applicationName?.trim();
          links.add(
            TaskSourceLink(
              url: uri.toString(),
              label: [
                if (displayName != null && displayName.isNotEmpty) displayName,
                if (applicationName != null &&
                    applicationName.isNotEmpty &&
                    applicationName != displayName)
                  applicationName,
              ].join(' · '),
            ),
          );
        }
        nextLink = page.nextLink;
      } while (nextLink != null);
      return List.unmodifiable(links);
    });

final attachmentUploadCoordinatorProvider =
    ChangeNotifierProvider<AttachmentUploadCoordinator>(
      (ref) => AttachmentUploadCoordinator(),
    );

final microsoftEventAttachmentsProvider =
    FutureProvider.family<
      List<MicrosoftEventAttachment>,
      ({String accountId, String calendarId, String eventId})
    >(
      (ref, key) => ref
          .read(microsoftCalendarApiClientForAccountProvider(key.accountId))
          .listEventAttachments(
            calendarId: key.calendarId,
            eventId: key.eventId,
          ),
    );

final microsoftTaskAttachmentsProvider =
    FutureProvider.family<
      List<MicrosoftTodoAttachmentDto>,
      ({String accountId, String taskListId, String taskId})
    >((ref, key) async {
      final client = ref.read(
        microsoftTodoApiClientForAccountProvider(key.accountId),
      );
      if (client is! MicrosoftTodoAttachmentsApiClient) {
        throw StateError('Microsoft task attachments are unavailable.');
      }
      final items = <MicrosoftTodoAttachmentDto>[];
      final pages = PageGuard();
      String? nextLink;
      do {
        pages.visit(nextLink);
        final page = await (client as MicrosoftTodoAttachmentsApiClient)
            .listTaskAttachmentsPage(
              taskListId: key.taskListId,
              taskId: key.taskId,
              nextLink: nextLink,
            );
        items.addAll(page.attachments);
        nextLink = page.nextLink;
      } while (nextLink != null);
      return items;
    });

final microsoftCalendarApiClientForAccountProvider =
    Provider.family<MicrosoftCalendarApiClient, String>((ref, accountId) {
      final config = ref.watch(buildConfigProvider);
      final account = ref
          .watch(accountsStreamProvider)
          .valueOrNull
          ?.where((candidate) => candidate.id == accountId)
          .firstOrNull;
      final broker = ref.watch(accountTokenBrokerProvider);
      Future<String> authorization(
        MicrosoftGraphAuthorizationKind kind,
        String? claims,
      ) => broker is MicrosoftGraphAuthorizationBroker
          ? (broker as MicrosoftGraphAuthorizationBroker)
                .microsoftGraphAuthorizationHeader(
                  accountId,
                  kind,
                  claims: claims,
                )
          : claims == null
          ? switch (kind) {
              MicrosoftGraphAuthorizationKind.ordinary =>
                broker.authorizationHeader(BusyProvider.microsoft, accountId),
              MicrosoftGraphAuthorizationKind.sharedCalendar =>
                broker.microsoftSharedCalendarAuthorizationHeader(accountId),
              MicrosoftGraphAuthorizationKind.category =>
                broker.microsoftCategoryAuthorizationHeader(accountId),
            }
          : throw StateError('Claims authorization is unavailable.');
      return MicrosoftCalendarApiClient(
        httpClient: ref.watch(baseHttpClientProvider),
        baseUri: Uri.parse(config.microsoftGraphBaseUrl),
        responseTimeZone: ref.watch(localTimeZoneProvider),
        accountTenantId: account?.tenantId,
        authorizationHeaderWithClaimsProvider: (claims) =>
            authorization(MicrosoftGraphAuthorizationKind.ordinary, claims),
        sharedCalendarAuthorizationHeaderWithClaimsProvider: (claims) =>
            authorization(
              MicrosoftGraphAuthorizationKind.sharedCalendar,
              claims,
            ),
        categoryAuthorizationHeaderWithClaimsProvider: (claims) =>
            authorization(MicrosoftGraphAuthorizationKind.category, claims),
        unauthorizedRefreshProvider: () => ref
            .read(accountTokenBrokerProvider)
            .recoverUnauthorized(BusyProvider.microsoft, accountId),
      );
    });

final microsoftMasterCategoriesProvider =
    FutureProvider.family<List<MicrosoftMasterCategory>, String>(
      (ref, accountId) => ref
          .watch(microsoftCalendarApiClientForAccountProvider(accountId))
          .listMasterCategories(),
    );

final microsoftCategoryAuthorizationProvider =
    Provider<MicrosoftCategoryAuthorization?>((ref) {
      final gateway = ref.watch(applicationMicrosoftOAuthServiceProvider);
      return gateway is MicrosoftCategoryAuthorization
          ? gateway as MicrosoftCategoryAuthorization
          : null;
    });

final microsoftTodoTaskRemoteClientForAccountProvider =
    Provider.family<TaskRemoteClient, String>((ref, accountId) {
      return MicrosoftTodoTaskRemoteClient(
        client: ref.watch(microsoftTodoApiClientForAccountProvider(accountId)),
        defaultTimeZone: ref.watch(localTimeZoneProvider),
      );
    });

final taskRemoteApiClientForAccountProvider =
    Provider.family<TaskRemoteClient?, String>((ref, accountId) {
      final accounts = ref.watch(accountsStreamProvider).valueOrNull;
      AccountEntity? account;
      for (final candidate in accounts ?? const <AccountEntity>[]) {
        if (candidate.id == accountId) {
          account = candidate;
          break;
        }
      }
      if (account == null) {
        return null;
      }
      if (account.provider == BusyProvider.google &&
          (!ref.watch(buildConfigProvider).googleSetupAvailable ||
              !account.isSyncEligible)) {
        return null;
      }
      return switch (account.provider) {
        BusyProvider.microsoft => ref.watch(
          microsoftTodoTaskRemoteClientForAccountProvider(accountId),
        ),
        BusyProvider.google => ref.watch(
          googleTasksApiClientForAccountProvider(accountId),
        ),
        BusyProvider.appleICloud ||
        BusyProvider.nextcloud ||
        BusyProvider.caldav ||
        BusyProvider.deviceCalendars ||
        BusyProvider.webCal => null,
      };
    });

final calendarRemoteApiClientForAccountProvider =
    Provider.family<CloudCalendarClient?, String>((ref, accountId) {
      final accounts = ref.watch(accountsStreamProvider).valueOrNull;
      AccountEntity? account;
      for (final candidate in accounts ?? const <AccountEntity>[]) {
        if (candidate.id == accountId) {
          account = candidate;
          break;
        }
      }
      if (account == null) return null;
      if (account.provider == BusyProvider.google &&
          (!ref.watch(buildConfigProvider).googleSetupAvailable ||
              !account.isSyncEligible)) {
        return null;
      }
      return switch (account.provider) {
        BusyProvider.google => ref.watch(
          googleCalendarApiClientForAccountProvider(accountId),
        ),
        BusyProvider.microsoft => ref.watch(
          microsoftCalendarApiClientForAccountProvider(accountId),
        ),
        BusyProvider.appleICloud ||
        BusyProvider.nextcloud ||
        BusyProvider.caldav ||
        BusyProvider.deviceCalendars ||
        BusyProvider.webCal => null,
      };
    });
