// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: text_direction_code_point_in_literal, text_direction_code_point_in_comment
// Flutter 3.50 still generates delegates for the SDK Material and Cupertino types.
// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Polish (`pl`).
class AppLocalizationsPl extends AppLocalizations {
  AppLocalizationsPl([String locale = 'pl']) : super(locale);

  @override
  String get deviceCalendars => 'Kalendarze urządzenia';

  @override
  String get deviceCalendarWrite => 'Zezwól na edycję';

  @override
  String get deviceCalendarGuide =>
      'Wybierz kalendarze do zapisania bez powielania kont. Android obsługuje synchronizację i przypomnienia.';

  @override
  String get deviceCalendarUnavailable =>
      'Sprawdź uprawnienia i dostawcę kalendarza w ustawieniach.';

  @override
  String deviceCalendarSavedOutsideWindow(
    DateTime firstDate,
    DateTime endDate,
  ) {
    final intl.DateFormat firstDateDateFormat = intl.DateFormat.yMMMd(
      localeName,
    );
    final String firstDateString = firstDateDateFormat.format(firstDate);
    final intl.DateFormat endDateDateFormat = intl.DateFormat.yMMMd(localeName);
    final String endDateString = endDateDateFormat.format(endDate);

    return 'Zapisano w kalendarzu systemowym. BusyMax wyświetla wydarzenia od $firstDateString do $endDateString (bez daty końcowej, UTC).';
  }

  @override
  String get deviceCalendarCreationUncertain =>
      'BusyMax nie mógł potwierdzić poprzedniego zapisu. Przed utworzeniem nowego wydarzenia sprawdź kalendarz systemowy.';

  @override
  String get googleRetired =>
      'Bezpośrednia synchronizacja Google zakończona. Przed usunięciem wyeksportuj wydarzenia, zadania i oczekujące zmiany do prywatnego pliku JSON. Kalendarze urządzenia nie przenoszą zadań ani zmian.';

  @override
  String get registrationPersonalGuide =>
      'Tylko konto Google, które utworzyło projekt Personal, może go autoryzować. Zmiana na Internal lub External jest niemożliwa.';

  @override
  String get davCollectionRemovalPartial =>
      'Nie można było usunąć niektórych elementów. Kolekcja nadal istnieje. Odśwież przed ponowną próbą.';

  @override
  String get caldavConflictDuplicationSchedulingWarning =>
      'Ten element zawiera uczestników. Jego zduplikowanie może spowodować wysłanie zaproszeń lub aktualizacji przez serwer CalDAV. Zezwolić na duplikowanie?';

  @override
  String get caldavTaskDuplicationSchedulingWarning =>
      'To zadanie lub jego podzadania mają uczestników. Duplikowanie może spowodować wysłanie zaproszeń lub aktualizacji zadań przez serwer CalDAV. Zezwolić na duplikowanie?';

  @override
  String get caldavSchedulingWarning =>
      'To wydarzenie ma uczestników. Po zapisaniu lub usunięciu serwer CalDAV może ich powiadomić podczas synchronizacji zmiany.';

  @override
  String get caldavNativeImport =>
      'Importuj pełne zasoby wydarzeń i zadań. W przypadku elementów z uczestnikami serwer CalDAV może wysyłać zaproszenia lub aktualizacje spotkań. Istniejące identyfikatory UID są pomijane, chyba że wybierzesz nowe kopie. Nieobsługiwane zasoby są zgłaszane osobno.';

  @override
  String get davInsufficientStorage =>
      'Serwer nie ma wystarczającej ilości miejsca, aby utworzyć tę kolekcję.';

  @override
  String get davCollectionPropertyRejected =>
      'Serwer odrzucił żądaną właściwość kolekcji.';

  @override
  String get davCollectionDiscoveryRequired =>
      'Odśwież to konto, aby zaktualizować możliwości i uprawnienia serwera.';

  @override
  String get caldavImportSchedulingWarning =>
      'Ten plik zawiera uczestników. Zezwalam na ten import, który może spowodować wysłanie zaproszeń lub aktualizacji spotkań przez serwer CalDAV.';

  @override
  String nextcloudCanonicalServerReview(String entered, String canonical) {
    return 'Nextcloud zwrócił adres $canonical dla serwera $entered. Zezwolić BusyMax na wysłanie nowego hasła aplikacji na ten adres?';
  }

  @override
  String get contactsAccountsUnavailable =>
      'Nie udało się wczytać kont kontaktów';

  @override
  String get launchAtLoginManagedExternally =>
      'BusyMax został uruchomiony przez ustawienia autostartu pulpitu. Usuń stamtąd jego wpis, a następnie zakończ i ponownie uruchom BusyMax, aby użyć tego przełącznika.';

  @override
  String get timeFormat => 'Format czasu';

  @override
  String get firstDayOfWeek => 'Pierwszy dzień tygodnia';

  @override
  String get systemDefault => 'Domyślne ustawienie systemu';

  @override
  String systemDefaultResolved(String weekday) {
    return 'Domyślne ustawienie systemu ($weekday)';
  }

  @override
  String get timeFormatTwelveHour => '12-godzinny';

  @override
  String get timeFormatTwentyFourHour => '24-godzinny';

  @override
  String get timeEndOfDay => 'koniec dnia';

  @override
  String get timePeriod => 'Pora dnia';

  @override
  String get launchAtLoginReadFailed =>
      'Nie udało się ustalić stanu uruchamiania przy logowaniu.';

  @override
  String get launchAtLoginUnavailable =>
      'Uruchamianie przy logowaniu jest niedostępne w tym systemie.';

  @override
  String get windowsStartupEnabledByPolicy =>
      'Administrator włączył automatyczne uruchamianie i nie można tego tutaj zmienić.';

  @override
  String get settingsSaveFailed =>
      'Nie udało się zapisać ustawień. Zmiany mogą zostać utracone po ponownym uruchomieniu BusyMax.';

  @override
  String get nextcloudExportCollection => 'Eksportuj zasoby kolekcji';

  @override
  String nextcloudImportItems(int count) {
    return 'Liczba znalezionych zasobów wydarzeń i zadań: $count';
  }

  @override
  String get nextcloudSchedulingInbox =>
      'Skrzynka wiadomości dotyczących spotkań';

  @override
  String get nextcloudInboxExplanation =>
      'Nextcloud uwzględnia te wiadomości w Twoich kalendarzach. Potwierdzenie wiadomości usuwa tylko wiadomość ze skrzynki, a nie wydarzenie.';

  @override
  String get nextcloudInboxEmpty => 'Brak wiadomości dotyczących spotkań.';

  @override
  String get nextcloudAcknowledge => 'Potwierdź wiadomość';

  @override
  String get nextcloudAcknowledgeConfirm =>
      'Usunąć tę wiadomość dotyczącą spotkania ze skrzynki? Wydarzenie w kalendarzu zostanie zachowane.';

  @override
  String get nextcloudGuestAvailability => 'Sprawdź dostępność uczestników';

