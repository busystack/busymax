// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: text_direction_code_point_in_literal, text_direction_code_point_in_comment
// Flutter 3.50 still generates delegates for the SDK Material and Cupertino types.
// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get deviceCalendars => 'Календари устройства';

  @override
  String get deviceCalendarWrite => 'Разрешить изменения';

  @override
  String get deviceCalendarGuide =>
      'Выберите календари для хранения без дублирования учётных записей. За синхронизацию и напоминания отвечает Android.';

  @override
  String get deviceCalendarUnavailable =>
      'Проверьте разрешения и доступность календаря в настройках.';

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

    return 'Событие сохранено в системном календаре. BusyMax показывает события с $firstDateString включительно до $endDateString (UTC).';
  }

  @override
  String get deviceCalendarCreationUncertain =>
      'BusyMax не удалось подтвердить предыдущее сохранение. Проверьте системный календарь, прежде чем создавать новое событие.';

  @override
  String get googleRetired =>
      'Прямая синхронизация Google прекращена. До удаления экспортируйте события, задачи и ожидающие изменения в конфиденциальный файл JSON. Календари устройства не переносят задачи и изменения.';

  @override
  String get registrationPersonalGuide =>
      'Авторизация проекта Personal доступна только создавшему его аккаунту Google. Перейти на Internal или External нельзя.';

  @override
  String get davCollectionRemovalPartial =>
      'Некоторые элементы не удалось удалить. Коллекция сохранена. Обновите данные перед повторной попыткой.';

  @override
  String get caldavConflictDuplicationSchedulingWarning =>
      'В этом элементе есть участники. При его дублировании сервер CalDAV может отправить приглашения или обновления. Разрешить дублирование?';

  @override
  String get caldavTaskDuplicationSchedulingWarning =>
      'Эта задача или её подзадачи содержат участников. При дублировании сервер CalDAV может отправить приглашения или обновления задач. Разрешить дублирование?';

  @override
  String get caldavSchedulingWarning =>
      'У этого события есть участники. При сохранении или удалении сервер CalDAV может уведомить их, когда изменение будет синхронизировано.';

  @override
  String get caldavNativeImport =>
      'Импорт полных ресурсов событий и задач. Для элементов с участниками сервер CalDAV может отправлять приглашения или обновления встреч. Существующие UID пропускаются, если не выбрано создание новых копий. О неподдерживаемых ресурсах сообщается отдельно.';

  @override
  String get davInsufficientStorage =>
      'На сервере недостаточно места для создания этой коллекции.';

  @override
  String get davCollectionPropertyRejected =>
      'Сервер отклонил запрошенное свойство коллекции.';

  @override
  String get davCollectionDiscoveryRequired =>
      'Обновите эту учётную запись, чтобы обновить сведения о возможностях и разрешениях сервера.';

  @override
  String get caldavImportSchedulingWarning =>
      'Этот файл содержит участников. Я разрешаю импорт, при котором сервер CalDAV может отправить приглашения или обновления встреч.';

  @override
  String nextcloudCanonicalServerReview(String entered, String canonical) {
    return 'Nextcloud вернул $canonical для сервера $entered. Разрешить BusyMax отправить новый пароль приложения на этот адрес?';
  }

  @override
  String get contactsAccountsUnavailable =>
      'Не удалось загрузить учётные записи контактов';

  @override
  String get launchAtLoginManagedExternally =>
      'BusyMax запущен через настройки автозапуска рабочего стола. Удалите его запись там, затем полностью завершите и снова откройте BusyMax, чтобы использовать этот переключатель.';

  @override
  String get timeFormat => 'Формат времени';

  @override
  String get firstDayOfWeek => 'Первый день недели';

  @override
  String get systemDefault => 'Системное значение';

  @override
  String systemDefaultResolved(String weekday) {
    return 'Системное значение ($weekday)';
  }

  @override
  String get timeFormatTwelveHour => '12 часов';

  @override
  String get timeFormatTwentyFourHour => '24 часа';

  @override
  String get timeEndOfDay => 'конец дня';

  @override
  String get timePeriod => 'Время суток';

  @override
  String get launchAtLoginReadFailed =>
      'Не удалось определить состояние запуска при входе в систему.';

  @override
  String get launchAtLoginUnavailable =>
      'Запуск при входе в систему недоступен в этой системе.';

  @override
  String get windowsStartupEnabledByPolicy =>
      'Автозапуск включён администратором, и его нельзя изменить здесь.';

  @override
  String get settingsSaveFailed =>
      'Не удалось сохранить настройки. Изменения могут быть потеряны при перезапуске BusyMax.';

  @override
  String get nextcloudExportCollection => 'Экспортировать ресурсы коллекции';

  @override
  String nextcloudImportItems(int count) {
    return 'Найдено ресурсов событий/задач: $count';
  }

  @override
  String get nextcloudSchedulingInbox => 'Входящие приглашения';

  @override
  String get nextcloudInboxExplanation =>
      'Nextcloud обрабатывает эти сообщения в ваших календарях. Подтверждение удаляет только сообщение, но не событие.';

  @override
  String get nextcloudInboxEmpty => 'Сообщений планирования нет.';

  @override
  String get nextcloudAcknowledge => 'Подтвердить получение';

  @override
  String get nextcloudAcknowledgeConfirm =>
      'Удалить это сообщение из входящих? Событие останется в календаре.';

  @override
  String get nextcloudGuestAvailability => 'Проверить доступность участников';

  @override
  String nextcloudTrashRetention(int days) {
    return 'Хранение в корзине сервера: $days дн.';
  }

  @override
  String get nextcloudCancelMeeting => 'Отменить встречу';

  @override
  String get nextcloudDeclineAndRemove => 'Отклонить и удалить приглашение';

  @override
  String get nextcloudDeclineRemovalWarning =>
      'При синхронизации будет отправлен отказ. Встреча организатора не отменяется.';

  @override
  String get nextcloudAvailabilityUnknown => 'Доступность неизвестна';

  @override
  String get nextcloudAvailabilityFree =>
      'Для этого интервала занятое время не указано';

  @override
  String get nextcloudAvailabilityBusy => 'Периоды занятости';

  @override
  String get nextcloudSchedulingPending =>
      'Nextcloud отправит обновления при синхронизации. Локальное сохранение не подтверждает доставку.';

  @override
  String get nextcloudAttendeeRestrictions =>
      'Изменять встречу может только организатор или уполномоченный представитель. Ответить на приглашение можно в его сведениях.';

  @override
  String get nextcloudMeetingMoveUnsupported =>
      'Эту встречу нельзя переместить копированием и удалением. Используйте календарь с той же учётной идентичностью планирования.';

  @override
  String get nextcloudSchedulingStatus => 'Статус планирования на сервере';

  @override
  String get nextcloudImportFollowUp =>
      'Импортированные ресурсы сохранены локально. Обновление напоминаний ожидается; не импортируйте их повторно.';

  @override
  String get nextcloudNativeImport =>
      'Импортировать полные события и задачи без отправки приглашений. Существующие UID пропускаются, если не выбраны новые копии. Неподдерживаемые ресурсы указываются отдельно.';

  @override
  String get nextcloudImportMethod =>
      'Файл содержит сообщения планирования. Импорт сохраняет содержимое и удаляет METHOD, но не обрабатывает приглашения и ответы.';

  @override
  String get nextcloudImportCopies =>
      'Импортировать новые копии с новыми идентификаторами';

  @override
  String get nextcloudCollectionSettings => 'Настройки коллекции';

  @override
  String get nextcloudSharing => 'Общий доступ';

  @override
  String get nextcloudOwned => 'Собственная';

  @override
  String get nextcloudShared => 'Общая';

  @override
  String get nextcloudDelegated => 'Делегированная';

  @override
  String get nextcloudSubscription => 'Подписка';

  @override
  String get nextcloudDeleted => 'Удалённая';

  @override
  String get nextcloudMetadataEditable =>
      'Содержимое календаря доступно только для чтения; свойства коллекции можно изменять.';

  @override
  String get nextcloudServerOrder =>
      'Порядок на сервере (отдельно от боковой панели)';

  @override
  String get nextcloudCalendarEnabled => 'Включена на сервере';

  @override
  String get nextcloudAvailability =>
      'Учитывать коллекцию при проверке доступности';

  @override
  String get nextcloudCalendarTimezone =>
      'Часовой пояс календаря (документ VTIMEZONE)';

  @override
  String get nextcloudRefreshPending =>
      'Изменение сохранено в Nextcloud. Обновление ожидается; не повторяйте изменение.';

  @override
  String get davRefreshPending =>
      'Изменение сохранено на сервере CalDAV. Обновление ожидается; не повторяйте изменение.';

  @override
  String get davCollectionCreationPending =>
      'Создание коллекции ожидается. Синхронизируйте эту учётную запись перед новой попыткой; не повторяйте операцию.';

  @override
  String get davCollectionCreationDenied =>
      'Сервер не разрешил создание коллекции.';

  @override
  String get nextcloudOutcomeUnknown =>
      'Результат на сервере не подтверждён. Обновите данные перед повторной попыткой.';

  @override
  String get nextcloudRemoveShared => 'Удалить общий календарь/список';

  @override
  String get nextcloudRemoveMixed =>
      'Коллекция содержит события и задачи. При её удалении будут удалены и те и другие.';

  @override
  String get nextcloudReadAccess => 'Только чтение';

  @override
  String get nextcloudWriteAccess => 'Чтение и запись';

  @override
  String get nextcloudRecipientSearch => 'Найти людей или группы';

  @override
  String get nextcloudNoRecipients => 'Подходящих людей или групп нет.';

  @override
  String get nextcloudRevokeShare => 'Отозвать доступ';

  @override
  String get nextcloudPublish => 'Опубликовать ссылку';

  @override
  String get nextcloudUnpublish => 'Прекратить публикацию';

  @override
  String get nextcloudPublishWarning =>
      'Любой обладатель опубликованной ссылки может получить доступ к календарю. Опубликовать?';

  @override
  String get nextcloudTrash => 'Удалённые календари и задачи';

  @override
  String get nextcloudTrashEmpty => 'Удалённых элементов календаря нет.';

  @override
  String get nextcloudRestore => 'Восстановить';

  @override
  String get nextcloudPermanentDelete => 'Удалить навсегда';

  @override
  String get nextcloudPermanentDeleteWarning =>
      'Удалить элемент навсегда? Его нельзя будет восстановить из корзины календарей Nextcloud.';

  @override
  String get nextcloudDiscoveryRequired =>
      'Обновите эту учётную запись, чтобы обновить возможности и права Nextcloud.';

  @override
  String get nextcloudConflict =>
      'Элемент или его права изменились. Обновите данные и проверьте их перед повторной попыткой.';

  @override
  String get nextcloudItemUnavailable =>
      'Этот элемент больше недоступен. Обновите данные, чтобы проверить его состояние.';

  @override
  String get nextcloudFederationInvitations => 'Приглашения в общие календари';

  @override
  String get nextcloudFederationEmpty =>
      'Нет ожидающих приглашений в общие календари.';

  @override
  String get nextcloudFederationGrant =>
      'Общий доступ создан на этом сервере. Принятие приглашения и синхронизация на другом сервере не подтверждены.';

  @override
  String get nextcloudTrashDisabled =>
      'Хранение удалённых элементов календаря на этом сервере отключено.';

  @override
  String get nextcloudOperationDenied => 'Nextcloud не разрешил эту операцию.';

  @override
  String get nextcloudUnsupported => 'Сервер не поддерживает эту операцию.';

  @override
  String get nextcloudPendingChanges =>
      'Сохраните или отмените изменения коллекции перед закрытием.';

  @override
  String get nextcloudServerUnavailable =>
      'Nextcloud недоступен. Кэшированные элементы и ожидающие изменения сохранены.';

  @override
  String get mapsShow => 'Показать на карте';

  @override
  String get openLink => 'Открыть ссылку';

  @override
  String get externalLocationOpenFailed =>
      'Не удалось открыть местоположение во внешнем приложении.';

  @override
  String scheduleProposedRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String get scheduleRescheduleFailed =>
      'Не удалось перенести событие. Его сохранённое время не изменилось.';

  @override
  String get scheduleRescheduleStale =>
      'Событие изменилось во время перетаскивания. Повторите попытку.';

  @override
  String get scheduleRescheduleNotificationsFailed =>
      'Новое время сохранено, но обновить напоминания не удалось.';

  @override
  String get moveUp => 'Переместить вверх';

  @override
  String get moveDown => 'Переместить вниз';

  @override
  String get windowsSupport => 'Поддержка';

  @override
  String get windowsThirdPartyLicenses => 'Лицензии сторонних компонентов';

  @override
  String get windowsSearch => 'Поиск';

  @override
  String get windowsStartupDisabledByUser =>
      'Отключено пользователем в параметрах Windows.';

  @override
  String get windowsStartupDisabledByPolicy => 'Отключено политикой Windows.';

  @override
  String get windowsStartupUnavailable =>
      'Доступно после установки BusyMax из пакета MSIX.';

  @override
  String get windowsReminderExitNotice =>
      'Напоминания прекращаются после полного выхода из BusyMax. Оставьте приложение работать в фоновом режиме, чтобы получать их.';

  @override
  String get windowsProductVersionLabel => 'Версия продукта';

  @override
  String get windowsPackageVersionLabel => 'Версия пакета Windows';

  @override
  String get windowsUnpackaged => 'Без пакета';

  @override
  String get windowsAgendaLoadMore => 'Загрузить ещё элементы повестки';

  @override
  String repeatWeeklyDaySummary(String dayKey, String day) {
    String _temp0 = intl.Intl.selectLogic(dayKey, {
      'MO': 'понедельникам',
      'TU': 'вторникам',
      'WE': 'средам',
      'TH': 'четвергам',
      'FR': 'пятницам',
      'SA': 'субботам',
      'SU': 'воскресеньям',
      'other': '$day',
    });
    return '$_temp0';
  }

  @override
  String repeatOnTwoMonthDaysSummary(String first, String second) {
    return '$first и $second числа каждого месяца';
  }

  @override
  String repeatYearlyOnTwoMonthDaysSummary(
    String frequency,
    String month,
    String firstDay,
    String secondDay,
  ) {
    return '$frequency: $month, $firstDay и $secondDay числа';
  }

  @override
  String repeatYearlyInTwoMonthsOnMonthDaySummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String day,
  ) {
    return '$frequency: $firstMonth и $secondMonth, $day числа';
  }

  @override
  String repeatYearlyInTwoMonthsOnTwoMonthDaysSummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String firstDay,
    String secondDay,
  ) {
    return '$frequency: $firstMonth и $secondMonth, $firstDay и $secondDay числа';
  }

  @override
  String repeatYearlyInTwoMonthsOnMonthDaysSummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String days,
  ) {
    return '$frequency: $firstMonth и $secondMonth, $days числа';
  }

  @override
  String get appTitle => 'BusyMax';

  @override
  String get connectGoogleAccount =>
      'Подключите аккаунты Google, Microsoft, Apple iCloud Calendar или Nextcloud.';

  @override
  String get googleTasksProvider => 'Google Tasks';

  @override
  String get microsoftTodoProvider => 'Microsoft To Do';

  @override
  String get providerNotConfigured => 'Этот сервис не настроен.';

  @override
  String get waitingForGoogleSignIn => 'Ожидание входа через Google...';

  @override
  String get waitingForMicrosoftSignIn => 'Ожидание входа через Microsoft...';

  @override
  String get microsoftSignInNotConfigured =>
      'Вход через Microsoft не настроен. Задайте MICROSOFT_OAUTH_CLIENT_ID.';

  @override
  String get cancel => 'Отмена';

  @override
  String get close => 'Закрыть';

  @override
  String get windowMinimize => 'Свернуть';

  @override
  String get windowMaximize => 'Развернуть';

  @override
  String get windowRestore => 'Восстановить';

  @override
  String get exit => 'Выйти';

  @override
  String get options => 'Параметры';

  @override
  String get showScheduleCalendar => 'Показать календарь';

  @override
  String get hideScheduleCalendar => 'Скрыть календарь';

  @override
  String get showScheduleTaskList => 'Показать список задач';

  @override
  String get hideScheduleTaskList => 'Скрыть список задач';

  @override
  String get showScheduleAccount => 'Показать аккаунт';

  @override
  String get hideScheduleAccount => 'Скрыть аккаунт';

  @override
  String get someAccountSourcesVisible => 'Некоторые коллекции видны';

  @override
  String get noAccountSourcesVisible => 'Все коллекции скрыты по отдельности';

  @override
  String get accountHiddenInSchedule => 'Аккаунт скрыт в расписании';

  @override
  String get showAccountToChangeVisibility =>
      'Покажите аккаунт, чтобы изменить видимость коллекций';

  @override
  String get scheduleAccountSettings => 'Настройки аккаунта';

  @override
  String get scheduleAccountUnavailable => 'Аккаунт недоступен';

  @override
  String get hide => 'Скрыть';

  @override
  String get show => 'Показать';

  @override
  String get export => 'Экспортировать';

  @override
  String get save => 'Сохранить';

  @override
  String get settings => 'Настройки';

  @override
  String get all => 'Все';

  @override
  String get calendarEvents => 'События';

  @override
  String get calendarTasks => 'Задачи';

  @override
  String get calendar => 'Календарь';

  @override
  String get calendars => 'Календари';

  @override
  String get newCalendar => 'Новый календарь';

  @override
  String get calendarColor => 'Цвет календаря';

  @override
  String calendarColorOption(int number) {
    return 'Цвет $number';
  }

  @override
  String get calendarManagementUnsupported =>
      'Этот провайдер не поддерживает управление календарями в BusyMax.';

  @override
  String get primaryCalendarCannotDelete =>
      'Основной календарь нельзя удалить.';

  @override
  String calendarCreateFailed(String error) {
    return 'Не удалось создать календарь: $error';
  }

  @override
  String get calendarCreatedRefreshPending =>
      'Календарь создан, но BusyMax не смог обновить учётную запись. Он появится после следующей синхронизации.';

  @override
  String calendarUpdateFailed(String error) {
    return 'Не удалось обновить календарь: $error';
  }

  @override
  String calendarDeleteFailed(String error) {
    return 'Не удалось удалить календарь: $error';
  }

  @override
  String get newEvent => 'Новое событие';

  @override
  String get refreshCalendar => 'Обновить календарь';

  @override
  String get openInProvider => 'Открыть в сервисе';

  @override
  String get linkedResources => 'Связанные ресурсы';

  @override
  String get noLinkedResources => 'Нет связанных ресурсов';

  @override
  String get attachments => 'Вложения';

  @override
  String get attachmentsNotLoaded => 'Вложения не загружены';

  @override
  String get hideFromSchedule => 'Скрыть из расписания';

  @override
  String get showInSchedule => 'Показывать в расписании';

  @override
  String get noCalendarsSynced => 'Синхронизированных календарей пока нет.';

  @override
  String get allDay => 'Весь день';

  @override
  String moreItems(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '+ ещё $countString';
  }

  @override
  String get noEventsOrTasks => 'Нет событий или задач';

  @override
  String get scheduleLoading => 'Загрузка расписания...';

  @override
  String get scheduleUnavailable => 'Расписание недоступно';

  @override
  String get scheduleNoSources => 'Нет видимых календарей или списков задач';

  @override
  String get scheduleNoSourcesDescription =>
      'Выберите в настройках, что нужно показывать, а затем обновите расписание.';

  @override
  String get scheduleNoVisibleSources =>
      'Нет видимых календарей, списков задач или журналов';

  @override
  String get scheduleNoSearchResults => 'Подходящих событий или задач нет';

  @override
  String get scheduleNoMatchingItems =>
      'Подходящих событий, задач или записей в журналах нет';

  @override
  String get scheduleNoSearchResultsDescription =>
      'Попробуйте изменить запрос или сбросить текущие фильтры.';

  @override
  String get refresh => 'Обновить';

  @override
  String get trayOpenBusyMax => 'Открыть BusyMax';

  @override
  String get trayShowBusyMax => 'Показать BusyMax';

  @override
  String get trayNewEvent => 'Новое событие…';

  @override
  String get trayNewTask => 'Новая задача…';

  @override
  String get trayToday => 'Сегодня';

  @override
  String get trayAllDay => 'Весь день';

  @override
  String get trayNow => 'Сейчас';

  @override
  String get trayCalendarEvent => 'Событие календаря';

  @override
  String get trayUntitledEvent => 'Событие без названия';

  @override
  String get trayNothingElseToday => 'На сегодня больше ничего';

  @override
  String trayTasksDueToday(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Сегодня истекает срок $count задачи',
      many: 'Сегодня истекает срок $count задач',
      few: 'Сегодня истекает срок $count задач',
      one: 'Сегодня истекает срок 1 задачи',
    );
    return '$_temp0';
  }

  @override
  String get trayOpenTodayAgenda => 'Открыть расписание на сегодня';

  @override
  String get traySyncNow => 'Синхронизировать сейчас';

  @override
  String get traySyncing => 'Синхронизация…';

  @override
  String get trayNotConnected => 'Не подключено';

  @override
  String get trayNotYetSynced => 'Ещё не синхронизировано';

  @override
  String get trayLastSyncedJustNow => 'Синхронизировано только что';

  @override
  String trayLastSyncedMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Синхронизировано $count минуты назад',
      many: 'Синхронизировано $count минут назад',
      few: 'Синхронизировано $count минуты назад',
      one: 'Синхронизировано минуту назад',
    );
    return '$_temp0';
  }

  @override
  String trayLastSyncedHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Синхронизировано $count часа назад',
      many: 'Синхронизировано $count часов назад',
      few: 'Синхронизировано $count часа назад',
      one: 'Синхронизировано час назад',
    );
    return '$_temp0';
  }

  @override
  String trayLastSyncedDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Синхронизировано $count дня назад',
      many: 'Синхронизировано $count дней назад',
      few: 'Синхронизировано $count дня назад',
      one: 'Синхронизировано день назад',
    );
    return '$_temp0';
  }

  @override
  String get traySettings => 'Настройки';

  @override
  String get trayQuitBusyMax => 'Выйти из BusyMax';

  @override
  String get agendaLoadMoreOverdue => 'Загрузить ещё просроченные задачи';

  @override
  String get agendaLoadMoreNoDate => 'Загрузить ещё задачи без даты';

  @override
  String get viewDay => 'День';

  @override
  String get viewWeek => 'Неделя';

  @override
  String get viewMonth => 'Месяц';

  @override
  String get viewYear => 'Год';

  @override
  String get viewAgenda => 'Расписание';

  @override
  String get scheduleSettings => 'Расписание';

  @override
  String get scheduleDisplaySettings => 'Отображение расписания';

  @override
  String get newEventsAndTasks => 'Новые события и задачи';

  @override
  String get defaultCalendar => 'Календарь по умолчанию';

  @override
  String get defaultTaskList => 'Список задач по умолчанию';

  @override
  String get lastUsed => 'Последний использованный';

  @override
  String get scheduleDisplayHoursDescription =>
      'В представлениях дня и недели изначально отображается этот период. Более ранние или поздние записи при необходимости расширяют его.';

  @override
  String get scheduleDayStartsAt => 'Начало дня';

  @override
  String get scheduleDayEndsAt => 'Конец дня';

  @override
  String get sourceCalendar => 'Календарь';

  @override
  String get sourceTaskList => 'Список задач';

  @override
  String get createChoiceTitle => 'Создать';

  @override
  String get createEventAtTime => 'Событие';

  @override
  String get createTaskAtDate => 'Задача';

  @override
  String get editEvent => 'Изменить событие';

  @override
  String get eventTitle => 'Название события';

  @override
  String get location => 'Место';

  @override
  String get timeSlot => 'Интервал времени';

  @override
  String get startDateTime => 'Дата и время начала';

  @override
  String get endDateTime => 'Дата и время окончания';

  @override
  String get doesNotRepeat => 'Не повторяется';

  @override
  String get defaultReminder => 'Напоминание по умолчанию';

  @override
  String get guests => 'Гости';

  @override
  String get noGuests => 'Нет гостей';

  @override
  String get attendeeRequired => 'Обязательно';

  @override
  String get attendeeOptional => 'Необязательно';

  @override
  String get meetingSection => 'Встреча';

  @override
  String get addGoogleMeet => 'Добавить Google Meet';

  @override
  String get addTeamsMeeting => 'Добавить встречу Microsoft Teams';

  @override
  String get onlineMeetingAdded => 'Онлайн-встреча добавлена';

  @override
  String get requestResponses => 'Запрашивать ответы';

  @override
  String get requestResponsesDescription =>
      'Попросите гостей ответить на приглашение.';

  @override
  String get hideGuestList => 'Скрыть список гостей';

  @override
  String get hideGuestListDescription => 'Гости не видят других приглашённых.';

  @override
  String get allowNewTimeProposals => 'Разрешить новые предложения времени';

  @override
  String get allowNewTimeProposalsDescription =>
      'Гости могут предложить другое время встречи.';

  @override
  String get notifyGuestsTitle => 'Уведомить гостей?';

  @override
  String get notifyGuestsSaveMessage =>
      'На встрече есть гости. Отправить приглашения или обновления события при сохранении?';

  @override
  String get notifyGuestsDeleteMessage =>
      'На встрече есть гости. Отправить отмену при удалении?';

  @override
  String get sendUpdates => 'Отправить обновления';

  @override
  String get sendCancellation => 'Отправить отмену';

  @override
  String get doNotSend => 'Не отправлять';

  @override
  String get microsoftNotifyGuestsSaveTitle => 'Сохранить встречу?';

  @override
  String get microsoftNotifyGuestsSaveMessage =>
      'Microsoft отправит гостям приглашения или обновления события.';

  @override
  String get microsoftNotifyGuestsDeleteTitle => 'Удалить встречу?';

  @override
  String get microsoftNotifyGuestsDeleteMessage =>
      'Microsoft отправит гостям отмену.';

  @override
  String get organizer => 'Организатор';

  @override
  String get yourResponse => 'Ваш ответ';

  @override
  String get guestResponses => 'Ответы гостей';

  @override
  String get respond => 'Ответить';

  @override
  String get acceptInvitation => 'Принять';

  @override
  String get tentativeInvitation => 'Под вопросом';

  @override
  String get declineInvitation => 'Отклонить';

  @override
  String get joinMeeting => 'Присоединиться к встрече';

  @override
  String get responseAccepted => 'Принято';

  @override
  String get responseTentative => 'Под вопросом';

  @override
  String get responseDeclined => 'Отклонено';

  @override
  String get responseNeedsAction => 'Ожидается ответ';

  @override
  String get responseNotResponded => 'Нет ответа';

  @override
  String get responseOrganizer => 'Организатор';

  @override
  String invitationResponseFailed(String error) {
    return 'Не удалось отправить ответ: $error';
  }

  @override
  String get joinMeetingFailed => 'Не удалось открыть ссылку на встречу.';

  @override
  String get description => 'Описание';

  @override
  String get availabilityShowAs => 'Показывать как';

  @override
  String get busy => 'Занят';

  @override
  String get visibility => 'Видимость';

  @override
  String get defaultVisibility => 'Видимость по умолчанию';

  @override
  String get conference => 'Конференция';

  @override
  String get noConference => 'Без конференции';

  @override
  String get providerCalendar => 'Календарь сервиса';

  @override
  String get formatBoldShortLabel => 'Ж';

  @override
  String get formatBoldTooltip => 'Полужирный';

  @override
  String get formatItalicShortLabel => 'К';

  @override
  String get formatItalicTooltip => 'Курсив';

  @override
  String get formatUnderlineShortLabel => 'Ч';

  @override
  String get formatUnderlineTooltip => 'Подчёркнутый';

  @override
  String reminderMinutesBefore(int minutes) {
    final intl.NumberFormat minutesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String minutesString = minutesNumberFormat.format(minutes);

    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'За $minutesString минуты',
      many: 'За $minutesString минут',
      few: 'За $minutesString минуты',
      one: 'За $minutesString минуту',
    );
    return '$_temp0';
  }

  @override
  String get reminderAtStart => 'В момент начала';

  @override
  String reminderHoursBefore(int hours) {
    final intl.NumberFormat hoursNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String hoursString = hoursNumberFormat.format(hours);

    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'За $hoursString часа',
      many: 'За $hoursString часов',
      few: 'За $hoursString часа',
      one: 'За $hoursString час',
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
      other: 'За $daysString дня',
      many: 'За $daysString дней',
      few: 'За $daysString дня',
      one: 'За $daysString день',
    );
    return '$_temp0';
  }

  @override
  String get availabilityFree => 'Свободен';

  @override
  String get availabilityTentative => 'Под вопросом';

  @override
  String get availabilityOutOfOffice => 'Нет на рабочем месте';

  @override
  String get availabilityWorkingElsewhere => 'Работа в другом месте';

  @override
  String get visibilityDefault => 'По умолчанию';

  @override
  String get visibilityPublic => 'Общедоступное';

  @override
  String get visibilityPrivate => 'Личное';

  @override
  String get visibilityConfidential => 'Конфиденциальное';

  @override
  String get sensitivityNormal => 'Обычная';

  @override
  String get sensitivityPersonal => 'Личная';

  @override
  String get tasks => 'Задачи';

  @override
  String get allTasks => 'Все задачи';

  @override
  String tasksInList(String title) {
    return 'Задачи в списке «$title»';
  }

  @override
  String get taskLists => 'Списки задач';

  @override
  String get navigation => 'Навигация';

  @override
  String get mainMenu => 'Главное меню';

  @override
  String get keyboardShortcuts => 'Сочетания клавиш';

  @override
  String get shortcutGroupGeneral => 'Общие';

  @override
  String get shortcutKeyboardShortcutsDescription =>
      'Показать эту справку по сочетаниям клавиш';

  @override
  String get shortcutGroupNavigation => 'Навигация';

  @override
  String get shortcutNextPeriod => 'Следующий период';

  @override
  String get shortcutNextPeriodDescription =>
      'Следующая неделя в представлении недели, следующий месяц в представлении месяца и так далее';

  @override
  String get shortcutPreviousPeriod => 'Предыдущий период';

  @override
  String get shortcutPreviousPeriodDescription =>
      'Предыдущая неделя в представлении недели, предыдущий месяц в представлении месяца и так далее';

  @override
  String get shortcutJumpToToday => 'Перейти к сегодняшнему дню';

  @override
  String get shortcutGroupView => 'Представление';

  @override
  String get viewSelector => 'Представление';

  @override
  String get shortcutDayView => 'Представление дня';

  @override
  String get shortcutWeekView => 'Представление недели';

  @override
  String get shortcutMonthView => 'Представление месяца';

  @override
  String get shortcutYearView => 'Представление года';

  @override
  String get shortcutAgendaView => 'Расписание';

  @override
  String get shortcutGroupCreateAndEdit => 'Создание и редактирование';

  @override
  String get shortcutSaveItem => 'Сохранить событие или задачу';

  @override
  String get shortcutDeleteItem => 'Удалить событие или задачу';

  @override
  String get shortcutGroupTaskEditing => 'Редактирование задач';

  @override
  String get shortcutCancelEditing => 'Отменить редактирование';

  @override
  String get shortcutCancelEditingDescription =>
      'Выйти из режима редактирования задачи или закрыть сведения о ней';

  @override
  String get aboutBusyMax => 'О приложении BusyMax';

  @override
  String get aboutBusyMaxDescription => 'Календарь и задачи';

  @override
  String get aboutAppInformation => 'Сведения о приложении';

  @override
  String get license => 'Лицензия';

  @override
  String get apacheLicenseName => 'Apache License 2.0';

  @override
  String get website => 'Веб-сайт';

  @override
  String get sourceCode => 'Исходный код';

  @override
  String get reportAnIssue => 'Сообщить о проблеме';

  @override
  String get sendFeedback => 'Отправить отзыв';

  @override
  String get feedbackSubmit => 'Отправить';

  @override
  String get feedbackCategory => 'Категория';

  @override
  String get feedbackSelectCategory => 'Выберите категорию';

  @override
  String get feedbackCategoryProblem => 'Проблема или ошибка';

  @override
  String get feedbackCategoryFeature => 'Запрос функции';

  @override
  String get feedbackCategoryPrivacySecurity =>
      'Проблема конфиденциальности или безопасности';

  @override
  String get feedbackCategoryUsability => 'Проблема удобства использования';

  @override
  String get feedbackCategoryOther => 'Другое';

  @override
  String get feedbackSubject => 'Тема';

  @override
  String get feedbackDetailedMessage => 'Подробное сообщение';

  @override
  String get feedbackReplyEmail =>
      'Адрес электронной почты для ответа (необязательно)';

  @override
  String get feedbackIncludeTechnicalDetails => 'Включить технические сведения';

  @override
  String get feedbackTechnicalDetailsDisclosure =>
      'Будут добавлены только название и версия операционной системы и выбранный язык приложения. Журналы, данные аккаунтов, имена файлов и другие диагностические сведения не добавляются.';

  @override
  String get feedbackCategoryRequired => 'Выберите категорию.';

  @override
  String get feedbackSubjectLengthError =>
      'Тема должна содержать от 3 до 120 символов.';

  @override
  String get feedbackMessageLengthError =>
      'Сообщение должно содержать от 10 до 5 000 символов.';

  @override
  String get feedbackInvalidEmail =>
      'Введите действительный адрес электронной почты.';

  @override
  String get feedbackConnectionError =>
      'Не удалось подключиться к BusyStack. Проверьте подключение и повторите попытку.';

  @override
  String get feedbackTimeoutError =>
      'Время ожидания запроса истекло. Текст отзыва сохранён. Повторите попытку.';

  @override
  String get feedbackRateLimitedError =>
      'Из этой сети было отправлено слишком много отзывов. Подождите и повторите попытку.';

  @override
  String get feedbackRejectedError =>
      'Сервер отклонил отправку. Проверьте поля и повторите попытку.';

  @override
  String get feedbackServerError =>
      'BusyStack сейчас не может принять ваш отзыв. Текст отзыва сохранён. Повторите попытку.';

  @override
  String feedbackSuccess(String id) {
    return 'Отзыв отправлен. Номер: $id';
  }

  @override
  String get toggleSidebar => 'Показать или скрыть боковую панель';

  @override
  String get showSidebar => 'Показать боковую панель';

  @override
  String get hideSidebar => 'Скрыть боковую панель';

  @override
  String get accounts => 'Аккаунты';

  @override
  String get currentAccount => 'Текущий аккаунт';

  @override
  String get switchAccount => 'Сменить аккаунт';

  @override
  String get addGoogleAccount => 'Добавить аккаунт Google';

  @override
  String get addMicrosoftAccount => 'Добавить аккаунт Microsoft';

  @override
  String get googleProvider => 'Google';

  @override
  String get microsoftProvider => 'Microsoft';

  @override
  String get signedInAccount => 'Выполнен вход';

  @override
  String get removeAccount => 'Удалить аккаунт…';

  @override
  String get removingAccount => 'Удаление аккаунта…';

  @override
  String get removeAccountDescription =>
      'Остановить синхронизацию и удалить данные этого аккаунта с устройства.';

  @override
  String removeAccountTitle(String account) {
    return 'Удалить $account из BusyMax?';
  }

  @override
  String get removeAccountConfirmation =>
      'С устройства будут удалены кэшированные задачи, календари, события, напоминания и ожидающие автономные изменения. Несинхронизированные изменения будут потеряны. Копии календарей, событий, списков задач и задач у поставщика не удаляются.';

  @override
  String get revokeGoogleAccess =>
      'Также отозвать у BusyMax доступ к этому аккаунту Google';

  @override
  String get revokeGoogleAccessDescription =>
      'Перед повторным подключением аккаунта потребуется снова предоставить доступ.';

  @override
  String get removeAccountAction => 'Удалить аккаунт';

  @override
  String get removeAccountFailed =>
      'Не удалось завершить удаление аккаунта. Повторите попытку.';

  @override
  String get accountRemovedGoogleRevokeFailed =>
      'Аккаунт удалён с этого устройства, но отозвать доступ BusyMax к Google не удалось. Вы можете отозвать доступ в аккаунте Google.';

  @override
  String get newTaskList => 'Новый список задач';

  @override
  String taskListCreateFailed(String error) {
    return 'Не удалось создать список задач: $error';
  }

  @override
  String taskListRenameFailed(String error) {
    return 'Не удалось переименовать список задач: $error';
  }

  @override
  String taskListDeleteFailed(String error) {
    return 'Не удалось удалить список задач: $error';
  }

  @override
  String get taskListPendingChangesPreventRemoval =>
      'Перед удалением списка синхронизируйте учётную запись или устраните заблокированные изменения этого списка задач в разделе «Диагностика».';

  @override
  String get signInToViewTaskLists =>
      'Войдите, чтобы просмотреть списки задач.';

  @override
  String get noTaskListsSynced => 'Синхронизированных списков задач пока нет.';

  @override
  String get listActions => 'Действия со списком';

  @override
  String get rename => 'Переименовать';

  @override
  String get delete => 'Удалить';

  @override
  String get renameList => 'Переименовать список';

  @override
  String get deleteList => 'Удалить список';

  @override
  String get unshare => 'Отменить общий доступ';

  @override
  String get readOnlyTaskListCannotRename =>
      'Этот список задач доступен только для чтения и не может быть переименован.';

  @override
  String get taskListCannotDelete =>
      'Этот список задач нельзя удалить с текущими разрешениями.';

  @override
  String get builtInMicrosoftList => 'Встроенный';

  @override
  String get builtInMicrosoftListCannotRenameDelete =>
      'Встроенные списки Microsoft To Do нельзя переименовывать или удалять.';

  @override
  String deleteListConfirmation(String title) {
    return 'Удалить «$title» из Google Tasks?';
  }

  @override
  String deleteTaskListConfirmation(String title) {
    return 'Удалить «$title» и все его задачи?';
  }

  @override
  String unshareTaskListConfirmation(String title) {
    return 'Отменить общий доступ к «$title» для этого аккаунта?';
  }

  @override
  String get deleteEvent => 'Удалить событие';

  @override
  String get title => 'Название';

  @override
  String get create => 'Создать';

  @override
  String get newTask => 'Новая задача';

  @override
  String get clearCompleted => 'Удалить выполненные';

  @override
  String get refreshList => 'Обновить список';

  @override
  String get refreshAll => 'Обновить всё';

  @override
  String get refreshAccount => 'Обновить аккаунт';

  @override
  String get refreshCollection => 'Обновить коллекцию';

  @override
  String get syncPartiallyCompleted => 'Обновление выполнено частично';

  @override
  String get syncDeferred => 'Обновление отложено';

  @override
  String get syncPendingChanges => 'Локальные изменения ожидают синхронизации';

  @override
  String get syncFailedLocalChanges =>
      'Не удалось синхронизировать некоторые локальные изменения';

  @override
  String get syncQueued => 'Обновление в очереди';

  @override
  String get syncNotYetRefreshed => 'Синхронизации ещё не было';

  @override
  String syncLastRefreshed(String date) {
    return 'Последнее обновление $date';
  }

  @override
  String get scheduleCoverageWarning =>
      'Некоторые события могут отсутствовать.';

  @override
  String get listRefreshed => 'Список обновлён.';

  @override
  String exportedFile(String path) {
    return 'Экспортировано в $path';
  }

  @override
  String exportFailed(String error) {
    return 'Не удалось экспортировать: $error';
  }

  @override
  String refreshFailed(String error) {
    return 'Не удалось обновить: $error';
  }

  @override
  String get selectOrCreateTaskList =>
      'Сначала выберите или создайте список задач.';

  @override
  String get signInToViewTasks => 'Войдите, чтобы просмотреть задачи.';

  @override
  String get noTasks => 'Задач нет.';

  @override
  String get noTasksYet => 'Задач пока нет';

  @override
  String get noTasksYetMessage =>
      'Создайте задачу или обновите аккаунты, чтобы начать.';

  @override
  String get noTasksInList => 'В этом списке нет задач.';

  @override
  String get overdue => 'Просроченные';

  @override
  String get today => 'Сегодня';

  @override
  String get tomorrow => 'Завтра';

  @override
  String get upcoming => 'Предстоящие';

  @override
  String get noDate => 'Без даты';

  @override
  String get completed => 'Выполненные';

  @override
  String duePrefix(String date) {
    return 'Срок: $date';
  }

  @override
  String dateTimeDisplay(String date, String time) {
    return '$date, $time';
  }

  @override
  String get taskDetails => 'Сведения о задаче';

  @override
  String get editTask => 'Изменить задачу';

  @override
  String get noTaskSelected => 'Задача не выбрана.';

  @override
  String get noTaskSelectedHelper =>
      'Выберите задачу, чтобы просмотреть и изменить её сведения.';

  @override
  String get taskUnavailable => 'Задача недоступна.';

  @override
  String get signInToEditTasks => 'Войдите, чтобы изменять задачи.';

  @override
  String get refreshTask => 'Обновить задачу';

  @override
  String get primarySection => 'Основные сведения';

  @override
  String get statusSection => 'Состояние';

  @override
  String get openStatus => 'Открыта';

  @override
  String get doneStatus => 'Выполнено';

  @override
  String get taskStatus => 'Статус';

  @override
  String get taskStatusNone => 'Нет статуса';

  @override
  String get taskStatusNeedsAction => 'Требуется действие';

  @override
  String get taskStatusInProcess => 'Выполняется';

  @override
  String get taskStatusCompleted => 'Завершена';

  @override
  String get taskStatusCancelled => 'Отменена';

  @override
  String completionPercent(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return 'Выполнено на $percentString%';
  }

  @override
  String get completionDate => 'Дата выполнения';

  @override
  String get priority => 'Приоритет';

  @override
  String get priorityNone => 'Без приоритета';

  @override
  String priorityHighValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Приоритет $priorityString · высокий';
  }

  @override
  String priorityMediumValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Приоритет $priorityString · средний';
  }

  @override
  String priorityLowValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Приоритет $priorityString · низкий';
  }

  @override
  String get taskUrl => 'URL задачи';

  @override
  String get invalidTaskUrl => 'Введите абсолютный URL вместе со схемой.';

  @override
  String get classification => 'Классификация';

  @override
  String get classificationPublic =>
      'При общем доступе показывать задачу полностью';

  @override
  String get classificationConfidential =>
      'При общем доступе показывать только занятость';

  @override
  String get classificationPrivate => 'При общем доступе скрывать эту задачу';

  @override
  String get pinTask => 'Закрепить задачу';

  @override
  String get notes => 'Заметки';

  @override
  String get dueDate => 'Срок';

  @override
  String get clearDueDate => 'Удалить срок выполнения';

  @override
  String get dueTime => 'Время выполнения';

  @override
  String get startDate => 'Дата начала';

  @override
  String get startTime => 'Время начала';

  @override
  String get endDate => 'Дата окончания';

  @override
  String get endTime => 'Время окончания';

  @override
  String get reminderDate => 'Дата напоминания';

  @override
  String get reminderTime => 'Время напоминания';

  @override
  String get reminder => 'Напоминание';

  @override
  String get addReminder => 'Добавить напоминание';

  @override
  String get reminders => 'Напоминания';

  @override
  String get noReminders => 'Нет напоминаний';

  @override
  String get editReminder => 'Изменить напоминание';

  @override
  String get beforeTaskStarts => 'До начала задачи';

  @override
  String get beforeTaskDue => 'До срока выполнения задачи';

  @override
  String get afterTaskStarts => 'После начала задачи';

  @override
  String get afterTaskDue => 'После срока выполнения задачи';

  @override
  String get relativeToTaskStart => 'Относительно даты начала задачи';

  @override
  String get relativeToTaskDue => 'Относительно срока выполнения задачи';

  @override
  String get reminderTimeOfDay => 'Время суток';

  @override
  String get absoluteReminder => 'В указанную дату и время';

  @override
  String get reminderAmount => 'Количество';

  @override
  String get reminderUnit => 'Единица';

  @override
  String get reminderUnitSeconds => 'Секунды';

  @override
  String get reminderUnitMinutes => 'Минуты';

  @override
  String get reminderUnitHours => 'Часы';

  @override
  String get reminderUnitDays => 'Дни';

  @override
  String get reminderUnitWeeks => 'Недели';

  @override
  String get reminderAtTaskStart => 'В момент начала задачи';

  @override
  String get reminderAtTaskDue => 'В момент наступления срока задачи';

  @override
  String get unsupportedReminder =>
      'Тип этого напоминания сохраняется, но его время нельзя изменить.';

  @override
  String get relatedRemindersTitle => 'Сохранить связанные напоминания?';

  @override
  String relatedRemindersDescription(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'На эту дату приходится $countString связанных напоминаний. Сохранить их текущие дату и время?';
  }

  @override
  String get discardRelatedReminders => 'Удалить напоминания';

  @override
  String get keepRelatedReminders => 'Сохранить напоминания';

  @override
  String get addGuest => 'Добавить гостя';

  @override
  String get addGuestEmail => 'Добавить адрес электронной почты гостя';

  @override
  String get removeReminder => 'Удалить напоминание';

  @override
  String get off => 'Выкл.';

  @override
  String get repeat => 'Повтор';

  @override
  String get repeatNone => 'Не повторять';

  @override
  String get noneValue => 'Нет';

  @override
  String get repeatDaily => 'Ежедневно';

  @override
  String get repeatWeekly => 'Еженедельно';

  @override
  String get repeatMonthly => 'Ежемесячно';

  @override
  String get repeatYearly => 'Ежегодно';

  @override
  String get repeatEvery => 'Интервал';

  @override
  String get repeatOn => 'Повторять в';

  @override
  String get repeatEnd => 'Завершить повтор';

  @override
  String get repeatNever => 'Никогда';

  @override
  String get repeatUntil => 'В указанную дату';

  @override
  String get repeatAfter => 'После указанного числа повторений';

  @override
  String get repeatCount => 'Число повторений';

  @override
  String get repeatDayOfMonth => 'Дни месяца';

  @override
  String get repeatMonths => 'Месяцы';

  @override
  String get repeatOrdinal => 'Порядок дня недели';

  @override
  String get repeatSpecificDays => 'Определённые дни';

  @override
  String get repeatFirst => 'Первый';

  @override
  String get repeatSecond => 'Второй';

  @override
  String get repeatThird => 'Третий';

  @override
  String get repeatFourth => 'Четвёртый';

  @override
  String get repeatFifth => 'Пятый';

  @override
  String get repeatSecondToLast => 'Предпоследний';

  @override
  String get repeatLast => 'Последний';

  @override
  String get repeatAnyDay => 'День';

  @override
  String get repeatWeekday => 'Будний день';

  @override
  String get repeatWeekendDay => 'Выходной день';

  @override
  String repeatOrdinalDaySummary(String dayKey, String day) {
    String _temp0 = intl.Intl.selectLogic(dayKey, {
      'MO': 'понедельник',
      'TU': 'вторник',
      'WE': 'среду',
      'TH': 'четверг',
      'FR': 'пятницу',
      'SA': 'субботу',
      'SU': 'воскресенье',
      'day': 'день',
      'weekday': 'будний день',
      'weekend': 'выходной день',
      'other': '$day',
    });
    return '$_temp0';
  }

  @override
  String repeatEveryDays(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Каждые $countString дн.';
  }

  @override
  String repeatEveryWeeks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Каждые $countString нед.';
  }

  @override
  String repeatEveryMonths(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Каждые $countString мес.';
  }

  @override
  String repeatEveryYears(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Каждые $countString г.';
  }

  @override
  String repeatOnDaysSummary(String days) {
    return 'по $days';
  }

  @override
  String repeatOnMonthDaysSummary(String days) {
    return '$days числа месяца';
  }

  @override
  String repeatOnOrdinalSummary(String position, String days) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': 'в первый $days',
      'second': 'во второй $days',
      'third': 'в третий $days',
      'fourth': 'в четвёртый $days',
      'fifth': 'в пятый $days',
      'secondToLast': 'в предпоследний $days',
      'last': 'в последний $days',
      'other': 'в $days',
    });
    return '$_temp0';
  }

  @override
  String repeatInMonthsSummary(String months) {
    return 'в месяцы $months';
  }

  @override
  String repeatTimesSummary(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString раза',
      many: '$countString раз',
      few: '$countString раза',
      one: '$countString раз',
    );
    return '$_temp0';
  }

  @override
  String repeatUntilSummary(String date) {
    return 'до $date';
  }

  @override
  String get unsupportedRecurrencePreserved =>
      'Это правило повторения использует параметры, которые этот редактор не изменяет.';

  @override
  String get taskRecurrenceDestinationUnsupported =>
      'Этот список не поддерживает такой шаблон повторения. Измените шаблон или выберите другой список.';

  @override
  String get taskRecurrenceRequiresDate =>
      'Добавьте дату начала или срок выполнения для этого шаблона либо отключите повторение.';

  @override
  String recurrenceUnsupportedByProvider(String provider) {
    return 'Это повторение нельзя использовать с $provider.';
  }

  @override
  String get importance => 'Важность';

  @override
  String get importanceLow => 'Низкая';

  @override
  String get importanceNormal => 'Обычная';

  @override
  String get importanceHigh => 'Высокая';

  @override
  String get categories => 'Категории';

  @override
  String get scheduleSection => 'Расписание';

  @override
  String get dueGroup => 'Срок';

  @override
  String get startGroup => 'Начало';

  @override
  String get reminderGroup => 'Напоминание';

  @override
  String get organizationSection => 'Организация';

  @override
  String get actionsSection => 'Действия';

  @override
  String get advancedSection => 'Дополнительно';

  @override
  String get addCategory => 'Добавить категорию';

  @override
  String get list => 'Список';

  @override
  String get microsoftMoveUnsupported =>
      'В этой версии перенос между списками для аккаунтов Microsoft To Do не поддерживается.';

  @override
  String get createSubtask => 'Создать подзадачу';

  @override
  String get subtasks => 'Подзадачи';

  @override
  String get duplicateTask => 'Дублировать задачу';

  @override
  String get taskDuplicated => 'Задача продублирована.';

  @override
  String taskDuplicateFailed(String error) {
    return 'Не удалось продублировать задачу: $error';
  }

  @override
  String get hideSubtasks => 'Скрыть подзадачи';

  @override
  String get hideClosedSubtasks => 'Скрыть закрытые подзадачи';

  @override
  String get moveToTop => 'Переместить в самый верх';

  @override
  String get deleteTask => 'Удалить задачу';

  @override
  String get newSubtask => 'Новая подзадача';

  @override
  String deleteTaskConfirmation(String title) {
    return 'Удалить «$title»?';
  }

  @override
  String get deleteAssignedTaskWarning =>
      'Это также удалит исходную задачу в Google Документах или пространствах Chat.';

  @override
  String get metadata => 'Метаданные';

  @override
  String get id => 'Идентификатор';

  @override
  String get etag => 'ETag';

  @override
  String get updated => 'Обновлено';

  @override
  String get parent => 'Родительская задача';

  @override
  String get position => 'Позиция';

  @override
  String get webLink => 'Веб-ссылка';

  @override
  String get assignment => 'Назначение';

  @override
  String get localState => 'Локальное состояние';

  @override
  String get pendingSync => 'Ожидает синхронизации';

  @override
  String get synced => 'Синхронизировано';

  @override
  String get account => 'Аккаунт';

  @override
  String get sync => 'Синхронизация';

  @override
  String get forceFullResync => 'Принудительная полная синхронизация';

  @override
  String get forceFullResyncDescription =>
      'Заново создаёт базовое состояние синхронизации календарей и задач доступных аккаунтов, если это поддерживается, и проверяет подписки. Используйте для устранения проблем синхронизации.';

  @override
  String get runInBackgroundWhenClosed =>
      'Продолжать работу после закрытия окна';

  @override
  String get showTrayIcon => 'Показывать значок в области уведомлений';

  @override
  String get startMinimizedToTray =>
      'Запускать свёрнутым в область уведомлений';

  @override
  String get launchAtLogin => 'Запускать при входе';

  @override
  String get launchAtLoginDescription =>
      'Запускайте BusyMax в фоновом режиме, чтобы напоминания работали после входа в систему.';

  @override
  String get launchAtLoginFailed =>
      'Не удалось изменить настройку запуска при входе.';

  @override
  String get requiresTrayIcon => 'Требуется значок в области уведомлений.';

  @override
  String syncFailed(String error) {
    return 'Синхронизация не удалась: $error';
  }

  @override
  String get notifySyncFailures => 'Уведомлять об ошибках синхронизации';

  @override
  String get notifyConflicts => 'Уведомлять о конфликтах';

  @override
  String get notifyDueToday => 'Уведомлять о задачах на сегодня';

  @override
  String get eventReminders => 'Напоминания о событиях';

  @override
  String get onState => 'Вкл.';

  @override
  String get taskReminders => 'Напоминания о задачах';

  @override
  String get notificationDetailLevel => 'Содержимое уведомлений';

  @override
  String get notificationDetailPrivate => 'Скрывать подробности';

  @override
  String get notificationDetailNormal => 'Показывать подробности';

  @override
  String get quietHours => 'Период без уведомлений';

  @override
  String get quietHoursDescription => 'Не показывать уведомления в это время.';

  @override
  String get quietHoursStart => 'Начало периода';

  @override
  String get quietHoursEnd => 'Конец периода';

  @override
  String get notifications => 'Уведомления';

  @override
  String get windowsNotificationsUnavailable =>
      'Уведомления Windows недоступны';

  @override
  String get windowsNotificationsUnpackaged =>
      'Эта незапакованная сборка для разработки не может использовать уведомления Windows. Для проверки напоминаний установите тестово подписанный MSIX.';

  @override
  String get windowsNotificationsInstalledFailure =>
      'BusyMax не удалось инициализировать уведомления Windows. Напоминания не будут отображаться, пока проблема установки не будет устранена.';

  @override
  String get appearance => 'Внешний вид';

  @override
  String get theme => 'Тема';

  @override
  String get themeSystem => 'Системная';

  @override
  String get settingsSystem => 'Система';

  @override
  String get themeLight => 'Светлая';

  @override
  String get themeDark => 'Тёмная';

  @override
  String get themeFamily => 'Семейство тем';

  @override
  String get themeFamilyYaru => 'Стандартная тема Ubuntu (Yaru)';

  @override
  String get localization => 'Язык';

  @override
  String get currentLocale => 'Язык приложения';

  @override
  String get privacy => 'Конфиденциальность';

  @override
  String get redactTaskContentInDiagnostics =>
      'Скрывать содержимое задач в диагностике';

  @override
  String get developerDiagnostics => 'Диагностика для разработчиков';

  @override
  String get diagnostics => 'Диагностика';

  @override
  String get apiInspectorDisabled => 'Показать инспектор API';

  @override
  String get googleTasksApi => 'API Google Tasks';

  @override
  String discoveryRevision(String revision) {
    return 'Версия Discovery: $revision';
  }

  @override
  String get implementedMethods => 'Реализованные методы';

  @override
  String get supportsTasksScopes =>
      'Поддерживает области разрешений tasks и tasks.readonly';

  @override
  String get requiresTasksScope => 'Требуется область разрешений tasks';

  @override
  String get blockedPendingOperations => 'Заблокированные операции';

  @override
  String get signInToInspectPendingOperations =>
      'Войдите, чтобы просмотреть ожидающие операции.';

  @override
  String get noBlockedPendingOperations => 'Заблокированных операций нет.';

  @override
  String get operationActions => 'Действия с операцией';

  @override
  String pendingOpListId(String id) {
    return 'список=$id';
  }

  @override
  String pendingOpTaskId(String id) {
    return 'задача=$id';
  }

  @override
  String pendingOpAttempts(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'попытки=$countString';
  }

  @override
  String get retry => 'Повторить';

  @override
  String get discard => 'Отменить';

  @override
  String get discardChangesAction => 'Не сохранять';

  @override
  String get discardChanges => 'Не сохранять изменения?';

  @override
  String get discardChangesConfirmation =>
      'Несохранённые изменения этой задачи будут потеряны.';

  @override
  String get retryCompleted => 'Повторная попытка завершена.';

  @override
  String get discardPendingOperation => 'Удалить заблокированную операцию?';

  @override
  String get discardPendingOperationConfirmation =>
      'Заблокированная локальная операция будет удалена. При следующей синхронизации данные будут заново загружены из Google Tasks.';

  @override
  String get pendingOperationDiscarded => 'Заблокированная операция удалена.';

  @override
  String get syncFailureNotificationTitle => 'Сбой синхронизации BusyMax';

  @override
  String syncFailureNotificationBody(String message) {
    return 'Сбой фоновой синхронизации. $message';
  }

  @override
  String get conflictNotificationTitle => 'Конфликт синхронизации BusyMax';

  @override
  String conflictNotificationBody(String summary) {
    return 'Ожидающее локальное изменение заблокировано. $summary';
  }

  @override
  String get dueTodayNotificationTitle => 'Задачи на сегодня';

  @override
  String dueTodayNotificationBody(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Сегодня нужно выполнить $countString задачи.',
      many: 'Сегодня нужно выполнить $countString задач.',
      few: 'Сегодня нужно выполнить $countString задачи.',
      one: 'Сегодня нужно выполнить $countString задачу.',
    );
    return '$_temp0';
  }

  @override
  String get eventReminderNotificationTitle => 'Напоминание о событии';

  @override
  String get taskReminderNotificationTitle => 'Напоминание о задаче';

  @override
  String get eventReminderNotificationBody => 'Событие скоро начнётся.';

  @override
  String get taskReminderNotificationBody =>
      'Срок выполнения задачи скоро наступит.';

  @override
  String get notificationOpenAction => 'Открыть';

  @override
  String get notificationSnoozeAction => 'Отложить на 10 минут';

  @override
  String get notificationDismissAction => 'Закрыть';

  @override
  String get notificationDetailsHidden =>
      'Сведения скрыты настройками конфиденциальности.';

  @override
  String get previousMonth => 'Предыдущий месяц';

  @override
  String get nextMonth => 'Следующий месяц';

  @override
  String get openMonthView => 'Открыть представление месяца';

  @override
  String get previousYear => 'Предыдущий год';

  @override
  String get nextYear => 'Следующий год';

  @override
  String get openYearView => 'Открыть представление года';

  @override
  String weekNumberTooltip(int number) {
    final intl.NumberFormat numberNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String numberString = numberNumberFormat.format(number);

    return 'Неделя $numberString';
  }

  @override
  String get resizeAllDayPanel => 'Изменить размер панели «Весь день»';

  @override
  String scheduleItemCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString записи',
      many: '$countString записей',
      few: '$countString записи',
      one: '$countString запись',
    );
    return '$_temp0';
  }

  @override
  String get readOnlyCalendar => 'Этот календарь доступен только для чтения.';

  @override
  String get selectTimeZone => 'Выберите часовой пояс';

  @override
  String get searchLocations => 'Поиск мест';

  @override
  String get noLocationsFound => 'Места не найдены';

  @override
  String get requiredField => 'Это поле обязательно.';

  @override
  String get providerConnectionDescription =>
      'Подключите календари и задачи одного из следующих поставщиков.';

  @override
  String get appleICloudProvider => 'Календарь Apple iCloud';

  @override
  String get nextcloudProvider => 'Nextcloud';

  @override
  String get appleICloudTasksProvider => 'Apple iCloud';

  @override
  String get nextcloudTasksProvider => 'Задачи Nextcloud';

  @override
  String get addAppleICloudAccount => 'Добавить аккаунт Календаря Apple iCloud';

  @override
  String get addNextcloudAccount => 'Добавить аккаунт Nextcloud';

  @override
  String get waitingForAppleICloud => 'Подключение к Apple iCloud…';

  @override
  String get waitingForNextcloud => 'Ожидание авторизации Nextcloud…';

  @override
  String get connectAppleICloudTitle => 'Подключить Календарь Apple iCloud';

  @override
  String get appleAccountEmail => 'Электронная почта аккаунта Apple';

  @override
  String get appleAppSpecificPassword => 'Пароль для приложения';

  @override
  String get appleAppSpecificPasswordHelp =>
      'Создайте пароль для приложения после включения двухфакторной аутентификации аккаунта Apple.';

  @override
  String get appleAppSpecificPasswordResetWarning =>
      'Сброс пароля аккаунта Apple отзывает пароли для приложений.';

  @override
  String get connectNextcloudTitle => 'Подключить Nextcloud';

  @override
  String get nextcloudServerUrl => 'Сервер Nextcloud или адрес CalDAV';

  @override
  String get nextcloudServerUrlHelp =>
      'Введите URL сервера Nextcloud или вставьте основной адрес CalDAV, скопированный из Nextcloud.';

  @override
  String get nextcloudBrowserAuthorizationHelp =>
      'BusyMax откроет браузер. Разрешите доступ и вернитесь в BusyMax.';

  @override
  String get connectAccountAction => 'Подключить';

  @override
  String get cancelAccountConnection => 'Отменить подключение';

  @override
  String get nextcloudAccountRemovedRevokeFailed =>
      'Аккаунт удалён локально, но пароль приложения Nextcloud не удалось отозвать.';

  @override
  String get davReauthenticationRequired =>
      'Подключите аккаунт заново, чтобы возобновить синхронизацию.';

  @override
  String get davTemporarilyUnavailable => 'Этот аккаунт временно недоступен.';

  @override
  String get davPermissionChanged =>
      'Разрешения сервера изменились. Ожидающие изменения приостановлены.';

  @override
  String get davUnsupportedServer =>
      'Этот сервер или профиль поставщика не поддерживается.';

  @override
  String get collectionSettings => 'Календари и списки задач';

  @override
  String get calendarContent => 'События календаря';

  @override
  String get taskContent => 'Задачи';

  @override
  String get readOnlySharedCollection => 'Только чтение';

  @override
  String get pendingLocally => 'Ожидает локально';

  @override
  String get conflictBlocked => 'Заблокировано из-за конфликта';

  @override
  String get authenticationBlocked => 'Заблокировано до повторного подключения';

  @override
  String get operationFailed => 'Операция не выполнена';

  @override
  String get keepServerVersion => 'Сохранить версию сервера';

  @override
  String get reapplyLocalChange =>
      'Проверить и повторно применить локальное изменение';

  @override
  String get duplicateLocalItem => 'Дублировать как новый элемент';

  @override
  String get davConnectionState => 'Состояние подключения';

  @override
  String get davConnected => 'Подключено';

  @override
  String get davConnecting => 'Подключение…';

  @override
  String get davSignedOut => 'Выполнен выход';

  @override
  String davLastSuccessfulSync(String time) {
    return 'Последняя успешная синхронизация: $time';
  }

  @override
  String get davNeverSynced => 'Ещё не синхронизировано';

  @override
  String get refreshCollections => 'Обновить календари и списки задач';

  @override
  String nextcloudServerHost(String host) {
    return 'Сервер: $host';
  }

  @override
  String get collectionSupportsEvents => 'Календарь событий';

  @override
  String get collectionSupportsTasks => 'Список задач';

  @override
  String get collectionSupportsEventsAndTasks => 'События и задачи';

  @override
  String get writableCollection => 'Доступно для записи';

  @override
  String get sharedCollection => 'Общий доступ';

  @override
  String collectionLastSynced(String time) {
    return 'Последняя синхронизация: $time';
  }

  @override
  String collectionSyncError(String code) {
    return 'Проблема синхронизации: $code';
  }

  @override
  String get syncConflicts => 'Конфликты синхронизации';

  @override
  String remoteChangedAt(String time) {
    return 'Изменено на сервере: $time';
  }

  @override
  String localPendingEdit(String summary) {
    return 'Локальное изменение: $summary';
  }

  @override
  String get conflictResolutionFailed => 'Не удалось разрешить конфликт.';

  @override
  String get recurringEventScope => 'Область повторяющегося события';

  @override
  String get entireSeries => 'Вся серия';

  @override
  String get singleOccurrence => 'Это событие';

  @override
  String get thisAndFollowingEvents => 'Это и последующие события';

  @override
  String get thisAndFutureUnavailable => 'Не поддерживается этим поставщиком.';

  @override
  String get thisAndFutureMoveUnavailable =>
      'Это и последующие события нельзя безопасно переместить. Выберите это событие или всю серию.';

  @override
  String get entireSeriesMoveUnavailable =>
      'Правило повтора недоступно локально. Переместите только это событие.';

  @override
  String get copyEventAndDeleteOriginal =>
      'Скопировать событие и удалить оригинал?';

  @override
  String copyEventMoveWarning(String source, String destination) {
    return 'BusyMax не может напрямую переместить это событие из $source в $destination. Сначала будет создана копия, а оригинал будет удалён только после успешного копирования. Идентификаторы события изменятся; статусы ответов участников могут быть сброшены, а приглашения или отмены — отправлены; ссылки на конференции, вложения, напоминания, поля поставщика и исключения повтора могут не сохраниться.';
  }

  @override
  String get copyAndDelete => 'Скопировать и удалить';

  @override
  String get chooseRecurringEventScope =>
      'Выберите, применять ли это изменение ко всей серии, только к этому событию или к этому и последующим событиям.';

  @override
  String get taskDueBeforeStart => 'Срок не может быть раньше начала.';

  @override
  String get taskStartDueTimeModeMismatch =>
      'Укажите время начала и срока или сделайте задачу на весь день.';

  @override
  String deleteCalendarConfirmation(String title) {
    return 'Удалить «$title»?';
  }

  @override
  String get setCustomCalendarName => 'Задать своё название';

  @override
  String get setAction => 'Задать';

  @override
  String get removeFromMyCalendars => 'Удалить из моих календарей';

  @override
  String get removeAction => 'Удалить';

  @override
  String removeOpenedSharedCalendarConfirmation(String title) {
    return 'Убрать «$title» из BusyMax? Календарь владельца и его события не будут удалены.';
  }

  @override
  String get attachmentUploadUnresolved =>
      'Загрузка могла завершиться. Обновите список вложений, чтобы проверить результат перед повторной загрузкой.';

  @override
  String removeCalendarConfirmation(String title) {
    return 'Удалить «$title» из вашего списка Google Календаря? Общий календарь и его события удалены не будут.';
  }

  @override
  String get calendarCannotRemove =>
      'Этот календарь нельзя удалить или убрать из аккаунта.';

  @override
  String get calendarPendingChangesPreventRemoval =>
      'Дождитесь синхронизации ожидающих изменений этого календаря перед удалением или отключением.';

  @override
  String get calendarSubscriptions => 'Подписки на календари';

  @override
  String get calendarSubscriptionsDescription =>
      'Добавляйте календари только для чтения, обновляемые по защищённому URL WebCal.';

  @override
  String get addCalendarSubscription => 'Добавить подписку на календарь';

  @override
  String get subscriptionName => 'Локальное имя';

  @override
  String get subscriptionUrl => 'URL подписки';

  @override
  String get subscriptionUrlHelp =>
      'Введите HTTPS- или webcal-URL. BusyMax хранит полный URL в защищённом хранилище.';

  @override
  String get subscriptionUrlInvalid =>
      'Введите действительный HTTPS- или webcal-URL без данных пользователя или фрагмента.';

  @override
  String get subscriptionColor => 'Локальный цвет';

  @override
  String get subscriptionColorHelp =>
      'Используйте шестизначный цвет, например #3584E4.';

  @override
  String get subscriptionColorInvalid =>
      'Введите шестизначный шестнадцатеричный цвет.';

  @override
  String get subscriptionRefreshMode => 'Частота обновления';

  @override
  String get subscriptionAutomatic => 'Автоматически';

  @override
  String get subscriptionHourly => 'Ежечасно';

  @override
  String get subscriptionSixHours => 'Каждые шесть часов';

  @override
  String get subscriptionDaily => 'Ежедневно';

  @override
  String subscriptionSafeOrigin(String origin) {
    return 'Источник: $origin';
  }

  @override
  String get subscriptionSafeOriginUnavailable =>
      'Введите действительный URL для просмотра безопасного источника.';

  @override
  String get subscriptionReadOnly => 'Подписка только для чтения';

  @override
  String get subscriptionNeverRefreshed => 'Ещё не обновлялось';

  @override
  String subscriptionLastRefresh(String time) {
    return 'Последнее успешное обновление: $time';
  }

  @override
  String subscriptionNextRefresh(String time) {
    return 'Следующее обновление: $time';
  }

  @override
  String get subscriptionStatusHealthy => 'Актуально';

  @override
  String subscriptionStatusIssue(String code) {
    return 'Проблема обновления: $code';
  }

  @override
  String get refreshNow => 'Обновить сейчас';

  @override
  String get unsubscribe => 'Отменить подписку';

  @override
  String unsubscribeCalendarTitle(String name) {
    return 'Отменить подписку на «$name»?';
  }

  @override
  String get unsubscribeCalendarConfirmation =>
      'Локальная подписка и кэшированные события будут удалены. Опубликованный календарь не изменится.';

  @override
  String get addSubscriptionAction => 'Добавить подписку';

  @override
  String subscriptionOperationFailed(String error) {
    return 'Ошибка подписки на календарь: $error';
  }

  @override
  String get subscriptions => 'Подписки';

  @override
  String get calendarImport => 'Импорт календаря';

  @override
  String get calendarImportDescription =>
      'Выберите файл, просмотрите его события, а затем выберите доступный для записи календарь, который должен их принять.';

  @override
  String get importIcsFile => 'Импортировать файл .ics';

  @override
  String get importIcsPreview => 'Импортировать события календаря';

  @override
  String importEventsFound(int count) {
    return 'Наборы импортируемых событий: $count';
  }

  @override
  String importInvalidEvents(int count) {
    return 'Недопустимые события: $count';
  }

  @override
  String importFieldsOmitted(String fields) {
    return 'Намеренно пропущено: $fields';
  }

  @override
  String get noWritableCalendars =>
      'Нет доступного календаря назначения с правом записи.';

  @override
  String get importDestinationCalendar => 'Календарь назначения';

  @override
  String get importIcsConfirm => 'Импортировать события';

  @override
  String get importIcsComplete => 'Импорт завершён';

  @override
  String importQueued(int count) {
    return 'Импортировано или поставлено в очередь: $count';
  }

  @override
  String importDuplicatesSkipped(int count) {
    return 'Пропущено дубликатов: $count';
  }

  @override
  String importUnsupportedSets(int count) {
    return 'Неподдерживаемые наборы повторений: $count';
  }

  @override
  String importIcsFailed(String error) {
    return 'Не удалось импортировать файл календаря: $error';
  }

  @override
  String get networkOffline => 'Нет подключения';

  @override
  String get networkOfflineDescription =>
      'Изменения будут синхронизированы после восстановления подключения.';

  @override
  String get networkOfflineTryAgain =>
      'Нет подключения к сети. Подключитесь к Интернету и повторите попытку.';

  @override
  String repeatOnMonthDaysSummaryMultiple(String days) {
    return 'в дни месяца $days';
  }

  @override
  String get repeatSummarySeparator => ' ';

  @override
  String repeatMonthDayValue(String day) {
    return '$day-го';
  }

  @override
  String repeatWeekdayListPair(String first, String second) {
    return '$first и $second';
  }

  @override
  String repeatWeekdayListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatMonthDayListPair(String first, String second) {
    return '$first и $second';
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
    return '$first и $second';
  }

  @override
  String repeatYearlyMonthDayListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatYearlyMonthListPair(String first, String second) {
    return '$first и $second';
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
    return '$frequency: $month, $day числа';
  }

  @override
  String repeatYearlyOnMonthDaysSummary(
    String frequency,
    String month,
    String days,
  ) {
    return '$frequency: $month, $days числа';
  }

  @override
  String repeatYearlyInMonthsOnMonthDaySummary(
    String frequency,
    String months,
    String day,
  ) {
    return '$frequency: $months, $day числа';
  }

  @override
  String repeatYearlyInMonthsOnMonthDaysSummary(
    String frequency,
    String months,
    String days,
  ) {
    return '$frequency: $months, $days числа';
  }

  @override
  String repeatYearlyOnOrdinalSummary(
    String frequency,
    String month,
    String position,
    String days,
  ) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': 'в первый $days',
      'second': 'во второй $days',
      'third': 'в третий $days',
      'fourth': 'в четвёртый $days',
      'fifth': 'в пятый $days',
      'secondToLast': 'в предпоследний $days',
      'last': 'в последний $days',
      'other': 'в $days',
    });
    return '$frequency: $month, $_temp0';
  }

  @override
  String repeatYearlyInMonthsOnOrdinalSummary(
    String frequency,
    String months,
    String position,
    String days,
  ) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': 'в первый $days',
      'second': 'во второй $days',
      'third': 'в третий $days',
      'fourth': 'в четвёртый $days',
      'fifth': 'в пятый $days',
      'secondToLast': 'в предпоследний $days',
      'last': 'в последний $days',
      'other': 'в $days',
    });
    return '$frequency: $months, $_temp0';
  }

  @override
  String get searchFilters => 'Фильтры поиска';

  @override
  String get searchType => 'Тип';

  @override
  String get searchDate => 'Дата';

  @override
  String get searchAnyDate => 'Любая дата (загруженные данные)';

  @override
  String get eventLink => 'Ссылка на событие';

  @override
  String get eventLinkOpenFailed => 'Не удалось открыть ссылку.';

  @override
  String get scheduleRangeIncomplete =>
      'Не удалось проверить некоторые события. Показаны загруженные данные.';

  @override
  String get searchThisWeek => 'Эта неделя';

  @override
  String get searchCustomRange => 'Свой диапазон';

  @override
  String get searchTaskStatus => 'Статус задач';

  @override
  String get searchTaskDue => 'Срок задач';

  @override
  String get searchAnyDueState => 'Любой срок';

  @override
  String get searchNoDueDate => 'Без срока';

  @override
  String get searchPerson => 'Участник';

  @override
  String get searchSources => 'Источники';

  @override
  String get searchClearFilters => 'Сбросить фильтры';

  @override
  String get searchFiltersAction => 'Фильтры';

  @override
  String get searchNoSources => 'Нет видимых источников';

  @override
  String get searchClearText => 'Очистить текст';

  @override
  String get openSharedCalendar => 'Открыть общий основной календарь';

  @override
  String get manageCalendarSharing => 'Управление доступом к календарю';

  @override
  String get shareRecipientEmail => 'Адрес получателя';

  @override
  String get shareRole => 'Роль доступа';

  @override
  String get addCalendarShare => 'Добавить доступ';

  @override
  String get sharingRefreshFailed =>
      'Доступ изменён, но список разрешений не обновился. Обновите его перед следующим изменением.';

  @override
  String get sharingRateLimited =>
      'Общий доступ временно ограничен. Повторите попытку после окончания ожидания.';

  @override
  String get attachmentUploadRateLimited =>
      'Загрузка вложений временно ограничена. Повторите попытку после окончания ожидания.';

  @override
  String get sharingPermissionUnavailable =>
      'Разрешения на общий доступ к этому календарю недоступны.';

  @override
  String get calendarShareFreeBusy => 'Только занятость';

  @override
  String get calendarShareLimitedRead => 'Просмотр ограниченных сведений';

  @override
  String get calendarShareRead => 'Просмотр всех сведений';

  @override
  String get calendarShareWrite => 'Изменение событий';

  @override
  String get calendarShareWriteWithoutPrivate =>
      'Изменение без личных сведений';

  @override
  String get calendarShareOwner => 'Владелец';

  @override
  String get eventLabel => 'Метка события';

  @override
  String get loadOutlookCategories => 'Загрузить категории Outlook';

  @override
  String get outlookCategoriesUnavailable =>
      'Категории Outlook недоступны; существующие назначения сохранены.';

  @override
  String get googleEventType => 'Тип события';

  @override
  String get googleRegularEvent => 'Обычное событие';

  @override
  String get googleFocusTime => 'Время концентрации';

  @override
  String get googleOutOfOffice => 'Вне офиса';

  @override
  String get googleWorkingLocation => 'Рабочее место';

  @override
  String get googleDeclineInvitations => 'Отклонять пересекающиеся приглашения';

  @override
  String get googleDeclineNone => 'Не отклонять';

  @override
  String get googleDeclineNew => 'Отклонять новые приглашения';

  @override
  String get googleDeclineAll => 'Отклонять все пересекающиеся приглашения';

  @override
  String get googleDeclineMessage => 'Сообщение об отклонении';

  @override
  String get googleChatStatus => 'Статус чата';

  @override
  String get googleChatAvailable => 'Доступен';

  @override
  String get googleChatDoNotDisturb => 'Не беспокоить';

  @override
  String get googleWorkAtHome => 'Дома';

  @override
  String get googleWorkAtOffice => 'В офисе';

  @override
  String get googleWorkAtCustomLocation => 'Другое место';

  @override
  String get googleWorkLocationLabel => 'Название места';

  @override
  String get googleStatusPrimaryOnly =>
      'Для событий статуса Google нужен основной календарь Google.';

  @override
  String unknownEventLabel(String id) {
    return 'Неизвестная метка ($id)';
  }

  @override
  String get calendarOwnerEmail =>
      'Адрес электронной почты владельца календаря';

  @override
  String registrationSetupTitle(String provider) {
    return 'Настроить $provider';
  }

  @override
  String get registrationSetupGuide => 'Руководство по настройке';

  @override
  String get registrationMicrosoftInstructions =>
      'Используйте регистрацию общедоступного приложения в клиенте Entra, разрешающем регистрацию приложений. Укажите ID приложения и типы учётных записей. Секрет клиента не нужен.';

  @override
  String get registrationImportGoogle => 'Импортировать данные Google OAuth';

  @override
  String get registrationValidate => 'Проверить регистрацию';

  @override
  String get registrationAuthorize => 'Авторизовать в браузере';

  @override
  String get registrationClientId => 'ID приложения/клиента';

  @override
  String get registrationTenantId => 'ID клиента Entra';

  @override
  String get registrationAudience => 'Поддерживаемые учётные записи';

  @override
  String get registrationBothAudience =>
      'Личные и организационные учётные записи';

  @override
  String get registrationOrganizationAudience =>
      'Организационные учётные записи';

  @override
  String get registrationPersonalAudience => 'Личные учётные записи';

  @override
  String get registrationTenantAudience => 'Один клиент организации';

  @override
  String registrationSummary(String clientId) {
    return 'Регистрация: $clientId';
  }

  @override
  String get registrationMigrate => 'Перейти сейчас';

  @override
  String get registrationReplace => 'Заменить регистрацию';

  @override
  String registrationRetirementNotice(String provider, String setup) {
    return 'Этот аккаунт использует исходную регистрацию $provider для существующих аккаунтов. Для замены настройте $setup и подключите аккаунт повторно. Календари, задачи и локальные изменения сохранятся.';
  }

  @override
  String get registrationContinue =>
      'Продолжить пользоваться этой учётной записью';

  @override
  String get registrationGoogleProject => 'Проект Google Cloud';

  @override
  String get registrationMicrosoftApp => 'Регистрация приложения Microsoft';

  @override
  String get registrationUserOwned =>
      'Регистрация, предоставленная пользователем';

  @override
  String get registrationShared => 'Общая регистрация (переходный период)';

  @override
  String get registrationUnresolved =>
      'Происхождение регистрации не установлено. Данные учётной записи сохранены.';

  @override
  String get registrationOfficialDocumentation => 'Официальная документация';

  @override
  String registrationAndroidIdentity(
    String packageName,
    String signatureHash,
    String redirectUri,
  ) {
    return 'Пакет: $packageName\nХеш подписи: $signatureHash\nURI перенаправления: $redirectUri';
  }

  @override
  String get oauthRegistrationRejected =>
      'Проверьте тип клиента, поддерживаемые учётные записи, разрешения и перенаправление регистрации. Выберите импортированную конфигурацию заново.';

  @override
  String get oauthAuthorizationCodeUnusable =>
      'Не удалось завершить эту авторизацию. Начните заново; существующее подключение сохранено.';

  @override
  String get oauthPermissionRefused =>
      'В авторизации отказано или не предоставлены нужные разрешения. Повторите попытку и предоставьте необходимые разрешения.';

  @override
  String get oauthProviderThrottled =>
      'Поставщик ограничивает запросы. Подождите перед новой попыткой; существующее подключение сохранено.';

  @override
  String get oauthProviderTemporaryFailure =>
      'Временная проблема поставщика помешала авторизации. Повторите попытку; существующее подключение сохранено.';

  @override
  String get oauthAuthorizationTimedOut =>
      'Время авторизации истекло. Повторите попытку и заново выберите импортированную конфигурацию.';

  @override
  String get oauthWrongAccount =>
      'Авторизуйте учётную запись, выбранную для повторного подключения. Существующее подключение сохранено.';

  @override
  String get oauthSecureStorageUnavailable =>
      'Защищённое хранилище недоступно. Восстановите доступ и повторите попытку.';

  @override
  String get oauthRevokedRemovalIncomplete =>
      'Удалённая авторизация отозвана, но очистка учётной записи не завершена. Перезапустите BusyMax, чтобы повторить локальное восстановление.';

  @override
  String get addAccount => 'Добавить аккаунт';

  @override
  String get registrationConnect => 'Подключить';

  @override
  String get registrationBack => 'Назад';

  @override
  String get registrationReplaceGoogle => 'Заменить JSON OAuth для компьютера';

  @override
  String get registrationSelectedConfiguration => 'Выбранная конфигурация';

  @override
  String get registrationDirectoryId => 'ID каталога/тенанта';

  @override
  String get registrationInvalidId => 'Введите корректный UUID.';

  @override
  String get registrationExpired =>
      'Срок действия конфигурации истёк. Импортируйте её снова или измените поля регистрации перед подключением.';

  @override
  String get registrationOwnProjectRequired =>
      'Выберите регистрацию из собственного проекта или тенанта.';

  @override
  String get registrationSetupFailed =>
      'Не удалось завершить настройку. Повторите попытку.';

  @override
  String get registrationLinkFailed =>
      'Не удалось открыть ссылку. Проверьте браузер и повторите попытку.';

  @override
  String get registrationPermissions => 'Разрешения';

  @override
  String get registrationDesktopClient => 'Приложение для компьютера';

  @override
  String get registrationOpenGoogleConsole => 'Открыть консоль Google Cloud';

  @override
  String get registrationGoogleAudienceHelp =>
      'Требования Google к публикации и тестовым пользователям';

  @override
  String get registrationDesktopHelp =>
      'Инструкция по регистрации приложения для компьютера';

  @override
  String get registrationOpenEntra =>
      'Открыть центр администрирования Microsoft Entra';

  @override
  String get registrationGuideGoogleProject =>
      'Откройте Google Cloud Console. В верхнем списке проектов выберите свой проект или выберите New project, введите название и нажмите Create. Оставьте этот проект выбранным для следующих шагов.';

  @override
  String get registrationGuideGoogleClient =>
      'Приложение для компьютера → Desktop app → JSON → Импортировать данные Google OAuth → Подключить';

  @override
  String get registrationGuideMicrosoftApp =>
      'Войдите в центр администрирования Microsoft Entra. Через Settings выберите клиент, где разрешено регистрировать приложения. Откройте Entra ID → App registrations → New registration. Введите BusyMax в Name и выберите типы аккаунтов на следующем шаге. Если регистрация заблокирована, попросите администратора клиента предоставить доступ.';

  @override
  String get registrationGuideMicrosoftRedirect =>
      'В регистрации откройте Authentication → Add a platform → Mobile and desktop applications. Выберите или введите URI перенаправления ниже и нажмите Configure для сохранения. BusyMax использует системный браузер. Секрет клиента не требуется.';

  @override
  String get registrationGuideMicrosoftPermissions =>
      'Откройте API permissions → Add a permission → Microsoft Graph → Delegated permissions. Найдите и выберите каждую область ниже, затем нажмите Add permissions. Сохраните User.Read, если он уже есть. Если организация требует согласия администратора, попросите администратора использовать Grant admin consent для клиента.';

  @override
  String get registrationGuideMicrosoftConnect =>
      'Нажмите Назад, чтобы вернуться к форме. Вставьте Application (client) ID и выберите те же поддерживаемые аккаунты, что в регистрации. Для одного клиента организации вставьте также Directory (tenant) ID. Нажмите Подключить и войдите в нужный аккаунт в браузере. BusyMax проверяет поля локально; Microsoft запрашивает ваше согласие при входе в браузере.';

  @override
  String get registrationGoogleImportFailed =>
      'Не удалось импортировать этот файл. Выберите корректный JSON OAuth для компьютера. Предыдущая корректная конфигурация сохраняется.';

  @override
  String get registrationGoogleSetupInstructions =>
      'Инструкции по настройке Google';

  @override
  String get registrationMicrosoftSetupInstructions =>
      'Инструкции по настройке Microsoft';

  @override
  String get registrationDesktopConfiguration =>
      'Настройка OAuth для компьютера';

  @override
  String get registrationNoFileSelected => 'Файл не выбран';

  @override
  String get registrationChooseFile => 'Выбрать файл…';

  @override
  String get registrationReplaceFile => 'Заменить…';

  @override
  String get registrationGoogleIntroduction =>
      'Выберите JSON OAuth для компьютера из собственного проекта Google Cloud.';

  @override
  String get registrationMicrosoftIntroduction =>
      'Введите данные собственной регистрации приложения Microsoft.';

  @override
  String get registrationSetupInstructions => 'Инструкции по настройке';

  @override
  String get registrationInstructionsDescription =>
      'Создайте конфигурацию для подключения аккаунта.';

  @override
  String get registrationEnableApis => 'Включить Calendar и Tasks';

  @override
  String get registrationConsentScreen => 'Настроить экран согласия';

  @override
  String get registrationAppName => 'Название приложения';

  @override
  String get registrationScopes => 'Области доступа';

  @override
  String get registrationRedirectUri => 'URI перенаправления';

  @override
  String get registrationOpenApiLibrary => 'Открыть библиотеку API Google';

  @override
  String get registrationOpenBranding =>
      'Открыть Branding в Google Auth Platform';

  @override
  String get registrationOpenDataAccess =>
      'Открыть Data Access в Google Auth Platform';

  @override
  String get registrationOpenClients =>
      'Открыть Clients в Google Auth Platform';

  @override
  String get registrationOpenEntraAuthentication =>
      'Открыть регистрации Entra для настройки Authentication';

  @override
  String get registrationOpenEntraPermissions =>
      'Открыть регистрации Entra для настройки API permissions';

  @override
  String get registrationCopy => 'Копировать';

  @override
  String get registrationCopyAll => 'Копировать всё';

  @override
  String get registrationGuideGoogleApis =>
      'Включите API Calendar или Tasks для выбранных сервисов. Подтвердите только выбранные разрешения.';

  @override
  String get registrationGuideMicrosoftAudience =>
      'В Supported account types выберите Personal accounts only для личного аккаунта, Multiple Entra ID tenants для аккаунтов организаций, Any Entra ID Tenant + Personal Microsoft accounts для обоих или Single tenant only для этого каталога. Нажмите Register. В Overview скопируйте Application (client) ID; для одного клиента также Directory (tenant) ID. Выберите соответствующий вариант поддерживаемых аккаунтов в BusyMax.';

  @override
  String get registrationConnectBusyMax => 'Подключить через BusyMax';

  @override
  String get registrationRecommended => 'Рекомендуется';

  @override
  String get registrationOtherMethods => 'Другие способы подключения';

  @override
  String get registrationMicrosoftCustom =>
      'Собственная регистрация приложения';

  @override
  String get registrationMethodsIntroduction =>
      'Выберите способ подключения аккаунта.';

  @override
  String get registrationCustomDescription =>
      'Используйте регистрацию, которой управляете сами.';

  @override
  String get registrationSharedUnavailable =>
      'Подключение через BusyMax недоступно в этой сборке. Ниже можно использовать другой способ подключения.';

  @override
  String get registrationBusyMaxManaged =>
      'Регистрация под управлением BusyMax';

  @override
  String get registrationBranding => 'Настройте бренд и домены';

  @override
  String get registrationPublishing => 'Опубликуйте для обычного использования';

  @override
  String get registrationOpenAudience =>
      'Открыть Audience в Google Auth Platform';

  @override
  String get registrationGuideWorkspaceProject =>
      'Запросите Desktop OAuth JSON у администратора или откройте Google Cloud Console и выберите проект вашей организации Google Workspace. Для создания откройте Управление ресурсами → Создать проект, введите Название проекта, выберите организацию или её папку в поле Родительский ресурс и нажмите Создать. Выберите этот проект для следующих шагов. Для создания нужны права Project Creator, для настройки OAuth — OAuth Config Editor, для включения API — Service Usage Admin или равноценные права. При блокировке обратитесь к администратору.';

  @override
  String get registrationGuideGoogleBranding =>
      'В Branding → App domain добавьте разрешённые домены проекта перед адресами главной страницы, политики конфиденциальности и условий использования, затем Save. Приложения External в производстве требуют этих ссылок. Используйте собственные домены и подтвердите владение в Search Console, если Google требует проверку бренда. Ссылка на политику BusyMax не подтверждает владение busystack.org вашим проектом.';

  @override
  String get registrationGuideGooglePublishing =>
      'В Audience выберите Publish app и подтвердите In production. Не оставляйте обычное использование в Testing: эти авторизации Calendar/Tasks и токены обновления истекают через семь дней. Публикация и проверка — отдельные процессы. Личное использование менее чем 100 пользователями может не требовать проверки, с предупреждениями и лимитом; широкое распространение может требовать одобрения бренда и разрешений. Производственные авторизации тоже могут истекать или отзываться.';

  @override
  String get registrationGuideWorkspacePermissions =>
      'Согласуйте эти разрешения с администратором. Приложения Internal не обязаны перечислять их на экране согласия. По запросу откройте Data Access → Add or remove scopes, добавьте значения, затем Update и Save. Ограничения администратора могут препятствовать авторизации.';

  @override
  String get registrationGuideMicrosoftOptionalPermissions =>
      'Разрешения для общих календарей и категорий запрашиваются отдельно при включении этих дополнительных функций; не добавляйте их к обязательной настройке выше.';

  @override
  String get registrationGuideWorkspaceAudience =>
      'Откройте Google Auth Platform → Branding. Для новой настройки выберите Get started. Введите BusyMax в App name, выберите свой User support email и нажмите Next. В Audience выберите Internal. Нажмите Next, введите свой адрес в Contact Information и нажмите Next. Примите User Data Policy и выберите Continue и Create. Если настройка уже есть, проверьте Branding и Audience.\n\nInternal допускает только аккаунты родительской организации проекта с учётом ограничений администратора. Список тестовых пользователей не нужен. BusyMax не может проверить эти настройки консоли по JSON.';

  @override
  String get contactsTitle => 'Контакты';

  @override
  String get contactsLinkedDescription =>
      'Использовать кэшированные контакты этой учётной записи при добавлении гостей события.';

  @override
  String get contactsEnableSuggestions => 'Включить предложения контактов';

  @override
  String get contactsReadOnlyUse =>
      'Контакты только для чтения для предложений участников';

  @override
  String get contactsReadPermissionDescription =>
      'Запрашивает доступ к контактам только для чтения';

  @override
  String get contactsSuggestionsEnabled => 'Предложения контактов включены';

  @override
  String get contactsNeedsAttention => 'Контакты требуют внимания';

  @override
  String get contactsDisableForAccount =>
      'Отключить контакты для этой учётной записи';

  @override
  String get contactsOnlyDescription =>
      'Эти источники не зависят от учётных записей календаря и задач.';

  @override
  String get contactsAddCardDav => 'Добавить контакты CardDAV';

  @override
  String get contactsAddNextcloud => 'Добавить контакты Nextcloud';

  @override
  String get contactsUseForAttendees =>
      'Использовать для предложений участников';

  @override
  String get contactsServerUrlLabel => 'URL-адрес сервера HTTPS';

  @override
  String get contactsUsernameLabel => 'Имя пользователя';

  @override
  String get contactsPasswordLabel => 'Пароль';

  @override
  String get accountReconnectRequired =>
      'Подключите этот аккаунт заново, чтобы возобновить синхронизацию.';

  @override
  String get googleReconnectRequired =>
      'Подключите аккаунт Google заново, чтобы возобновить синхронизацию календарей и задач.';

  @override
  String get reconnectGoogleAccount => 'Подключить аккаунт Google заново';

  @override
  String get reconnectAccount => 'Подключить этот аккаунт заново';

  @override
  String reconnectSelectedAccount(String account) {
    return 'Подключить $account заново. Календари, задачи и ожидающие локальные изменения будут сохранены.';
  }

  @override
  String get googleIdentityUnverified =>
      'Не удалось подтвердить личность владельца этого старого подключения Google. Календари, задачи и ожидающие изменения сохранены. Добавьте отдельное подключение Google для безопасной синхронизации. Ожидающие изменения останутся в исходном аккаунте.';

  @override
  String get addSeparateGoogleAccount =>
      'Добавить отдельное подключение Google';

  @override
  String seriesPatternChangeConfirmation(String before, String after) {
    return 'Изменение правила повторения может добавить или удалить даты.\n\nСейчас: $before\nПредложено: $after\n\nСохранить это правило?';
  }

  @override
  String get connectedAccounts => 'Подключённые аккаунты';

  @override
  String get contactsIndependentAccounts => 'Независимые аккаунты контактов';

  @override
  String get contactsNextcloudReuse =>
      'Подсказки используют существующие учётные данные этого аккаунта через интеграцию контактов только для чтения.';

  @override
  String get contactsRetrySync => 'Повторить синхронизацию контактов';

  @override
  String get contactsPreferenceFailed =>
      'Не удалось сохранить настройку источника контактов.';

  @override
  String get contactsSuggestionsDisabled => 'Подсказки контактов отключены';

  @override
  String get contactsSyncFailed =>
      'Не удалось синхронизировать контакты. Повторите попытку или переподключите аккаунт, если авторизация истекла.';

  @override
  String get registrationRecoveryDescription =>
      'Сохранённая регистрация или привязка учётных данных недоступна либо отклонена. Для восстановления явно замените регистрацию этого аккаунта; данные сохранятся.';

  @override
  String get revalidateAccount => 'Проверить подключение';

  @override
  String get openSharedPrimaryDescription =>
      'Открывает основной календарь указанного владельца. Другие общие календари обнаруживаются при обычной синхронизации аккаунта.';

  @override
  String get showInBusyMax => 'Показывать в BusyMax';

  @override
  String get showInGoogleCalendarList =>
      'Показывать в списке календарей Google';

  @override
  String get googleVisibilityHelp =>
      'Выбор BusyMax действует локально. Видимость Google меняет ваш список в Google; скрытые календари нельзя показать в BusyMax.';

  @override
  String get primaryCalendarVisibilityExplanation =>
      'Основной календарь Google остаётся в списке.';

  @override
  String get accountsLoading => 'Загрузка аккаунтов…';

  @override
  String get accountsLoadFailed =>
      'Не удалось загрузить аккаунты. Откройте раздел «Аккаунты» заново.';

  @override
  String get collectionsLoading => 'Загрузка коллекций…';

  @override
  String get collectionsLoadFailed =>
      'Не удалось загрузить коллекции. Кэш сохранён; повторите синхронизацию.';

  @override
  String get collectionsNotDiscovered =>
      'Обнаружение ещё не завершено. Обновите или переподключите аккаунт.';

  @override
  String get collectionsEmpty => 'Коллекции не найдены.';

  @override
  String get accountReadyToSync => 'Готово к синхронизации';

  @override
  String get accountSyncProblem => 'Синхронизация требует внимания';

  @override
  String get accountServiceUnreachable => 'Не удалось связаться с сервисом';

  @override
  String get accountSyncDetails => 'Подробности синхронизации';

  @override
  String get accountReconnectStatus => 'Требуется повторное подключение';

  @override
  String get accountRegistrationStatus =>
      'Регистрация приложения требует внимания';

  @override
  String get collectionsUnavailable => 'Коллекции недоступны';

  @override
  String get accountContactSuggestions =>
      'Предлагать гостей из контактов этого аккаунта';

  @override
  String get accountLoadingSignInSettings => 'Загрузка настроек входа…';

  @override
  String get contactsNoAddressBooks => 'Нет доступных адресных книг';

  @override
  String get contactsSourcesUnavailable =>
      'Не удалось загрузить адресные книги';

  @override
  String get syncNoRecord => 'Время успешной синхронизации не записано';

  @override
  String get cachedSyncError =>
      'Сбой синхронизации; данные в кэше могут быть устаревшими.';

  @override
  String get calendarRemotePending => 'Ожидается изменение видимости в Google';

  @override
  String get calendarRemoteFailed =>
      'Не удалось изменить видимость в Google. Показано последнее подтверждённое состояние Google. BusyMax по-прежнему учитывает ожидающее изменение. Повторите попытку или отмените изменение.';

  @override
  String discardCalendarSettingsConfirmation(String calendar, String settings) {
    return 'Отменить ожидающие изменения календаря «$calendar»?\n\nБудут восстановлены предыдущие значения этих настроек:\n$settings\n\nВыбор календарей в BusyMax сохранится. Изменения не будут отправлены в Google.';
  }

  @override
  String get sharedCalendarUnavailable =>
      'Нет доступа; показаны данные из кэша. Повторите синхронизацию или удалите календарь из своего списка.';

  @override
  String get invalidCollectionColor =>
      'Введите шестизначный или восьмизначный шестнадцатеричный цвет, начиная с #.';

  @override
  String get invalidCollectionOrder => 'Введите целое число.';

  @override
  String get invalidCollectionTimezone =>
      'Введите корректный документ часового пояса с VTIMEZONE и TZID.';

  @override
  String get invalidCollectionValue =>
      'Исправьте это значение перед сохранением.';

  @override
  String get accountAlreadyConnected =>
      'Этот аккаунт уже подключён. Используйте его действие переподключения.';

  @override
  String get nextcloudRemovalAuthorizationDescription =>
      'BusyMax также попытается отозвать пароль приложения Nextcloud этого аккаунта. Локальное удаление может завершиться, даже если отзыв не удался.';

  @override
  String get dailySummaryTime => 'Время ежедневной сводки';

  @override
  String get reminderTimeInPast =>
      'Выберите текущую минуту или будущее время напоминания.';

  @override
  String get notificationsBlocked =>
      'Android блокирует уведомления или их категорию. Напоминания сохранены. Проверьте системные настройки уведомлений.';

  @override
  String get notificationsAllowed =>
      'Системные настройки разрешают уведомления BusyMax.';

  @override
  String get notificationsUnknown =>
      'Состояние доставки недоступно. Проверьте системные настройки.';

  @override
  String get notificationExactAlarms => 'Доступ к точным будильникам включён.';

  @override
  String get notificationInexactAlarms =>
      'Доступ к точным будильникам недоступен. Android может доставлять напоминания позже.';

  @override
  String get dailySummaryScope => 'Все учётные записи';

  @override
  String get notificationsSystemBlocked =>
      'Системные настройки уведомлений блокируют BusyMax. Напоминания сохранены.';

  @override
  String get notificationItemUnavailable =>
      'Это напоминание больше недоступно. Возможно, элемент был изменён или удалён.';

  @override
  String clearCompletedGoogleConfirmation(
    String list,
    String account,
    int count,
  ) {
    return 'Очистить завершённые задачи в «$list» ($account)?\n\nGoogle Tasks очистит или скроет завершённые элементы. Сейчас завершено: $count.';
  }

  @override
  String clearCompletedNextcloudConfirmation(
    String list,
    String account,
    int count,
  ) {
    return 'Удалить $count деревьев закрытых корневых задач из «$list» ($account)?\n\nИх подзадачи также будут удалены.';
  }

  @override
  String get taskMoveAfterSaveFailed =>
      'Изменения сохранены, но задачу не удалось переместить. Повторите перемещение.';

  @override
  String get taskDraftConflict =>
      'Эта задача изменилась после открытия. Ваши изменения сохранены. Проверьте актуальную задачу перед повторной попыткой.';

  @override
  String get taskUnavailableDraftRetained =>
      'Эта задача недоступна. Ваши несохранённые изменения сохранены.';

  @override
  String get taskDurationRequiresStart =>
      'Укажите срок выполнения перед удалением начала задачи с длительностью.';

  @override
  String get privateServerCertificates => 'Сертификаты частных серверов';

  @override
  String get reviewServerCertificate => 'Проверить сертификат сервера';

  @override
  String get certificateStandard => 'Стандартный HTTPS';

  @override
  String get certificatePrivateCa => 'Частный центр сертификации';

  @override
  String get certificatePinnedLeaf => 'Закреплённый самоподписанный сертификат';

  @override
  String get certificateImportCa => 'Импортировать частный УЦ';

  @override
  String get certificateReplacePin => 'Проверить замену сертификата';

  @override
  String get certificateUseStandard => 'Вернуться к стандартному HTTPS';

  @override
  String get certificateApprove => 'Одобрить эту политику сертификатов';

  @override
  String get certificateReject => 'Отклонить';

  @override
  String get certificatePrevious => 'Ранее одобренные сертификаты';

  @override
  String get certificateInvalid =>
      'Недопустимый сертификат или настройка частного УЦ';

  @override
  String get certificateFirstUseWarning =>
      'Шифрование само по себе не подтверждает личность сервера при первом подключении. До одобрения сравните отпечаток SHA-256 с администратором по независимому доверенному каналу.';

  @override
  String get certificateRenewalHelp =>
      'Предпочтителен частный УЦ: сертификаты сервера могут обновляться под его управлением. Любая замена закреплённого сертификата требует проверки, даже с тем же ключом. Публичные сертификаты обновляются обычно.';

  @override
  String get certificateBrowserBoundary =>
      'Авторизация проходит во внешнем браузере. Одобрение в BusyMax не меняет его доверие; браузер должен доверять серверу отдельно.';

  @override
  String certificateDetails(
    String subject,
    String issuer,
    String notBefore,
    String notAfter,
    String fingerprint,
  ) {
    return 'Субъект: $subject\nИздатель: $issuer\nДействует с: $notBefore\nДействует до: $notAfter\nОтпечаток SHA-256: $fingerprint';
  }

  @override
  String certificateFailure(String reason) {
    String _temp0 = intl.Intl.selectLogic(reason, {
      'approvalRequired': 'Требуется одобрение',
      'pinMismatch': 'Закреплённый сертификат изменился',
      'expired': 'Сертификат истёк',
      'notYetValid': 'Сертификат ещё не действует',
      'hostnameMismatch': 'Имя сервера не совпадает',
      'invalidPolicy': 'Недопустимая настройка частного УЦ',
      'ineligible': 'Сертификат не подходит',
      'verificationFailed': 'Проверка TLS не выполнена',
      'other': 'Проверка TLS не выполнена',
    });
    return '$_temp0';
  }

  @override
  String get addCalDavAccount => 'Добавить учётную запись CalDAV';

  @override
  String get caldavServerUrl => 'URL сервера';

  @override
  String get caldavUsername => 'Имя пользователя';

  @override
  String get caldavPassword => 'Пароль или пароль приложения';

  @override
  String get caldavInvalidServerUrl =>
      'Введите HTTPS-адрес без учётных данных, параметров запроса и фрагмента.';

  @override
  String get caldavHttpsHelp =>
      'Введите HTTPS-адрес сервера или прямой адрес CalDAV. Пароль хранится безопасно.';

  @override
  String get davPermissionsUnknown =>
      'Сервер не сообщил разрешения. Он проверит запрошенные изменения.';

  @override
  String get localNetworkAccessRequired => 'Требуется доступ к локальной сети';

  @override
  String get localNetworkAccessRecovery =>
      'Чтобы подключиться к этому серверу, разрешите BusyMax доступ к устройствам поблизости в настройках Android и повторите попытку.';

  @override
  String get taskReminderRequiresAnchor =>
      'Измените относительное напоминание перед удалением связанного с ним начала или срока.';

  @override
  String get attachmentInvalidOrTooLarge =>
      'Это вложение недействительно или превышает допустимый размер.';

  @override
  String get moveEvent => 'Переместить событие';

  @override
  String get agendaLoadMoreDays => 'Загрузить следующие дни';

  @override
  String get journals => 'Журналы';

  @override
  String get newJournalEntry => 'Новая запись в журнале';

  @override
  String get newJournalSource => 'Новый журнал';

  @override
  String get editJournalEntry => 'Изменить запись в журнале';

  @override
  String get noScheduleItems => 'Нет событий, задач или записей в журналах';

  @override
  String get newJournal => 'Новая запись';

  @override
  String get newJournalCollection => 'Новая коллекция журналов';

  @override
  String get journalEditorSource => 'Журнал';

  @override
  String get journalCollection => 'Коллекция журналов';

  @override
  String get untitledJournal => 'Запись без названия';

  @override
  String get journalNoEntries => 'Записи журнала не найдены.';

  @override
  String get journalOperationFailed =>
      'Не удалось выполнить действие с журналом.';

  @override
  String get journalPendingRecovery =>
      'В ожидающей записи журнала есть конфликтующие версии одного повторения. Перед отправкой выберите по одной версии каждого повторения. Исходный запрос можно экспортировать в пакете восстановления.';

  @override
  String get journalRecoveryUncertain =>
      'Исходный запрос мог дойти до сервера. Исправление станет доступно, когда сервер подтвердит, что запрос можно безопасно заменить. Пакет восстановления по-прежнему можно экспортировать.';

  @override
  String get journalCheckRecovery => 'Проверить сервер перед исправлением';

  @override
  String get journalExportRecovery =>
      'Экспортировать пакет восстановления (JSON)';

  @override
  String get journalReapplyReviewedUpdate =>
      'Поставить проверенную запись журнала в очередь';

  @override
  String get journalCollectionExportRecovery =>
      'Записи, ожидающие восстановления, исключены из экспорта календаря. Откройте соответствующую запись в разделе «Журналы», чтобы проверить или экспортировать ожидающий запрос.';

  @override
  String get journalDraftSaved => 'Черновик сохранён на этом устройстве';

  @override
  String get journalDraftWriteFailed =>
      'Не удалось сохранить черновик журнала на этом устройстве.';

  @override
  String get journalDraftStale =>
      'Запись журнала изменилась с момента создания черновика. Можно скопировать свои изменения, прежде чем отбросить черновик и снова открыть запись.';

  @override
  String get journalEditOccurrence => 'Изменить это повторение';

  @override
  String get journalEditFuture => 'Изменить это и последующие повторения';

  @override
  String get journalDeleteOccurrence => 'Удалить это повторение';

  @override
  String get journalCancelFuture => 'Отменить это и последующие повторения';

  @override
  String get journalDeleteFuture => 'Удалить это и последующие повторения';

  @override
  String get journalMove => 'Переместить запись журнала';

  @override
  String get journalExportCollection => 'Экспортировать коллекцию журналов';

  @override
  String get journalDeleteCollection => 'Удалить коллекцию';

  @override
  String get journalDeleteCollectionConfirmation =>
      'Удалить коллекцию и всё её содержимое без возможности восстановления?';

  @override
  String get journalCollectionHasDrafts =>
      'Сохраните или отбросьте черновики в коллекции, прежде чем удалять её.';

  @override
  String get journalDetails => 'Сведения о журнале';

  @override
  String get journalDetailField => 'Поле журнала';

  @override
  String get journalAddField => 'Добавить поле';

  @override
  String get journalAddParameter => 'Добавить параметр';

  @override
  String get journalParameterName => 'Имя параметра';

  @override
  String get journalParameterValues =>
      'Значения параметра, по одному на строку';

  @override
  String get journalPickDate => 'Выбрать дату';

  @override
  String get journalPickTime => 'Выбрать время';

  @override
  String get journalDated => 'Записи с датой';

  @override
  String get journalDate => 'Дата';

  @override
  String get journalSeriesDateModeNotice =>
      'При смене режима времени серии сохраняются местные даты и время. Для серии на весь день выбранное время применяется к каждой исходной дате.';

  @override
  String get journalEntry => 'Запись в журнале';

  @override
  String get journalStatusDraft => 'Черновик';

  @override
  String get journalStatusFinal => 'Окончательная';

  @override
  String get journalEditingUnavailable => 'Эту запись нельзя редактировать.';

  @override
  String get journalStatus => 'Статус';

  @override
  String get journalAddDescription => 'Добавить описание';

  @override
  String get journalRemoveDescription => 'Удалить описание';

  @override
  String get journalDuplicate => 'Создать копию записи';

  @override
  String get journalDeleteSeries => 'Удалить всю запись со всеми повторениями?';

  @override
  String get journalFloatingTime => 'Местное время';

  @override
  String get journalZonedTime => 'Время с часовым поясом';

  @override
  String get journalRetainedDrafts => 'Локальные черновики журнала';

  @override
  String get journalDiscardConfirmation =>
      'Несохранённые изменения этой записи журнала будут удалены.';

  @override
  String get journalActionUsesSavedEntry =>
      'Для этого действия используется сохранённая запись. Несохранённые изменения останутся в локальном черновике.';

  @override
  String get journalStatusUnspecified => 'Не указано';

  @override
  String get journalStatusCancelled => 'Отменено';

  @override
  String get journalDescriptionSettings => 'Настройки описания';

  @override
  String get journalDescriptionLanguage => 'Язык';

  @override
  String get journalAlternateRepresentation => 'Альтернативное представление';

  @override
  String get journalRelatedItems => 'Связанные элементы';

  @override
  String get journalInspectOccurrences => 'Найти повторение';

  @override
  String get journalTechnicalDetails => 'Технические сведения';

  @override
  String get journalStoredProperties => 'Сохранённые свойства';

  @override
  String get journalAdditionalProperties => 'Дополнительные свойства';

  @override
  String get journalAdditionalComponents =>
      'Дополнительные структурированные компоненты';

  @override
  String get journalPropertyType => 'Тип свойства';

  @override
  String get journalComponentType => 'Тип компонента';

  @override
  String get journalAddProperty => 'Добавить свойство';

  @override
  String get journalAddComponent => 'Добавить компонент';

  @override
  String get journalPersonSearch => 'Имя или электронная почта';

  @override
  String get journalParticipants => 'Участники';

  @override
  String get participantName => 'Имя участника';

  @override
  String get participantDescription => 'Описание участника';

  @override
  String get participantUrl => 'URL участника';

  @override
  String get reportAssignmentProgress => 'Сообщить о ходе выполнения';

  @override
  String get assignmentProgressPercent => 'Ход выполнения (0–100 %)';

  @override
  String get participantCalendarAddress => 'Адрес календаря';

  @override
  String get participantType => 'Тип участника';

  @override
  String get invalidCalendarAddress =>
      'Введите адрес календаря или электронной почты.';

  @override
  String get attendeeRole => 'Роль участника';

  @override
  String get attendeeChair => 'Председатель';

  @override
  String get attendeeNonParticipant => 'Не участвует';

  @override
  String get journalEditParticipant => 'Изменить участника';

  @override
  String get journalAddParticipant => 'Добавить участника';

  @override
  String get journalTimeReference => 'Система отсчёта времени';

  @override
  String get refreshJournal => 'Обновить журнал';

  @override
  String get journalColor => 'Цвет журнала';

  @override
  String get journalAddRelatedItem => 'Добавить связанный элемент';

  @override
  String get journalChangeRelatedItem => 'Изменить связанный элемент';

  @override
  String get journalResumeImport => 'Продолжить импорт';

  @override
  String get registrationPersonalOnboarding =>
      'Для индивидуального использования откройте настройку Personal mode. Если есть список проектов, выберите Create a new project. Google автоматически даст проекту имя.';

  @override
  String get registrationPersonalClientForm =>
      'Выберите Desktop app и введите имя клиента. Не отмечайте Use this client for an AI-powered agent. Примите условия и нажмите Continue.';

  @override
  String get registrationGoogleDownloadJson =>
      'В окне OAuth client created перед закрытием выберите Download JSON. Храните файл в закрытом месте вне системы контроля версий. Google больше не покажет полный секрет.';

  @override
  String get registrationGoogleApiChoices =>
      'В API Library включите Google Calendar API для календаря и Google Tasks API для задач. Включайте People API только для необязательного чтения контактов.';

  @override
  String get registrationGoogleScopeSelection =>
      'Откройте Data Access → Add or remove scopes. Оставьте openid, email и profile (последние два могут называться userinfo.email и userinfo.profile). Добавьте точные разрешения нужных служб и contacts.readonly только для контактов. Filter ищет по части имени. Проверьте полные имена и нажмите Update, затем Save.';

  @override
  String get registrationGoogleConnectServices =>
      'В BusyMax импортируйте JSON с данными Google OAuth. Выберите календарь, задачи или оба сервиса, подключитесь и подтвердите доступ в браузере. Чтение контактов включается отдельно в настройках аккаунта.';

  @override
  String get registrationGoogleAlternativeConfigurations =>
      'Другие варианты настройки';

  @override
  String get registrationPersonalAccounts =>
      'Чтобы подключить несколько аккаунтов Google, в каждом из них создайте отдельный проект Personal и файл Desktop OAuth JSON. Добавьте каждый аккаунт Google в BusyMax, импортируйте его файл и войдите с аккаунтом создателя проекта.';

  @override
  String get registrationPersonalExemptions =>
      'Для Personal mode не нужны проверка OAuth, публикация External и регистрация тестовых пользователей. Семидневный срок действия для External Testing не применяется. Если в Data Access видно предупреждение о проверке, проверьте выбранный проект и тип Personal в Google Auth Platform → Audience.';

  @override
  String get accountsAndSubscriptions => 'Учётные записи и подписки';

  @override
  String get contactAccountsHeading => 'Учётные записи контактов';

  @override
  String get addContactAccount => 'Добавить учётную запись контактов';

  @override
  String get subscribedCalendars => 'Календари по подписке';

  @override
  String get subscribeToCalendar => 'Подписаться на календарь';

  @override
  String get calendarLink => 'Ссылка на календарь';

  @override
  String get showAllSources => 'Показать все';

  @override
  String get hideAllSources => 'Скрыть все';

  @override
  String get generalSection => 'Основные';

  @override
  String get exportIcsFile => 'Экспортировать файл .ics…';

  @override
  String get checkCalendarLink => 'Проверить ссылку';

  @override
  String get subscriptionAutomaticReadOnly =>
      'Календари по подписке обновляются автоматически. Их содержимое доступно только для чтения.';

  @override
  String get calendarColorCustom => 'Другой цвет…';
}