  @override
  String nextcloudTrashRetention(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dnia',
      many: '$days dni',
      few: '$days dni',
      one: '$days dzień',
    );
    return 'Okres przechowywania w koszu serwera: $_temp0';
  }

  @override
  String get nextcloudCancelMeeting => 'Odwołaj spotkanie';

  @override
  String get nextcloudDeclineAndRemove => 'Odrzuć i usuń zaproszenie';

  @override
  String get nextcloudDeclineRemovalWarning =>
      'Usunięcie tego zaproszenia spowoduje wysłanie odmowy podczas synchronizacji. Nie odwoła spotkania organizatora.';

  @override
  String get nextcloudAvailabilityUnknown => 'Dostępność nieznana';

  @override
  String get nextcloudAvailabilityFree =>
      'Nie zgłoszono zajętych terminów w tym przedziale';

  @override
  String get nextcloudAvailabilityBusy => 'Zajęte terminy';

  @override
  String get nextcloudSchedulingPending =>
      'Nextcloud wyśle aktualizacje spotkania po zsynchronizowaniu tej zmiany. Zapis lokalny nie potwierdza dostarczenia.';

  @override
  String get nextcloudAttendeeRestrictions =>
      'Tylko organizator lub upoważniony pełnomocnik może zmieniać szczegóły spotkania. Możesz odpowiedzieć na zaproszenie w jego szczegółach.';

  @override
  String get nextcloudMeetingMoveUnsupported =>
      'Tego spotkania nie można przenieść przez skopiowanie i usunięcie. Użyj kalendarza powiązanego z tą samą tożsamością używaną do planowania spotkań.';

  @override
  String get nextcloudSchedulingStatus => 'Stan obsługi spotkania na serwerze';

  @override
  String get nextcloudImportFollowUp =>
      'Zaimportowane zasoby zapisano lokalnie. Odświeżenie przypomnień oczekuje na wykonanie; nie importuj zasobów ponownie.';

  @override
  String get nextcloudNativeImport =>
      'Importuj kompletne zasoby wydarzeń i zadań bez wysyłania zaproszeń. Istniejące identyfikatory UID są pomijane, chyba że wybierzesz nowe kopie. Nieobsługiwane zasoby są zgłaszane osobno.';

  @override
  String get nextcloudImportMethod =>
      'Ten plik zawiera wiadomości dotyczące spotkań. Import zapisuje ich treść i usuwa METHOD; nie przetwarza zaproszenia ani odpowiedzi.';

  @override
  String get nextcloudImportCopies =>
      'Importuj jako nowe kopie z nowymi identyfikatorami';

  @override
  String get nextcloudCollectionSettings => 'Ustawienia kolekcji';

  @override
  String get nextcloudSharing => 'Udostępnianie';

  @override
  String get nextcloudOwned => 'Własna';

  @override
  String get nextcloudShared => 'Udostępniona';

  @override
  String get nextcloudDelegated => 'Delegowana';

  @override
  String get nextcloudSubscription => 'Subskrypcja';

  @override
  String get nextcloudDeleted => 'Usunięta';

  @override
  String get nextcloudMetadataEditable =>
      'Zawartość kalendarza jest tylko do odczytu; można zmieniać właściwości kolekcji.';

  @override
  String get nextcloudServerOrder =>
      'Kolejność na serwerze (niezależna od kolejności w panelu bocznym)';

  @override
  String get nextcloudCalendarEnabled => 'Włączona na serwerze';

  @override
  String get nextcloudAvailability =>
      'Uwzględniaj tę kolekcję przy określaniu dostępności';

  @override
  String get nextcloudCalendarTimezone =>
      'Strefa czasowa kalendarza (dokument VTIMEZONE)';

  @override
  String get nextcloudRefreshPending =>
      'Zmianę zapisano w Nextcloud. Odświeżenie oczekuje na wykonanie; nie powtarzaj zmiany.';

  @override
  String get davRefreshPending =>
      'Zmianę zapisano na serwerze CalDAV. Odświeżenie oczekuje na wykonanie; nie powtarzaj zmiany.';

  @override
  String get davCollectionCreationPending =>
      'Tworzenie kolekcji oczekuje na wykonanie. Zsynchronizuj to konto przed ponowną próbą; nie powtarzaj operacji.';

  @override
  String get davCollectionCreationDenied =>
      'Serwer nie zezwolił na utworzenie kolekcji.';

  @override
  String get nextcloudOutcomeUnknown =>
      'Nie udało się potwierdzić wyniku operacji na serwerze. Odśwież przed ponowną próbą.';

  @override
  String get nextcloudRemoveShared => 'Usuń udostępniony kalendarz lub listę';

  @override
  String get nextcloudRemoveMixed =>
      'Ta kolekcja zawiera wydarzenia i zadania. Jej usunięcie spowoduje usunięcie zarówno wydarzeń, jak i zadań.';

  @override
  String get nextcloudReadAccess => 'Tylko do odczytu';

  @override
  String get nextcloudWriteAccess => 'Odczyt i zapis';

  @override
  String get nextcloudRecipientSearch => 'Znajdź osoby lub grupy';

  @override
  String get nextcloudNoRecipients => 'Brak pasujących osób lub grup.';

  @override
  String get nextcloudRevokeShare => 'Odbierz dostęp';

  @override
  String get nextcloudPublish => 'Opublikuj link';

  @override
  String get nextcloudUnpublish => 'Zakończ publikowanie';

  @override
  String get nextcloudPublishWarning =>
      'Każda osoba mająca opublikowany link może mieć możliwość odczytania tego kalendarza. Opublikować go?';

  @override
  String get nextcloudTrash => 'Usunięte kalendarze i zadania';

  @override
  String get nextcloudTrashEmpty => 'Brak usuniętych elementów kalendarza.';

  @override
  String get nextcloudRestore => 'Przywróć';

  @override
  String get nextcloudPermanentDelete => 'Usuń trwale';

  @override
  String get nextcloudPermanentDeleteWarning =>
      'Trwale usunąć ten element? Nie będzie można go przywrócić z kosza kalendarza Nextcloud.';

  @override
  String get nextcloudDiscoveryRequired =>
      'Odśwież to konto, aby zaktualizować funkcje i uprawnienia Nextcloud.';

  @override
  String get nextcloudConflict =>
      'Element lub jego uprawnienia uległy zmianie. Odśwież i sprawdź przed ponowną próbą.';

  @override
  String get nextcloudItemUnavailable =>
      'Ten element nie jest już dostępny. Odśwież, aby sprawdzić jego stan.';

  @override
  String get nextcloudFederationInvitations =>
      'Zaproszenia do współdzielonych kalendarzy';

  @override
  String get nextcloudFederationEmpty =>
      'Brak oczekujących zaproszeń do współdzielonych kalendarzy.';

  @override
  String get nextcloudFederationGrant =>
      'Utworzono udostępnienie na tym serwerze. Zdalne przyjęcie i synchronizacja nie zostały potwierdzone.';

  @override
  String get nextcloudTrashDisabled =>
      'Przechowywanie usuniętych elementów kalendarza jest wyłączone na tym serwerze.';

  @override
  String get nextcloudOperationDenied =>
      'Nextcloud nie zezwolił na tę operację.';

  @override
  String get nextcloudUnsupported => 'Serwer nie obsługuje tej operacji.';

  @override
  String get nextcloudPendingChanges =>
      'Przed zamknięciem zapisz lub odrzuć zmiany w kolekcji.';

  @override
  String get nextcloudServerUnavailable =>
      'Nie udało się połączyć z Nextcloud. Dane w pamięci podręcznej i oczekujące operacje pozostają bez zmian.';

  @override
  String get mapsShow => 'Pokaż na mapie';

  @override
  String get openLink => 'Otwórz link';

  @override
  String get externalLocationOpenFailed =>
      'Nie udało się otworzyć lokalizacji w aplikacji zewnętrznej.';

  @override
  String scheduleProposedRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String get scheduleRescheduleFailed =>
      'Nie udało się zmienić terminu wydarzenia. Zapisany termin nie został zmieniony.';

  @override
  String get scheduleRescheduleStale =>
      'To wydarzenie zmieniło się podczas przeciągania. Spróbuj ponownie.';

  @override
  String get scheduleRescheduleNotificationsFailed =>
      'Nowy termin zapisano, ale nie udało się odświeżyć przypomnień.';

  @override
  String get moveUp => 'Przenieś w górę';

  @override
  String get moveDown => 'Przenieś w dół';

  @override
  String get windowsSupport => 'Pomoc techniczna';

  @override
  String get windowsThirdPartyLicenses => 'Licencje innych firm';

  @override
  String get windowsSearch => 'Szukaj';

  @override
  String get windowsStartupDisabledByUser =>
      'Wyłączone przez użytkownika w ustawieniach systemu Windows.';

  @override
  String get windowsStartupDisabledByPolicy =>
      'Wyłączone przez zasady systemu Windows.';

  @override
  String get windowsStartupUnavailable =>
      'Dostępne po zainstalowaniu BusyMax z pakietu MSIX.';

  @override
  String get windowsReminderExitNotice =>
      'Przypomnienia przestają działać po całkowitym zamknięciu BusyMax. Aby je otrzymywać, pozostaw aplikację uruchomioną w tle.';

  @override
  String get windowsProductVersionLabel => 'Wersja produktu';

  @override
  String get windowsPackageVersionLabel => 'Wersja pakietu Windows';

  @override
  String get windowsUnpackaged => 'Bez pakietu instalacyjnego';

  @override
  String get windowsAgendaLoadMore => 'Wczytaj więcej elementów planu dnia';

  @override
  String repeatWeeklyDaySummary(String dayKey, String day) {
    String _temp0 = intl.Intl.selectLogic(dayKey, {
      'MO': 'w poniedziałek',
      'TU': 'we wtorek',
      'WE': 'w środę',
      'TH': 'w czwartek',
      'FR': 'w piątek',
      'SA': 'w sobotę',
      'SU': 'w niedzielę',
      'other': '$day',
    });
    return '$_temp0';
  }

  @override
  String repeatOnTwoMonthDaysSummary(String first, String second) {
    return 'w dniach $first i $second miesiąca';
  }

  @override
  String repeatYearlyOnTwoMonthDaysSummary(
    String frequency,
    String month,
    String firstDay,
    String secondDay,
  ) {
    return '$frequency, $firstDay i $secondDay $month';
  }

  @override
  String repeatYearlyInTwoMonthsOnMonthDaySummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String day,
  ) {
    return '$frequency, $day $firstMonth i $secondMonth';
  }

  @override
  String repeatYearlyInTwoMonthsOnTwoMonthDaysSummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String firstDay,
    String secondDay,
  ) {
    return '$frequency, $firstDay i $secondDay $firstMonth i $secondMonth';
  }

  @override
  String repeatYearlyInTwoMonthsOnMonthDaysSummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String days,
  ) {
    return '$frequency, $days $firstMonth i $secondMonth';
  }

  @override
  String get appTitle => 'BusyMax';

  @override
  String get connectGoogleAccount =>
      'Połącz konta Google, Microsoft, Kalendarza Apple iCloud lub Nextcloud.';

  @override
  String get googleTasksProvider => 'Zadania Google';

  @override
  String get microsoftTodoProvider => 'Microsoft To Do';

  @override
  String get providerNotConfigured => 'Ten dostawca nie jest skonfigurowany.';

  @override
  String get waitingForGoogleSignIn => 'Oczekiwanie na logowanie przez Google…';

  @override
  String get waitingForMicrosoftSignIn =>
      'Oczekiwanie na logowanie przez Microsoft…';

  @override
  String get microsoftSignInNotConfigured =>
      'Logowanie przez Microsoft nie jest skonfigurowane. Ustaw MICROSOFT_OAUTH_CLIENT_ID.';

  @override
  String get cancel => 'Anuluj';

  @override
  String get close => 'Zamknij';

  @override
  String get windowMinimize => 'Minimalizuj';

  @override
  String get windowMaximize => 'Maksymalizuj';

  @override
  String get windowRestore => 'Przywróć';

  @override
  String get exit => 'Zakończ';

  @override
  String get options => 'Opcje';

  @override
  String get showScheduleCalendar => 'Pokaż kalendarz';

  @override
  String get hideScheduleCalendar => 'Ukryj kalendarz';

  @override
  String get showScheduleTaskList => 'Pokaż listę zadań';

  @override
  String get hideScheduleTaskList => 'Ukryj listę zadań';

  @override
  String get showScheduleAccount => 'Pokaż konto';

  @override
  String get hideScheduleAccount => 'Ukryj konto';

  @override
  String get someAccountSourcesVisible => 'Niektóre kolekcje są widoczne';

  @override
  String get noAccountSourcesVisible =>
      'Wszystkie kolekcje są ukryte indywidualnie';

  @override
  String get accountHiddenInSchedule => 'Konto jest ukryte w harmonogramie';

  @override
  String get showAccountToChangeVisibility =>
      'Pokaż konto, aby zmienić widoczność kolekcji';

  @override
  String get scheduleAccountSettings => 'Ustawienia konta';

  @override
  String get scheduleAccountUnavailable => 'Konto jest niedostępne';

  @override
  String get hide => 'Ukryj';

  @override
  String get show => 'Pokaż';

  @override
  String get export => 'Eksportuj';

  @override
  String get save => 'Zapisz';

  @override
  String get settings => 'Ustawienia';

  @override
  String get all => 'Wszystkie';

  @override
  String get calendarEvents => 'Wydarzenia';

  @override
  String get calendarTasks => 'Zadania';

  @override
  String get calendar => 'Kalendarz';

  @override
  String get calendars => 'Kalendarze';

  @override
  String get newCalendar => 'Nowy kalendarz';

  @override
  String get calendarColor => 'Kolor kalendarza';

  @override
  String calendarColorOption(int number) {
    final intl.NumberFormat numberNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String numberString = numberNumberFormat.format(number);

    return 'Kolor $numberString';
  }

  @override
  String get calendarManagementUnsupported =>
      'Ten dostawca nie obsługuje zarządzania kalendarzami w BusyMax.';

  @override
  String get primaryCalendarCannotDelete =>
      'Nie można usunąć kalendarza głównego.';

  @override
  String calendarCreateFailed(String error) {
    return 'Nie udało się utworzyć kalendarza: $error';
  }

  @override
  String get calendarCreatedRefreshPending =>
      'Kalendarz został utworzony, ale BusyMax nie mógł odświeżyć konta. Pojawi się po następnej synchronizacji.';

  @override
  String calendarUpdateFailed(String error) {
    return 'Nie udało się zaktualizować kalendarza: $error';
  }

  @override
  String calendarDeleteFailed(String error) {
    return 'Nie udało się usunąć kalendarza: $error';
  }

  @override
  String get newEvent => 'Nowe wydarzenie';

  @override
  String get refreshCalendar => 'Odśwież kalendarz';

  @override
  String get openInProvider => 'Otwórz u dostawcy';

  @override
  String get linkedResources => 'Połączone zasoby';

  @override
  String get noLinkedResources => 'Brak połączonych zasobów';

  @override
  String get attachments => 'Załączniki';

  @override
  String get attachmentsNotLoaded => 'Załączniki nie zostały wczytane';

  @override
  String get hideFromSchedule => 'Ukryj w harmonogramie';

  @override
  String get showInSchedule => 'Pokaż w harmonogramie';

  @override
  String get noCalendarsSynced =>
      'Nie zsynchronizowano jeszcze żadnych kalendarzy.';

  @override
  String get allDay => 'Cały dzień';

  @override
  String moreItems(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '+$countString więcej';
  }

  @override
  String get noEventsOrTasks => 'Brak wydarzeń i zadań';

  @override
  String get scheduleLoading => 'Wczytywanie harmonogramu…';

  @override
  String get scheduleUnavailable => 'Harmonogram niedostępny';

  @override
  String get scheduleNoSources => 'Brak widocznych kalendarzy i list zadań';

  @override
  String get scheduleNoSourcesDescription =>
      'Wybierz w ustawieniach, co ma być widoczne, a następnie odśwież.';

  @override
  String get scheduleNoVisibleSources =>
      'Brak widocznych kalendarzy, list zadań i dzienników';

  @override
  String get scheduleNoSearchResults => 'Brak pasujących wydarzeń i zadań';

  @override
  String get scheduleNoMatchingItems =>
      'Brak pasujących wydarzeń, zadań i wpisów w dzienniku';

  @override
  String get scheduleNoSearchResultsDescription =>
      'Zmień wyszukiwane hasło lub wyczyść bieżące filtry.';

  @override
  String get refresh => 'Odśwież';

  @override
  String get trayOpenBusyMax => 'Otwórz BusyMax';

  @override
  String get trayShowBusyMax => 'Pokaż BusyMax';

  @override
  String get trayNewEvent => 'Nowe wydarzenie…';

  @override
  String get trayNewTask => 'Nowe zadanie…';

  @override
  String get trayToday => 'Dzisiaj';

  @override
  String get trayAllDay => 'Cały dzień';

  @override
  String get trayNow => 'Teraz';

  @override
  String get trayCalendarEvent => 'Wydarzenie w kalendarzu';

  @override
  String get trayUntitledEvent => 'Wydarzenie bez tytułu';

  @override
  String get trayNothingElseToday => 'Na dzisiaj to wszystko';

  @override
  String trayTasksDueToday(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString zadania na dzisiaj',
      many: '$countString zadań na dzisiaj',
      few: '$countString zadania na dzisiaj',
      one: '$countString zadanie na dzisiaj',
    );
    return '$_temp0';
  }

  @override
  String get trayOpenTodayAgenda => 'Otwórz dzisiejszy plan dnia';

  @override
  String get traySyncNow => 'Synchronizuj teraz';

  @override
  String get traySyncing => 'Synchronizowanie…';

  @override
  String get trayNotConnected => 'Brak połączenia';

  @override
  String get trayNotYetSynced => 'Jeszcze nie zsynchronizowano';

  @override
  String get trayLastSyncedJustNow => 'Ostatnia synchronizacja: przed chwilą';

  @override
  String trayLastSyncedMinutesAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ostatnia synchronizacja: $countString minuty temu',
      many: 'Ostatnia synchronizacja: $countString minut temu',
      few: 'Ostatnia synchronizacja: $countString minuty temu',
      one: 'Ostatnia synchronizacja: $countString minutę temu',
    );
    return '$_temp0';
  }

  @override
  String trayLastSyncedHoursAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ostatnia synchronizacja: $countString godziny temu',
      many: 'Ostatnia synchronizacja: $countString godzin temu',
      few: 'Ostatnia synchronizacja: $countString godziny temu',
      one: 'Ostatnia synchronizacja: $countString godzinę temu',
    );
    return '$_temp0';
  }

  @override
  String trayLastSyncedDaysAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ostatnia synchronizacja: $countString dnia temu',
      many: 'Ostatnia synchronizacja: $countString dni temu',
      few: 'Ostatnia synchronizacja: $countString dni temu',
      one: 'Ostatnia synchronizacja: $countString dzień temu',
    );
    return '$_temp0';
  }

  @override
  String get traySettings => 'Ustawienia';

  @override
  String get trayQuitBusyMax => 'Zakończ BusyMax';

  @override
  String get agendaLoadMoreOverdue => 'Wczytaj więcej zaległych zadań';

  @override
  String get agendaLoadMoreNoDate => 'Wczytaj więcej zadań bez daty';

  @override
  String get viewDay => 'Dzień';

  @override
  String get viewWeek => 'Tydzień';

  @override
  String get viewMonth => 'Miesiąc';

  @override
  String get viewYear => 'Rok';

  @override
  String get viewAgenda => 'Plan dnia';

  @override
  String get scheduleSettings => 'Harmonogram';

  @override
  String get scheduleDisplaySettings => 'Wyświetlanie harmonogramu';

  @override
  String get newEventsAndTasks => 'Nowe wydarzenia i zadania';

  @override
  String get defaultCalendar => 'Domyślny kalendarz';

  @override
  String get defaultTaskList => 'Domyślna lista zadań';

  @override
  String get lastUsed => 'Ostatnio używane';

  @override
  String get scheduleDisplayHoursDescription =>
      'Widoki dnia i tygodnia otwierają się w tym zakresie godzin. Wcześniejsze i późniejsze elementy rozszerzają zakres w razie potrzeby.';

  @override
  String get scheduleDayStartsAt => 'Początek dnia';

  @override
  String get scheduleDayEndsAt => 'Koniec dnia';

  @override
  String get sourceCalendar => 'Kalendarz';

  @override
  String get sourceTaskList => 'Lista zadań';

  @override
  String get createChoiceTitle => 'Utwórz';

  @override
  String get createEventAtTime => 'Wydarzenie';

  @override
  String get createTaskAtDate => 'Zadanie';

  @override
  String get editEvent => 'Edytuj wydarzenie';

  @override
  String get eventTitle => 'Tytuł wydarzenia';

  @override
  String get location => 'Lokalizacja';

  @override
  String get timeSlot => 'Przedział czasowy';

  @override
  String get startDateTime => 'Data i godzina rozpoczęcia';

  @override
  String get endDateTime => 'Data i godzina zakończenia';

  @override
  String get doesNotRepeat => 'Nie powtarza się';

  @override
  String get defaultReminder => 'Domyślne przypomnienie';

  @override
  String get guests => 'Uczestnicy';

  @override
  String get noGuests => 'Brak uczestników';

  @override
  String get attendeeRequired => 'Wymagany';

  @override
  String get attendeeOptional => 'Opcjonalny';

  @override
  String get meetingSection => 'Spotkanie';

  @override
  String get addGoogleMeet => 'Dodaj Google Meet';

  @override
  String get addTeamsMeeting => 'Dodaj spotkanie Microsoft Teams';

  @override
  String get onlineMeetingAdded => 'Dodano spotkanie online';

  @override
  String get requestResponses => 'Poproś o odpowiedź';

  @override
  String get requestResponsesDescription =>
      'Poproś uczestników o odpowiedź na zaproszenie.';

  @override
  String get hideGuestList => 'Ukryj listę uczestników';

  @override
  String get hideGuestListDescription =>
      'Uczestnicy nie widzą, kto jeszcze został zaproszony.';

  @override
  String get allowNewTimeProposals => 'Zezwalaj na proponowanie innego terminu';

  @override
  String get allowNewTimeProposalsDescription =>
      'Uczestnicy mogą zaproponować inny termin spotkania.';

  @override
  String get notifyGuestsTitle => 'Powiadomić uczestników?';

  @override
  String get notifyGuestsSaveMessage =>
      'To spotkanie ma uczestników. Wysłać zaproszenia lub aktualizacje wydarzenia po zapisaniu?';

  @override
  String get notifyGuestsDeleteMessage =>
      'To spotkanie ma uczestników. Wysłać powiadomienie o odwołaniu po usunięciu?';

  @override
  String get sendUpdates => 'Wyślij aktualizacje';

  @override
  String get sendCancellation => 'Wyślij powiadomienie o odwołaniu';

  @override
  String get doNotSend => 'Nie wysyłaj';

  @override
  String get microsoftNotifyGuestsSaveTitle => 'Zapisać spotkanie?';

  @override
  String get microsoftNotifyGuestsSaveMessage =>
      'Microsoft wyśle uczestnikom zaproszenia lub aktualizacje wydarzenia.';

  @override
  String get microsoftNotifyGuestsDeleteTitle => 'Usunąć spotkanie?';

  @override
  String get microsoftNotifyGuestsDeleteMessage =>
      'Microsoft wyśle uczestnikom powiadomienie o odwołaniu.';

  @override
  String get organizer => 'Organizator';

  @override
  String get yourResponse => 'Twoja odpowiedź';

  @override
  String get guestResponses => 'Odpowiedzi uczestników';

  @override
  String get respond => 'Odpowiedz';

  @override
  String get acceptInvitation => 'Zaakceptuj';

  @override
  String get tentativeInvitation => 'Zaakceptuj wstępnie';

  @override
  String get declineInvitation => 'Odrzuć';

  @override
  String get joinMeeting => 'Dołącz do spotkania';

  @override
  String get responseAccepted => 'Zaakceptowano';

  @override
  String get responseTentative => 'Wstępnie zaakceptowano';

  @override
  String get responseDeclined => 'Odrzucono';

  @override
  String get responseNeedsAction => 'Oczekiwanie na odpowiedź';

  @override
  String get responseNotResponded => 'Brak odpowiedzi';

  @override
  String get responseOrganizer => 'Organizator';

  @override
  String invitationResponseFailed(String error) {
    return 'Nie udało się wysłać odpowiedzi: $error';
  }

  @override
  String get joinMeetingFailed => 'Nie udało się otworzyć linku do spotkania.';

  @override
  String get description => 'Opis';

  @override
  String get availabilityShowAs => 'Dostępność / Pokaż jako';

  @override
  String get busy => 'Zajęty';

  @override
  String get visibility => 'Widoczność';

  @override
  String get defaultVisibility => 'Domyślna widoczność';

  @override
  String get conference => 'Konferencja';

  @override
  String get noConference => 'Brak konferencji';

  @override
  String get providerCalendar => 'Kalendarz u dostawcy';

  @override
  String get formatBoldShortLabel => 'B';

  @override
  String get formatBoldTooltip => 'Pogrubienie';

  @override
  String get formatItalicShortLabel => 'I';

  @override
  String get formatItalicTooltip => 'Kursywa';

  @override
  String get formatUnderlineShortLabel => 'U';

  @override
  String get formatUnderlineTooltip => 'Podkreślenie';

  @override
  String reminderMinutesBefore(int minutes) {
    final intl.NumberFormat minutesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String minutesString = minutesNumberFormat.format(minutes);

    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutesString minuty wcześniej',
      many: '$minutesString minut wcześniej',
      few: '$minutesString minuty wcześniej',
      one: '$minutesString minutę wcześniej',
    );
    return '$_temp0';
  }

  @override
  String get reminderAtStart => 'W momencie rozpoczęcia';

  @override
  String reminderHoursBefore(int hours) {
    final intl.NumberFormat hoursNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String hoursString = hoursNumberFormat.format(hours);

    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hoursString godziny wcześniej',
      many: '$hoursString godzin wcześniej',
      few: '$hoursString godziny wcześniej',
      one: '$hoursString godzinę wcześniej',
    );
    return '$_temp0';
  }

  @override
  String reminderDaysBefore(int days) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);

    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$daysString dnia wcześniej',
      many: '$daysString dni wcześniej',
      few: '$daysString dni wcześniej',
      one: '$daysString dzień wcześniej',
    );
    return '$_temp0';
  }

  @override
  String get availabilityFree => 'Wolny';

  @override
  String get availabilityTentative => 'Wstępnie zajęty';

  @override
  String get availabilityOutOfOffice => 'Poza biurem';

  @override
  String get availabilityWorkingElsewhere => 'Praca w innym miejscu';

  @override
  String get visibilityDefault => 'Domyślna';

  @override
  String get visibilityPublic => 'Publiczna';

  @override
  String get visibilityPrivate => 'Prywatna';

  @override
  String get visibilityConfidential => 'Poufna';

  @override
  String get sensitivityNormal => 'Zwykła';

  @override
  String get sensitivityPersonal => 'Osobista';

  @override
  String get tasks => 'Zadania';

  @override
  String get allTasks => 'Wszystkie zadania';

  @override
  String tasksInList(String title) {
    return 'Zadania na liście $title';
  }

  @override
  String get taskLists => 'Listy zadań';

  @override
  String get navigation => 'Nawigacja';

  @override
  String get mainMenu => 'Menu główne';

  @override
  String get keyboardShortcuts => 'Skróty klawiszowe';

  @override
  String get shortcutGroupGeneral => 'Ogólne';

  @override
  String get shortcutKeyboardShortcutsDescription => 'Pokaż tę listę skrótów';

  @override
  String get shortcutGroupNavigation => 'Nawigacja';

  @override
  String get shortcutNextPeriod => 'Następny okres';

  @override
  String get shortcutNextPeriodDescription =>
      'Następny tydzień w widoku tygodnia, następny miesiąc w widoku miesiąca itd.';

  @override
  String get shortcutPreviousPeriod => 'Poprzedni okres';

  @override
  String get shortcutPreviousPeriodDescription =>
      'Poprzedni tydzień w widoku tygodnia, poprzedni miesiąc w widoku miesiąca itd.';

  @override
  String get shortcutJumpToToday => 'Przejdź do dzisiaj';

  @override
  String get shortcutGroupView => 'Widok';

  @override
  String get viewSelector => 'Widok';

  @override
  String get shortcutDayView => 'Widok dnia';

  @override
  String get shortcutWeekView => 'Widok tygodnia';

  @override
  String get shortcutMonthView => 'Widok miesiąca';

  @override
  String get shortcutYearView => 'Widok roku';

  @override
  String get shortcutAgendaView => 'Widok planu dnia';

  @override
  String get shortcutGroupCreateAndEdit => 'Tworzenie i edycja';

  @override
  String get shortcutSaveItem => 'Zapisz wydarzenie lub zadanie';

  @override
  String get shortcutDeleteItem => 'Usuń wydarzenie lub zadanie';

  @override
  String get shortcutGroupTaskEditing => 'Edycja zadań';

  @override
  String get shortcutCancelEditing => 'Anuluj edycję';

  @override
  String get shortcutCancelEditingDescription =>
      'Zamknij edycję lub szczegóły zadania';

  @override
  String get aboutBusyMax => 'O BusyMax';

  @override
  String get aboutBusyMaxDescription => 'Kalendarz i zadania';

  @override
  String get aboutAppInformation => 'Informacje o aplikacji';

  @override
  String get license => 'Licencja';

  @override
  String get apacheLicenseName => 'Apache License 2.0';

  @override
  String get website => 'Strona internetowa';

  @override
  String get sourceCode => 'Kod źródłowy';

  @override
  String get reportAnIssue => 'Zgłoś problem';

  @override
  String get sendFeedback => 'Wyślij opinię';

  @override
  String get feedbackSubmit => 'Wyślij';

  @override
  String get feedbackCategory => 'Kategoria';

  @override
  String get feedbackSelectCategory => 'Wybierz kategorię';

  @override
  String get feedbackCategoryProblem => 'Problem lub błąd';

  @override
  String get feedbackCategoryFeature => 'Propozycja funkcji';

  @override
  String get feedbackCategoryPrivacySecurity =>
      'Kwestia prywatności lub bezpieczeństwa';

  @override
  String get feedbackCategoryUsability => 'Problem z obsługą';

  @override
  String get feedbackCategoryOther => 'Inne';

  @override
  String get feedbackSubject => 'Temat';

  @override
  String get feedbackDetailedMessage => 'Szczegółowy opis';

  @override
  String get feedbackReplyEmail => 'Adres e-mail do odpowiedzi (opcjonalnie)';

  @override
  String get feedbackIncludeTechnicalDetails => 'Dołącz informacje techniczne';

  @override
  String get feedbackTechnicalDetailsDisclosure =>
      'Dodaje tylko nazwę i wersję systemu operacyjnego oraz język aplikacji. Nie dołącza dzienników, danych kont, nazw plików ani innych danych diagnostycznych.';

  @override
  String get feedbackCategoryRequired => 'Wybierz kategorię.';

  @override
  String get feedbackSubjectLengthError =>
      'Temat musi mieć od 3 do 120 znaków.';

  @override
  String get feedbackMessageLengthError =>
      'Wiadomość musi mieć od 10 do 5000 znaków.';

  @override
  String get feedbackInvalidEmail => 'Wpisz prawidłowy adres e-mail.';

  @override
  String get feedbackConnectionError =>
      'Nie udało się połączyć z BusyStack. Sprawdź połączenie i spróbuj ponownie.';

  @override
  String get feedbackTimeoutError =>
      'Upłynął limit czasu żądania. Twoja opinia nie została usunięta; spróbuj ponownie.';

  @override
  String get feedbackRateLimitedError =>
      'Z tej sieci wysłano zbyt wiele opinii. Poczekaj i spróbuj ponownie.';

  @override
  String get feedbackRejectedError =>
      'Serwer odrzucił zgłoszenie. Sprawdź pola i spróbuj ponownie.';

  @override
  String get feedbackServerError =>
      'BusyStack nie może teraz przyjąć Twojej opinii. Jej treść nie została usunięta; spróbuj ponownie.';

  @override
  String feedbackSuccess(String id) {
    return 'Wysłano opinię. Numer zgłoszenia: $id';
  }

  @override
  String get toggleSidebar => 'Pokaż lub ukryj panel boczny';

  @override
  String get showSidebar => 'Pokaż panel boczny';

  @override
  String get hideSidebar => 'Ukryj panel boczny';

  @override
  String get accounts => 'Konta';

  @override
  String get currentAccount => 'Bieżące konto';

  @override
  String get switchAccount => 'Przełącz konto';

  @override
  String get addGoogleAccount => 'Dodaj konto Google';

  @override
  String get addMicrosoftAccount => 'Dodaj konto Microsoft';

  @override
  String get googleProvider => 'Google';

  @override
  String get microsoftProvider => 'Microsoft';

  @override
  String get signedInAccount => 'Zalogowano';

  @override
  String get removeAccount => 'Usuń konto…';

  @override
  String get removingAccount => 'Usuwanie konta…';

  @override
  String get removeAccountDescription =>
      'Zatrzymaj synchronizację i usuń dane tego konta z urządzenia.';

  @override
  String removeAccountTitle(String account) {
    return 'Usunąć konto $account z BusyMax?';
  }

  @override
  String get removeAccountConfirmation =>
      'Spowoduje to usunięcie z tego urządzenia zapisanych w pamięci podręcznej zadań, kalendarzy, wydarzeń, przypomnień i oczekujących zmian offline. Niezsynchronizowane zmiany zostaną utracone. Kopie kalendarzy, wydarzeń, list zadań i zadań u dostawcy nie zostaną usunięte.';

  @override
  String get revokeGoogleAccess =>
      'Odbierz również BusyMax dostęp do tego konta Google';

  @override
  String get revokeGoogleAccessDescription =>
      'Przed ponownym połączeniem trzeba będzie jeszcze raz przyznać dostęp.';

  @override
  String get removeAccountAction => 'Usuń konto';

  @override
  String get removeAccountFailed =>
      'Nie udało się zakończyć usuwania konta. Spróbuj ponownie.';

  @override
  String get accountRemovedGoogleRevokeFailed =>
      'Konto usunięto z tego urządzenia, ale BusyMax nie mógł odebrać dostępu do Google. Możesz go odebrać w ustawieniach konta Google.';

  @override
  String get newTaskList => 'Nowa lista zadań';

  @override
  String taskListCreateFailed(String error) {
    return 'Nie udało się utworzyć listy zadań: $error';
  }

  @override
  String taskListRenameFailed(String error) {
    return 'Nie udało się zmienić nazwy listy zadań: $error';
  }

  @override
  String taskListDeleteFailed(String error) {
    return 'Nie udało się usunąć listy zadań: $error';
  }

  @override
  String get taskListPendingChangesPreventRemoval =>
      'Przed usunięciem listy zsynchronizuj konto lub rozwiąż zablokowane zmiany tej listy zadań w Diagnostyce.';

  @override
  String get signInToViewTaskLists =>
      'Zaloguj się, aby wyświetlić listy zadań.';

  @override
  String get noTaskListsSynced =>
      'Nie zsynchronizowano jeszcze żadnych list zadań.';

  @override
  String get listActions => 'Działania na liście';

  @override
  String get rename => 'Zmień nazwę';

  @override
  String get delete => 'Usuń';

  @override
  String get renameList => 'Zmień nazwę listy';

  @override
  String get deleteList => 'Usuń listę';

  @override
  String get unshare => 'Cofnij udostępnienie';

  @override
  String get readOnlyTaskListCannotRename =>
      'Ta lista zadań jest tylko do odczytu i nie można zmienić jej nazwy.';

  @override
  String get taskListCannotDelete =>
      'Nie masz uprawnień do usunięcia tej listy zadań.';

  @override
  String get builtInMicrosoftList => 'Wbudowana';

  @override
  String get builtInMicrosoftListCannotRenameDelete =>
      'Nie można zmieniać nazw ani usuwać wbudowanych list Microsoft To Do.';

  @override
  String deleteListConfirmation(String title) {
    return 'Usunąć „$title” z Zadań Google?';
  }

  @override
  String deleteTaskListConfirmation(String title) {
    return 'Usunąć „$title” wraz ze wszystkimi zadaniami?';
  }

  @override
  String unshareTaskListConfirmation(String title) {
    return 'Cofnąć udostępnienie „$title” temu kontu?';
  }

  @override
  String get deleteEvent => 'Usuń wydarzenie';

  @override
  String get title => 'Tytuł';

  @override
  String get create => 'Utwórz';

  @override
  String get newTask => 'Nowe zadanie';

  @override
  String get clearCompleted => 'Wyczyść ukończone';

  @override
  String get refreshList => 'Odśwież listę';

  @override
  String get refreshAll => 'Odśwież wszystko';

  @override
  String get refreshAccount => 'Odśwież konto';

  @override
  String get refreshCollection => 'Odśwież kolekcję';

  @override
  String get syncPartiallyCompleted => 'Odświeżanie zakończone częściowo';

  @override
  String get syncDeferred => 'Odświeżanie odłożone';

  @override
  String get syncPendingChanges => 'Oczekujące zmiany lokalne';

  @override
  String get syncFailedLocalChanges =>
      'Nie udało się zsynchronizować niektórych zmian lokalnych';

  @override
  String get syncQueued => 'Odświeżanie w kolejce';

  @override
  String get syncNotYetRefreshed => 'Jeszcze nie synchronizowano';

  @override
  String syncLastRefreshed(String date) {
    return 'Ostatnio odświeżono $date';
  }

  @override
  String get scheduleCoverageWarning => 'Niektórych wydarzeń może brakować.';

  @override
  String get listRefreshed => 'Odświeżono listę.';

  @override
  String exportedFile(String path) {
    return 'Wyeksportowano do $path';
  }

  @override
  String exportFailed(String error) {
    return 'Eksport nie powiódł się: $error';
  }

  @override
  String refreshFailed(String error) {
    return 'Odświeżanie nie powiodło się: $error';
  }

  @override
  String get selectOrCreateTaskList =>
      'Wybierz lub utwórz listę zadań, aby rozpocząć.';

  @override
  String get signInToViewTasks => 'Zaloguj się, aby wyświetlić zadania.';

  @override
  String get noTasks => 'Brak zadań.';

  @override
  String get noTasksYet => 'Nie ma jeszcze zadań';

  @override
  String get noTasksYetMessage =>
      'Utwórz zadanie lub odśwież konta, aby rozpocząć.';

  @override
  String get noTasksInList => 'Brak zadań na tej liście.';

  @override
  String get overdue => 'Zaległe';

  @override
  String get today => 'Dzisiaj';

  @override
  String get tomorrow => 'Jutro';

  @override
  String get upcoming => 'Nadchodzące';

  @override
  String get noDate => 'Bez daty';

  @override
  String get completed => 'Ukończone';

  @override
  String duePrefix(String date) {
    return 'Termin: $date';
  }

  @override
  String dateTimeDisplay(String date, String time) {
    return '$date · $time';
  }

  @override
  String get taskDetails => 'Szczegóły zadania';

  @override
  String get editTask => 'Edytuj zadanie';

  @override
  String get noTaskSelected => 'Nie wybrano zadania.';

  @override
  String get noTaskSelectedHelper =>
      'Wybierz zadanie, aby wyświetlić i edytować szczegóły.';

  @override
  String get taskUnavailable => 'Zadanie niedostępne.';

  @override
  String get signInToEditTasks => 'Zaloguj się, aby edytować zadania.';

  @override
  String get refreshTask => 'Odśwież zadanie';

  @override
  String get primarySection => 'Podstawowe';

  @override
  String get statusSection => 'Stan';

  @override
  String get openStatus => 'Otwarte';

  @override
  String get doneStatus => 'Wykonane';

  @override
  String get taskStatus => 'Stan';

  @override
  String get taskStatusNone => 'Brak stanu';

  @override
  String get taskStatusNeedsAction => 'Wymaga działania';

  @override
  String get taskStatusInProcess => 'W toku';

  @override
  String get taskStatusCompleted => 'Ukończone';

  @override
  String get taskStatusCancelled => 'Anulowane';

  @override
  String completionPercent(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return 'Ukończono $percentString%';
  }

  @override
  String get completionDate => 'Data ukończenia';

  @override
  String get priority => 'Priorytet';

  @override
  String get priorityNone => 'Brak priorytetu';

  @override
  String priorityHighValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Priorytet $priorityString · Wysoki';
  }

  @override
  String priorityMediumValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Priorytet $priorityString · Średni';
  }

  @override
  String priorityLowValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Priorytet $priorityString · Niski';
  }

  @override
  String get taskUrl => 'URL';

  @override
  String get invalidTaskUrl =>
      'Wpisz bezwzględny adres URL, łącznie ze schematem.';

  @override
  String get classification => 'Klasyfikacja';

  @override
  String get classificationPublic => 'Po udostępnieniu pokazuj całe zadanie';

  @override
  String get classificationConfidential =>
      'Po udostępnieniu pokazuj tylko zajęty termin';

  @override
  String get classificationPrivate => 'Po udostępnieniu ukrywaj to zadanie';

  @override
  String get pinTask => 'Przypnij zadanie';

  @override
  String get notes => 'Notatki';

  @override
  String get dueDate => 'Termin wykonania';

  @override
  String get clearDueDate => 'Wyczyść termin wykonania';

  @override
  String get dueTime => 'Godzina wykonania';

  @override
  String get startDate => 'Data rozpoczęcia';

  @override
  String get startTime => 'Godzina rozpoczęcia';

  @override
  String get endDate => 'Data zakończenia';

  @override
  String get endTime => 'Godzina zakończenia';

  @override
  String get reminderDate => 'Data przypomnienia';

  @override
  String get reminderTime => 'Godzina przypomnienia';

  @override
  String get reminder => 'Przypomnienie';

  @override
  String get addReminder => 'Dodaj przypomnienie';

  @override
  String get reminders => 'Przypomnienia';

  @override
  String get noReminders => 'Brak przypomnień';

  @override
  String get editReminder => 'Edytuj przypomnienie';

  @override
  String get beforeTaskStarts => 'Przed rozpoczęciem zadania';

  @override
  String get beforeTaskDue => 'Przed terminem wykonania zadania';

  @override
  String get afterTaskStarts => 'Po rozpoczęciu zadania';

  @override
  String get afterTaskDue => 'Po terminie wykonania zadania';

  @override
  String get relativeToTaskStart => 'Względem daty rozpoczęcia zadania';

  @override
  String get relativeToTaskDue => 'Względem terminu wykonania zadania';

  @override
  String get reminderTimeOfDay => 'Pora dnia';

  @override
  String get absoluteReminder => 'W określonym dniu i o określonej godzinie';

  @override
  String get reminderAmount => 'Liczba jednostek';

  @override
  String get reminderUnit => 'Jednostka';

  @override
  String get reminderUnitSeconds => 'Sekundy';

  @override
  String get reminderUnitMinutes => 'Minuty';

  @override
  String get reminderUnitHours => 'Godziny';

  @override
  String get reminderUnitDays => 'Dni';

  @override
  String get reminderUnitWeeks => 'Tygodnie';

  @override
  String get reminderAtTaskStart => 'W momencie rozpoczęcia zadania';

  @override
  String get reminderAtTaskDue => 'W terminie wykonania zadania';

  @override
  String get unsupportedReminder =>
      'Ten typ przypomnienia jest zachowywany, ale nie można edytować jego terminu.';

  @override
  String get relatedRemindersTitle => 'Zachować powiązane przypomnienia?';

  @override
  String relatedRemindersDescription(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Liczba przypomnień powiązanych z tą datą: $countString. Zachować je z obecną datą i godziną?';
  }

  @override
  String get discardRelatedReminders => 'Usuń przypomnienia';

  @override
  String get keepRelatedReminders => 'Zachowaj przypomnienia';

  @override
  String get addGuest => 'Dodaj uczestnika';

  @override
  String get addGuestEmail => 'Dodaj adres e-mail uczestnika';

  @override
  String get removeReminder => 'Usuń przypomnienie';

  @override
  String get off => 'Wyłączone';

  @override
  String get repeat => 'Powtarzanie';

  @override
  String get repeatNone => 'Bez powtarzania';

  @override
  String get noneValue => 'Brak';

  @override
  String get repeatDaily => 'Codziennie';

  @override
  String get repeatWeekly => 'Co tydzień';

  @override
  String get repeatMonthly => 'Co miesiąc';

  @override
  String get repeatYearly => 'Co rok';

  @override
  String get repeatEvery => 'Odstęp';

  @override
  String get repeatOn => 'Powtarzaj w dniach';

  @override
  String get repeatEnd => 'Koniec powtarzania';

  @override
  String get repeatNever => 'Nigdy';

  @override
  String get repeatUntil => 'W określonym dniu';

  @override
  String get repeatAfter => 'Po określonej liczbie wystąpień';

  @override
  String get repeatCount => 'Liczba wystąpień';

  @override
  String get repeatDayOfMonth => 'Dni miesiąca';

  @override
  String get repeatMonths => 'Miesiące';

  @override
  String get repeatOrdinal => 'Kolejność dnia tygodnia';

  @override
  String get repeatSpecificDays => 'Wybrane dni';

  @override
  String get repeatFirst => 'Pierwszy';

  @override
  String get repeatSecond => 'Drugi';

  @override
  String get repeatThird => 'Trzeci';

  @override
  String get repeatFourth => 'Czwarty';

  @override
  String get repeatFifth => 'Piąty';

  @override
  String get repeatSecondToLast => 'Przedostatni';

  @override
  String get repeatLast => 'Ostatni';

  @override
  String get repeatAnyDay => 'Dzień';

  @override
  String get repeatWeekday => 'Dzień roboczy';

  @override
  String get repeatWeekendDay => 'Dzień weekendu';

  @override
  String repeatOrdinalDaySummary(String dayKey, String day) {
    String _temp0 = intl.Intl.selectLogic(dayKey, {
      'firstMO': 'w pierwszy poniedziałek',
      'firstTU': 'w pierwszy wtorek',
      'firstWE': 'w pierwszą środę',
      'firstTH': 'w pierwszy czwartek',
      'firstFR': 'w pierwszy piątek',
      'firstSA': 'w pierwszą sobotę',
      'firstSU': 'w pierwszą niedzielę',
      'firstday': 'w pierwszy dzień',
      'firstweekday': 'w pierwszy dzień roboczy',
      'firstweekend': 'w pierwszy dzień weekendu',
      'secondMO': 'w drugi poniedziałek',
      'secondTU': 'w drugi wtorek',
      'secondWE': 'w drugą środę',
      'secondTH': 'w drugi czwartek',
      'secondFR': 'w drugi piątek',
      'secondSA': 'w drugą sobotę',
      'secondSU': 'w drugą niedzielę',
      'secondday': 'w drugi dzień',
      'secondweekday': 'w drugi dzień roboczy',
      'secondweekend': 'w drugi dzień weekendu',
      'thirdMO': 'w trzeci poniedziałek',
      'thirdTU': 'w trzeci wtorek',
      'thirdWE': 'w trzecią środę',
      'thirdTH': 'w trzeci czwartek',
      'thirdFR': 'w trzeci piątek',
      'thirdSA': 'w trzecią sobotę',
      'thirdSU': 'w trzecią niedzielę',
      'thirdday': 'w trzeci dzień',
      'thirdweekday': 'w trzeci dzień roboczy',
      'thirdweekend': 'w trzeci dzień weekendu',
      'fourthMO': 'w czwarty poniedziałek',
      'fourthTU': 'w czwarty wtorek',
      'fourthWE': 'w czwartą środę',
      'fourthTH': 'w czwarty czwartek',
      'fourthFR': 'w czwarty piątek',
      'fourthSA': 'w czwartą sobotę',
      'fourthSU': 'w czwartą niedzielę',
      'fourthday': 'w czwarty dzień',
      'fourthweekday': 'w czwarty dzień roboczy',
      'fourthweekend': 'w czwarty dzień weekendu',
      'fifthMO': 'w piąty poniedziałek',
      'fifthTU': 'w piąty wtorek',
      'fifthWE': 'w piątą środę',
      'fifthTH': 'w piąty czwartek',
      'fifthFR': 'w piąty piątek',
      'fifthSA': 'w piątą sobotę',
      'fifthSU': 'w piątą niedzielę',
      'fifthday': 'w piąty dzień',
      'fifthweekday': 'w piąty dzień roboczy',
      'fifthweekend': 'w piąty dzień weekendu',
      'secondToLastMO': 'w przedostatni poniedziałek',
      'secondToLastTU': 'w przedostatni wtorek',
      'secondToLastWE': 'w przedostatnią środę',
      'secondToLastTH': 'w przedostatni czwartek',
      'secondToLastFR': 'w przedostatni piątek',
      'secondToLastSA': 'w przedostatnią sobotę',
      'secondToLastSU': 'w przedostatnią niedzielę',
      'secondToLastday': 'w przedostatni dzień',
      'secondToLastweekday': 'w przedostatni dzień roboczy',
      'secondToLastweekend': 'w przedostatni dzień weekendu',
      'lastMO': 'w ostatni poniedziałek',
      'lastTU': 'w ostatni wtorek',
      'lastWE': 'w ostatnią środę',
      'lastTH': 'w ostatni czwartek',
      'lastFR': 'w ostatni piątek',
      'lastSA': 'w ostatnią sobotę',
      'lastSU': 'w ostatnią niedzielę',
      'lastday': 'w ostatni dzień',
      'lastweekday': 'w ostatni dzień roboczy',
      'lastweekend': 'w ostatni dzień weekendu',
      'other': 'w $day',
    });
    return '$_temp0';
  }

  @override
  String repeatEveryDays(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Co $countString dnia',
      many: 'Co $countString dni',
      few: 'Co $countString dni',
      one: 'Codziennie',
    );
    return '$_temp0';
  }

  @override
  String repeatEveryWeeks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Co $countString tygodnia',
      many: 'Co $countString tygodni',
      few: 'Co $countString tygodnie',
      one: 'Co tydzień',
    );
    return '$_temp0';
  }

  @override
  String repeatEveryMonths(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Co $countString miesiąca',
      many: 'Co $countString miesięcy',
      few: 'Co $countString miesiące',
      one: 'Co miesiąc',
    );
    return '$_temp0';
  }

  @override
  String repeatEveryYears(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Co $countString roku',
      many: 'Co $countString lat',
      few: 'Co $countString lata',
      one: 'Co rok',
    );
    return '$_temp0';
  }

  @override
  String repeatOnDaysSummary(String days) {
    return '$days';
  }

  @override
  String repeatOnMonthDaysSummary(String days) {
    return '$days. dnia miesiąca';
  }

  @override
  String repeatOnOrdinalSummary(String position, String days) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': '$days',
      'second': '$days',
      'third': '$days',
      'fourth': '$days',
      'fifth': '$days',
      'secondToLast': '$days',
      'last': '$days',
      'other': '$days',
    });
    return '$_temp0';
  }

  @override
  String repeatInMonthsSummary(String months) {
    return 'w miesiącach: $months';
  }

  @override
  String repeatTimesSummary(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString raza',
      many: '$countString razy',
      few: '$countString razy',
      one: '$countString raz',
    );
    return '$_temp0';
  }

  @override
  String repeatUntilSummary(String date) {
    return 'do $date';
  }

  @override
  String get unsupportedRecurrencePreserved =>
      'Ta reguła powtarzania korzysta z opcji, których ten edytor nie zmienia.';

  @override
  String get taskRecurrenceDestinationUnsupported =>
      'Ta lista nie obsługuje tego wzorca powtarzania. Zmień wzorzec lub wybierz inną listę.';

  @override
  String get taskRecurrenceRequiresDate =>
      'Dodaj datę rozpoczęcia lub termin wykonania, aby użyć tego wzorca, albo wyłącz powtarzanie.';

  @override
  String recurrenceUnsupportedByProvider(String provider) {
    return 'Tego powtarzania nie można użyć u dostawcy $provider.';
  }

  @override
  String get importance => 'Ważność';

  @override
  String get importanceLow => 'Niska';

  @override
  String get importanceNormal => 'Zwykła';

  @override
  String get importanceHigh => 'Wysoka';

  @override
  String get categories => 'Kategorie';

  @override
  String get scheduleSection => 'Harmonogram';

  @override
  String get dueGroup => 'Termin wykonania';

  @override
  String get startGroup => 'Rozpoczęcie';

  @override
  String get reminderGroup => 'Przypomnienie';

  @override
  String get organizationSection => 'Organizacja';

  @override
  String get actionsSection => 'Działania';

  @override
  String get advancedSection => 'Zaawansowane';

  @override
  String get addCategory => 'Dodaj kategorię';

  @override
  String get list => 'Lista';

  @override
  String get microsoftMoveUnsupported =>
      'W tej wersji przenoszenie między listami nie jest obsługiwane dla kont Microsoft To Do.';

  @override
  String get createSubtask => 'Utwórz podzadanie';

  @override
  String get subtasks => 'Podzadania';

  @override
  String get duplicateTask => 'Duplikuj zadanie';

  @override
  String get taskDuplicated => 'Zduplikowano zadanie.';

  @override
  String taskDuplicateFailed(String error) {
    return 'Nie udało się zduplikować zadania: $error';
  }

  @override
  String get hideSubtasks => 'Ukryj podzadania';

  @override
  String get hideClosedSubtasks => 'Ukryj zamknięte podzadania';

  @override
  String get moveToTop => 'Przenieś na początek';

  @override
  String get deleteTask => 'Usuń zadanie';

  @override
  String get newSubtask => 'Nowe podzadanie';

  @override
  String deleteTaskConfirmation(String title) {
    return 'Usunąć „$title”?';
  }

  @override
  String get deleteAssignedTaskWarning =>
      'Spowoduje to również usunięcie oryginalnego zadania w Dokumentach Google lub pokojach Chat.';

  @override
  String get metadata => 'Metadane';

  @override
  String get id => 'ID';

  @override
  String get etag => 'ETag';

  @override
  String get updated => 'Zaktualizowano';

  @override
  String get parent => 'Element nadrzędny';

  @override
  String get position => 'Pozycja';

  @override
  String get webLink => 'Link internetowy';

  @override
  String get assignment => 'Przypisanie';

  @override
  String get localState => 'Stan lokalny';

  @override
  String get pendingSync => 'Oczekuje na synchronizację';

  @override
  String get synced => 'Zsynchronizowano';

  @override
  String get account => 'Konto';

  @override
  String get sync => 'Synchronizuj';

  @override
  String get forceFullResync => 'Wymuś pełną synchronizację';

  @override
  String get forceFullResyncDescription =>
      'Odtwarza stan bazowy synchronizacji kalendarzy i zadań na kwalifikujących się kontach, jeśli jest to obsługiwane, i sprawdza subskrypcje. Służy do rozwiązywania problemów z synchronizacją.';

  @override
  String get runInBackgroundWhenClosed =>
      'Kontynuuj działanie po zamknięciu okna';

  @override
  String get showTrayIcon => 'Pokaż ikonę w zasobniku systemowym';

  @override
  String get startMinimizedToTray =>
      'Uruchamiaj zminimalizowane do zasobnika systemowego';

  @override
  String get launchAtLogin => 'Uruchamiaj przy logowaniu';

  @override
  String get launchAtLoginDescription =>
      'Uruchamiaj BusyMax w tle, aby przypomnienia działały po zalogowaniu do systemu.';

  @override
  String get launchAtLoginFailed =>
      'Nie udało się zmienić ustawienia uruchamiania przy logowaniu.';

  @override
  String get requiresTrayIcon => 'Wymaga ikony w zasobniku systemowym.';

  @override
  String syncFailed(String error) {
    return 'Synchronizacja nie powiodła się: $error';
  }

  @override
  String get notifySyncFailures => 'Powiadomienia o błędach synchronizacji';

  @override
  String get notifyConflicts => 'Powiadomienia o konfliktach';

  @override
  String get notifyDueToday => 'Powiadomienia o zadaniach na dzisiaj';

  @override
  String get eventReminders => 'Przypomnienia o wydarzeniach';

  @override
  String get onState => 'Włączone';

  @override
  String get taskReminders => 'Przypomnienia o zadaniach';

  @override
  String get notificationDetailLevel => 'Szczegółowość powiadomień';

  @override
  String get notificationDetailPrivate => 'Prywatne';

  @override
  String get notificationDetailNormal => 'Zwykłe';

  @override
  String get quietHours => 'Godziny ciszy';

  @override
  String get quietHoursDescription => 'Wstrzymaj powiadomienia w tym okresie.';

  @override
  String get quietHoursStart => 'Początek godzin ciszy';

  @override
  String get quietHoursEnd => 'Koniec godzin ciszy';

  @override
  String get notifications => 'Powiadomienia';

  @override
  String get windowsNotificationsUnavailable =>
      'Powiadomienia systemu Windows są niedostępne';

  @override
  String get windowsNotificationsUnpackaged =>
      'Ta wersja deweloperska bez pakietu instalacyjnego nie może korzystać z powiadomień systemu Windows. Zainstaluj pakiet MSIX z podpisem testowym, aby przetestować przypomnienia.';

  @override
  String get windowsNotificationsInstalledFailure =>
      'BusyMax nie mógł zainicjować powiadomień systemu Windows. Przypomnienia nie będą wyświetlane do czasu rozwiązania tego problemu z instalacją.';

  @override
  String get appearance => 'Wygląd';

  @override
  String get theme => 'Motyw';

  @override
  String get themeSystem => 'Systemowy';

  @override
  String get settingsSystem => 'System';

  @override
  String get themeLight => 'Jasny';

  @override
  String get themeDark => 'Ciemny';

  @override
  String get themeFamily => 'Rodzina motywów';

  @override
  String get themeFamilyYaru => 'Natywny Ubuntu (Yaru)';

  @override
  String get localization => 'Język i region';

  @override
  String get currentLocale => 'Język aplikacji';

  @override
  String get privacy => 'Prywatność';

  @override
  String get redactTaskContentInDiagnostics =>
      'Ukrywaj treść zadań w danych diagnostycznych';

  @override
  String get developerDiagnostics => 'Diagnostyka dla deweloperów';

  @override
  String get diagnostics => 'Diagnostyka';

  @override
  String get apiInspectorDisabled => 'Pokaż inspektor API';

  @override
  String get googleTasksApi => 'API Zadań Google';

  @override
  String discoveryRevision(String revision) {
    return 'Wersja dokumentu discovery: $revision';
  }

  @override
  String get implementedMethods => 'Zaimplementowane metody';

  @override
  String get supportsTasksScopes =>
      'Obsługuje zakresy uprawnień tasks i tasks.readonly';

  @override
  String get requiresTasksScope => 'Wymaga zakresu uprawnień tasks';

  @override
  String get blockedPendingOperations => 'Zablokowane operacje oczekujące';

  @override
  String get signInToInspectPendingOperations =>
      'Zaloguj się, aby sprawdzić oczekujące operacje.';

  @override
  String get noBlockedPendingOperations =>
      'Brak zablokowanych operacji oczekujących.';

  @override
  String get operationActions => 'Działania na operacji';

  @override
  String pendingOpListId(String id) {
    return 'lista=$id';
  }

  @override
  String pendingOpTaskId(String id) {
    return 'zadanie=$id';
  }

  @override
  String pendingOpAttempts(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'próby=$countString';
  }

  @override
  String get retry => 'Ponów';

  @override
  String get discard => 'Odrzuć';

  @override
  String get discardChangesAction => 'Odrzuć zmiany';

  @override
  String get discardChanges => 'Odrzucić zmiany?';

  @override
  String get discardChangesConfirmation =>
      'Niezapisane zmiany w tym zadaniu zostaną utracone.';

  @override
  String get retryCompleted => 'Ponowienie zakończone.';

  @override
  String get discardPendingOperation => 'Odrzucić oczekującą operację?';

  @override
  String get discardPendingOperationConfirmation =>
      'Spowoduje to usunięcie zablokowanej operacji lokalnej. Następna synchronizacja odświeży dane z Zadań Google.';

  @override
  String get pendingOperationDiscarded => 'Odrzucono oczekującą operację.';

  @override
  String get syncFailureNotificationTitle =>
      'Synchronizacja BusyMax nie powiodła się';

  @override
  String syncFailureNotificationBody(String message) {
    return 'Synchronizacja w tle nie powiodła się. $message';
  }

  @override
  String get conflictNotificationTitle => 'Konflikt synchronizacji BusyMax';

  @override
  String conflictNotificationBody(String summary) {
    return 'Oczekująca zmiana lokalna została zablokowana. $summary';
  }

  @override
  String get dueTodayNotificationTitle => 'Zadania na dzisiaj';

  @override
  String dueTodayNotificationBody(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString zadania ma termin na dzisiaj.',
      many: '$countString zadań ma termin na dzisiaj.',
      few: '$countString zadania mają termin na dzisiaj.',
      one: '$countString zadanie ma termin na dzisiaj.',
      zero: 'Brak zadań z terminem na dzisiaj.',
    );
    return '$_temp0';
  }

  @override
  String get eventReminderNotificationTitle => 'Przypomnienie o wydarzeniu';

  @override
  String get taskReminderNotificationTitle => 'Przypomnienie o zadaniu';

  @override
  String get eventReminderNotificationBody =>
      'Wydarzenie wkrótce się rozpocznie.';

  @override
  String get taskReminderNotificationBody =>
      'Zbliża się termin wykonania zadania.';

  @override
  String get notificationOpenAction => 'Otwórz';

  @override
  String get notificationSnoozeAction => 'Przypomnij za 10 minut';

  @override
  String get notificationDismissAction => 'Zamknij';

  @override
  String get notificationDetailsHidden =>
      'Szczegóły są ukryte przez ustawienia prywatności.';

  @override
  String get previousMonth => 'Poprzedni miesiąc';

  @override
  String get nextMonth => 'Następny miesiąc';

  @override
  String get openMonthView => 'Otwórz widok miesiąca';

  @override
  String get previousYear => 'Poprzedni rok';

  @override
  String get nextYear => 'Następny rok';

  @override
  String get openYearView => 'Otwórz widok roku';

  @override
  String weekNumberTooltip(int number) {
    final intl.NumberFormat numberNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String numberString = numberNumberFormat.format(number);

    return 'Tydzień $numberString';
  }

  @override
  String get resizeAllDayPanel => 'Zmień rozmiar panelu wydarzeń całodniowych';

  @override
  String scheduleItemCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString elementu',
      many: '$countString elementów',
      few: '$countString elementy',
      one: '$countString element',
    );
    return '$_temp0';
  }

  @override
  String get readOnlyCalendar => 'Ten kalendarz jest tylko do odczytu.';

  @override
  String get selectTimeZone => 'Wybierz strefę czasową';

  @override
  String get searchLocations => 'Szukaj lokalizacji';

  @override
  String get noLocationsFound => 'Nie znaleziono lokalizacji';

  @override
  String get requiredField => 'To pole jest wymagane.';

  @override
  String get providerConnectionDescription =>
      'Połącz kalendarze i zadania od jednego z tych dostawców.';

  @override
  String get appleICloudProvider => 'Kalendarz Apple iCloud';

  @override
  String get nextcloudProvider => 'Nextcloud';

  @override
  String get appleICloudTasksProvider => 'Apple iCloud';

  @override
  String get nextcloudTasksProvider => 'Zadania Nextcloud';

  @override
  String get addAppleICloudAccount => 'Dodaj konto Kalendarza Apple iCloud';

  @override
  String get addNextcloudAccount => 'Dodaj konto Nextcloud';

  @override
  String get waitingForAppleICloud => 'Łączenie z Apple iCloud…';

  @override
  String get waitingForNextcloud => 'Oczekiwanie na autoryzację Nextcloud…';

  @override
  String get connectAppleICloudTitle => 'Połącz Kalendarz Apple iCloud';

  @override
  String get appleAccountEmail => 'Adres e-mail konta Apple';

  @override
  String get appleAppSpecificPassword => 'Hasło aplikacji';

  @override
  String get appleAppSpecificPasswordHelp =>
      'Utwórz hasło aplikacji po włączeniu uwierzytelniania dwupoziomowego na koncie Apple.';

  @override
  String get appleAppSpecificPasswordResetWarning =>
      'Zresetowanie hasła konta Apple unieważnia hasła aplikacji.';

  @override
  String get connectNextcloudTitle => 'Połącz Nextcloud';

  @override
  String get nextcloudServerUrl => 'Adres serwera Nextcloud lub CalDAV';

  @override
  String get nextcloudServerUrlHelp =>
      'Wpisz adres URL serwera Nextcloud lub wklej główny adres CalDAV skopiowany z Nextcloud.';

  @override
  String get nextcloudBrowserAuthorizationHelp =>
      'BusyMax otworzy przeglądarkę. Zatwierdź tam dostęp, a następnie wróć do BusyMax.';

  @override
  String get connectAccountAction => 'Połącz';

  @override
  String get cancelAccountConnection => 'Anuluj łączenie';

  @override
  String get nextcloudAccountRemovedRevokeFailed =>
      'Konto usunięto lokalnie, ale nie udało się unieważnić jego hasła aplikacji Nextcloud.';

  @override
  String get davReauthenticationRequired =>
      'Połącz to konto ponownie, aby wznowić synchronizację.';

  @override
  String get davTemporarilyUnavailable =>
      'To konto jest tymczasowo niedostępne.';

  @override
  String get davPermissionChanged =>
      'Uprawnienia na serwerze uległy zmianie. Oczekujące zmiany zostały wstrzymane.';

  @override
  String get davUnsupportedServer =>
      'Ten serwer lub profil dostawcy nie jest obsługiwany.';

  @override
  String get collectionSettings => 'Kalendarze i listy zadań';

  @override
  String get calendarContent => 'Wydarzenia w kalendarzu';

  @override
  String get taskContent => 'Zadania';

  @override
  String get readOnlySharedCollection => 'Tylko do odczytu';

  @override
  String get pendingLocally => 'Oczekuje lokalnie';

  @override
  String get conflictBlocked => 'Zablokowane przez konflikt';

  @override
  String get authenticationBlocked => 'Zablokowane do ponownego połączenia';

  @override
  String get operationFailed => 'Operacja nie powiodła się';

  @override
  String get keepServerVersion => 'Zachowaj wersję z serwera';

  @override
  String get reapplyLocalChange => 'Sprawdź i ponownie zastosuj zmianę lokalną';

  @override
  String get duplicateLocalItem => 'Duplikuj jako nowy element';

  @override
  String get davConnectionState => 'Stan połączenia';

  @override
  String get davConnected => 'Połączono';

  @override
  String get davConnecting => 'Łączenie…';

  @override
  String get davSignedOut => 'Wylogowano';

  @override
  String davLastSuccessfulSync(String time) {
    return 'Ostatnia udana synchronizacja: $time';
  }

  @override
  String get davNeverSynced => 'Jeszcze nie zsynchronizowano';

  @override
  String get refreshCollections => 'Odśwież kalendarze i listy zadań';

  @override
  String nextcloudServerHost(String host) {
    return 'Serwer: $host';
  }

  @override
  String get collectionSupportsEvents => 'Kalendarz wydarzeń';

  @override
  String get collectionSupportsTasks => 'Lista zadań';

  @override
  String get collectionSupportsEventsAndTasks => 'Wydarzenia i zadania';

  @override
  String get writableCollection => 'Możliwy zapis';

  @override
  String get sharedCollection => 'Udostępniona';

  @override
  String collectionLastSynced(String time) {
    return 'Ostatnia synchronizacja: $time';
  }

  @override
  String collectionSyncError(String code) {
    return 'Problem z synchronizacją: $code';
  }

  @override
  String get syncConflicts => 'Konflikty synchronizacji';

  @override
  String remoteChangedAt(String time) {
    return 'Zmieniono na serwerze: $time';
  }

  @override
  String localPendingEdit(String summary) {
    return 'Zmiana lokalna: $summary';
  }

  @override
  String get conflictResolutionFailed => 'Nie udało się rozwiązać konfliktu.';

  @override
  String get recurringEventScope => 'Zakres wydarzenia cyklicznego';

  @override
  String get entireSeries => 'Cała seria';

  @override
  String get singleOccurrence => 'To wydarzenie';

  @override
  String get thisAndFollowingEvents => 'To i kolejne wydarzenia';

  @override
  String get thisAndFutureUnavailable =>
      'Ten dostawca nie obsługuje tej opcji.';

  @override
  String get thisAndFutureMoveUnavailable =>
      'Nie można bezpiecznie przenieść tego i kolejnych wydarzeń. Wybierz to wydarzenie lub całą serię.';

  @override
  String get entireSeriesMoveUnavailable =>
      'Reguła powtarzania nie jest dostępna lokalnie. Zamiast tego przenieś to wydarzenie.';

  @override
  String get copyEventAndDeleteOriginal =>
      'Skopiować wydarzenie i usunąć oryginał?';

  @override
  String copyEventMoveWarning(String source, String destination) {
    return 'BusyMax nie może przenieść tego wydarzenia bezpośrednio z $source do $destination. Najpierw utworzy kopię, a oryginał usunie dopiero po jej pomyślnym utworzeniu. Identyfikatory wydarzenia zmienią się; odpowiedzi uczestników mogą zostać zresetowane, a zaproszenia lub powiadomienia o odwołaniu mogą zostać wysłane. Linki do konferencji, załączniki, przypomnienia, pola specyficzne dla dostawcy i wyjątki powtarzania mogą nie zostać przeniesione.';
  }

  @override
  String get copyAndDelete => 'Skopiuj i usuń';

  @override
  String get chooseRecurringEventScope =>
      'Wybierz, czy zmiana dotyczy całej serii, tylko tego wystąpienia, czy tego i kolejnych wydarzeń.';

  @override
  String get taskDueBeforeStart =>
      'Termin wykonania nie może być wcześniejszy niż rozpoczęcie.';

  @override
  String get taskStartDueTimeModeMismatch =>
      'Ustaw godziny rozpoczęcia i wykonania albo ustaw zadanie jako całodniowe.';

  @override
  String deleteCalendarConfirmation(String title) {
    return 'Usunąć „$title”?';
  }

  @override
  String get setCustomCalendarName => 'Ustaw własną nazwę';

  @override
  String get setAction => 'Ustaw';

  @override
  String get removeFromMyCalendars => 'Usuń z moich kalendarzy';

  @override
  String get removeAction => 'Usuń';

  @override
  String removeOpenedSharedCalendarConfirmation(String title) {
    return 'Usunąć „$title” z BusyMax? Kalendarz właściciela i jego wydarzenia nie zostaną usunięte.';
  }

  @override
  String get attachmentUploadUnresolved =>
      'Przesyłanie mogło się zakończyć. Odśwież załączniki, aby sprawdzić wynik przed ponownym przesłaniem.';

  @override
  String removeCalendarConfirmation(String title) {
    return 'Usunąć „$title” z listy Kalendarza Google? Udostępniony kalendarz i jego wydarzenia nie zostaną usunięte.';
  }

  @override
  String get calendarCannotRemove =>
      'Tego kalendarza nie można usunąć ani odłączyć od tego konta.';

  @override
  String get calendarPendingChangesPreventRemoval =>
      'Przed usunięciem lub odłączeniem kalendarza poczekaj na zakończenie synchronizacji jego oczekujących zmian.';

  @override
  String get calendarSubscriptions => 'Subskrypcje kalendarzy';

  @override
  String get calendarSubscriptionsDescription =>
      'Dodaj kalendarze tylko do odczytu, odświeżane z bezpiecznego adresu WebCal.';

  @override
  String get addCalendarSubscription => 'Dodaj subskrypcję kalendarza';

  @override
  String get subscriptionName => 'Nazwa lokalna';

  @override
  String get subscriptionUrl => 'Adres URL subskrypcji';

  @override
  String get subscriptionUrlHelp =>
      'Wpisz adres HTTPS lub webcal. BusyMax przechowuje pełny adres URL w bezpiecznym magazynie.';

  @override
  String get subscriptionUrlInvalid =>
      'Wpisz prawidłowy adres HTTPS lub webcal bez danych użytkownika ani fragmentu.';

  @override
  String get subscriptionColor => 'Kolor lokalny';

  @override
  String get subscriptionColorHelp =>
      'Użyj sześciocyfrowego kodu koloru, np. #3584E4.';

  @override
  String get subscriptionColorInvalid =>
      'Wpisz sześciocyfrowy szesnastkowy kod koloru.';

  @override
  String get subscriptionRefreshMode => 'Częstotliwość odświeżania';

  @override
  String get subscriptionAutomatic => 'Automatycznie';

  @override
  String get subscriptionHourly => 'Co godzinę';

  @override
  String get subscriptionSixHours => 'Co sześć godzin';

  @override
  String get subscriptionDaily => 'Codziennie';

  @override
  String subscriptionSafeOrigin(String origin) {
    return 'Źródło: $origin';
  }

  @override
  String get subscriptionSafeOriginUnavailable =>
      'Wpisz prawidłowy adres URL, aby wyświetlić jego źródło bez ujawniania poufnych danych.';

  @override
  String get subscriptionReadOnly => 'Subskrypcja tylko do odczytu';

  @override
  String get subscriptionNeverRefreshed => 'Jeszcze nie odświeżono';

  @override
  String subscriptionLastRefresh(String time) {
    return 'Ostatnie udane odświeżenie: $time';
  }

  @override
  String subscriptionNextRefresh(String time) {
    return 'Następne odświeżenie: $time';
  }

  @override
  String get subscriptionStatusHealthy => 'Aktualne';

  @override
  String subscriptionStatusIssue(String code) {
    return 'Problem z odświeżaniem: $code';
  }

  @override
  String get refreshNow => 'Odśwież teraz';

  @override
  String get unsubscribe => 'Anuluj subskrypcję';

  @override
  String unsubscribeCalendarTitle(String name) {
    return 'Anulować subskrypcję „$name”?';
  }

  @override
  String get unsubscribeCalendarConfirmation =>
      'Spowoduje to usunięcie lokalnej subskrypcji i jej wydarzeń z pamięci podręcznej. Opublikowany kalendarz nie zostanie zmieniony.';

  @override
  String get addSubscriptionAction => 'Dodaj subskrypcję';

  @override
  String subscriptionOperationFailed(String error) {
    return 'Subskrypcja kalendarza nie powiodła się: $error';
  }

  @override
  String get subscriptions => 'Subskrypcje';

  @override
  String get calendarImport => 'Import kalendarza';

  @override
  String get calendarImportDescription =>
      'Wybierz plik, sprawdź jego wydarzenia, a następnie wybierz kalendarz docelowy z możliwością zapisu.';

  @override
  String get importIcsFile => 'Importuj plik .ics';

  @override
  String get importIcsPreview => 'Importuj wydarzenia kalendarza';

  @override
  String importEventsFound(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Zestawy wydarzeń możliwe do zaimportowania: $countString';
  }

  @override
  String importInvalidEvents(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Nieprawidłowe wydarzenia: $countString';
  }

  @override
  String importFieldsOmitted(String fields) {
    return 'Celowo pominięto: $fields';
  }

  @override
  String get noWritableCalendars =>
      'Brak dostępnego kalendarza docelowego z możliwością zapisu.';

  @override
  String get importDestinationCalendar => 'Kalendarz docelowy';

  @override
  String get importIcsConfirm => 'Importuj wydarzenia';

  @override
  String get importIcsComplete => 'Import zakończony';

  @override
  String importQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Zaimportowano lub dodano do kolejki: $countString';
  }

  @override
  String importDuplicatesSkipped(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Pominięte duplikaty: $countString';
  }

  @override
  String importUnsupportedSets(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Nieobsługiwane zestawy powtarzania: $countString';
  }

  @override
  String importIcsFailed(String error) {
    return 'Nie udało się zaimportować pliku kalendarza: $error';
  }

  @override
  String get networkOffline => 'Brak połączenia';

  @override
  String get networkOfflineDescription =>
      'Zmiany zostaną zsynchronizowane po przywróceniu połączenia.';

  @override
  String get networkOfflineTryAgain =>
      'Brak połączenia. Połącz się z internetem i spróbuj ponownie.';

  @override
  String repeatOnMonthDaysSummaryMultiple(String days) {
    return 'w dniach $days miesiąca';
  }

  @override
  String get repeatSummarySeparator => ' ';

  @override
  String repeatMonthDayValue(String day) {
    return '$day';
  }

  @override
  String repeatWeekdayListPair(String first, String second) {
    return '$first i $second';
  }

  @override
  String repeatWeekdayListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatMonthDayListPair(String first, String second) {
    return '$first i $second';
  }

  @override
  String repeatMonthDayListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatYearlyMonthValue(String month, String monthKey) {
    String _temp0 = intl.Intl.selectLogic(monthKey, {'other': '$month'});
    return '$_temp0';
  }

  @override
  String repeatYearlyMonthDayListPair(String first, String second) {
    return '$first i $second';
  }

  @override
  String repeatYearlyMonthDayListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatYearlyMonthListPair(String first, String second) {
    return '$first i $second';
  }

  @override
  String repeatYearlyMonthListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatYearlyOnMonthDaySummary(
    String frequency,
    String month,
    String day,
  ) {
    return '$frequency, $day $month';
  }

  @override
  String repeatYearlyOnMonthDaysSummary(
    String frequency,
    String month,
    String days,
  ) {
    return '$frequency, $days $month';
  }

  @override
  String repeatYearlyInMonthsOnMonthDaySummary(
    String frequency,
    String months,
    String day,
  ) {
    return '$frequency, $day $months';
  }

  @override
  String repeatYearlyInMonthsOnMonthDaysSummary(
    String frequency,
    String months,
    String days,
  ) {
    return '$frequency, $days $months';
  }

  @override
  String repeatYearlyOnOrdinalSummary(
    String frequency,
    String month,
    String position,
    String days,
  ) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': '$days $month',
      'second': '$days $month',
      'third': '$days $month',
      'fourth': '$days $month',
      'fifth': '$days $month',
      'secondToLast': '$days $month',
      'last': '$days $month',
      'other': '$days $month',
    });
    return '$frequency, $_temp0';
  }

  @override
  String repeatYearlyInMonthsOnOrdinalSummary(
    String frequency,
    String months,
    String position,
    String days,
  ) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': '1. $days w miesiącach: $months',
      'second': '2. $days w miesiącach: $months',
      'third': '3. $days w miesiącach: $months',
      'fourth': '4. $days w miesiącach: $months',
      'fifth': '5. $days w miesiącach: $months',
      'secondToLast': '$days (przedostatnie wystąpienie w miesiącach: $months)',
      'last': '$days (ostatnie wystąpienie w miesiącach: $months)',
      'other': '$days w miesiącach: $months',
    });
    return '$frequency, $_temp0';
  }

  @override
  String get searchFilters => 'Filtry wyszukiwania';

  @override
  String get searchType => 'Typ';

  @override
  String get searchDate => 'Data';

  @override
  String get searchAnyDate => 'Dowolna data (pobrane dane)';

  @override
  String get eventLink => 'Link do wydarzenia';

  @override
  String get eventLinkOpenFailed => 'Nie można otworzyć linku.';

  @override
  String get scheduleRangeIncomplete =>
      'Nie można było sprawdzić części wydarzeń. Wyświetlane są pobrane dane.';

  @override
  String get searchThisWeek => 'Ten tydzień';

  @override
  String get searchCustomRange => 'Zakres niestandardowy';

  @override
  String get searchTaskStatus => 'Stan zadania';

  @override
  String get searchTaskDue => 'Termin zadania';

  @override
  String get searchAnyDueState => 'Dowolny stan terminu';

  @override
  String get searchNoDueDate => 'Bez terminu';

  @override
  String get searchPerson => 'Osoba';

  @override
  String get searchSources => 'Źródła';

  @override
  String get searchClearFilters => 'Resetuj filtry';

  @override
  String get searchFiltersAction => 'Filtry';

  @override
  String get searchNoSources => 'Brak widocznych źródeł';

  @override
  String get searchClearText => 'Wyczyść tekst';

  @override
  String get openSharedCalendar => 'Otwórz udostępniony kalendarz główny';

  @override
  String get manageCalendarSharing => 'Zarządzaj udostępnianiem kalendarza';

  @override
  String get shareRecipientEmail => 'Adres e-mail odbiorcy';

  @override
  String get shareRole => 'Rola dostępu';

  @override
  String get addCalendarShare => 'Dodaj dostęp';

  @override
  String get sharingRefreshFailed =>
      'Udostępnienie zmieniono, ale nie udało się odświeżyć listy uprawnień. Wczytaj ją ponownie przed następną zmianą.';

  @override
  String get sharingRateLimited =>
      'Udostępnianie jest tymczasowo ograniczone. Spróbuj ponownie po upływie czasu oczekiwania.';

  @override
  String get attachmentUploadRateLimited =>
      'Przesyłanie załączników jest tymczasowo ograniczone. Spróbuj ponownie po upływie czasu oczekiwania.';

  @override
  String get sharingPermissionUnavailable =>
      'Uprawnienia udostępniania nie są dostępne dla tego kalendarza.';

  @override
  String get calendarShareFreeBusy => 'Tylko wolny/zajęty';

  @override
  String get calendarShareLimitedRead => 'Odczyt ograniczonych szczegółów';

  @override
  String get calendarShareRead => 'Odczyt wszystkich szczegółów';

  @override
  String get calendarShareWrite => 'Edytowanie wydarzeń';

  @override
  String get calendarShareWriteWithoutPrivate =>
      'Edytowanie bez prywatnych szczegółów';

  @override
  String get calendarShareOwner => 'Właściciel';

  @override
  String get eventLabel => 'Etykieta wydarzenia';

  @override
  String get loadOutlookCategories => 'Wczytaj kategorie Outlooka';

  @override
  String get outlookCategoriesUnavailable =>
      'Kategorie Outlooka są niedostępne; istniejące przypisania zostają zachowane.';

  @override
  String get googleEventType => 'Typ wydarzenia';

  @override
  String get googleRegularEvent => 'Zwykłe wydarzenie';

  @override
  String get googleFocusTime => 'Czas skupienia';

  @override
  String get googleOutOfOffice => 'Poza biurem';

  @override
  String get googleWorkingLocation => 'Miejsce pracy';

  @override
  String get googleDeclineInvitations => 'Odrzuć nakładające się zaproszenia';

  @override
  String get googleDeclineNone => 'Nie odrzucaj';

  @override
  String get googleDeclineNew => 'Odrzuć nowe zaproszenia';

  @override
  String get googleDeclineAll => 'Odrzuć wszystkie kolidujące zaproszenia';

  @override
  String get googleDeclineMessage => 'Wiadomość odmowy';

  @override
  String get googleChatStatus => 'Stan czatu';

  @override
  String get googleChatAvailable => 'Dostępny';

  @override
  String get googleChatDoNotDisturb => 'Nie przeszkadzać';

  @override
  String get googleWorkAtHome => 'Dom';

  @override
  String get googleWorkAtOffice => 'Biuro';

  @override
  String get googleWorkAtCustomLocation => 'Niestandardowe miejsce';

  @override
  String get googleWorkLocationLabel => 'Nazwa miejsca';

  @override
  String get googleStatusPrimaryOnly =>
      'Wydarzenia stanu Google wymagają głównego kalendarza Google.';

  @override
  String unknownEventLabel(String id) {
    return 'Nieznana etykieta ($id)';
  }

  @override
  String get calendarOwnerEmail => 'Adres e-mail właściciela kalendarza';

  @override
  String registrationSetupTitle(String provider) {
    return 'Skonfiguruj $provider';
  }

  @override
  String get registrationSetupGuide => 'Instrukcja konfiguracji';

  @override
  String get registrationMicrosoftInstructions =>
      'Użyj publicznej rejestracji aplikacji w dzierżawie Entra, która zezwala na rejestracje. Podaj identyfikator klienta i typy kont. Sekret klienta nie jest potrzebny.';

  @override
  String get registrationImportGoogle => 'Importuj dane OAuth Google';

  @override
  String get registrationValidate => 'Sprawdź rejestrację';

  @override
  String get registrationAuthorize => 'Autoryzuj w przeglądarce';

  @override
  String get registrationClientId => 'Identyfikator aplikacji/klienta';

  @override
  String get registrationTenantId => 'Identyfikator dzierżawy';

  @override
  String get registrationAudience => 'Obsługiwane konta';

  @override
  String get registrationBothAudience => 'Konta osobiste i organizacyjne';

  @override
  String get registrationOrganizationAudience => 'Konta organizacyjne';

  @override
  String get registrationPersonalAudience => 'Konta osobiste';

  @override
  String get registrationTenantAudience => 'Jedna dzierżawa organizacji';

  @override
  String registrationSummary(String clientId) {
    return 'Rejestracja: $clientId';
  }

  @override
  String get registrationMigrate => 'Migruj teraz';

  @override
  String get registrationReplace => 'Zastąp rejestrację';

  @override
  String registrationRetirementNotice(String provider, String setup) {
    return 'To konto używa pierwotnej rejestracji $provider zarezerwowanej dla istniejących kont. Aby ją zastąpić, skonfiguruj $setup i połącz konto ponownie. Kalendarze, zadania i lokalne zmiany zostaną zachowane.';
  }

  @override
  String get registrationContinue => 'Kontynuuj używanie tego konta';

  @override
  String get registrationGoogleProject => 'Projekt Google Cloud';

  @override
  String get registrationMicrosoftApp => 'Rejestracja aplikacji Microsoft';

  @override
  String get registrationUserOwned => 'Rejestracja podana przez użytkownika';

  @override
  String get registrationShared => 'Wspólna rejestracja (okres przejściowy)';

  @override
  String get registrationUnresolved =>
      'Pochodzenie rejestracji nie jest ustalone. Dane konta są zachowane.';

  @override
  String get registrationOfficialDocumentation => 'Oficjalna dokumentacja';

  @override
  String registrationAndroidIdentity(
    String packageName,
    String signatureHash,
    String redirectUri,
  ) {
    return 'Pakiet: $packageName\nSkrót podpisu: $signatureHash\nURI przekierowania: $redirectUri';
  }

  @override
  String get oauthRegistrationRejected =>
      'Sprawdź typ klienta, obsługiwane konta, uprawnienia i przekierowanie rejestracji. Ponownie wybierz zaimportowaną konfigurację.';

  @override
  String get oauthAuthorizationCodeUnusable =>
      'Nie udało się ukończyć tej autoryzacji. Rozpocznij ponownie; obecne połączenie zostaje zachowane.';

  @override
  String get oauthPermissionRefused =>
      'Odmówiono autoryzacji lub brakuje wymaganych uprawnień. Spróbuj ponownie i przyznaj potrzebne uprawnienia.';

  @override
  String get oauthProviderThrottled =>
      'Dostawca ogranicza żądania. Poczekaj przed kolejną próbą; obecne połączenie zostaje zachowane.';

  @override
  String get oauthProviderTemporaryFailure =>
      'Tymczasowy problem dostawcy uniemożliwił autoryzację. Spróbuj ponownie; obecne połączenie zostaje zachowane.';

  @override
  String get oauthAuthorizationTimedOut =>
      'Upłynął czas autoryzacji. Spróbuj ponownie i ponownie wybierz zaimportowaną konfigurację.';

  @override
  String get oauthWrongAccount =>
      'Autoryzuj konto wybrane do ponownego połączenia. Obecne połączenie zostaje zachowane.';

  @override
  String get oauthSecureStorageUnavailable =>
      'Bezpieczny magazyn jest niedostępny. Przywróć dostęp i spróbuj ponownie.';

  @override
  String get oauthRevokedRemovalIncomplete =>
      'Zdalna autoryzacja została cofnięta, ale nie udało się ukończyć czyszczenia konta. Uruchom BusyMax ponownie, aby ponowić odzyskiwanie lokalne.';

  @override
  String get addAccount => 'Dodaj konto';

  @override
  String get registrationConnect => 'Połącz';

  @override
  String get registrationBack => 'Wstecz';

  @override
  String get registrationReplaceGoogle => 'Zastąp JSON OAuth dla komputera';

  @override
  String get registrationSelectedConfiguration => 'Wybrana konfiguracja';

  @override
  String get registrationDirectoryId => 'Identyfikator katalogu/dzierżawy';

  @override
  String get registrationInvalidId => 'Wpisz poprawny UUID.';

  @override
  String get registrationExpired =>
      'Ta konfiguracja wygasła. Zaimportuj ją ponownie lub zmień pola rejestracji przed połączeniem.';

  @override
  String get registrationOwnProjectRequired =>
      'Wybierz rejestrację z własnego projektu lub dzierżawy.';

  @override
  String get registrationSetupFailed =>
      'Nie udało się ukończyć konfiguracji. Spróbuj ponownie.';

  @override
  String get registrationLinkFailed =>
      'Nie udało się otworzyć odnośnika. Sprawdź przeglądarkę i spróbuj ponownie.';

  @override
  String get registrationPermissions => 'Uprawnienia';

  @override
  String get registrationDesktopClient => 'Aplikacja komputerowa';

  @override
  String get registrationOpenGoogleConsole => 'Otwórz konsolę Google Cloud';

  @override
  String get registrationGoogleAudienceHelp =>
      'Wymagania Google dotyczące publikacji i użytkowników testowych';

  @override
  String get registrationDesktopHelp =>
      'Instrukcje rejestracji aplikacji komputerowej';

  @override
  String get registrationOpenEntra =>
      'Otwórz centrum administracyjne Microsoft Entra';

  @override
  String get registrationGuideGoogleProject =>
      'Otwórz Google Cloud Console. Wybierz własny projekt w selektorze na górze lub wybierz New project, wpisz nazwę i wybierz Create. Pozostaw ten projekt wybrany w kolejnych krokach.';

  @override
  String get registrationGuideGoogleClient =>
      'Aplikacja komputerowa → Desktop app → JSON → Importuj dane OAuth Google → Połącz';

  @override
  String get registrationGuideMicrosoftApp =>
      'Zaloguj się do centrum administracyjnego Microsoft Entra. W Settings wybierz dzierżawę, w której możesz rejestrować aplikacje. Otwórz Entra ID → App registrations → New registration. Wpisz BusyMax w Name, a w następnym kroku wybierz typy kont. Jeśli rejestracja jest zablokowana, poproś administratora dzierżawy o dostęp.';

  @override
  String get registrationGuideMicrosoftRedirect =>
      'W rejestracji otwórz Authentication → Add a platform → Mobile and desktop applications. Wybierz lub wpisz URI przekierowania poniżej, a następnie wybierz Configure, aby je zapisać. BusyMax używa przeglądarki systemowej. Wpis tajny klienta nie jest wymagany.';

  @override
  String get registrationGuideMicrosoftPermissions =>
      'Otwórz API permissions → Add a permission → Microsoft Graph → Delegated permissions. Wyszukaj i wybierz każdy zakres poniżej, a następnie Add permissions. Zachowaj User.Read, jeśli już istnieje. Jeśli organizacja wymaga zgody administratora, poproś administratora o użycie Grant admin consent dla dzierżawy.';

  @override
  String get registrationGuideMicrosoftConnect =>
      'Wybierz Wstecz, aby wrócić do formularza. Wklej Application (client) ID i wybierz takie same Obsługiwane konta jak w rejestracji. Dla jednej dzierżawy organizacji wklej również Directory (tenant) ID. Wybierz Połącz i zaloguj się w przeglądarce na właściwe konto. BusyMax sprawdza pola lokalnie; Microsoft prosi o zgodę podczas logowania w przeglądarce.';

  @override
  String get registrationGoogleImportFailed =>
      'Nie udało się zaimportować tego pliku. Wybierz poprawny JSON OAuth dla komputera. Poprzedni poprawny wybór zostaje zachowany.';

  @override
  String get registrationGoogleSetupInstructions =>
      'Instrukcje konfiguracji Google';

  @override
  String get registrationMicrosoftSetupInstructions =>
      'Instrukcje konfiguracji Microsoft';

  @override
  String get registrationDesktopConfiguration =>
      'Konfiguracja OAuth na komputerze';

  @override
  String get registrationNoFileSelected => 'Nie wybrano pliku';

  @override
  String get registrationChooseFile => 'Wybierz plik…';

  @override
  String get registrationReplaceFile => 'Zastąp…';

  @override
  String get registrationGoogleIntroduction =>
      'Wybierz plik JSON OAuth na komputerze z własnego projektu Google Cloud.';

  @override
  String get registrationMicrosoftIntroduction =>
      'Wprowadź dane własnej rejestracji aplikacji Microsoft.';

  @override
  String get registrationSetupInstructions => 'Instrukcje konfiguracji';

  @override
  String get registrationInstructionsDescription =>
      'Utwórz konfigurację potrzebną do połączenia konta.';

  @override
  String get registrationEnableApis => 'Włącz Calendar i Tasks';

  @override
  String get registrationConsentScreen => 'Skonfiguruj ekran zgody';

  @override
  String get registrationAppName => 'Nazwa aplikacji';

  @override
  String get registrationScopes => 'Zakresy';

  @override
  String get registrationRedirectUri => 'URI przekierowania';

  @override
  String get registrationOpenApiLibrary => 'Otwórz bibliotekę API Google';

  @override
  String get registrationOpenBranding =>
      'Otwórz Branding w Google Auth Platform';

  @override
  String get registrationOpenDataAccess =>
      'Otwórz Data Access w Google Auth Platform';

  @override
  String get registrationOpenClients => 'Otwórz Clients w Google Auth Platform';

  @override
  String get registrationOpenEntraAuthentication =>
      'Otwórz rejestracje Entra, aby ustawić Authentication';

  @override
  String get registrationOpenEntraPermissions =>
      'Otwórz rejestracje Entra, aby ustawić API permissions';

  @override
  String get registrationCopy => 'Kopiuj';

  @override
  String get registrationCopyAll => 'Kopiuj wszystko';

  @override
  String get registrationGuideGoogleApis =>
      'Włącz API Calendar lub Tasks dla wybranych usług. Zatwierdź tylko wybrane uprawnienia.';

  @override
  String get registrationGuideMicrosoftAudience =>
      'W Supported account types wybierz Personal accounts only dla konta osobistego, Multiple Entra ID tenants dla kont organizacji, Any Entra ID Tenant + Personal Microsoft accounts dla obu lub Single tenant only dla tego katalogu. Wybierz Register. W Overview skopiuj Application (client) ID; dla jednej dzierżawy również Directory (tenant) ID. Użyj odpowiedniej opcji Obsługiwane konta w BusyMax.';

  @override
  String get registrationConnectBusyMax => 'Połącz przez BusyMax';

  @override
  String get registrationRecommended => 'Zalecane';

  @override
  String get registrationOtherMethods => 'Inne metody połączenia';

  @override
  String get registrationMicrosoftCustom => 'Własna rejestracja aplikacji';

  @override
  String get registrationMethodsIntroduction =>
      'Wybierz sposób połączenia konta.';

  @override
  String get registrationCustomDescription =>
      'Użyj rejestracji, którą zarządzasz.';

  @override
  String get registrationSharedUnavailable =>
      'Połączenie przez BusyMax jest niedostępne w tej kompilacji. Poniżej możesz użyć innej metody połączenia.';

  @override
  String get registrationBusyMaxManaged =>
      'Rejestracja zarządzana przez BusyMax';

  @override
  String get registrationBranding => 'Skonfiguruj markę i domeny';

  @override
  String get registrationPublishing => 'Opublikuj do zwykłego użytku';

  @override
  String get registrationOpenAudience =>
      'Otwórz Audience w Google Auth Platform';

  @override
  String get registrationGuideWorkspaceProject =>
      'Poproś administratora o JSON OAuth dla aplikacji komputerowej lub otwórz Google Cloud Console i wybierz projekt należący do Twojej organizacji Google Workspace. Aby go utworzyć, otwórz Zarządzaj zasobami → Utwórz projekt, wpisz Nazwę projektu, wybierz organizację lub jej folder w polu Zasób nadrzędny i wybierz Utwórz. Wybierz ten projekt do dalszych kroków. Utworzenie wymaga Project Creator, konfiguracja OAuth — OAuth Config Editor, a włączenie API — Service Usage Admin lub równoważnych uprawnień. Jeśli działanie jest zablokowane, poproś administratora o pomoc.';

  @override
  String get registrationGuideGoogleBranding =>
      'W Branding → App domain dodaj autoryzowane domeny projektu przed adresami strony głównej, prywatności i warunków korzystania, a następnie Save. Aplikacje External w produkcji wymagają tych linków. Używaj własnych domen i potwierdź ich własność w Search Console, jeśli Google wymaga weryfikacji marki. Link prywatności BusyMax nie potwierdza, że Twój projekt jest właścicielem busystack.org.';

  @override
  String get registrationGuideGooglePublishing =>
      'W Audience wybierz Publish app i potwierdź In production. Nie zostawiaj zwykłego użytku w Testing: te autoryzacje Calendar/Tasks i tokeny odświeżania wygasają po siedmiu dniach. Publikacja i weryfikacja są odrębne. Użytek osobisty z mniej niż 100 użytkownikami może być zwolniony z weryfikacji, z ostrzeżeniami i limitem; szersza dystrybucja może wymagać zatwierdzenia marki i zakresów. Autoryzacje produkcyjne nadal mogą wygasnąć lub zostać cofnięte.';

  @override
  String get registrationGuideWorkspacePermissions =>
      'Omów te zakresy z administratorem. Aplikacje Internal nie muszą ich wyświetlać na ekranie zgody. Na żądanie otwórz Data Access → Add or remove scopes, dodaj wartości, potem Update i Save. Ograniczenia administratora mogą nadal blokować autoryzację.';

  @override
  String get registrationGuideMicrosoftOptionalPermissions =>
      'Uprawnienia do udostępnionych kalendarzy i kategorii są żądane osobno przy włączaniu opcjonalnych funkcji; nie dodawaj ich do wymaganej konfiguracji powyżej.';

  @override
  String get registrationGuideWorkspaceAudience =>
      'Przejdź do Google Auth Platform → Branding. Jeśli konfiguracja nie została rozpoczęta, wybierz Get started. Wpisz BusyMax w App name, wybierz własny User support email i wybierz Next. W Audience wybierz Internal. Wybierz Next, wpisz swój e-mail w Contact Information i wybierz Next. Zaakceptuj User Data Policy, a następnie wybierz Continue i Create. Jeśli konfiguracja już istnieje, sprawdź Branding i Audience.\n\nInternal dopuszcza tylko konta organizacji nadrzędnej projektu, z ograniczeniami administratora. Lista testerów nie jest potrzebna. BusyMax nie potwierdzi tych ustawień konsoli na podstawie JSON.';

  @override
  String get contactsTitle => 'Kontakty';

  @override
  String get contactsLinkedDescription =>
      'Używaj kontaktów z pamięci podręcznej tego konta podczas dodawania gości wydarzenia.';

  @override
  String get contactsEnableSuggestions => 'Włącz sugestie kontaktów';

  @override
  String get contactsReadOnlyUse =>
      'Kontakty tylko do odczytu na potrzeby sugestii uczestników';

  @override
  String get contactsReadPermissionDescription =>
      'Prosi o dostęp do kontaktów tylko do odczytu';

  @override
  String get contactsSuggestionsEnabled => 'Sugestie kontaktów są włączone';

  @override
  String get contactsNeedsAttention => 'Kontakty wymagają uwagi';

  @override
  String get contactsDisableForAccount => 'Wyłącz kontakty dla tego konta';

  @override
  String get contactsOnlyDescription =>
      'Te źródła są niezależne od kont kalendarza i zadań.';

  @override
  String get contactsAddCardDav => 'Dodaj kontakty CardDAV';

  @override
  String get contactsAddNextcloud => 'Dodaj kontakty Nextcloud';

  @override
  String get contactsUseForAttendees => 'Używaj do sugerowania uczestników';

  @override
  String get contactsServerUrlLabel => 'Adres URL serwera HTTPS';

  @override
  String get contactsUsernameLabel => 'Nazwa użytkownika';

  @override
  String get contactsPasswordLabel => 'Hasło';

  @override
  String get accountReconnectRequired =>
      'Połącz ponownie to konto, aby wznowić synchronizację.';

  @override
  String get googleReconnectRequired =>
      'Połącz ponownie konto Google, aby wznowić synchronizację kalendarzy i zadań.';

  @override
  String get reconnectGoogleAccount => 'Połącz ponownie konto Google';

  @override
  String get reconnectAccount => 'Połącz ponownie to konto';

  @override
  String reconnectSelectedAccount(String account) {
    return 'Połącz ponownie $account. Kalendarze, zadania i oczekujące zmiany lokalne zostaną zachowane.';
  }

  @override
  String get googleIdentityUnverified =>
      'Nie można zweryfikować tożsamości tego starszego połączenia Google. Kalendarze, zadania i oczekujące zmiany są zachowane. Dodaj osobne połączenie Google, aby bezpiecznie synchronizować. Oczekujące zmiany pozostaną na pierwotnym koncie.';

  @override
  String get addSeparateGoogleAccount => 'Dodaj osobne połączenie Google';

  @override
  String seriesPatternChangeConfirmation(String before, String after) {
    return 'Ta zmiana reguły powtarzania może dodać lub usunąć daty.\n\nObecnie: $before\nPropozycja: $after\n\nZapisać tę regułę?';
  }

  @override
  String get connectedAccounts => 'Połączone konta';

  @override
  String get contactsIndependentAccounts => 'Niezależne konta kontaktów';

  @override
  String get contactsNextcloudReuse =>
      'Sugestie używają istniejących danych logowania tego konta przez integrację kontaktów tylko do odczytu.';

  @override
  String get contactsRetrySync => 'Ponów synchronizację kontaktów';

  @override
  String get contactsPreferenceFailed =>
      'Nie udało się zapisać ustawienia źródła kontaktów.';

  @override
  String get contactsSuggestionsDisabled => 'Sugestie kontaktów wyłączone';

  @override
  String get contactsSyncFailed =>
      'Nie udało się zsynchronizować kontaktów. Spróbuj ponownie lub połącz konto ponownie, jeśli autoryzacja wygasła.';

  @override
  String get registrationRecoveryDescription =>
      'Zapisana rejestracja lub powiązanie danych logowania jest niedostępne albo odrzucone. Jawnie zastąp rejestrację tego konta, aby je odzyskać; dane zostaną zachowane.';

  @override
  String get revalidateAccount => 'Sprawdź połączenie ponownie';

  @override
  String get openSharedPrimaryDescription =>
      'Otwiera główny kalendarz wskazanego właściciela. Inne udostępnione kalendarze są wykrywane podczas zwykłej synchronizacji konta.';

  @override
  String get showInBusyMax => 'Pokaż w BusyMax';

  @override
  String get showInGoogleCalendarList => 'Pokaż na liście kalendarzy Google';

  @override
  String get googleVisibilityHelp =>
      'Wybór BusyMax jest lokalny. Widoczność Google zmienia listę w Google; ukrytych kalendarzy nie można wyświetlić w BusyMax.';

  @override
  String get primaryCalendarVisibilityExplanation =>
      'Główny kalendarz Google pozostaje na liście.';

  @override
  String get accountsLoading => 'Ładowanie kont…';

  @override
  String get accountsLoadFailed =>
      'Nie udało się załadować kont. Otwórz Konta ponownie.';

  @override
  String get collectionsLoading => 'Ładowanie kolekcji…';

  @override
  String get collectionsLoadFailed =>
      'Nie udało się załadować kolekcji. Pamięć podręczna jest zachowana; ponów synchronizację.';

  @override
  String get collectionsNotDiscovered =>
      'Wykrywanie nie zostało zakończone. Odśwież lub połącz konto ponownie.';

  @override
  String get collectionsEmpty => 'Nie znaleziono kolekcji.';

  @override
  String get accountReadyToSync => 'Gotowe do synchronizacji';

  @override
  String get accountSyncProblem => 'Synchronizacja wymaga uwagi';

  @override
  String get accountServiceUnreachable => 'Nie można połączyć się z usługą';

  @override
  String get accountSyncDetails => 'Szczegóły synchronizacji';

  @override
  String get accountReconnectStatus => 'Wymagane ponowne połączenie';

  @override
  String get accountRegistrationStatus => 'Rejestracja aplikacji wymaga uwagi';

  @override
  String get collectionsUnavailable => 'Kolekcje niedostępne';

  @override
  String get accountContactSuggestions =>
      'Sugeruj gości z kontaktów tego konta';

  @override
  String get accountLoadingSignInSettings => 'Wczytywanie ustawień logowania…';

  @override
  String get contactsNoAddressBooks => 'Brak dostępnych książek adresowych';

  @override
  String get contactsSourcesUnavailable =>
      'Nie można wczytać książek adresowych';

  @override
  String get syncNoRecord => 'Brak zapisanego czasu udanej synchronizacji';

  @override
  String get cachedSyncError =>
      'Synchronizacja nie powiodła się; dane w pamięci podręcznej mogą być nieaktualne.';

  @override
  String get calendarRemotePending =>
      'Oczekiwanie na zmianę widoczności Google';

  @override
  String get calendarRemoteFailed =>
      'Zmiana widoczności w Google nie powiodła się. Wyświetlany jest ostatni potwierdzony stan Google. BusyMax nadal stosuje oczekującą zmianę. Ponów próbę lub odrzuć zmianę.';

  @override
  String discardCalendarSettingsConfirmation(String calendar, String settings) {
    return 'Odrzucić oczekujące zmiany kalendarza „$calendar”?\n\nTe ustawienia wrócą do poprzednich wartości:\n$settings\n\nWybór kalendarzy w BusyMax zostanie zachowany. Żadne zmiany nie zostaną wysłane do Google.';
  }

  @override
  String get sharedCalendarUnavailable =>
      'Dostęp niedostępny; wyświetlane są dane z pamięci podręcznej. Ponów synchronizację lub usuń kalendarz z listy.';

  @override
  String get invalidCollectionColor =>
      'Wpisz sześcio- lub ośmiocyfrowy kolor szesnastkowy zaczynający się od #.';

  @override
  String get invalidCollectionOrder => 'Wpisz liczbę całkowitą.';

  @override
  String get invalidCollectionTimezone =>
      'Wpisz prawidłowy dokument strefy czasowej zawierający VTIMEZONE i TZID.';

  @override
  String get invalidCollectionValue => 'Popraw tę wartość przed zapisaniem.';

  @override
  String get accountAlreadyConnected =>
      'To konto jest już połączone. Użyj jego opcji ponownego połączenia.';

  @override
  String get nextcloudRemovalAuthorizationDescription =>
      'BusyMax spróbuje też unieważnić hasło aplikacji Nextcloud tego konta. Usunięcie lokalne może się udać nawet wtedy, gdy unieważnienie się nie powiedzie.';

  @override
  String get dailySummaryTime => 'Godzina codziennego podsumowania';

  @override
  String get reminderTimeInPast =>
      'Wybierz bieżącą minutę lub przyszłą godzinę przypomnienia.';

  @override
  String get notificationsBlocked =>
      'Android blokuje powiadomienia lub ich kategorię. Przypomnienia zostały zapisane. Sprawdź systemowe ustawienia powiadomień.';

  @override
  String get notificationsAllowed =>
      'Ustawienia systemu zezwalają na powiadomienia BusyMax.';

  @override
  String get notificationsUnknown =>
      'Stan dostarczania jest niedostępny. Sprawdź ustawienia systemu.';

  @override
  String get notificationExactAlarms =>
      'Dostęp do dokładnych alarmów jest włączony.';

  @override
  String get notificationInexactAlarms =>
      'Dostęp do dokładnych alarmów jest niedostępny. Android może dostarczać przypomnienia później.';

  @override
  String get dailySummaryScope => 'Wszystkie konta';

  @override
  String get notificationsSystemBlocked =>
      'Systemowe ustawienia powiadomień blokują BusyMax. Przypomnienia zostały zapisane.';

  @override
  String get notificationItemUnavailable =>
      'To przypomnienie nie jest już dostępne. Element mógł zostać zmieniony lub usunięty.';

  @override
  String clearCompletedGoogleConfirmation(
    String list,
    String account,
    int count,
  ) {
    return 'Wyczyścić ukończone zadania z „$list” ($account)?\n\nGoogle Tasks wyczyści lub ukryje ukończone elementy. Obecnie ukończone: $count.';
  }

  @override
  String clearCompletedNextcloudConfirmation(
    String list,
    String account,
    int count,
  ) {
    return 'Usunąć $count drzew zamkniętych zadań głównych z „$list” ($account)?\n\nIch podzadania również zostaną usunięte.';
  }

  @override
  String get taskMoveAfterSaveFailed =>
      'Zmiany zostały zapisane, ale nie udało się przenieść zadania. Ponów przenoszenie.';

  @override
  String get taskDraftConflict =>
      'To zadanie zmieniło się od jego otwarcia. Twoje zmiany zostały zachowane. Sprawdź aktualne zadanie przed ponowieniem.';

  @override
  String get taskUnavailableDraftRetained =>
      'To zadanie jest niedostępne. Niezapisane zmiany zostały zachowane.';

  @override
  String get taskDurationRequiresStart =>
      'Ustaw termin przed usunięciem początku zadania z określonym czasem trwania.';

  @override
  String get privateServerCertificates => 'Certyfikaty prywatnych serwerów';

  @override
  String get reviewServerCertificate => 'Sprawdź certyfikat serwera';

  @override
  String get certificateStandard => 'Standardowy HTTPS';

  @override
  String get certificatePrivateCa => 'Prywatny urząd certyfikacji';

  @override
  String get certificatePinnedLeaf => 'Przypięty certyfikat samopodpisany';

  @override
  String get certificateImportCa => 'Importuj prywatny CA';

  @override
  String get certificateReplacePin => 'Sprawdź certyfikat zastępczy';

  @override
  String get certificateUseStandard => 'Wróć do standardowego HTTPS';

  @override
  String get certificateApprove => 'Zatwierdź tę politykę certyfikatów';

  @override
  String get certificateReject => 'Odrzuć';

  @override
  String get certificatePrevious => 'Poprzednio zatwierdzone certyfikaty';

  @override
  String get certificateInvalid =>
      'Nieprawidłowy certyfikat lub konfiguracja prywatnego CA';

  @override
  String get certificateFirstUseWarning =>
      'Samo szyfrowanie nie potwierdza tożsamości serwera przy pierwszym użyciu. Przed zatwierdzeniem porównaj odcisk SHA-256 z administratorem przez niezależny zaufany kanał.';

  @override
  String get certificateRenewalHelp =>
      'Zalecany jest prywatny CA: certyfikaty serwera mogą być przez niego odnawiane. Każda zmiana przypiętego certyfikatu wymaga sprawdzenia, nawet z tym samym kluczem. Publiczne certyfikaty odnawiają się normalnie.';

  @override
  String get certificateBrowserBoundary =>
      'Autoryzacja odbywa się w zewnętrznej przeglądarce. Zgoda w BusyMax nie zmienia jej zaufania; przeglądarka musi osobno ufać serwerowi.';

  @override
  String certificateDetails(
    String subject,
    String issuer,
    String notBefore,
    String notAfter,
    String fingerprint,
  ) {
    return 'Podmiot: $subject\nWystawca: $issuer\nWażny od: $notBefore\nWażny do: $notAfter\nOdcisk SHA-256: $fingerprint';
  }

  @override
  String certificateFailure(String reason) {
    String _temp0 = intl.Intl.selectLogic(reason, {
      'approvalRequired': 'Wymagana zgoda',
      'pinMismatch': 'Przypięty certyfikat został zmieniony',
      'expired': 'Certyfikat wygasł',
      'notYetValid': 'Certyfikat jeszcze nieważny',
      'hostnameMismatch': 'Niezgodna nazwa serwera',
      'invalidPolicy': 'Nieprawidłowa konfiguracja prywatnego CA',
      'ineligible': 'Nieodpowiedni certyfikat',
      'verificationFailed': 'Weryfikacja TLS nie powiodła się',
      'other': 'Weryfikacja TLS nie powiodła się',
    });
    return '$_temp0';
  }

  @override
  String get addCalDavAccount => 'Dodaj konto CalDAV';

  @override
  String get caldavServerUrl => 'Adres URL serwera';

  @override
  String get caldavUsername => 'Nazwa użytkownika';

  @override
  String get caldavPassword => 'Hasło lub hasło aplikacji';

  @override
  String get caldavInvalidServerUrl =>
      'Podaj adres HTTPS bez danych logowania, zapytania i fragmentu.';

  @override
  String get caldavHttpsHelp =>
      'Podaj adres HTTPS serwera lub bezpośredni punkt końcowy CalDAV. Hasło jest bezpiecznie przechowywane.';

  @override
  String get davPermissionsUnknown =>
      'Serwer nie podał uprawnień. Sprawdzi żądane zmiany.';

  @override
  String get localNetworkAccessRequired => 'Wymagany dostęp do sieci lokalnej';

  @override
  String get localNetworkAccessRecovery =>
      'Aby połączyć się z tym serwerem, zezwól aplikacji BusyMax na dostęp do urządzeń w pobliżu w ustawieniach Androida, a następnie spróbuj ponownie.';

  @override
  String get taskReminderRequiresAnchor =>
      'Zmień przypomnienie względne przed usunięciem jego początku lub terminu.';

  @override
  String get attachmentInvalidOrTooLarge =>
      'Ten załącznik jest nieprawidłowy lub przekracza limit rozmiaru.';

  @override
  String get moveEvent => 'Przenieś wydarzenie';

  @override
  String get agendaLoadMoreDays => 'Wczytaj więcej dni';

  @override
  String get journals => 'Dzienniki';

  @override
  String get newJournalEntry => 'Nowy wpis w dzienniku';

  @override
  String get newJournalSource => 'Nowy dziennik';

  @override
  String get editJournalEntry => 'Edytuj wpis w dzienniku';

  @override
  String get noScheduleItems => 'Brak wydarzeń, zadań i wpisów w dzienniku';

  @override
  String get newJournal => 'Nowy wpis';

  @override
  String get newJournalCollection => 'Nowa kolekcja dziennika';

  @override
  String get journalEditorSource => 'Dziennik';

  @override
  String get journalCollection => 'Kolekcja dziennika';

  @override
  String get untitledJournal => 'Wpis bez tytułu';

  @override
  String get journalNoEntries => 'Nie znaleziono wpisów w dzienniku.';

  @override
  String get journalOperationFailed =>
      'Operacja na dzienniku nie powiodła się.';

  @override
  String get journalPendingRecovery =>
      'Ten oczekujący wpis dziennika zawiera sprzeczne wersje tego samego wystąpienia. Przed wysłaniem wybierz jedną wersję dla każdego wystąpienia. Oryginalne żądanie możesz wyeksportować jako pakiet odzyskiwania.';

  @override
  String get journalRecoveryUncertain =>
      'Oryginalne żądanie mogło dotrzeć do serwera. Naprawa będzie dostępna, gdy serwer potwierdzi, że żądanie można bezpiecznie zastąpić. Nadal możesz wyeksportować pakiet odzyskiwania.';

  @override
  String get journalCheckRecovery => 'Sprawdź serwer przed naprawą';

  @override
  String get journalExportRecovery => 'Eksportuj pakiet odzyskiwania (JSON)';

  @override
  String get journalReapplyReviewedUpdate =>
      'Dodaj sprawdzony wpis dziennika do kolejki';

  @override
  String get journalCollectionExportRecovery =>
      'Wpisy oczekujące na odzyskanie pominięto przy eksporcie kalendarza. Otwórz odpowiedni wpis w Dziennikach, aby sprawdzić lub wyeksportować oczekujące żądanie.';

  @override
  String get journalDraftSaved => 'Zapisano szkic na tym urządzeniu';

  @override
  String get journalDraftWriteFailed =>
      'Nie udało się zapisać szkicu dziennika na tym urządzeniu.';

  @override
  String get journalDraftStale =>
      'Wpis w dzienniku zmienił się od utworzenia szkicu. Możesz skopiować zmiany przed odrzuceniem szkicu i ponownym otwarciem wpisu.';

  @override
  String get journalEditOccurrence => 'Edytuj to wystąpienie';

  @override
  String get journalEditFuture => 'Edytuj to i kolejne wystąpienia';

  @override
  String get journalDeleteOccurrence => 'Usuń to wystąpienie';

  @override
  String get journalCancelFuture => 'Anuluj to i kolejne wystąpienia';

  @override
  String get journalDeleteFuture => 'Usuń to i kolejne wystąpienia';

  @override
  String get journalMove => 'Przenieś wpis dziennika';

  @override
  String get journalExportCollection => 'Eksportuj kolekcję dzienników';

  @override
  String get journalDeleteCollection => 'Usuń kolekcję';

  @override
  String get journalDeleteCollectionConfirmation =>
      'Trwale usunąć tę kolekcję i całą jej zawartość?';

  @override
  String get journalCollectionHasDrafts =>
      'Przed usunięciem kolekcji zapisz lub odrzuć należące do niej szkice dziennika.';

  @override
  String get journalDetails => 'Szczegóły dziennika';

  @override
  String get journalDetailField => 'Pole dziennika';

  @override
  String get journalAddField => 'Dodaj pole';

  @override
  String get journalAddParameter => 'Dodaj parametr';

  @override
  String get journalParameterName => 'Nazwa parametru';

  @override
  String get journalParameterValues =>
      'Wartości parametru, po jednej w wierszu';

  @override
  String get journalPickDate => 'Wybierz datę';

  @override
  String get journalPickTime => 'Wybierz godzinę';

  @override
  String get journalDated => 'Wpisy z datą';

  @override
  String get journalDate => 'Data';

  @override
  String get journalSeriesDateModeNotice =>
      'Zmiana trybu czasu serii zachowuje lokalne daty i godziny. W serii całodniowej wybrana godzina jest stosowana do każdej pierwotnej daty.';

  @override
  String get journalEntry => 'Wpis w dzienniku';

  @override
  String get journalStatusDraft => 'Wersja robocza';

  @override
  String get journalStatusFinal => 'Wersja końcowa';

  @override
  String get journalEditingUnavailable => 'Nie można edytować tego wpisu.';

  @override
  String get journalStatus => 'Stan';

  @override
  String get journalAddDescription => 'Dodaj opis';

  @override
  String get journalRemoveDescription => 'Usuń opis';

  @override
  String get journalDuplicate => 'Powiel wpis';

  @override
  String get journalDeleteSeries => 'Usunąć cały wpis i jego powtórzenia?';

  @override
  String get journalFloatingTime => 'Czas lokalny';

  @override
  String get journalZonedTime => 'Czas ze strefą czasową';

  @override
  String get journalRetainedDrafts => 'Lokalne wersje robocze dziennika';

  @override
  String get journalDiscardConfirmation =>
      'Niezapisane zmiany w tym wpisie dziennika zostaną odrzucone.';

  @override
  String get journalActionUsesSavedEntry =>
      'Ta czynność używa zapisanego wpisu. Niezapisane zmiany pozostaną w lokalnej wersji roboczej.';

  @override
  String get journalStatusUnspecified => 'Nie określono';

  @override
  String get journalStatusCancelled => 'Anulowany';

  @override
  String get journalDescriptionSettings => 'Ustawienia opisu';

  @override
  String get journalDescriptionLanguage => 'Język';

  @override
  String get journalAlternateRepresentation => 'Alternatywna reprezentacja';

  @override
  String get journalRelatedItems => 'Powiązane elementy';

  @override
  String get journalInspectOccurrences => 'Znajdź wystąpienie';

  @override
  String get journalTechnicalDetails => 'Szczegóły techniczne';

  @override
  String get journalStoredProperties => 'Zapisane właściwości';

  @override
  String get journalAdditionalProperties => 'Dodatkowe właściwości';

  @override
  String get journalAdditionalComponents => 'Dodatkowe komponenty strukturalne';

  @override
  String get journalPropertyType => 'Typ właściwości';

  @override
  String get journalComponentType => 'Typ komponentu';

  @override
  String get journalAddProperty => 'Dodaj właściwość';

  @override
  String get journalAddComponent => 'Dodaj komponent';

  @override
  String get journalPersonSearch => 'Nazwa lub adres e-mail';

  @override
  String get journalParticipants => 'Uczestnicy';

  @override
  String get participantName => 'Nazwa uczestnika';

  @override
  String get participantDescription => 'Opis uczestnika';

  @override
  String get participantUrl => 'Adres URL uczestnika';

  @override
  String get reportAssignmentProgress => 'Zgłoś postęp';

  @override
  String get assignmentProgressPercent => 'Postęp (0–100%)';

  @override
  String get participantCalendarAddress => 'Adres kalendarza';

  @override
  String get participantType => 'Typ uczestnika';

  @override
  String get invalidCalendarAddress =>
      'Wprowadź adres kalendarza lub adres e-mail.';

  @override
  String get attendeeRole => 'Rola uczestnika';

  @override
  String get attendeeChair => 'Przewodniczący';

  @override
  String get attendeeNonParticipant => 'Osoba nieuczestnicząca';

  @override
  String get journalEditParticipant => 'Edytuj uczestnika';

  @override
  String get journalAddParticipant => 'Dodaj uczestnika';

  @override
  String get journalTimeReference => 'Odniesienie czasowe';

  @override
  String get refreshJournal => 'Odśwież dziennik';

  @override
  String get journalColor => 'Kolor dziennika';

  @override
  String get journalAddRelatedItem => 'Dodaj powiązany element';

  @override
  String get journalChangeRelatedItem => 'Zmień powiązany element';

  @override
  String get journalResumeImport => 'Wznów import';

  @override
  String get registrationPersonalOnboarding =>
      'Do użytku indywidualnego otwórz konfigurację Personal mode. Jeśli pojawi się selektor projektu, wybierz Create a new project. Google automatycznie nada nazwę projektowi.';

  @override
  String get registrationPersonalClientForm =>
      'Wybierz Desktop app i wpisz nazwę klienta. Pozostaw Use this client for an AI-powered agent odznaczone, zaakceptuj zasady i wybierz Continue.';

  @override
  String get registrationGoogleDownloadJson =>
      'W oknie OAuth client created wybierz Download JSON przed zamknięciem. Przechowuj plik prywatnie poza kontrolą wersji. Po zamknięciu Google nie pokaże ponownie pełnego sekretu.';

  @override
  String get registrationGoogleApiChoices =>
      'W API Library włącz Google Calendar API dla kalendarza i Google Tasks API dla zadań. Włącz People API tylko dla opcjonalnych kontaktów tylko do odczytu.';

  @override
  String get registrationGoogleScopeSelection =>
      'Otwórz Data Access → Add or remove scopes. Zachowaj openid, email i profile (dwa ostatnie mogą wystąpić jako userinfo.email i userinfo.profile). Dodaj dokładne zakresy wybranych usług oraz contacts.readonly tylko dla kontaktów. Filter dopasowuje także fragmenty nazw. Sprawdź pełne nazwy, a następnie kliknij Update i Save.';

  @override
  String get registrationGoogleConnectServices =>
      'W BusyMax zaimportuj dane logowania Google OAuth z JSON. Wybierz kalendarz, zadania lub obie usługi i zatwierdź połączenie w przeglądarce. Kontakty tylko do odczytu włącz oddzielnie w ustawieniach konta.';

  @override
  String get registrationGoogleAlternativeConfigurations => 'Inne konfiguracje';

  @override
  String get registrationPersonalAccounts =>
      'Aby połączyć kilka kont Google, na każdym koncie utwórz oddzielny projekt Personal i plik Desktop OAuth JSON. W BusyMax dodaj każde konto Google, zaimportuj jego plik i zaloguj się jako twórca projektu.';

  @override
  String get registrationPersonalExemptions =>
      'Personal mode nie wymaga weryfikacji OAuth, publikacji External ani rejestracji użytkowników testowych. Siedmiodniowe wygaśnięcie dla testów External nie obowiązuje. Jeśli Data Access pokazuje ostrzeżenie o weryfikacji, sprawdź wybrany projekt i potwierdź typ Personal w Google Auth Platform → Audience.';

  @override
  String get accountsAndSubscriptions => 'Konta i subskrypcje';

  @override
  String get contactAccountsHeading => 'Konta kontaktów';

  @override
  String get addContactAccount => 'Dodaj konto kontaktów';

  @override
  String get subscribedCalendars => 'Subskrybowane kalendarze';

  @override
  String get subscribeToCalendar => 'Subskrybuj kalendarz';

  @override
  String get calendarLink => 'Link do kalendarza';

  @override
  String get showAllSources => 'Pokaż wszystkie';

  @override
  String get hideAllSources => 'Ukryj wszystkie';

  @override
  String get generalSection => 'Ogólne';

  @override
  String get exportIcsFile => 'Eksportuj plik .ics…';

  @override
  String get checkCalendarLink => 'Sprawdź link';

  @override
  String get subscriptionAutomaticReadOnly =>
      'Subskrybowane kalendarze są aktualizowane automatycznie. Ich zawartość jest tylko do odczytu.';

  @override
  String get calendarColorCustom => 'Kolor niestandardowy…';
}
