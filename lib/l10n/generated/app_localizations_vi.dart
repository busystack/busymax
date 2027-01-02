// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: text_direction_code_point_in_literal, text_direction_code_point_in_comment
// Flutter 3.50 still generates delegates for the SDK Material and Cupertino types.
// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get deviceCalendars => 'Lịch trên thiết bị';

  @override
  String get deviceCalendarWrite => 'Cho phép chỉnh sửa';

  @override
  String get deviceCalendarGuide =>
      'Chọn lịch để lưu, tránh trùng lặp. Android quản lý đồng bộ và lời nhắc.';

  @override
  String get deviceCalendarUnavailable =>
      'Kiểm tra quyền và nhà cung cấp lịch trong cài đặt.';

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

    return 'Đã lưu vào lịch hệ thống. BusyMax hiển thị sự kiện từ $firstDateString đến trước $endDateString (UTC).';
  }

  @override
  String get deviceCalendarCreationUncertain =>
      'BusyMax không thể xác nhận lần lưu trước. Hãy kiểm tra lịch hệ thống trước khi tạo sự kiện mới.';

  @override
  String get googleRetired =>
      'Đã ngừng đồng bộ trực tiếp với Google. Trước khi xóa, hãy xuất sự kiện, việc cần làm và thay đổi đang chờ sang tệp JSON riêng tư. Lịch thiết bị không chuyển việc cần làm hoặc thay đổi.';

  @override
  String get registrationPersonalGuide =>
      'Chỉ tài khoản Google đã tạo dự án Personal mới có thể cấp quyền. Không thể đổi thành Internal hoặc External.';

  @override
  String get davCollectionRemovalPartial =>
      'Không thể xóa một số mục. Bộ sưu tập vẫn còn. Hãy làm mới trước khi thử lại.';

  @override
  String get caldavConflictDuplicationSchedulingWarning =>
      'Mục này có người tham dự. Việc nhân bản có thể khiến máy chủ CalDAV gửi lời mời hoặc thông báo cập nhật. Cho phép nhân bản?';

  @override
  String get caldavTaskDuplicationSchedulingWarning =>
      'Tác vụ này hoặc các tác vụ con có người tham gia. Việc nhân bản có thể khiến máy chủ CalDAV gửi lời mời hoặc cập nhật tác vụ. Cho phép nhân bản?';

  @override
  String get caldavSchedulingWarning =>
      'Sự kiện này có người tham dự. Khi lưu hoặc xóa, máy chủ CalDAV có thể thông báo cho họ lúc thay đổi được đồng bộ.';

  @override
  String get caldavNativeImport =>
      'Nhập tài nguyên đầy đủ của sự kiện và công việc. Với các mục có người tham dự, máy chủ CalDAV có thể gửi lời mời hoặc cập nhật cuộc họp. Các UID hiện có sẽ bị bỏ qua trừ khi bạn chọn tạo bản sao mới. Tài nguyên không được hỗ trợ sẽ được báo cáo riêng.';

  @override
  String get davInsufficientStorage =>
      'Máy chủ không đủ dung lượng lưu trữ để tạo bộ sưu tập này.';

  @override
  String get davCollectionPropertyRejected =>
      'Máy chủ đã từ chối một thuộc tính được yêu cầu của bộ sưu tập.';

  @override
  String get davCollectionDiscoveryRequired =>
      'Làm mới tài khoản này để cập nhật khả năng và quyền của máy chủ.';

  @override
  String get caldavImportSchedulingWarning =>
      'Tệp này có người tham dự. Tôi cho phép nhập tệp, thao tác có thể khiến máy chủ CalDAV gửi lời mời hoặc cập nhật cuộc họp.';

  @override
  String nextcloudCanonicalServerReview(String entered, String canonical) {
    return 'Nextcloud trả về $canonical cho máy chủ $entered. Cho phép BusyMax gửi mật khẩu ứng dụng mới đến địa chỉ này?';
  }

  @override
  String get contactsAccountsUnavailable =>
      'Không thể tải các tài khoản danh bạ';

  @override
  String get launchAtLoginManagedExternally =>
      'BusyMax được mở bởi cài đặt khởi động của môi trường máy tính. Xóa mục BusyMax ở đó, rồi thoát hẳn và mở lại BusyMax để dùng công tắc này.';

  @override
  String get timeFormat => 'Định dạng giờ';

  @override
  String get firstDayOfWeek => 'Ngày đầu tuần';

  @override
  String get systemDefault => 'Mặc định hệ thống';

  @override
  String systemDefaultResolved(String weekday) {
    return 'Mặc định hệ thống ($weekday)';
  }

  @override
  String get timeFormatTwelveHour => '12 giờ';

  @override
  String get timeFormatTwentyFourHour => '24 giờ';

  @override
  String get timeEndOfDay => 'cuối ngày';

  @override
  String get timePeriod => 'Buổi trong ngày';

  @override
  String get launchAtLoginReadFailed =>
      'Không thể xác định trạng thái khởi chạy khi đăng nhập.';

  @override
  String get launchAtLoginUnavailable =>
      'Hệ thống này không hỗ trợ khởi chạy khi đăng nhập.';

  @override
  String get windowsStartupEnabledByPolicy =>
      'Quản trị viên đã bật tự động khởi động và không thể thay đổi tại đây.';

  @override
  String get settingsSaveFailed =>
      'Không thể lưu cài đặt. Các thay đổi có thể bị mất khi BusyMax khởi động lại.';

  @override
  String get nextcloudExportCollection => 'Xuất tài nguyên bộ sưu tập';

  @override
  String nextcloudImportItems(int count) {
    return 'Tìm thấy $count tài nguyên sự kiện/công việc';
  }

  @override
  String get nextcloudSchedulingInbox => 'Hộp thư lời mời';

  @override
  String get nextcloudInboxExplanation =>
      'Nextcloud xử lý các thư này vào lịch của bạn. Xác nhận chỉ xóa thư, không xóa sự kiện.';

  @override
  String get nextcloudInboxEmpty => 'Không có thư lập lịch.';

  @override
  String get nextcloudAcknowledge => 'Xác nhận thư';

  @override
  String get nextcloudAcknowledgeConfirm =>
      'Xóa thư này khỏi hộp thư đến? Sự kiện lịch sẽ được giữ lại.';

  @override
  String get nextcloudGuestAvailability => 'Kiểm tra thời gian rảnh của khách';

  @override
  String nextcloudTrashRetention(int days) {
    return 'Thời gian lưu trong thùng rác máy chủ: $days ngày';
  }

  @override
  String get nextcloudCancelMeeting => 'Hủy cuộc họp';

  @override
  String get nextcloudDeclineAndRemove => 'Từ chối và xóa lời mời';

  @override
  String get nextcloudDeclineRemovalWarning =>
      'Việc xóa sẽ gửi lời từ chối khi đồng bộ. Cuộc họp của người tổ chức không bị hủy.';

  @override
  String get nextcloudAvailabilityUnknown => 'Chưa rõ thời gian rảnh';

  @override
  String get nextcloudAvailabilityFree =>
      'Không có khoảng bận nào được báo trong thời gian này';

  @override
  String get nextcloudAvailabilityBusy => 'Các khoảng bận';

  @override
  String get nextcloudSchedulingPending =>
      'Nextcloud sẽ gửi cập nhật cuộc họp khi đồng bộ. Lưu cục bộ không xác nhận đã gửi đến người nhận.';

  @override
  String get nextcloudAttendeeRestrictions =>
      'Chỉ người tổ chức hoặc đại diện được ủy quyền mới được sửa chi tiết. Bạn có thể trả lời lời mời trong phần chi tiết.';

  @override
  String get nextcloudMeetingMoveUnsupported =>
      'Không thể chuyển cuộc họp bằng cách sao chép rồi xóa. Hãy dùng lịch thuộc cùng danh tính lập lịch.';

  @override
  String get nextcloudSchedulingStatus => 'Trạng thái lập lịch trên máy chủ';

  @override
  String get nextcloudImportFollowUp =>
      'Tài nguyên nhập đã được lưu cục bộ. Đang chờ cập nhật lời nhắc; không nhập lại.';

  @override
  String get nextcloudNativeImport =>
      'Nhập đầy đủ sự kiện và công việc mà không gửi lời mời. Bỏ qua UID đã có trừ khi chọn bản sao mới. Tài nguyên không hỗ trợ được báo riêng.';

  @override
  String get nextcloudImportMethod =>
      'Tệp chứa thư lập lịch. Nhập sẽ lưu nội dung và loại bỏ METHOD; không xử lý lời mời hay phản hồi.';

  @override
  String get nextcloudImportCopies =>
      'Nhập thành bản sao mới với danh tính mới';

  @override
  String get nextcloudCollectionSettings => 'Cài đặt bộ sưu tập';

  @override
  String get nextcloudSharing => 'Chia sẻ';

  @override
  String get nextcloudOwned => 'Sở hữu';

  @override
  String get nextcloudShared => 'Được chia sẻ';

  @override
  String get nextcloudDelegated => 'Được ủy quyền';

  @override
  String get nextcloudSubscription => 'Đăng ký';

  @override
  String get nextcloudDeleted => 'Đã xóa';

  @override
  String get nextcloudMetadataEditable =>
      'Nội dung lịch chỉ đọc; vẫn có thể đổi thuộc tính bộ sưu tập.';

  @override
  String get nextcloudServerOrder =>
      'Thứ tự trên máy chủ (tách biệt với thanh bên)';

  @override
  String get nextcloudCalendarEnabled => 'Bật trên máy chủ';

  @override
  String get nextcloudAvailability =>
      'Tính bộ sưu tập này khi kiểm tra thời gian rảnh';

  @override
  String get nextcloudCalendarTimezone => 'Múi giờ lịch (tài liệu VTIMEZONE)';

  @override
  String get nextcloudRefreshPending =>
      'Đã lưu thay đổi trên Nextcloud. Đang chờ làm mới; không lặp lại thay đổi.';

  @override
  String get davRefreshPending =>
      'Đã lưu thay đổi trên máy chủ CalDAV. Đang chờ làm mới; không lặp lại thay đổi.';

  @override
  String get davCollectionCreationPending =>
      'Đang chờ tạo bộ sưu tập. Hãy đồng bộ hóa tài khoản này trước khi thử lại; không lặp lại thao tác.';

  @override
  String get davCollectionCreationDenied =>
      'Máy chủ không cho phép tạo bộ sưu tập.';

  @override
  String get nextcloudOutcomeUnknown =>
      'Không thể xác nhận kết quả trên máy chủ. Làm mới trước khi thử lại.';

  @override
  String get nextcloudRemoveShared => 'Gỡ lịch/danh sách được chia sẻ';

  @override
  String get nextcloudRemoveMixed =>
      'Bộ sưu tập có sự kiện và công việc. Xóa bộ sưu tập sẽ xóa cả hai.';

  @override
  String get nextcloudReadAccess => 'Chỉ đọc';

  @override
  String get nextcloudWriteAccess => 'Đọc và ghi';

  @override
  String get nextcloudRecipientSearch => 'Tìm người hoặc nhóm';

  @override
  String get nextcloudNoRecipients => 'Không có người hoặc nhóm phù hợp.';

  @override
  String get nextcloudRevokeShare => 'Thu hồi quyền truy cập';

  @override
  String get nextcloudPublish => 'Công bố liên kết';

  @override
  String get nextcloudUnpublish => 'Ngừng công bố';

  @override
  String get nextcloudPublishWarning =>
      'Bất kỳ ai có liên kết được công bố đều có thể đọc lịch này. Công bố?';

  @override
  String get nextcloudTrash => 'Lịch và công việc đã xóa';

  @override
  String get nextcloudTrashEmpty => 'Không có mục lịch đã xóa.';

  @override
  String get nextcloudRestore => 'Khôi phục';

  @override
  String get nextcloudPermanentDelete => 'Xóa vĩnh viễn';

  @override
  String get nextcloudPermanentDeleteWarning =>
      'Xóa vĩnh viễn mục này? Không thể khôi phục từ thùng rác lịch của Nextcloud.';

  @override
  String get nextcloudDiscoveryRequired =>
      'Làm mới tài khoản này để cập nhật các tính năng và quyền Nextcloud.';

  @override
  String get nextcloudConflict =>
      'Mục hoặc quyền của mục đã thay đổi. Hãy làm mới và kiểm tra trước khi thử lại.';

  @override
  String get nextcloudItemUnavailable =>
      'Mục này không còn khả dụng. Làm mới để kiểm tra trạng thái hiện tại.';

  @override
  String get nextcloudFederationInvitations => 'Lời mời lịch được chia sẻ';

  @override
  String get nextcloudFederationEmpty =>
      'Không có lời mời lịch được chia sẻ đang chờ.';

  @override
  String get nextcloudFederationGrant =>
      'Đã tạo chia sẻ trên máy chủ này. Chưa xác nhận việc chấp nhận và đồng bộ ở máy chủ từ xa.';

  @override
  String get nextcloudTrashDisabled =>
      'Máy chủ này không lưu các mục lịch đã xóa.';

  @override
  String get nextcloudOperationDenied =>
      'Nextcloud không cho phép thao tác này.';

  @override
  String get nextcloudUnsupported => 'Máy chủ không hỗ trợ thao tác này.';

  @override
  String get nextcloudPendingChanges =>
      'Lưu hoặc bỏ thay đổi bộ sưu tập trước khi đóng.';

  @override
  String get nextcloudServerUnavailable =>
      'Không thể kết nối Nextcloud. Dữ liệu đệm và thay đổi đang chờ vẫn nguyên vẹn.';

  @override
  String get mapsShow => 'Hiển thị trên bản đồ';

  @override
  String get openLink => 'Mở liên kết';

  @override
  String get externalLocationOpenFailed =>
      'Không thể mở vị trí trong ứng dụng bên ngoài.';

  @override
  String scheduleProposedRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String get scheduleRescheduleFailed =>
      'Không thể đổi lịch sự kiện. Thời gian đã lưu không thay đổi.';

  @override
  String get scheduleRescheduleStale =>
      'Sự kiện này đã thay đổi trong khi bạn kéo. Vui lòng thử lại.';

  @override
  String get scheduleRescheduleNotificationsFailed =>
      'Đã lưu thời gian mới nhưng không thể cập nhật lời nhắc.';

  @override
  String get moveUp => 'Di chuyển lên';

  @override
  String get moveDown => 'Di chuyển xuống';

  @override
  String get windowsSupport => 'Hỗ trợ';

  @override
  String get windowsThirdPartyLicenses => 'Giấy phép bên thứ ba';

  @override
  String get windowsSearch => 'Tìm kiếm';

  @override
  String get windowsStartupDisabledByUser =>
      'Người dùng đã tắt trong Cài đặt Windows.';

  @override
  String get windowsStartupDisabledByPolicy =>
      'Đã tắt theo chính sách Windows.';

  @override
  String get windowsStartupUnavailable =>
      'Khả dụng sau khi cài đặt BusyMax từ gói MSIX.';

  @override
  String get windowsReminderExitNotice =>
      'Lời nhắc sẽ dừng khi thoát hẳn BusyMax. Hãy để ứng dụng chạy trong nền để nhận lời nhắc.';

  @override
  String get windowsProductVersionLabel => 'Phiên bản sản phẩm';

  @override
  String get windowsPackageVersionLabel => 'Phiên bản gói Windows';

  @override
  String get windowsUnpackaged => 'Chưa đóng gói';

  @override
  String get windowsAgendaLoadMore => 'Tải thêm mục lịch biểu';

  @override
  String repeatWeeklyDaySummary(String dayKey, String day) {
    String _temp0 = intl.Intl.selectLogic(dayKey, {
      'MO': 'Thứ Hai',
      'TU': 'Thứ Ba',
      'WE': 'Thứ Tư',
      'TH': 'Thứ Năm',
      'FR': 'Thứ Sáu',
      'SA': 'Thứ Bảy',
      'SU': 'Chủ Nhật',
      'other': '$day',
    });
    return '$_temp0';
  }

  @override
  String repeatOnTwoMonthDaysSummary(String first, String second) {
    return 'vào các ngày $first và $second';
  }

  @override
  String repeatYearlyOnTwoMonthDaysSummary(
    String frequency,
    String month,
    String firstDay,
    String secondDay,
  ) {
    return '$frequency vào các ngày $firstDay và $secondDay của $month';
  }

  @override
  String repeatYearlyInTwoMonthsOnMonthDaySummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String day,
  ) {
    return '$frequency vào ngày $day của $firstMonth và $secondMonth';
  }

  @override
  String repeatYearlyInTwoMonthsOnTwoMonthDaysSummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String firstDay,
    String secondDay,
  ) {
    return '$frequency vào các ngày $firstDay và $secondDay của $firstMonth và $secondMonth';
  }

  @override
  String repeatYearlyInTwoMonthsOnMonthDaysSummary(
    String frequency,
    String firstMonth,
    String secondMonth,
    String days,
  ) {
    return '$frequency vào các ngày $days của $firstMonth và $secondMonth';
  }

  @override
  String get appTitle => 'BusyMax';

  @override
  String get connectGoogleAccount =>
      'Kết nối tài khoản Google, Microsoft, Apple iCloud Calendar hoặc Nextcloud.';

  @override
  String get googleTasksProvider => 'Google Tasks';

  @override
  String get microsoftTodoProvider => 'Microsoft To Do';

  @override
  String get providerNotConfigured => 'Dịch vụ này chưa được cấu hình.';

  @override
  String get waitingForGoogleSignIn => 'Đang chờ đăng nhập Google...';

  @override
  String get waitingForMicrosoftSignIn => 'Đang chờ đăng nhập Microsoft...';

  @override
  String get microsoftSignInNotConfigured =>
      'Tính năng đăng nhập Microsoft chưa được cấu hình. Hãy đặt MICROSOFT_OAUTH_CLIENT_ID.';

  @override
  String get cancel => 'Hủy';

  @override
  String get close => 'Đóng';

  @override
  String get windowMinimize => 'Thu nhỏ';

  @override
  String get windowMaximize => 'Phóng to';

  @override
  String get windowRestore => 'Khôi phục';

  @override
  String get exit => 'Thoát';

  @override
  String get options => 'Tùy chọn';

  @override
  String get showScheduleCalendar => 'Hiện lịch';

  @override
  String get hideScheduleCalendar => 'Ẩn lịch';

  @override
  String get showScheduleTaskList => 'Hiện danh sách công việc';

  @override
  String get hideScheduleTaskList => 'Ẩn danh sách công việc';

  @override
  String get showScheduleAccount => 'Hiện tài khoản';

  @override
  String get hideScheduleAccount => 'Ẩn tài khoản';

  @override
  String get someAccountSourcesVisible => 'Một số bộ sưu tập đang hiển thị';

  @override
  String get noAccountSourcesVisible =>
      'Tất cả bộ sưu tập đều được ẩn riêng lẻ';

  @override
  String get accountHiddenInSchedule => 'Tài khoản bị ẩn khỏi lịch trình';

  @override
  String get showAccountToChangeVisibility =>
      'Hiện tài khoản để thay đổi chế độ hiển thị của bộ sưu tập';

  @override
  String get scheduleAccountSettings => 'Cài đặt tài khoản';

  @override
  String get scheduleAccountUnavailable => 'Không thể truy cập tài khoản';

  @override
  String get hide => 'Ẩn';

  @override
  String get show => 'Hiện';

  @override
  String get export => 'Xuất';

  @override
  String get save => 'Lưu';

  @override
  String get settings => 'Cài đặt';

  @override
  String get all => 'Tất cả';

  @override
  String get calendarEvents => 'Sự kiện';

  @override
  String get calendarTasks => 'Công việc';

  @override
  String get calendar => 'Lịch';

  @override
  String get calendars => 'Lịch';

  @override
  String get newCalendar => 'Lịch mới';

  @override
  String get calendarColor => 'Màu lịch';

  @override
  String calendarColorOption(int number) {
    return 'Màu $number';
  }

  @override
  String get calendarManagementUnsupported =>
      'Nhà cung cấp này không hỗ trợ quản lý lịch trong BusyMax.';

  @override
  String get primaryCalendarCannotDelete => 'Không thể xóa lịch chính.';

  @override
  String calendarCreateFailed(String error) {
    return 'Không thể tạo lịch: $error';
  }

  @override
  String get calendarCreatedRefreshPending =>
      'Lịch đã được tạo nhưng BusyMax không thể làm mới tài khoản. Lịch sẽ xuất hiện sau lần đồng bộ tiếp theo.';

  @override
  String calendarUpdateFailed(String error) {
    return 'Không thể cập nhật lịch: $error';
  }

  @override
  String calendarDeleteFailed(String error) {
    return 'Không thể xóa lịch: $error';
  }

  @override
  String get newEvent => 'Sự kiện mới';

  @override
  String get refreshCalendar => 'Làm mới lịch';

  @override
  String get openInProvider => 'Mở trong dịch vụ';

  @override
  String get linkedResources => 'Tài nguyên liên kết';

  @override
  String get noLinkedResources => 'Không có tài nguyên liên kết';

  @override
  String get attachments => 'Tệp đính kèm';

  @override
  String get attachmentsNotLoaded => 'Chưa tải tệp đính kèm';

  @override
  String get hideFromSchedule => 'Ẩn khỏi lịch biểu';

  @override
  String get showInSchedule => 'Hiện trong lịch biểu';

  @override
  String get noCalendarsSynced => 'Chưa có lịch nào được đồng bộ.';

  @override
  String get allDay => 'Cả ngày';

  @override
  String moreItems(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '+$countString mục khác';
  }

  @override
  String get noEventsOrTasks => 'Không có sự kiện hoặc công việc';

  @override
  String get scheduleLoading => 'Đang tải lịch biểu...';

  @override
  String get scheduleUnavailable => 'Lịch biểu không khả dụng';

  @override
  String get scheduleNoSources =>
      'Không có lịch hoặc danh sách công việc nào đang hiển thị';

  @override
  String get scheduleNoSourcesDescription =>
      'Chọn nội dung cần hiển thị trong Cài đặt, sau đó làm mới lịch biểu.';

  @override
  String get scheduleNoVisibleSources =>
      'Không có lịch, danh sách công việc hoặc nhật ký nào đang hiển thị';

  @override
  String get scheduleNoSearchResults =>
      'Không có sự kiện hoặc công việc phù hợp';

  @override
  String get scheduleNoMatchingItems =>
      'Không có sự kiện, công việc hoặc mục nhật ký phù hợp';

  @override
  String get scheduleNoSearchResultsDescription =>
      'Thử tìm kiếm khác hoặc xóa các bộ lọc hiện tại.';

  @override
  String get refresh => 'Làm mới';

  @override
  String get trayOpenBusyMax => 'Mở BusyMax';

  @override
  String get trayShowBusyMax => 'Hiển thị BusyMax';

  @override
  String get trayNewEvent => 'Sự kiện mới…';

  @override
  String get trayNewTask => 'Công việc mới…';

  @override
  String get trayToday => 'Hôm nay';

  @override
  String get trayAllDay => 'Cả ngày';

  @override
  String get trayNow => 'Bây giờ';

  @override
  String get trayCalendarEvent => 'Sự kiện lịch';

  @override
  String get trayUntitledEvent => 'Sự kiện chưa có tiêu đề';

  @override
  String get trayNothingElseToday => 'Hôm nay không còn gì khác';

  @override
  String trayTasksDueToday(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count công việc đến hạn hôm nay',
      one: '1 công việc đến hạn hôm nay',
    );
    return '$_temp0';
  }

  @override
  String get trayOpenTodayAgenda => 'Mở lịch hôm nay';

  @override
  String get traySyncNow => 'Đồng bộ ngay';

  @override
  String get traySyncing => 'Đang đồng bộ…';

  @override
  String get trayNotConnected => 'Chưa kết nối';

  @override
  String get trayNotYetSynced => 'Chưa đồng bộ';

  @override
  String get trayLastSyncedJustNow => 'Vừa đồng bộ';

  @override
  String trayLastSyncedMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đồng bộ $count phút trước',
      one: 'Đồng bộ 1 phút trước',
    );
    return '$_temp0';
  }

  @override
  String trayLastSyncedHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đồng bộ $count giờ trước',
      one: 'Đồng bộ 1 giờ trước',
    );
    return '$_temp0';
  }

  @override
  String trayLastSyncedDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Đồng bộ $count ngày trước',
      one: 'Đồng bộ 1 ngày trước',
    );
    return '$_temp0';
  }

  @override
  String get traySettings => 'Cài đặt';

  @override
  String get trayQuitBusyMax => 'Thoát BusyMax';

  @override
  String get agendaLoadMoreOverdue => 'Tải thêm công việc quá hạn';

  @override
  String get agendaLoadMoreNoDate => 'Tải thêm công việc không có ngày';

  @override
  String get viewDay => 'Ngày';

  @override
  String get viewWeek => 'Tuần';

  @override
  String get viewMonth => 'Tháng';

  @override
  String get viewYear => 'Năm';

  @override
  String get viewAgenda => 'Lịch biểu';

  @override
  String get scheduleSettings => 'Lịch biểu';

  @override
  String get scheduleDisplaySettings => 'Hiển thị lịch biểu';

  @override
  String get newEventsAndTasks => 'Sự kiện và công việc mới';

  @override
  String get defaultCalendar => 'Lịch mặc định';

  @override
  String get defaultTaskList => 'Danh sách công việc mặc định';

  @override
  String get lastUsed => 'Dùng gần nhất';

  @override
  String get scheduleDisplayHoursDescription =>
      'Chế độ xem Ngày và Tuần ban đầu hiển thị khoảng thời gian này. Các mục sớm hơn hoặc muộn hơn sẽ mở rộng khoảng hiển thị khi cần.';

  @override
  String get scheduleDayStartsAt => 'Ngày bắt đầu lúc';

  @override
  String get scheduleDayEndsAt => 'Ngày kết thúc lúc';

  @override
  String get sourceCalendar => 'Lịch';

  @override
  String get sourceTaskList => 'Danh sách công việc';

  @override
  String get createChoiceTitle => 'Tạo';

  @override
  String get createEventAtTime => 'Sự kiện';

  @override
  String get createTaskAtDate => 'Công việc';

  @override
  String get editEvent => 'Chỉnh sửa sự kiện';

  @override
  String get eventTitle => 'Tiêu đề sự kiện';

  @override
  String get location => 'Địa điểm';

  @override
  String get timeSlot => 'Khoảng thời gian';

  @override
  String get startDateTime => 'Ngày/giờ bắt đầu';

  @override
  String get endDateTime => 'Ngày/giờ kết thúc';

  @override
  String get doesNotRepeat => 'Không lặp lại';

  @override
  String get defaultReminder => 'Lời nhắc mặc định';

  @override
  String get guests => 'Khách mời';

  @override
  String get noGuests => 'Không có khách';

  @override
  String get attendeeRequired => 'Bắt buộc';

  @override
  String get attendeeOptional => 'Tùy chọn';

  @override
  String get meetingSection => 'Cuộc họp';

  @override
  String get addGoogleMeet => 'Thêm Google Meet';

  @override
  String get addTeamsMeeting => 'Thêm cuộc họp Microsoft Teams';

  @override
  String get onlineMeetingAdded => 'Đã thêm cuộc họp trực tuyến';

  @override
  String get requestResponses => 'Yêu cầu phản hồi';

  @override
  String get requestResponsesDescription => 'Yêu cầu khách trả lời lời mời.';

  @override
  String get hideGuestList => 'Ẩn danh sách khách';

  @override
  String get hideGuestListDescription =>
      'Khách không thể xem những người khác được mời.';

  @override
  String get allowNewTimeProposals => 'Cho phép đề xuất thời gian mới';

  @override
  String get allowNewTimeProposalsDescription =>
      'Khách có thể đề xuất thời gian họp khác.';

  @override
  String get notifyGuestsTitle => 'Thông báo cho khách?';

  @override
  String get notifyGuestsSaveMessage =>
      'Cuộc họp này có khách. Gửi lời mời hoặc cập nhật sự kiện khi lưu?';

  @override
  String get notifyGuestsDeleteMessage =>
      'Cuộc họp này có khách. Gửi thông báo hủy khi xóa?';

  @override
  String get sendUpdates => 'Gửi cập nhật';

  @override
  String get sendCancellation => 'Gửi thông báo hủy';

  @override
  String get doNotSend => 'Không gửi';

  @override
  String get microsoftNotifyGuestsSaveTitle => 'Lưu cuộc họp?';

  @override
  String get microsoftNotifyGuestsSaveMessage =>
      'Microsoft sẽ gửi lời mời hoặc cập nhật sự kiện cho khách.';

  @override
  String get microsoftNotifyGuestsDeleteTitle => 'Xóa cuộc họp?';

  @override
  String get microsoftNotifyGuestsDeleteMessage =>
      'Microsoft sẽ gửi thông báo hủy cho khách.';

  @override
  String get organizer => 'Người tổ chức';

  @override
  String get yourResponse => 'Phản hồi của bạn';

  @override
  String get guestResponses => 'Phản hồi của khách';

  @override
  String get respond => 'Phản hồi';

  @override
  String get acceptInvitation => 'Chấp nhận';

  @override
  String get tentativeInvitation => 'Tạm thời';

  @override
  String get declineInvitation => 'Từ chối';

  @override
  String get joinMeeting => 'Tham gia cuộc họp';

  @override
  String get responseAccepted => 'Đã chấp nhận';

  @override
  String get responseTentative => 'Tạm thời';

  @override
  String get responseDeclined => 'Đã từ chối';

  @override
  String get responseNeedsAction => 'Đang chờ phản hồi';

  @override
  String get responseNotResponded => 'Chưa phản hồi';

  @override
  String get responseOrganizer => 'Người tổ chức';

  @override
  String invitationResponseFailed(String error) {
    return 'Không thể gửi phản hồi: $error';
  }

  @override
  String get joinMeetingFailed => 'Không thể mở liên kết cuộc họp.';

  @override
  String get description => 'Mô tả';

  @override
  String get availabilityShowAs => 'Tình trạng rảnh/bận / Hiển thị là';

  @override
  String get busy => 'Bận';

  @override
  String get visibility => 'Chế độ hiển thị';

  @override
  String get defaultVisibility => 'Chế độ hiển thị mặc định';

  @override
  String get conference => 'Cuộc họp';

  @override
  String get noConference => 'Không có cuộc họp';

  @override
  String get providerCalendar => 'Lịch của dịch vụ';

  @override
  String get formatBoldShortLabel => 'B';

  @override
  String get formatBoldTooltip => 'Đậm';

  @override
  String get formatItalicShortLabel => 'I';

  @override
  String get formatItalicTooltip => 'Nghiêng';

  @override
  String get formatUnderlineShortLabel => 'U';

  @override
  String get formatUnderlineTooltip => 'Gạch chân';

  @override
  String reminderMinutesBefore(int minutes) {
    final intl.NumberFormat minutesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String minutesString = minutesNumberFormat.format(minutes);

    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Trước $minutesString phút',
      one: 'Trước 1 phút',
    );
    return '$_temp0';
  }

  @override
  String get reminderAtStart => 'Khi bắt đầu';

  @override
  String reminderHoursBefore(int hours) {
    final intl.NumberFormat hoursNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String hoursString = hoursNumberFormat.format(hours);

    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'Trước $hoursString giờ',
      one: 'Trước 1 giờ',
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
      other: 'Trước $daysString ngày',
      one: 'Trước 1 ngày',
    );
    return '$_temp0';
  }

  @override
  String get availabilityFree => 'Rảnh';

  @override
  String get availabilityTentative => 'Dự kiến';

  @override
  String get availabilityOutOfOffice => 'Vắng mặt';

  @override
  String get availabilityWorkingElsewhere => 'Làm việc ở nơi khác';

  @override
  String get visibilityDefault => 'Mặc định';

  @override
  String get visibilityPublic => 'Công khai';

  @override
  String get visibilityPrivate => 'Riêng tư';

  @override
  String get visibilityConfidential => 'Bảo mật';

  @override
  String get sensitivityNormal => 'Bình thường';

  @override
  String get sensitivityPersonal => 'Cá nhân';

  @override
  String get tasks => 'Công việc';

  @override
  String get allTasks => 'Tất cả công việc';

  @override
  String tasksInList(String title) {
    return 'Công việc trong $title';
  }

  @override
  String get taskLists => 'Danh sách công việc';

  @override
  String get navigation => 'Điều hướng';

  @override
  String get mainMenu => 'Trình đơn chính';

  @override
  String get keyboardShortcuts => 'Phím tắt';

  @override
  String get shortcutGroupGeneral => 'Chung';

  @override
  String get shortcutKeyboardShortcutsDescription =>
      'Hiển thị bảng tham khảo phím tắt này';

  @override
  String get shortcutGroupNavigation => 'Điều hướng';

  @override
  String get shortcutNextPeriod => 'Khoảng tiếp theo';

  @override
  String get shortcutNextPeriodDescription =>
      'Tuần tiếp theo trong chế độ xem tuần, tháng tiếp theo trong chế độ xem tháng, v.v.';

  @override
  String get shortcutPreviousPeriod => 'Khoảng trước đó';

  @override
  String get shortcutPreviousPeriodDescription =>
      'Tuần trước trong chế độ xem tuần, tháng trước trong chế độ xem tháng, v.v.';

  @override
  String get shortcutJumpToToday => 'Chuyển đến hôm nay';

  @override
  String get shortcutGroupView => 'Chế độ xem';

  @override
  String get viewSelector => 'Chế độ xem';

  @override
  String get shortcutDayView => 'Chế độ xem ngày';

  @override
  String get shortcutWeekView => 'Chế độ xem tuần';

  @override
  String get shortcutMonthView => 'Chế độ xem tháng';

  @override
  String get shortcutYearView => 'Chế độ xem năm';

  @override
  String get shortcutAgendaView => 'Chế độ xem lịch biểu';

  @override
  String get shortcutGroupCreateAndEdit => 'Tạo và chỉnh sửa';

  @override
  String get shortcutSaveItem => 'Lưu sự kiện hoặc công việc';

  @override
  String get shortcutDeleteItem => 'Xóa sự kiện hoặc công việc';

  @override
  String get shortcutGroupTaskEditing => 'Chỉnh sửa công việc';

  @override
  String get shortcutCancelEditing => 'Hủy chỉnh sửa';

  @override
  String get shortcutCancelEditingDescription =>
      'Đóng phần chỉnh sửa hoặc chi tiết công việc';

  @override
  String get aboutBusyMax => 'Giới thiệu BusyMax';

  @override
  String get aboutBusyMaxDescription => 'Lịch và công việc';

  @override
  String get aboutAppInformation => 'Thông tin ứng dụng';

  @override
  String get license => 'Giấy phép';

  @override
  String get apacheLicenseName => 'Apache License 2.0';

  @override
  String get website => 'Trang web';

  @override
  String get sourceCode => 'Mã nguồn';

  @override
  String get reportAnIssue => 'Báo cáo sự cố';

  @override
  String get sendFeedback => 'Gửi phản hồi';

  @override
  String get feedbackSubmit => 'Gửi';

  @override
  String get feedbackCategory => 'Danh mục';

  @override
  String get feedbackSelectCategory => 'Chọn một danh mục';

  @override
  String get feedbackCategoryProblem => 'Sự cố hoặc lỗi';

  @override
  String get feedbackCategoryFeature => 'Yêu cầu tính năng';

  @override
  String get feedbackCategoryPrivacySecurity =>
      'Vấn đề về quyền riêng tư hoặc bảo mật';

  @override
  String get feedbackCategoryUsability => 'Vấn đề về khả năng sử dụng';

  @override
  String get feedbackCategoryOther => 'Khác';

  @override
  String get feedbackSubject => 'Chủ đề';

  @override
  String get feedbackDetailedMessage => 'Nội dung chi tiết';

  @override
  String get feedbackReplyEmail =>
      'Địa chỉ email để nhận phản hồi (không bắt buộc)';

  @override
  String get feedbackIncludeTechnicalDetails => 'Bao gồm chi tiết kỹ thuật';

  @override
  String get feedbackTechnicalDetailsDisclosure =>
      'Chỉ thêm tên và phiên bản hệ điều hành cùng ngôn ngữ, khu vực của ứng dụng. Không bao gồm nhật ký, dữ liệu tài khoản, tên tệp hoặc thông tin chẩn đoán khác.';

  @override
  String get feedbackCategoryRequired => 'Hãy chọn một danh mục.';

  @override
  String get feedbackSubjectLengthError => 'Chủ đề phải có từ 3 đến 120 ký tự.';

  @override
  String get feedbackMessageLengthError =>
      'Nội dung phải có từ 10 đến 5.000 ký tự.';

  @override
  String get feedbackInvalidEmail => 'Nhập địa chỉ email hợp lệ.';

  @override
  String get feedbackConnectionError =>
      'Không thể kết nối với BusyStack. Hãy kiểm tra kết nối và thử lại.';

  @override
  String get feedbackTimeoutError =>
      'Yêu cầu đã hết thời gian chờ. Phản hồi của bạn chưa bị xóa; hãy thử lại.';

  @override
  String get feedbackRateLimitedError =>
      'Đã gửi quá nhiều phản hồi từ mạng này. Vui lòng chờ rồi thử lại.';

  @override
  String get feedbackRejectedError =>
      'Máy chủ đã từ chối nội dung gửi. Hãy kiểm tra các trường và thử lại.';

  @override
  String get feedbackServerError =>
      'BusyStack hiện không thể nhận phản hồi của bạn. Phản hồi chưa bị xóa; hãy thử lại.';

  @override
  String feedbackSuccess(String id) {
    return 'Đã gửi phản hồi. Mã tham chiếu: $id';
  }

  @override
  String get toggleSidebar => 'Hiện hoặc ẩn thanh bên';

  @override
  String get showSidebar => 'Hiện bảng bên';

  @override
  String get hideSidebar => 'Ẩn bảng bên';

  @override
  String get accounts => 'Tài khoản';

  @override
  String get currentAccount => 'Tài khoản hiện tại';

  @override
  String get switchAccount => 'Chuyển tài khoản';

  @override
  String get addGoogleAccount => 'Thêm tài khoản Google';

  @override
  String get addMicrosoftAccount => 'Thêm tài khoản Microsoft';

  @override
  String get googleProvider => 'Google';

  @override
  String get microsoftProvider => 'Microsoft';

  @override
  String get signedInAccount => 'Đã đăng nhập';

  @override
  String get removeAccount => 'Xóa tài khoản…';

  @override
  String get removingAccount => 'Đang xóa tài khoản…';

  @override
  String get removeAccountDescription =>
      'Dừng đồng bộ và xóa dữ liệu của tài khoản này khỏi thiết bị.';

  @override
  String removeAccountTitle(String account) {
    return 'Xóa $account khỏi BusyMax?';
  }

  @override
  String get removeAccountConfirmation =>
      'Thao tác này xóa khỏi thiết bị các công việc, lịch, sự kiện, lời nhắc và thay đổi ngoại tuyến đang chờ được lưu trong bộ nhớ đệm. Các thay đổi chưa đồng bộ sẽ mất. Bản sao lịch, sự kiện, danh sách công việc và công việc ở nhà cung cấp không bị xóa.';

  @override
  String get revokeGoogleAccess =>
      'Đồng thời thu hồi quyền truy cập của BusyMax vào tài khoản Google này';

  @override
  String get revokeGoogleAccessDescription =>
      'Bạn sẽ cần cấp lại quyền truy cập trước khi kết nối lại.';

  @override
  String get removeAccountAction => 'Xóa tài khoản';

  @override
  String get removeAccountFailed =>
      'Không thể hoàn tất việc xóa tài khoản. Hãy thử lại.';

  @override
  String get accountRemovedGoogleRevokeFailed =>
      'Tài khoản đã bị xóa khỏi thiết bị này, nhưng BusyMax không thể thu hồi quyền truy cập vào tài khoản Google. Bạn có thể thu hồi quyền trong phần cài đặt Tài khoản Google.';

  @override
  String get newTaskList => 'Danh sách công việc mới';

  @override
  String taskListCreateFailed(String error) {
    return 'Không thể tạo danh sách công việc: $error';
  }

  @override
  String taskListRenameFailed(String error) {
    return 'Không thể đổi tên danh sách công việc: $error';
  }

  @override
  String taskListDeleteFailed(String error) {
    return 'Không thể xóa danh sách công việc: $error';
  }

  @override
  String get taskListPendingChangesPreventRemoval =>
      'Hãy đồng bộ hóa tài khoản hoặc xử lý các thay đổi bị chặn của danh sách việc cần làm này trong mục Chẩn đoán trước khi xóa hoặc gỡ danh sách.';

  @override
  String get signInToViewTaskLists => 'Đăng nhập để xem danh sách công việc.';

  @override
  String get noTaskListsSynced =>
      'Chưa có danh sách công việc nào được đồng bộ.';

  @override
  String get listActions => 'Thao tác với danh sách';

  @override
  String get rename => 'Đổi tên';

  @override
  String get delete => 'Xóa';

  @override
  String get renameList => 'Đổi tên danh sách';

  @override
  String get deleteList => 'Xóa danh sách';

  @override
  String get unshare => 'Ngừng chia sẻ';

  @override
  String get readOnlyTaskListCannotRename =>
      'Danh sách công việc này ở chế độ chỉ đọc và không thể đổi tên.';

  @override
  String get taskListCannotDelete =>
      'Bạn không thể xóa danh sách công việc này với quyền hiện tại.';

  @override
  String get builtInMicrosoftList => 'Tích hợp sẵn';

  @override
  String get builtInMicrosoftListCannotRenameDelete =>
      'Không thể đổi tên hoặc xóa danh sách tích hợp sẵn của Microsoft To Do.';

  @override
  String deleteListConfirmation(String title) {
    return 'Xóa “$title” khỏi Google Tasks?';
  }

  @override
  String deleteTaskListConfirmation(String title) {
    return 'Xóa “$title” và tất cả công việc trong đó?';
  }

  @override
  String unshareTaskListConfirmation(String title) {
    return 'Ngừng chia sẻ “$title” khỏi tài khoản này?';
  }

  @override
  String get deleteEvent => 'Xóa sự kiện';

  @override
  String get title => 'Tiêu đề';

  @override
  String get create => 'Tạo';

  @override
  String get newTask => 'Công việc mới';

  @override
  String get clearCompleted => 'Xóa các công việc đã hoàn thành';

  @override
  String get refreshList => 'Làm mới danh sách';

  @override
  String get refreshAll => 'Làm mới tất cả';

  @override
  String get refreshAccount => 'Làm mới tài khoản';

  @override
  String get refreshCollection => 'Làm mới bộ sưu tập';

  @override
  String get syncPartiallyCompleted => 'Đã làm mới một phần';

  @override
  String get syncDeferred => 'Đã hoãn làm mới';

  @override
  String get syncPendingChanges => 'Có thay đổi cục bộ đang chờ';

  @override
  String get syncFailedLocalChanges =>
      'Không thể đồng bộ một số thay đổi cục bộ';

  @override
  String get syncQueued => 'Đang chờ làm mới';

  @override
  String get syncNotYetRefreshed => 'Chưa đồng bộ';

  @override
  String syncLastRefreshed(String date) {
    return 'Làm mới lần cuối $date';
  }

  @override
  String get scheduleCoverageWarning => 'Một số sự kiện có thể bị thiếu.';

  @override
  String get listRefreshed => 'Đã làm mới danh sách.';

  @override
  String exportedFile(String path) {
    return 'Đã xuất sang $path';
  }

  @override
  String exportFailed(String error) {
    return 'Xuất không thành công: $error';
  }

  @override
  String refreshFailed(String error) {
    return 'Làm mới không thành công: $error';
  }

  @override
  String get selectOrCreateTaskList =>
      'Chọn hoặc tạo một danh sách công việc để bắt đầu.';

  @override
  String get signInToViewTasks => 'Đăng nhập để xem công việc.';

  @override
  String get noTasks => 'Không có công việc.';

  @override
  String get noTasksYet => 'Chưa có công việc';

  @override
  String get noTasksYetMessage =>
      'Tạo một công việc hoặc làm mới tài khoản để bắt đầu.';

  @override
  String get noTasksInList => 'Không có công việc nào trong danh sách này.';

  @override
  String get overdue => 'Quá hạn';

  @override
  String get today => 'Hôm nay';

  @override
  String get tomorrow => 'Ngày mai';

  @override
  String get upcoming => 'Sắp tới';

  @override
  String get noDate => 'Không có ngày';

  @override
  String get completed => 'Đã hoàn thành';

  @override
  String duePrefix(String date) {
    return 'Đến hạn $date';
  }

  @override
  String dateTimeDisplay(String date, String time) {
    return '$date · $time';
  }

  @override
  String get taskDetails => 'Chi tiết công việc';

  @override
  String get editTask => 'Chỉnh sửa công việc';

  @override
  String get noTaskSelected => 'Chưa chọn công việc.';

  @override
  String get noTaskSelectedHelper =>
      'Chọn một công việc để xem và chỉnh sửa chi tiết.';

  @override
  String get taskUnavailable => 'Công việc không khả dụng.';

  @override
  String get signInToEditTasks => 'Đăng nhập để chỉnh sửa công việc.';

  @override
  String get refreshTask => 'Làm mới công việc';

  @override
  String get primarySection => 'Chính';

  @override
  String get statusSection => 'Trạng thái';

  @override
  String get openStatus => 'Chưa hoàn thành';

  @override
  String get doneStatus => 'Đã xong';

  @override
  String get taskStatus => 'Trạng thái';

  @override
  String get taskStatusNone => 'Không có trạng thái';

  @override
  String get taskStatusNeedsAction => 'Cần xử lý';

  @override
  String get taskStatusInProcess => 'Đang thực hiện';

  @override
  String get taskStatusCompleted => 'Đã hoàn thành';

  @override
  String get taskStatusCancelled => 'Đã hủy';

  @override
  String completionPercent(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return 'Đã hoàn thành $percentString%';
  }

  @override
  String get completionDate => 'Ngày hoàn thành';

  @override
  String get priority => 'Mức độ ưu tiên';

  @override
  String get priorityNone => 'Không có mức độ ưu tiên';

  @override
  String priorityHighValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Ưu tiên $priorityString · Cao';
  }

  @override
  String priorityMediumValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Ưu tiên $priorityString · Trung bình';
  }

  @override
  String priorityLowValue(int priority) {
    final intl.NumberFormat priorityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String priorityString = priorityNumberFormat.format(priority);

    return 'Ưu tiên $priorityString · Thấp';
  }

  @override
  String get taskUrl => 'URL công việc';

  @override
  String get invalidTaskUrl => 'Nhập URL tuyệt đối, bao gồm lược đồ.';

  @override
  String get classification => 'Phân loại';

  @override
  String get classificationPublic => 'Khi chia sẻ, hiển thị toàn bộ công việc';

  @override
  String get classificationConfidential =>
      'Khi chia sẻ, chỉ hiển thị trạng thái bận';

  @override
  String get classificationPrivate => 'Khi chia sẻ, ẩn công việc này';

  @override
  String get pinTask => 'Ghim công việc';

  @override
  String get notes => 'Ghi chú';

  @override
  String get dueDate => 'Ngày đến hạn';

  @override
  String get clearDueDate => 'Xóa ngày đến hạn';

  @override
  String get dueTime => 'Giờ đến hạn';

  @override
  String get startDate => 'Ngày bắt đầu';

  @override
  String get startTime => 'Giờ bắt đầu';

  @override
  String get endDate => 'Ngày kết thúc';

  @override
  String get endTime => 'Giờ kết thúc';

  @override
  String get reminderDate => 'Ngày nhắc';

  @override
  String get reminderTime => 'Giờ nhắc';

  @override
  String get reminder => 'Lời nhắc';

  @override
  String get addReminder => 'Thêm lời nhắc';

  @override
  String get reminders => 'Lời nhắc';

  @override
  String get noReminders => 'Không có lời nhắc';

  @override
  String get editReminder => 'Chỉnh sửa lời nhắc';

  @override
  String get beforeTaskStarts => 'Trước khi công việc bắt đầu';

  @override
  String get beforeTaskDue => 'Trước hạn chót của công việc';

  @override
  String get afterTaskStarts => 'Sau khi công việc bắt đầu';

  @override
  String get afterTaskDue => 'Sau hạn chót của công việc';

  @override
  String get relativeToTaskStart => 'Theo ngày bắt đầu công việc';

  @override
  String get relativeToTaskDue => 'Theo ngày đến hạn công việc';

  @override
  String get reminderTimeOfDay => 'Thời gian trong ngày';

  @override
  String get absoluteReminder => 'Vào ngày và giờ cụ thể';

  @override
  String get reminderAmount => 'Số lượng';

  @override
  String get reminderUnit => 'Đơn vị';

  @override
  String get reminderUnitSeconds => 'Giây';

  @override
  String get reminderUnitMinutes => 'Phút';

  @override
  String get reminderUnitHours => 'Giờ';

  @override
  String get reminderUnitDays => 'Ngày';

  @override
  String get reminderUnitWeeks => 'Tuần';

  @override
  String get reminderAtTaskStart => 'Khi công việc bắt đầu';

  @override
  String get reminderAtTaskDue => 'Khi công việc đến hạn';

  @override
  String get unsupportedReminder =>
      'Loại lời nhắc này được giữ lại nhưng không thể chỉnh sửa thời gian.';

  @override
  String get relatedRemindersTitle => 'Giữ lời nhắc liên quan?';

  @override
  String relatedRemindersDescription(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Ngày này có $countString lời nhắc liên quan. Giữ chúng ở ngày và giờ hiện tại?';
  }

  @override
  String get discardRelatedReminders => 'Xóa lời nhắc';

  @override
  String get keepRelatedReminders => 'Giữ lời nhắc';

  @override
  String get addGuest => 'Thêm khách mời';

  @override
  String get addGuestEmail => 'Thêm email khách mời';

  @override
  String get removeReminder => 'Xóa lời nhắc';

  @override
  String get off => 'Tắt';

  @override
  String get repeat => 'Lặp lại';

  @override
  String get repeatNone => 'Không lặp lại';

  @override
  String get noneValue => 'Không có';

  @override
  String get repeatDaily => 'Hằng ngày';

  @override
  String get repeatWeekly => 'Hằng tuần';

  @override
  String get repeatMonthly => 'Hằng tháng';

  @override
  String get repeatYearly => 'Hằng năm';

  @override
  String get repeatEvery => 'Khoảng lặp lại';

  @override
  String get repeatOn => 'Lặp lại vào';

  @override
  String get repeatEnd => 'Kết thúc lặp lại';

  @override
  String get repeatNever => 'Không bao giờ';

  @override
  String get repeatUntil => 'Vào ngày';

  @override
  String get repeatAfter => 'Sau một số lần xuất hiện';

  @override
  String get repeatCount => 'Số lần lặp';

  @override
  String get repeatDayOfMonth => 'Ngày trong tháng';

  @override
  String get repeatMonths => 'Tháng';

  @override
  String get repeatOrdinal => 'Vị trí ngày trong tuần';

  @override
  String get repeatSpecificDays => 'Ngày cụ thể';

  @override
  String get repeatFirst => 'Thứ nhất';

  @override
  String get repeatSecond => 'Thứ hai';

  @override
  String get repeatThird => 'Thứ ba';

  @override
  String get repeatFourth => 'Thứ tư';

  @override
  String get repeatFifth => 'Thứ năm';

  @override
  String get repeatSecondToLast => 'Áp chót';

  @override
  String get repeatLast => 'Cuối cùng';

  @override
  String get repeatAnyDay => 'Ngày';

  @override
  String get repeatWeekday => 'Ngày trong tuần';

  @override
  String get repeatWeekendDay => 'Ngày cuối tuần';

  @override
  String repeatOrdinalDaySummary(String dayKey, String day) {
    String _temp0 = intl.Intl.selectLogic(dayKey, {
      'MO': 'Thứ Hai',
      'TU': 'Thứ Ba',
      'WE': 'Thứ Tư',
      'TH': 'Thứ Năm',
      'FR': 'Thứ Sáu',
      'SA': 'Thứ Bảy',
      'SU': 'Chủ Nhật',
      'day': 'ngày',
      'weekday': 'ngày trong tuần',
      'weekend': 'ngày cuối tuần',
      'other': '$day',
    });
    return '$_temp0';
  }

  @override
  String repeatEveryDays(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Mỗi $countString ngày';
  }

  @override
  String repeatEveryWeeks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Mỗi $countString tuần';
  }

  @override
  String repeatEveryMonths(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Mỗi $countString tháng';
  }

  @override
  String repeatEveryYears(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Mỗi $countString năm';
  }

  @override
  String repeatOnDaysSummary(String days) {
    return 'vào $days';
  }

  @override
  String repeatOnMonthDaysSummary(String days) {
    return 'vào ngày $days trong tháng';
  }

  @override
  String repeatOnOrdinalSummary(String position, String days) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': 'vào $days đầu tiên',
      'second': 'vào $days thứ hai',
      'third': 'vào $days thứ ba',
      'fourth': 'vào $days thứ tư',
      'fifth': 'vào $days thứ năm',
      'secondToLast': 'vào $days áp chót',
      'last': 'vào $days cuối cùng',
      'other': 'vào $days',
    });
    return '$_temp0';
  }

  @override
  String repeatInMonthsSummary(String months) {
    return 'vào $months';
  }

  @override
  String repeatTimesSummary(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString lần',
    );
    return '$_temp0';
  }

  @override
  String repeatUntilSummary(String date) {
    return 'đến $date';
  }

  @override
  String get unsupportedRecurrencePreserved =>
      'Quy tắc lặp lại này sử dụng các tùy chọn mà trình chỉnh sửa này không thay đổi.';

  @override
  String get taskRecurrenceDestinationUnsupported =>
      'Danh sách này không hỗ trợ kiểu lặp này. Hãy đổi kiểu lặp hoặc chọn danh sách khác.';

  @override
  String get taskRecurrenceRequiresDate =>
      'Thêm ngày bắt đầu hoặc hạn chót để dùng kiểu lặp này, hoặc tắt lặp lại.';

  @override
  String recurrenceUnsupportedByProvider(String provider) {
    return 'Không thể sử dụng kiểu lặp lại này với $provider.';
  }

  @override
  String get importance => 'Mức độ quan trọng';

  @override
  String get importanceLow => 'Thấp';

  @override
  String get importanceNormal => 'Bình thường';

  @override
  String get importanceHigh => 'Cao';

  @override
  String get categories => 'Danh mục';

  @override
  String get scheduleSection => 'Lịch';

  @override
  String get dueGroup => 'Đến hạn';

  @override
  String get startGroup => 'Bắt đầu';

  @override
  String get reminderGroup => 'Lời nhắc';

  @override
  String get organizationSection => 'Sắp xếp';

  @override
  String get actionsSection => 'Thao tác';

  @override
  String get advancedSection => 'Nâng cao';

  @override
  String get addCategory => 'Thêm danh mục';

  @override
  String get list => 'Danh sách';

  @override
  String get microsoftMoveUnsupported =>
      'Phiên bản này không hỗ trợ di chuyển công việc giữa các danh sách trong tài khoản Microsoft To Do.';

  @override
  String get createSubtask => 'Tạo công việc con';

  @override
  String get subtasks => 'Công việc con';

  @override
  String get duplicateTask => 'Nhân bản công việc';

  @override
  String get taskDuplicated => 'Đã nhân bản công việc.';

  @override
  String taskDuplicateFailed(String error) {
    return 'Không thể nhân bản công việc: $error';
  }

  @override
  String get hideSubtasks => 'Ẩn công việc phụ';

  @override
  String get hideClosedSubtasks => 'Ẩn công việc phụ đã đóng';

  @override
  String get moveToTop => 'Chuyển lên đầu';

  @override
  String get deleteTask => 'Xóa công việc';

  @override
  String get newSubtask => 'Công việc con mới';

  @override
  String deleteTaskConfirmation(String title) {
    return 'Xóa “$title”?';
  }

  @override
  String get deleteAssignedTaskWarning =>
      'Thao tác này cũng xóa công việc gốc trong Google Tài liệu hoặc không gian Chat.';

  @override
  String get metadata => 'Siêu dữ liệu';

  @override
  String get id => 'ID';

  @override
  String get etag => 'ETag';

  @override
  String get updated => 'Đã cập nhật';

  @override
  String get parent => 'Công việc chính';

  @override
  String get position => 'Vị trí';

  @override
  String get webLink => 'Liên kết web';

  @override
  String get assignment => 'Phân công';

  @override
  String get localState => 'Trạng thái cục bộ';

  @override
  String get pendingSync => 'Đang chờ đồng bộ';

  @override
  String get synced => 'Đã đồng bộ';

  @override
  String get account => 'Tài khoản';

  @override
  String get sync => 'Đồng bộ';

  @override
  String get forceFullResync => 'Buộc đồng bộ hóa lại toàn bộ';

  @override
  String get forceFullResyncDescription =>
      'Tạo lại dữ liệu cơ sở để đồng bộ lịch và công việc cho các tài khoản đủ điều kiện nếu được hỗ trợ, đồng thời kiểm tra các đăng ký. Dùng để khắc phục sự cố đồng bộ hóa.';

  @override
  String get runInBackgroundWhenClosed => 'Tiếp tục chạy khi đóng cửa sổ';

  @override
  String get showTrayIcon => 'Hiện biểu tượng khay hệ thống';

  @override
  String get startMinimizedToTray => 'Khởi động thu nhỏ vào khay hệ thống';

  @override
  String get launchAtLogin => 'Khởi chạy khi đăng nhập';

  @override
  String get launchAtLoginDescription =>
      'Khởi chạy BusyMax trong nền để lời nhắc hoạt động sau khi bạn đăng nhập.';

  @override
  String get launchAtLoginFailed =>
      'Không thể cập nhật cài đặt khởi chạy khi đăng nhập.';

  @override
  String get requiresTrayIcon => 'Yêu cầu biểu tượng khay hệ thống.';

  @override
  String syncFailed(String error) {
    return 'Đồng bộ không thành công: $error';
  }

  @override
  String get notifySyncFailures => 'Thông báo khi đồng bộ thất bại';

  @override
  String get notifyConflicts => 'Thông báo khi có xung đột';

  @override
  String get notifyDueToday => 'Thông báo công việc đến hạn hôm nay';

  @override
  String get eventReminders => 'Lời nhắc sự kiện';

  @override
  String get onState => 'Bật';

  @override
  String get taskReminders => 'Lời nhắc công việc';

  @override
  String get notificationDetailLevel => 'Mức độ chi tiết của thông báo';

  @override
  String get notificationDetailPrivate => 'Riêng tư';

  @override
  String get notificationDetailNormal => 'Bình thường';

  @override
  String get quietHours => 'Giờ yên tĩnh';

  @override
  String get quietHoursDescription =>
      'Tạm dừng thông báo trong khoảng thời gian này.';

  @override
  String get quietHoursStart => 'Bắt đầu giờ yên tĩnh';

  @override
  String get quietHoursEnd => 'Kết thúc giờ yên tĩnh';

  @override
  String get notifications => 'Thông báo';

  @override
  String get windowsNotificationsUnavailable =>
      'Thông báo Windows không khả dụng';

  @override
  String get windowsNotificationsUnpackaged =>
      'Bản chạy phát triển chưa đóng gói này không thể dùng thông báo Windows. Hãy cài đặt MSIX được ký để thử nghiệm nhằm kiểm tra lời nhắc.';

  @override
  String get windowsNotificationsInstalledFailure =>
      'BusyMax không thể khởi tạo thông báo Windows. Lời nhắc sẽ không xuất hiện cho đến khi sự cố cài đặt này được khắc phục.';

  @override
  String get appearance => 'Giao diện';

  @override
  String get theme => 'Chủ đề';

  @override
  String get themeSystem => 'Hệ thống';

  @override
  String get settingsSystem => 'Hệ thống';

  @override
  String get themeLight => 'Sáng';

  @override
  String get themeDark => 'Tối';

  @override
  String get themeFamily => 'Họ chủ đề';

  @override
  String get themeFamilyYaru => 'Chủ đề Ubuntu nguyên bản (Yaru)';

  @override
  String get localization => 'Ngôn ngữ và khu vực';

  @override
  String get currentLocale => 'Ngôn ngữ và khu vực hiện tại';

  @override
  String get privacy => 'Quyền riêng tư';

  @override
  String get redactTaskContentInDiagnostics =>
      'Ẩn nội dung công việc trong thông tin chẩn đoán';

  @override
  String get developerDiagnostics => 'Chẩn đoán dành cho nhà phát triển';

  @override
  String get diagnostics => 'Chẩn đoán';

  @override
  String get apiInspectorDisabled => 'Hiện trình kiểm tra API';

  @override
  String get googleTasksApi => 'API Google Tasks';

  @override
  String discoveryRevision(String revision) {
    return 'Bản sửa đổi Discovery: $revision';
  }

  @override
  String get implementedMethods => 'Phương thức đã triển khai';

  @override
  String get supportsTasksScopes => 'Hỗ trợ phạm vi tasks và tasks.readonly';

  @override
  String get requiresTasksScope => 'Yêu cầu phạm vi tasks';

  @override
  String get blockedPendingOperations => 'Thao tác đang chờ bị chặn';

  @override
  String get signInToInspectPendingOperations =>
      'Đăng nhập để kiểm tra các thao tác đang chờ.';

  @override
  String get noBlockedPendingOperations =>
      'Không có thao tác đang chờ nào bị chặn.';

  @override
  String get operationActions => 'Hành động cho thao tác';

  @override
  String pendingOpListId(String id) {
    return 'danh_sách=$id';
  }

  @override
  String pendingOpTaskId(String id) {
    return 'công_việc=$id';
  }

  @override
  String pendingOpAttempts(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'số_lần_thử=$countString';
  }

  @override
  String get retry => 'Thử lại';

  @override
  String get discard => 'Hủy bỏ';

  @override
  String get discardChangesAction => 'Không lưu';

  @override
  String get discardChanges => 'Hủy bỏ thay đổi?';

  @override
  String get discardChangesConfirmation =>
      'Thao tác này sẽ hủy bỏ các chỉnh sửa chưa lưu đối với công việc.';

  @override
  String get retryCompleted => 'Đã thử lại.';

  @override
  String get discardPendingOperation => 'Hủy bỏ thao tác đang chờ?';

  @override
  String get discardPendingOperationConfirmation =>
      'Thao tác này sẽ xóa thao tác cục bộ bị chặn. Lần đồng bộ tiếp theo sẽ tải lại dữ liệu từ Google Tasks.';

  @override
  String get pendingOperationDiscarded => 'Đã hủy bỏ thao tác đang chờ.';

  @override
  String get syncFailureNotificationTitle => 'Đồng bộ BusyMax không thành công';

  @override
  String syncFailureNotificationBody(String message) {
    return 'Đồng bộ nền không thành công. $message';
  }

  @override
  String get conflictNotificationTitle => 'Xung đột đồng bộ BusyMax';

  @override
  String conflictNotificationBody(String summary) {
    return 'Một thay đổi cục bộ đang chờ đã bị chặn. $summary';
  }

  @override
  String get dueTodayNotificationTitle => 'Công việc đến hạn hôm nay';

  @override
  String dueTodayNotificationBody(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Có $countString công việc đến hạn hôm nay.',
      one: 'Có một công việc đến hạn hôm nay.',
    );
    return '$_temp0';
  }

  @override
  String get eventReminderNotificationTitle => 'Lời nhắc sự kiện';

  @override
  String get taskReminderNotificationTitle => 'Lời nhắc công việc';

  @override
  String get eventReminderNotificationBody => 'Sự kiện sắp bắt đầu.';

  @override
  String get taskReminderNotificationBody => 'Công việc sắp đến hạn.';

  @override
  String get notificationOpenAction => 'Mở';

  @override
  String get notificationSnoozeAction => 'Báo lại sau 10 phút';

  @override
  String get notificationDismissAction => 'Đóng';

  @override
  String get notificationDetailsHidden =>
      'Chi tiết bị ẩn theo cài đặt quyền riêng tư.';

  @override
  String get previousMonth => 'Tháng trước';

  @override
  String get nextMonth => 'Tháng sau';

  @override
  String get openMonthView => 'Mở chế độ xem tháng';

  @override
  String get previousYear => 'Năm trước';

  @override
  String get nextYear => 'Năm sau';

  @override
  String get openYearView => 'Mở chế độ xem năm';

  @override
  String weekNumberTooltip(int number) {
    final intl.NumberFormat numberNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String numberString = numberNumberFormat.format(number);

    return 'Tuần $numberString';
  }

  @override
  String get resizeAllDayPanel => 'Đổi kích thước bảng cả ngày';

  @override
  String scheduleItemCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString mục',
      one: '1 mục',
    );
    return '$_temp0';
  }

  @override
  String get readOnlyCalendar => 'Lịch này chỉ có thể đọc.';

  @override
  String get selectTimeZone => 'Chọn múi giờ';

  @override
  String get searchLocations => 'Tìm kiếm địa điểm';

  @override
  String get noLocationsFound => 'Không tìm thấy địa điểm';

  @override
  String get requiredField => 'Trường này là bắt buộc.';

  @override
  String get providerConnectionDescription =>
      'Kết nối lịch và công việc từ một trong các nhà cung cấp sau.';

  @override
  String get appleICloudProvider => 'Lịch Apple iCloud';

  @override
  String get nextcloudProvider => 'Nextcloud';

  @override
  String get appleICloudTasksProvider => 'Apple iCloud';

  @override
  String get nextcloudTasksProvider => 'Công việc Nextcloud';

  @override
  String get addAppleICloudAccount => 'Thêm tài khoản Lịch Apple iCloud';

  @override
  String get addNextcloudAccount => 'Thêm tài khoản Nextcloud';

  @override
  String get waitingForAppleICloud => 'Đang kết nối với Apple iCloud…';

  @override
  String get waitingForNextcloud => 'Đang chờ ủy quyền Nextcloud…';

  @override
  String get connectAppleICloudTitle => 'Kết nối Lịch Apple iCloud';

  @override
  String get appleAccountEmail => 'Email tài khoản Apple';

  @override
  String get appleAppSpecificPassword => 'Mật khẩu dành riêng cho ứng dụng';

  @override
  String get appleAppSpecificPasswordHelp =>
      'Tạo mật khẩu dành riêng cho ứng dụng sau khi bật xác thực hai yếu tố cho tài khoản Apple.';

  @override
  String get appleAppSpecificPasswordResetWarning =>
      'Đặt lại mật khẩu tài khoản Apple sẽ thu hồi các mật khẩu dành riêng cho ứng dụng.';

  @override
  String get connectNextcloudTitle => 'Kết nối Nextcloud';

  @override
  String get nextcloudServerUrl => 'Máy chủ Nextcloud hoặc địa chỉ CalDAV';

  @override
  String get nextcloudServerUrlHelp =>
      'Nhập URL máy chủ Nextcloud hoặc dán địa chỉ CalDAV chính được sao chép từ Nextcloud.';

  @override
  String get nextcloudBrowserAuthorizationHelp =>
      'BusyMax sẽ mở trình duyệt. Phê duyệt quyền truy cập ở đó rồi quay lại BusyMax.';

  @override
  String get connectAccountAction => 'Kết nối';

  @override
  String get cancelAccountConnection => 'Hủy kết nối';

  @override
  String get nextcloudAccountRemovedRevokeFailed =>
      'Tài khoản đã bị xóa cục bộ nhưng không thể thu hồi mật khẩu ứng dụng Nextcloud.';

  @override
  String get davReauthenticationRequired =>
      'Kết nối lại tài khoản này để tiếp tục đồng bộ.';

  @override
  String get davTemporarilyUnavailable =>
      'Tài khoản này tạm thời không khả dụng.';

  @override
  String get davPermissionChanged =>
      'Quyền máy chủ đã thay đổi. Các chỉnh sửa đang chờ bị tạm dừng.';

  @override
  String get davUnsupportedServer =>
      'Máy chủ hoặc hồ sơ nhà cung cấp này không được hỗ trợ.';

  @override
  String get collectionSettings => 'Lịch và danh sách công việc';

  @override
  String get calendarContent => 'Sự kiện lịch';

  @override
  String get taskContent => 'Công việc';

  @override
  String get readOnlySharedCollection => 'Chỉ đọc';

  @override
  String get pendingLocally => 'Đang chờ cục bộ';

  @override
  String get conflictBlocked => 'Bị chặn do xung đột';

  @override
  String get authenticationBlocked => 'Bị chặn cho đến khi kết nối lại';

  @override
  String get operationFailed => 'Thao tác không thành công';

  @override
  String get keepServerVersion => 'Giữ phiên bản máy chủ';

  @override
  String get reapplyLocalChange => 'Xem lại và áp dụng lại thay đổi cục bộ';

  @override
  String get duplicateLocalItem => 'Nhân bản thành mục mới';

  @override
  String get davConnectionState => 'Trạng thái kết nối';

  @override
  String get davConnected => 'Đã kết nối';

  @override
  String get davConnecting => 'Đang kết nối…';

  @override
  String get davSignedOut => 'Đã đăng xuất';

  @override
  String davLastSuccessfulSync(String time) {
    return 'Lần đồng bộ thành công gần nhất: $time';
  }

  @override
  String get davNeverSynced => 'Chưa đồng bộ';

  @override
  String get refreshCollections => 'Làm mới lịch và danh sách công việc';

  @override
  String nextcloudServerHost(String host) {
    return 'Máy chủ: $host';
  }

  @override
  String get collectionSupportsEvents => 'Lịch sự kiện';

  @override
  String get collectionSupportsTasks => 'Danh sách công việc';

  @override
  String get collectionSupportsEventsAndTasks => 'Sự kiện và công việc';

  @override
  String get writableCollection => 'Có thể ghi';

  @override
  String get sharedCollection => 'Đã chia sẻ';

  @override
  String collectionLastSynced(String time) {
    return 'Đồng bộ lần cuối: $time';
  }

  @override
  String collectionSyncError(String code) {
    return 'Sự cố đồng bộ: $code';
  }

  @override
  String get syncConflicts => 'Xung đột đồng bộ';

  @override
  String remoteChangedAt(String time) {
    return 'Máy chủ đã thay đổi: $time';
  }

  @override
  String localPendingEdit(String summary) {
    return 'Chỉnh sửa cục bộ: $summary';
  }

  @override
  String get conflictResolutionFailed => 'Không thể giải quyết xung đột.';

  @override
  String get recurringEventScope => 'Phạm vi sự kiện lặp lại';

  @override
  String get entireSeries => 'Toàn bộ chuỗi';

  @override
  String get singleOccurrence => 'Sự kiện này';

  @override
  String get thisAndFollowingEvents => 'Sự kiện này và các sự kiện tiếp theo';

  @override
  String get thisAndFutureUnavailable => 'Nhà cung cấp này không hỗ trợ.';

  @override
  String get thisAndFutureMoveUnavailable =>
      'Không thể di chuyển an toàn sự kiện này và các sự kiện tiếp theo. Hãy chọn sự kiện này hoặc toàn bộ chuỗi.';

  @override
  String get entireSeriesMoveUnavailable =>
      'Quy tắc lặp lại không có sẵn trên thiết bị. Hãy chỉ di chuyển sự kiện này.';

  @override
  String get copyEventAndDeleteOriginal => 'Sao chép sự kiện và xóa bản gốc?';

  @override
  String copyEventMoveWarning(String source, String destination) {
    return 'BusyMax không thể di chuyển trực tiếp sự kiện này từ $source sang $destination. Ứng dụng sẽ tạo bản sao trước và chỉ xóa bản gốc sau khi sao chép thành công. ID sự kiện sẽ thay đổi; trạng thái phản hồi của người tham dự có thể bị đặt lại và lời mời hoặc thông báo hủy có thể được gửi; liên kết cuộc họp, tệp đính kèm, lời nhắc, trường riêng của nhà cung cấp và ngoại lệ lặp lại có thể không được chuyển sang.';
  }

  @override
  String get copyAndDelete => 'Sao chép và xóa';

  @override
  String get chooseRecurringEventScope =>
      'Chọn áp dụng thay đổi này cho toàn bộ chuỗi, chỉ sự kiện này hay sự kiện này và các sự kiện tiếp theo.';

  @override
  String get taskDueBeforeStart =>
      'Hạn chót không được trước thời gian bắt đầu.';

  @override
  String get taskStartDueTimeModeMismatch =>
      'Đặt giờ cho cả thời gian bắt đầu và hạn chót, hoặc đặt công việc là cả ngày.';

  @override
  String deleteCalendarConfirmation(String title) {
    return 'Xóa “$title”?';
  }

  @override
  String get setCustomCalendarName => 'Đặt tên tùy chỉnh';

  @override
  String get setAction => 'Đặt';

  @override
  String get removeFromMyCalendars => 'Xóa khỏi lịch của tôi';

  @override
  String get removeAction => 'Xóa';

  @override
  String removeOpenedSharedCalendarConfirmation(String title) {
    return 'Xóa “$title” khỏi BusyMax? Lịch và các sự kiện của chủ sở hữu sẽ không bị xóa.';
  }

  @override
  String get attachmentUploadUnresolved =>
      'Tệp có thể đã được tải lên. Làm mới danh sách tệp đính kèm để kiểm tra trước khi tải lên lại.';

  @override
  String removeCalendarConfirmation(String title) {
    return 'Xóa “$title” khỏi danh sách Google Calendar của bạn? Lịch dùng chung và các sự kiện trong đó sẽ không bị xóa.';
  }

  @override
  String get calendarCannotRemove =>
      'Không thể xóa hoặc gỡ lịch này khỏi tài khoản.';

  @override
  String get calendarPendingChangesPreventRemoval =>
      'Hãy chờ các thay đổi đang chờ của lịch này đồng bộ xong trước khi xóa hoặc gỡ lịch.';

  @override
  String get calendarSubscriptions => 'Gói đăng ký lịch';

  @override
  String get calendarSubscriptionsDescription =>
      'Thêm lịch chỉ đọc được làm mới từ URL WebCal bảo mật.';

  @override
  String get addCalendarSubscription => 'Thêm gói đăng ký lịch';

  @override
  String get subscriptionName => 'Tên cục bộ';

  @override
  String get subscriptionUrl => 'URL gói đăng ký';

  @override
  String get subscriptionUrlHelp =>
      'Nhập URL HTTPS hoặc webcal. BusyMax giữ URL đầy đủ trong bộ nhớ an toàn.';

  @override
  String get subscriptionUrlInvalid =>
      'Nhập URL HTTPS hoặc webcal hợp lệ không có thông tin người dùng hoặc phân đoạn.';

  @override
  String get subscriptionColor => 'Màu cục bộ';

  @override
  String get subscriptionColorHelp => 'Sử dụng màu sáu chữ số như #3584E4.';

  @override
  String get subscriptionColorInvalid => 'Nhập màu thập lục phân sáu chữ số.';

  @override
  String get subscriptionRefreshMode => 'Tần suất làm mới';

  @override
  String get subscriptionAutomatic => 'Tự động';

  @override
  String get subscriptionHourly => 'Hàng giờ';

  @override
  String get subscriptionSixHours => 'Mỗi sáu giờ';

  @override
  String get subscriptionDaily => 'Hàng ngày';

  @override
  String subscriptionSafeOrigin(String origin) {
    return 'Nguồn: $origin';
  }

  @override
  String get subscriptionSafeOriginUnavailable =>
      'Nhập URL hợp lệ để xem trước nguồn an toàn.';

  @override
  String get subscriptionReadOnly => 'Gói đăng ký chỉ đọc';

  @override
  String get subscriptionNeverRefreshed => 'Chưa làm mới';

  @override
  String subscriptionLastRefresh(String time) {
    return 'Lần làm mới thành công gần nhất: $time';
  }

  @override
  String subscriptionNextRefresh(String time) {
    return 'Lần làm mới tiếp theo: $time';
  }

  @override
  String get subscriptionStatusHealthy => 'Đã cập nhật';

  @override
  String subscriptionStatusIssue(String code) {
    return 'Sự cố làm mới: $code';
  }

  @override
  String get refreshNow => 'Làm mới ngay';

  @override
  String get unsubscribe => 'Hủy đăng ký';

  @override
  String unsubscribeCalendarTitle(String name) {
    return 'Hủy đăng ký “$name”?';
  }

  @override
  String get unsubscribeCalendarConfirmation =>
      'Thao tác này xóa gói đăng ký cục bộ và các sự kiện đã lưu trong bộ nhớ đệm. Lịch đã xuất bản không thay đổi.';

  @override
  String get addSubscriptionAction => 'Thêm gói đăng ký';

  @override
  String subscriptionOperationFailed(String error) {
    return 'Gói đăng ký lịch không thành công: $error';
  }

  @override
  String get subscriptions => 'Gói đăng ký';

  @override
  String get calendarImport => 'Nhập lịch';

  @override
  String get calendarImportDescription =>
      'Chọn tệp, xem lại các sự kiện rồi chọn lịch có thể ghi để nhận chúng.';

  @override
  String get importIcsFile => 'Nhập tệp .ics';

  @override
  String get importIcsPreview => 'Nhập sự kiện lịch';

  @override
  String importEventsFound(int count) {
    return 'Bộ sự kiện có thể nhập: $count';
  }

  @override
  String importInvalidEvents(int count) {
    return 'Sự kiện không hợp lệ: $count';
  }

  @override
  String importFieldsOmitted(String fields) {
    return 'Cố ý bỏ qua: $fields';
  }

  @override
  String get noWritableCalendars => 'Không có lịch đích có thể ghi.';

  @override
  String get importDestinationCalendar => 'Lịch đích';

  @override
  String get importIcsConfirm => 'Nhập sự kiện';

  @override
  String get importIcsComplete => 'Đã nhập xong';

  @override
  String importQueued(int count) {
    return 'Đã nhập hoặc xếp hàng: $count';
  }

  @override
  String importDuplicatesSkipped(int count) {
    return 'Đã bỏ qua bản sao: $count';
  }

  @override
  String importUnsupportedSets(int count) {
    return 'Bộ lặp lại không được hỗ trợ: $count';
  }

  @override
  String importIcsFailed(String error) {
    return 'Không thể nhập tệp lịch: $error';
  }

  @override
  String get networkOffline => 'Ngoại tuyến';

  @override
  String get networkOfflineDescription =>
      'Các thay đổi sẽ được đồng bộ khi kết nối được khôi phục.';

  @override
  String get networkOfflineTryAgain =>
      'Bạn đang ngoại tuyến. Hãy kết nối Internet rồi thử lại.';

  @override
  String repeatOnMonthDaysSummaryMultiple(String days) {
    return 'vào các ngày $days trong tháng';
  }

  @override
  String get repeatSummarySeparator => ' ';

  @override
  String repeatMonthDayValue(String day) {
    return '$day';
  }

  @override
  String repeatWeekdayListPair(String first, String second) {
    return '$first và $second';
  }

  @override
  String repeatWeekdayListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatMonthDayListPair(String first, String second) {
    return '$first và $second';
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
    return '$first và $second';
  }

  @override
  String repeatYearlyMonthDayListStart(String first, String rest) {
    return '$first, $rest';
  }

  @override
  String repeatYearlyMonthListPair(String first, String second) {
    return '$first và $second';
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
    return '$frequency vào ngày $day $month';
  }

  @override
  String repeatYearlyOnMonthDaysSummary(
    String frequency,
    String month,
    String days,
  ) {
    return '$frequency vào các ngày $days của $month';
  }

  @override
  String repeatYearlyInMonthsOnMonthDaySummary(
    String frequency,
    String months,
    String day,
  ) {
    return '$frequency vào ngày $day của $months';
  }

  @override
  String repeatYearlyInMonthsOnMonthDaysSummary(
    String frequency,
    String months,
    String days,
  ) {
    return '$frequency vào các ngày $days của $months';
  }

  @override
  String repeatYearlyOnOrdinalSummary(
    String frequency,
    String month,
    String position,
    String days,
  ) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': 'đầu tiên',
      'second': 'thứ hai',
      'third': 'thứ ba',
      'fourth': 'thứ tư',
      'fifth': 'thứ năm',
      'secondToLast': 'áp chót',
      'last': 'cuối cùng',
      'other': '',
    });
    return '$frequency vào $days $_temp0 của $month';
  }

  @override
  String repeatYearlyInMonthsOnOrdinalSummary(
    String frequency,
    String months,
    String position,
    String days,
  ) {
    String _temp0 = intl.Intl.selectLogic(position, {
      'first': 'đầu tiên',
      'second': 'thứ hai',
      'third': 'thứ ba',
      'fourth': 'thứ tư',
      'fifth': 'thứ năm',
      'secondToLast': 'áp chót',
      'last': 'cuối cùng',
      'other': '',
    });
    return '$frequency vào $days $_temp0 của $months';
  }

  @override
  String get searchFilters => 'Bộ lọc tìm kiếm';

  @override
  String get searchType => 'Loại';

  @override
  String get searchDate => 'Ngày';

  @override
  String get searchAnyDate => 'Mọi ngày (dữ liệu đã tải)';

  @override
  String get eventLink => 'Liên kết sự kiện';

  @override
  String get eventLinkOpenFailed => 'Không thể mở liên kết.';

  @override
  String get scheduleRangeIncomplete =>
      'Không thể kiểm tra một số sự kiện. Đang hiển thị dữ liệu đã tải.';

  @override
  String get searchThisWeek => 'Tuần này';

  @override
  String get searchCustomRange => 'Khoảng tùy chọn';

  @override
  String get searchTaskStatus => 'Trạng thái công việc';

  @override
  String get searchTaskDue => 'Hạn công việc';

  @override
  String get searchAnyDueState => 'Mọi trạng thái hạn';

  @override
  String get searchNoDueDate => 'Không có hạn';

  @override
  String get searchPerson => 'Người';

  @override
  String get searchSources => 'Nguồn';

  @override
  String get searchClearFilters => 'Đặt lại bộ lọc';

  @override
  String get searchFiltersAction => 'Bộ lọc';

  @override
  String get searchNoSources => 'Không có nguồn nào hiển thị';

  @override
  String get searchClearText => 'Xóa văn bản';

  @override
  String get openSharedCalendar => 'Mở lịch chính được chia sẻ';

  @override
  String get manageCalendarSharing => 'Quản lý chia sẻ lịch';

  @override
  String get shareRecipientEmail => 'Email người nhận';

  @override
  String get shareRole => 'Vai trò truy cập';

  @override
  String get addCalendarShare => 'Thêm quyền truy cập';

  @override
  String get sharingRefreshFailed =>
      'Đã thay đổi chia sẻ nhưng không thể làm mới danh sách quyền. Hãy tải lại trước khi thay đổi tiếp.';

  @override
  String get sharingRateLimited =>
      'Việc chia sẻ đang tạm thời bị giới hạn. Hãy thử lại sau khi hết thời gian chờ.';

  @override
  String get attachmentUploadRateLimited =>
      'Việc tải tệp đính kèm lên đang tạm thời bị giới hạn. Hãy thử lại sau khi hết thời gian chờ.';

  @override
  String get sharingPermissionUnavailable =>
      'Không có quyền chia sẻ cho lịch này.';

  @override
  String get calendarShareFreeBusy => 'Chỉ xem bận/rảnh';

  @override
  String get calendarShareLimitedRead => 'Đọc thông tin hạn chế';

  @override
  String get calendarShareRead => 'Đọc mọi thông tin';

  @override
  String get calendarShareWrite => 'Chỉnh sửa sự kiện';

  @override
  String get calendarShareWriteWithoutPrivate =>
      'Chỉnh sửa không xem thông tin riêng tư';

  @override
  String get calendarShareOwner => 'Chủ sở hữu';

  @override
  String get eventLabel => 'Nhãn sự kiện';

  @override
  String get loadOutlookCategories => 'Tải danh mục Outlook';

  @override
  String get outlookCategoriesUnavailable =>
      'Không có danh mục Outlook; các mục đã gán vẫn được giữ nguyên.';

  @override
  String get googleEventType => 'Loại sự kiện';

  @override
  String get googleRegularEvent => 'Sự kiện thường';

  @override
  String get googleFocusTime => 'Thời gian tập trung';

  @override
  String get googleOutOfOffice => 'Vắng mặt';

  @override
  String get googleWorkingLocation => 'Nơi làm việc';

  @override
  String get googleDeclineInvitations => 'Từ chối lời mời trùng lịch';

  @override
  String get googleDeclineNone => 'Không từ chối';

  @override
  String get googleDeclineNew => 'Từ chối lời mời mới';

  @override
  String get googleDeclineAll => 'Từ chối mọi lời mời trùng lịch';

  @override
  String get googleDeclineMessage => 'Lời nhắn từ chối';

  @override
  String get googleChatStatus => 'Trạng thái trò chuyện';

  @override
  String get googleChatAvailable => 'Có mặt';

  @override
  String get googleChatDoNotDisturb => 'Không làm phiền';

  @override
  String get googleWorkAtHome => 'Nhà';

  @override
  String get googleWorkAtOffice => 'Văn phòng';

  @override
  String get googleWorkAtCustomLocation => 'Địa điểm tùy chỉnh';

  @override
  String get googleWorkLocationLabel => 'Tên địa điểm';

  @override
  String get googleStatusPrimaryOnly =>
      'Sự kiện trạng thái Google yêu cầu lịch Google chính của bạn.';

  @override
  String unknownEventLabel(String id) {
    return 'Nhãn không xác định ($id)';
  }

  @override
  String get calendarOwnerEmail => 'Email của chủ sở hữu lịch';

  @override
  String registrationSetupTitle(String provider) {
    return 'Thiết lập $provider';
  }

  @override
  String get registrationSetupGuide => 'Hướng dẫn thiết lập';

  @override
  String get registrationMicrosoftInstructions =>
      'Dùng đăng ký ứng dụng công khai trong đối tượng thuê Entra cho phép đăng ký. Nhập ID ứng dụng và loại tài khoản. Không cần bí mật ứng dụng.';

  @override
  String get registrationImportGoogle =>
      'Nhập thông tin xác thực OAuth của Google';

  @override
  String get registrationValidate => 'Kiểm tra đăng ký';

  @override
  String get registrationAuthorize => 'Cấp quyền trong trình duyệt';

  @override
  String get registrationClientId => 'ID ứng dụng/khách';

  @override
  String get registrationTenantId => 'ID đối tượng thuê';

  @override
  String get registrationAudience => 'Tài khoản được hỗ trợ';

  @override
  String get registrationBothAudience => 'Tài khoản cá nhân và tổ chức';

  @override
  String get registrationOrganizationAudience => 'Tài khoản tổ chức';

  @override
  String get registrationPersonalAudience => 'Tài khoản cá nhân';

  @override
  String get registrationTenantAudience => 'Một đối tượng thuê tổ chức';

  @override
  String registrationSummary(String clientId) {
    return 'Đăng ký: $clientId';
  }

  @override
  String get registrationMigrate => 'Chuyển đổi ngay';

  @override
  String get registrationReplace => 'Thay đăng ký';

  @override
  String registrationRetirementNotice(String provider, String setup) {
    return 'Tài khoản này dùng đăng ký $provider gốc dành cho tài khoản hiện có. Để thay thế, thiết lập $setup và kết nối lại tài khoản. Lịch, tác vụ và thay đổi cục bộ sẽ được giữ nguyên.';
  }

  @override
  String get registrationContinue => 'Tiếp tục dùng tài khoản này';

  @override
  String get registrationGoogleProject => 'Dự án Google Cloud';

  @override
  String get registrationMicrosoftApp => 'Đăng ký ứng dụng Microsoft';

  @override
  String get registrationUserOwned => 'Đăng ký do người dùng cung cấp';

  @override
  String get registrationShared => 'Đăng ký chung (chuyển tiếp)';

  @override
  String get registrationUnresolved =>
      'Chưa xác định nguồn đăng ký. Dữ liệu tài khoản được giữ lại.';

  @override
  String get registrationOfficialDocumentation => 'Tài liệu chính thức';

  @override
  String registrationAndroidIdentity(
    String packageName,
    String signatureHash,
    String redirectUri,
  ) {
    return 'Gói: $packageName\nMã băm chữ ký: $signatureHash\nURI chuyển hướng: $redirectUri';
  }

  @override
  String get oauthRegistrationRejected =>
      'Kiểm tra loại ứng dụng khách, tài khoản được hỗ trợ, quyền và chuyển hướng của đăng ký. Chọn lại cấu hình nếu đã nhập từ tệp.';

  @override
  String get oauthAuthorizationCodeUnusable =>
      'Không thể hoàn tất lần cấp quyền này. Bắt đầu lại; kết nối hiện tại được giữ nguyên.';

  @override
  String get oauthPermissionRefused =>
      'Việc cấp quyền bị từ chối hoặc thiếu quyền bắt buộc. Thử lại và cấp các quyền cần thiết.';

  @override
  String get oauthProviderThrottled =>
      'Nhà cung cấp đang giới hạn yêu cầu. Hãy chờ trước khi thử lại; kết nối hiện tại được giữ nguyên.';

  @override
  String get oauthProviderTemporaryFailure =>
      'Sự cố tạm thời của nhà cung cấp khiến việc cấp quyền không hoàn tất. Thử lại; kết nối hiện tại được giữ nguyên.';

  @override
  String get oauthAuthorizationTimedOut =>
      'Việc cấp quyền đã hết thời gian. Thử lại và chọn lại cấu hình nếu đã nhập từ tệp.';

  @override
  String get oauthWrongAccount =>
      'Cấp quyền cho tài khoản đã chọn để kết nối lại. Kết nối hiện tại được giữ nguyên.';

  @override
  String get oauthSecureStorageUnavailable =>
      'Không thể truy cập kho lưu trữ bảo mật. Khôi phục quyền truy cập rồi thử lại.';

  @override
  String get oauthRevokedRemovalIncomplete =>
      'Quyền truy cập từ xa đã bị thu hồi nhưng chưa thể hoàn tất việc dọn dẹp tài khoản. Khởi động lại BusyMax để thử khôi phục cục bộ.';

  @override
  String get addAccount => 'Thêm tài khoản';

  @override
  String get registrationConnect => 'Kết nối';

  @override
  String get registrationBack => 'Quay lại';

  @override
  String get registrationReplaceGoogle => 'Thay JSON OAuth máy tính';

  @override
  String get registrationSelectedConfiguration => 'Cấu hình đã chọn';

  @override
  String get registrationDirectoryId => 'ID thư mục/đối tượng thuê';

  @override
  String get registrationInvalidId => 'Nhập UUID hợp lệ.';

  @override
  String get registrationExpired =>
      'Cấu hình này đã hết hạn. Nhập lại hoặc sửa các trường đăng ký trước khi kết nối.';

  @override
  String get registrationOwnProjectRequired =>
      'Chọn đăng ký từ dự án hoặc đối tượng thuê của bạn.';

  @override
  String get registrationSetupFailed =>
      'Không thể hoàn tất thiết lập. Hãy thử lại.';

  @override
  String get registrationLinkFailed =>
      'Không thể mở liên kết. Kiểm tra trình duyệt và thử lại.';

  @override
  String get registrationPermissions => 'Quyền truy cập';

  @override
  String get registrationDesktopClient => 'Ứng dụng máy tính';

  @override
  String get registrationOpenGoogleConsole => 'Mở Google Cloud Console';

  @override
  String get registrationGoogleAudienceHelp =>
      'Yêu cầu Google về xuất bản và người dùng thử nghiệm';

  @override
  String get registrationDesktopHelp => 'Hướng dẫn đăng ký ứng dụng máy tính';

  @override
  String get registrationOpenEntra => 'Mở trung tâm quản trị Microsoft Entra';

  @override
  String get registrationGuideGoogleProject =>
      'Mở Google Cloud Console. Dùng bộ chọn dự án ở trên cùng để chọn dự án của bạn, hoặc chọn New project, nhập tên rồi chọn Create. Giữ dự án này được chọn trong các bước tiếp theo.';

  @override
  String get registrationGuideGoogleClient =>
      'Ứng dụng máy tính → Desktop app → JSON → Nhập thông tin xác thực OAuth của Google → Kết nối';

  @override
  String get registrationGuideMicrosoftApp =>
      'Đăng nhập trung tâm quản trị Microsoft Entra. Dùng Settings để chọn đối tượng thuê cho phép bạn đăng ký ứng dụng. Mở Entra ID → App registrations → New registration. Nhập BusyMax vào Name rồi chọn loại tài khoản ở bước tiếp theo. Nếu đăng ký bị chặn, hãy xin quyền truy cập từ quản trị viên đối tượng thuê.';

  @override
  String get registrationGuideMicrosoftRedirect =>
      'Trong đăng ký, mở Authentication → Add a platform → Mobile and desktop applications. Chọn hoặc nhập URI chuyển hướng bên dưới rồi chọn Configure để lưu. BusyMax dùng trình duyệt hệ thống. Không cần bí mật máy khách.';

  @override
  String get registrationGuideMicrosoftPermissions =>
      'Mở API permissions → Add a permission → Microsoft Graph → Delegated permissions. Tìm và chọn từng phạm vi bên dưới rồi chọn Add permissions. Giữ User.Read nếu đã có. Nếu tổ chức yêu cầu sự đồng ý của quản trị viên, hãy nhờ quản trị viên dùng Grant admin consent cho đối tượng thuê.';

  @override
  String get registrationGuideMicrosoftConnect =>
      'Chọn Quay lại để trở về biểu mẫu. Dán Application (client) ID và chọn Tài khoản được hỗ trợ giống đăng ký. Với Một đối tượng thuê tổ chức, dán cả Directory (tenant) ID. Chọn Kết nối và đăng nhập tài khoản mong muốn trong trình duyệt. BusyMax kiểm tra các trường cục bộ; Microsoft yêu cầu sự đồng ý khi đăng nhập trong trình duyệt.';

  @override
  String get registrationGoogleImportFailed =>
      'Không thể nhập tệp này. Chọn JSON OAuth máy tính hợp lệ. Lựa chọn hợp lệ trước đó được giữ lại.';

  @override
  String get registrationGoogleSetupInstructions =>
      'Hướng dẫn thiết lập Google';

  @override
  String get registrationMicrosoftSetupInstructions =>
      'Hướng dẫn thiết lập Microsoft';

  @override
  String get registrationDesktopConfiguration => 'Cấu hình OAuth cho máy tính';

  @override
  String get registrationNoFileSelected => 'Chưa chọn tệp';

  @override
  String get registrationChooseFile => 'Chọn tệp…';

  @override
  String get registrationReplaceFile => 'Thay thế…';

  @override
  String get registrationGoogleIntroduction =>
      'Chọn tệp JSON OAuth cho máy tính từ dự án Google Cloud của riêng bạn.';

  @override
  String get registrationMicrosoftIntroduction =>
      'Nhập thông tin đăng ký ứng dụng Microsoft của riêng bạn.';

  @override
  String get registrationSetupInstructions => 'Hướng dẫn thiết lập';

  @override
  String get registrationInstructionsDescription =>
      'Tạo cấu hình cần thiết để kết nối tài khoản.';

  @override
  String get registrationEnableApis => 'Bật Calendar và Tasks';

  @override
  String get registrationConsentScreen => 'Thiết lập màn hình đồng ý';

  @override
  String get registrationAppName => 'Tên ứng dụng';

  @override
  String get registrationScopes => 'Phạm vi';

  @override
  String get registrationRedirectUri => 'URI chuyển hướng';

  @override
  String get registrationOpenApiLibrary => 'Mở Thư viện API Google';

  @override
  String get registrationOpenBranding =>
      'Mở Branding trong Google Auth Platform';

  @override
  String get registrationOpenDataAccess =>
      'Mở Data Access trong Google Auth Platform';

  @override
  String get registrationOpenClients => 'Mở Clients trong Google Auth Platform';

  @override
  String get registrationOpenEntraAuthentication =>
      'Mở đăng ký ứng dụng Entra để thiết lập Authentication';

  @override
  String get registrationOpenEntraPermissions =>
      'Mở đăng ký ứng dụng Entra để thiết lập API permissions';

  @override
  String get registrationCopy => 'Sao chép';

  @override
  String get registrationCopyAll => 'Sao chép tất cả';

  @override
  String get registrationGuideGoogleApis =>
      'Bật API Calendar hoặc Tasks cho các dịch vụ đã chọn. Chỉ cấp quyền đã chọn.';

  @override
  String get registrationGuideMicrosoftAudience =>
      'Trong Supported account types, chọn Personal accounts only cho tài khoản cá nhân, Multiple Entra ID tenants cho tài khoản tổ chức, Any Entra ID Tenant + Personal Microsoft accounts cho cả hai, hoặc Single tenant only cho thư mục này. Chọn Register. Trong Overview, sao chép Application (client) ID; với một đối tượng thuê, sao chép cả Directory (tenant) ID. Chọn mục Tài khoản được hỗ trợ tương ứng trong BusyMax.';

  @override
  String get registrationConnectBusyMax => 'Kết nối bằng BusyMax';

  @override
  String get registrationRecommended => 'Được đề xuất';

  @override
  String get registrationOtherMethods => 'Các cách kết nối khác';

  @override
  String get registrationMicrosoftCustom => 'Đăng ký ứng dụng tùy chỉnh';

  @override
  String get registrationMethodsIntroduction =>
      'Chọn cách kết nối tài khoản của bạn.';

  @override
  String get registrationCustomDescription => 'Dùng đăng ký do bạn quản lý.';

  @override
  String get registrationSharedUnavailable =>
      'Kết nối bằng BusyMax không khả dụng trong bản dựng này. Bạn có thể dùng cách kết nối khác bên dưới.';

  @override
  String get registrationBusyMaxManaged => 'Đăng ký do BusyMax quản lý';

  @override
  String get registrationBranding => 'Cấu hình thương hiệu và miền';

  @override
  String get registrationPublishing => 'Xuất bản để sử dụng thông thường';

  @override
  String get registrationOpenAudience => 'Mở Audience của Google Auth Platform';

  @override
  String get registrationGuideWorkspaceProject =>
      'Xin Desktop OAuth JSON từ quản trị viên hoặc mở Google Cloud Console và chọn dự án thuộc tổ chức Google Workspace của bạn. Để tạo dự án, mở Quản lý tài nguyên → Tạo dự án, nhập Tên dự án, chọn tổ chức hoặc thư mục của tổ chức trong Tài nguyên mẹ rồi chọn Tạo. Chọn dự án đó cho các bước tiếp theo. Việc tạo cần Project Creator, cấu hình OAuth cần OAuth Config Editor, và bật API cần Service Usage Admin hoặc quyền tương đương. Nhờ quản trị viên trợ giúp nếu bị chặn.';

  @override
  String get registrationGuideGoogleBranding =>
      'Trong Branding → App domain, thêm miền được ủy quyền của dự án trước URL trang chủ, quyền riêng tư và điều khoản dịch vụ, rồi Save. Ứng dụng External trong sản xuất cần các liên kết này. Dùng miền bạn sở hữu và xác minh quyền sở hữu trong Search Console khi Google yêu cầu xác minh thương hiệu. Liên kết quyền riêng tư BusyMax không chứng minh dự án của bạn sở hữu busystack.org.';

  @override
  String get registrationGuideGooglePublishing =>
      'Trong Audience, chọn Publish app và xác nhận In production. Không để sử dụng thông thường ở Testing: các ủy quyền Calendar/Tasks và mã làm mới này hết hạn sau bảy ngày. Xuất bản và xác minh là hai việc riêng. Sử dụng cá nhân dưới 100 người có thể được miễn xác minh, với cảnh báo và giới hạn người dùng; phân phối rộng hơn có thể cần phê duyệt thương hiệu và phạm vi. Ủy quyền sản xuất vẫn có thể hết hạn hoặc bị thu hồi.';

  @override
  String get registrationGuideWorkspacePermissions =>
      'Xem các phạm vi này với quản trị viên. Ứng dụng Internal không cần liệt kê phạm vi trên màn hình đồng ý. Nếu được yêu cầu, mở Data Access → Add or remove scopes, thêm giá trị rồi Update và Save. Kiểm soát quản trị vẫn có thể hạn chế ủy quyền.';

  @override
  String get registrationGuideMicrosoftOptionalPermissions =>
      'Quyền lịch dùng chung và danh mục được yêu cầu riêng khi bật các tính năng tùy chọn; không thêm chúng vào thiết lập bắt buộc ở trên.';

  @override
  String get registrationGuideWorkspaceAudience =>
      'Vào Google Auth Platform → Branding. Nếu chưa bắt đầu thiết lập, chọn Get started. Nhập BusyMax vào App name, chọn User support email của bạn rồi chọn Next. Trong Audience, chọn Internal. Chọn Next, nhập email vào Contact Information rồi chọn Next. Chấp nhận User Data Policy rồi chọn Continue và Create. Nếu đã thiết lập, kiểm tra Branding và Audience.\n\nInternal chỉ cho phép tài khoản thuộc tổ chức mẹ của dự án, chịu kiểm soát của quản trị viên. Không cần danh sách người dùng thử. BusyMax không thể xác minh các thiết lập này từ JSON tải xuống.';

  @override
  String get contactsTitle => 'Danh bạ';

  @override
  String get contactsLinkedDescription =>
      'Dùng các liên hệ đã lưu đệm của tài khoản này khi thêm khách vào sự kiện.';

  @override
  String get contactsEnableSuggestions => 'Bật gợi ý liên hệ';

  @override
  String get contactsReadOnlyUse => 'Danh bạ chỉ đọc để gợi ý người tham dự';

  @override
  String get contactsReadPermissionDescription =>
      'Yêu cầu quyền chỉ đọc danh bạ';

  @override
  String get contactsSuggestionsEnabled => 'Đã bật gợi ý liên hệ';

  @override
  String get contactsNeedsAttention => 'Danh bạ cần được chú ý';

  @override
  String get contactsDisableForAccount => 'Tắt danh bạ cho tài khoản này';

  @override
  String get contactsOnlyDescription =>
      'Các nguồn này độc lập với tài khoản lịch và công việc.';

  @override
  String get contactsAddCardDav => 'Thêm danh bạ CardDAV';

  @override
  String get contactsAddNextcloud => 'Thêm danh bạ Nextcloud';

  @override
  String get contactsUseForAttendees => 'Dùng để gợi ý người tham dự';

  @override
  String get contactsServerUrlLabel => 'URL máy chủ HTTPS';

  @override
  String get contactsUsernameLabel => 'Tên người dùng';

  @override
  String get contactsPasswordLabel => 'Mật khẩu';

  @override
  String get accountReconnectRequired =>
      'Kết nối lại tài khoản này để tiếp tục đồng bộ.';

  @override
  String get googleReconnectRequired =>
      'Kết nối lại tài khoản Google để tiếp tục đồng bộ lịch và công việc.';

  @override
  String get reconnectGoogleAccount => 'Kết nối lại tài khoản Google';

  @override
  String get reconnectAccount => 'Kết nối lại tài khoản này';

  @override
  String reconnectSelectedAccount(String account) {
    return 'Kết nối lại $account. Lịch, công việc và thay đổi cục bộ đang chờ sẽ được giữ lại.';
  }

  @override
  String get googleIdentityUnverified =>
      'Không thể xác minh danh tính của kết nối Google cũ này. Lịch, công việc và thay đổi đang chờ được giữ lại. Thêm một kết nối Google riêng để đồng bộ an toàn. Thay đổi đang chờ vẫn thuộc tài khoản gốc.';

  @override
  String get addSeparateGoogleAccount => 'Thêm kết nối Google riêng';

  @override
  String seriesPatternChangeConfirmation(String before, String after) {
    return 'Thay đổi kiểu lặp có thể thêm hoặc xóa ngày.\n\nHiện tại: $before\nĐề xuất: $after\n\nLưu kiểu lặp này?';
  }

  @override
  String get connectedAccounts => 'Tài khoản đã kết nối';

  @override
  String get contactsIndependentAccounts => 'Tài khoản danh bạ độc lập';

  @override
  String get contactsNextcloudReuse =>
      'Gợi ý liên hệ dùng lại thông tin xác thực hiện có của tài khoản qua tích hợp danh bạ chỉ đọc.';

  @override
  String get contactsRetrySync => 'Thử đồng bộ danh bạ lại';

  @override
  String get contactsPreferenceFailed =>
      'Không thể lưu tùy chọn nguồn danh bạ.';

  @override
  String get contactsSuggestionsDisabled => 'Đã tắt gợi ý liên hệ';

  @override
  String get contactsSyncFailed =>
      'Không thể đồng bộ danh bạ. Thử lại hoặc kết nối lại tài khoản nếu quyền đã hết hạn.';

  @override
  String get registrationRecoveryDescription =>
      'Đăng ký đã lưu hoặc liên kết thông tin xác thực không khả dụng hoặc bị từ chối. Hãy thay thế rõ ràng đăng ký của tài khoản này để khôi phục; dữ liệu hiện có được giữ lại.';

  @override
  String get revalidateAccount => 'Xác minh lại kết nối';

  @override
  String get openSharedPrimaryDescription =>
      'Mở lịch chính của chủ sở hữu được chỉ định. Các lịch chia sẻ khác được tìm qua đồng bộ tài khoản thông thường.';

  @override
  String get showInBusyMax => 'Hiện trong BusyMax';

  @override
  String get showInGoogleCalendarList => 'Hiện trong danh sách lịch Google';

  @override
  String get googleVisibilityHelp =>
      'Lựa chọn BusyMax là cục bộ. Chế độ hiển thị Google thay đổi danh sách trên Google; lịch bị ẩn không thể hiển thị trong BusyMax.';

  @override
  String get primaryCalendarVisibilityExplanation =>
      'Lịch chính Google luôn nằm trong danh sách.';

  @override
  String get accountsLoading => 'Đang tải tài khoản…';

  @override
  String get accountsLoadFailed =>
      'Không thể tải tài khoản. Hãy mở lại Tài khoản.';

  @override
  String get collectionsLoading => 'Đang tải bộ sưu tập…';

  @override
  String get collectionsLoadFailed =>
      'Không thể tải bộ sưu tập. Dữ liệu đệm được giữ; hãy thử đồng bộ lại.';

  @override
  String get collectionsNotDiscovered =>
      'Chưa hoàn tất phát hiện. Hãy làm mới hoặc kết nối lại tài khoản.';

  @override
  String get collectionsEmpty => 'Không tìm thấy bộ sưu tập.';

  @override
  String get accountReadyToSync => 'Sẵn sàng đồng bộ';

  @override
  String get accountSyncProblem => 'Đồng bộ cần được xử lý';

  @override
  String get accountServiceUnreachable => 'Không thể kết nối với dịch vụ';

  @override
  String get accountSyncDetails => 'Chi tiết đồng bộ';

  @override
  String get accountReconnectStatus => 'Cần kết nối lại';

  @override
  String get accountRegistrationStatus => 'Đăng ký ứng dụng cần được xử lý';

  @override
  String get collectionsUnavailable => 'Bộ sưu tập không khả dụng';

  @override
  String get accountContactSuggestions =>
      'Đề xuất khách từ danh bạ của tài khoản này';

  @override
  String get accountLoadingSignInSettings => 'Đang tải cài đặt đăng nhập…';

  @override
  String get contactsNoAddressBooks => 'Không có sổ địa chỉ nào khả dụng';

  @override
  String get contactsSourcesUnavailable => 'Không thể tải sổ địa chỉ';

  @override
  String get syncNoRecord => 'Chưa ghi nhận thời điểm đồng bộ thành công';

  @override
  String get cachedSyncError => 'Đồng bộ thất bại; dữ liệu đệm có thể đã cũ.';

  @override
  String get calendarRemotePending => 'Đang chờ đổi chế độ hiển thị Google';

  @override
  String get calendarRemoteFailed =>
      'Thay đổi khả năng hiển thị trên Google không thành công. Trạng thái Google được xác nhận gần nhất đang hiển thị. BusyMax vẫn áp dụng thay đổi đang chờ. Hãy thử lại hoặc hủy thay đổi.';

  @override
  String discardCalendarSettingsConfirmation(String calendar, String settings) {
    return 'Hủy các thay đổi đang chờ của “$calendar”?\n\nCác cài đặt sau sẽ trở về giá trị trước đó:\n$settings\n\nLựa chọn lịch trong BusyMax của bạn được giữ nguyên. Không có thay đổi nào được gửi đến Google.';
  }

  @override
  String get sharedCalendarUnavailable =>
      'Không thể truy cập; đang hiện dữ liệu đệm. Thử đồng bộ lại hoặc xóa khỏi danh sách lịch.';

  @override
  String get invalidCollectionColor =>
      'Nhập màu thập lục phân gồm sáu hoặc tám chữ số, bắt đầu bằng #.';

  @override
  String get invalidCollectionOrder => 'Nhập số nguyên.';

  @override
  String get invalidCollectionTimezone =>
      'Nhập tài liệu múi giờ lịch hợp lệ chứa VTIMEZONE và TZID.';

  @override
  String get invalidCollectionValue => 'Sửa giá trị này trước khi lưu.';

  @override
  String get accountAlreadyConnected =>
      'Tài khoản này đã kết nối. Hãy dùng thao tác kết nối lại của tài khoản.';

  @override
  String get nextcloudRemovalAuthorizationDescription =>
      'BusyMax cũng sẽ thử thu hồi mật khẩu ứng dụng Nextcloud của tài khoản này. Việc xóa cục bộ vẫn có thể thành công dù thu hồi thất bại.';

  @override
  String get dailySummaryTime => 'Giờ tóm tắt hằng ngày';

  @override
  String get reminderTimeInPast =>
      'Chọn phút hiện tại hoặc thời gian nhắc trong tương lai.';

  @override
  String get notificationsBlocked =>
      'Android đang chặn thông báo hoặc một danh mục thông báo. Lời nhắc đã được lưu. Hãy kiểm tra cài đặt thông báo của hệ thống.';

  @override
  String get notificationsAllowed =>
      'Cài đặt hệ thống cho phép thông báo BusyMax.';

  @override
  String get notificationsUnknown =>
      'Không có trạng thái gửi thông báo. Hãy kiểm tra cài đặt hệ thống.';

  @override
  String get notificationExactAlarms => 'Quyền báo thức chính xác đã được bật.';

  @override
  String get notificationInexactAlarms =>
      'Không có quyền báo thức chính xác. Android có thể gửi lời nhắc muộn hơn.';

  @override
  String get dailySummaryScope => 'Tất cả tài khoản';

  @override
  String get notificationsSystemBlocked =>
      'Cài đặt thông báo của hệ thống đang chặn BusyMax. Lời nhắc đã được lưu.';

  @override
  String get notificationItemUnavailable =>
      'Lời nhắc này không còn khả dụng. Mục có thể đã được thay đổi hoặc xóa.';

  @override
  String clearCompletedGoogleConfirmation(
    String list,
    String account,
    int count,
  ) {
    return 'Xóa các công việc đã hoàn thành trong “$list” ($account)?\n\nGoogle Tasks sẽ xóa hoặc ẩn các mục đã hoàn thành. Hiện đã hoàn thành: $count.';
  }

  @override
  String clearCompletedNextcloudConfirmation(
    String list,
    String account,
    int count,
  ) {
    return 'Xóa $count cây công việc gốc đã đóng khỏi “$list” ($account)?\n\nCác công việc con cũng sẽ bị xóa.';
  }

  @override
  String get taskMoveAfterSaveFailed =>
      'Các chỉnh sửa đã được lưu nhưng không thể di chuyển công việc. Hãy thử di chuyển lại.';

  @override
  String get taskDraftConflict =>
      'Công việc này đã thay đổi kể từ khi bạn mở. Các chỉnh sửa được giữ lại. Hãy xem công việc mới nhất trước khi thử lại.';

  @override
  String get taskUnavailableDraftRetained =>
      'Công việc này không khả dụng. Các thay đổi chưa lưu được giữ lại.';

  @override
  String get taskDurationRequiresStart =>
      'Đặt thời hạn trước khi xóa thời điểm bắt đầu của công việc có thời lượng.';

  @override
  String get privateServerCertificates => 'Chứng chỉ máy chủ riêng';

  @override
  String get reviewServerCertificate => 'Xem xét chứng chỉ máy chủ';

  @override
  String get certificateStandard => 'HTTPS tiêu chuẩn';

  @override
  String get certificatePrivateCa => 'Cơ quan chứng thực riêng';

  @override
  String get certificatePinnedLeaf => 'Chứng chỉ tự ký được ghim';

  @override
  String get certificateImportCa => 'Nhập CA riêng';

  @override
  String get certificateReplacePin => 'Xem xét chứng chỉ thay thế';

  @override
  String get certificateUseStandard => 'Trở về HTTPS tiêu chuẩn';

  @override
  String get certificateApprove => 'Phê duyệt chính sách chứng chỉ này';

  @override
  String get certificateReject => 'Từ chối';

  @override
  String get certificatePrevious => 'Chứng chỉ đã phê duyệt trước đây';

  @override
  String get certificateInvalid =>
      'Chứng chỉ hoặc cấu hình CA riêng không hợp lệ';

  @override
  String get certificateFirstUseWarning =>
      'Chỉ mã hóa không xác minh được danh tính máy chủ trong lần dùng đầu. Trước khi phê duyệt, hãy so sánh dấu vân tay SHA-256 qua kênh quản trị viên độc lập đáng tin cậy.';

  @override
  String get certificateRenewalHelp =>
      'Ưu tiên CA riêng: chứng chỉ máy chủ có thể được gia hạn dưới CA đó. Mỗi thay đổi chứng chỉ được ghim đều cần xem xét rõ ràng, kể cả khi dùng cùng khóa. Chứng chỉ công khai được gia hạn bình thường.';

  @override
  String get certificateBrowserBoundary =>
      'Việc ủy quyền dùng trình duyệt bên ngoài. Phê duyệt trong BusyMax không cấu hình độ tin cậy của trình duyệt; trình duyệt phải tin máy chủ riêng biệt.';

  @override
  String certificateDetails(
    String subject,
    String issuer,
    String notBefore,
    String notAfter,
    String fingerprint,
  ) {
    return 'Chủ thể: $subject\nNhà phát hành: $issuer\nCó hiệu lực từ: $notBefore\nHết hạn: $notAfter\nDấu vân tay SHA-256: $fingerprint';
  }

  @override
  String certificateFailure(String reason) {
    String _temp0 = intl.Intl.selectLogic(reason, {
      'approvalRequired': 'Cần phê duyệt',
      'pinMismatch': 'Chứng chỉ được ghim đã thay đổi',
      'expired': 'Chứng chỉ đã hết hạn',
      'notYetValid': 'Chứng chỉ chưa có hiệu lực',
      'hostnameMismatch': 'Tên máy chủ không khớp',
      'invalidPolicy': 'Cấu hình CA riêng không hợp lệ',
      'ineligible': 'Chứng chỉ không đủ điều kiện',
      'verificationFailed': 'Xác minh TLS thất bại',
      'other': 'Xác minh TLS thất bại',
    });
    return '$_temp0';
  }

  @override
  String get addCalDavAccount => 'Thêm tài khoản CalDAV';

  @override
  String get caldavServerUrl => 'URL máy chủ';

  @override
  String get caldavUsername => 'Tên người dùng';

  @override
  String get caldavPassword => 'Mật khẩu hoặc mật khẩu ứng dụng';

  @override
  String get caldavInvalidServerUrl =>
      'Nhập URL HTTPS không chứa thông tin đăng nhập, truy vấn hoặc đoạn định danh.';

  @override
  String get caldavHttpsHelp =>
      'Nhập URL HTTPS của máy chủ hoặc địa chỉ CalDAV trực tiếp. Mật khẩu được lưu trữ an toàn.';

  @override
  String get davPermissionsUnknown =>
      'Máy chủ chưa thông báo quyền. Máy chủ sẽ kiểm tra các thay đổi được yêu cầu.';

  @override
  String get localNetworkAccessRequired => 'Cần quyền truy cập mạng cục bộ';

  @override
  String get localNetworkAccessRecovery =>
      'Để kết nối với máy chủ này, hãy cho phép BusyMax truy cập các thiết bị ở gần trong phần Cài đặt Android, rồi thử lại.';

  @override
  String get taskReminderRequiresAnchor =>
      'Điều chỉnh lời nhắc tương đối trước khi xóa thời gian bắt đầu hoặc hạn chót của lời nhắc.';

  @override
  String get attachmentInvalidOrTooLarge =>
      'Tệp đính kèm này không hợp lệ hoặc vượt quá giới hạn kích thước.';

  @override
  String get moveEvent => 'Di chuyển sự kiện';

  @override
  String get agendaLoadMoreDays => 'Tải thêm ngày';

  @override
  String get journals => 'Nhật ký';

  @override
  String get newJournalEntry => 'Mục nhật ký mới';

  @override
  String get newJournalSource => 'Nhật ký mới';

  @override
  String get editJournalEntry => 'Chỉnh sửa mục nhật ký';

  @override
  String get noScheduleItems => 'Không có sự kiện, công việc hoặc mục nhật ký';

  @override
  String get newJournal => 'Mục mới';

  @override
  String get newJournalCollection => 'Bộ sưu tập nhật ký mới';

  @override
  String get journalEditorSource => 'Nhật ký';

  @override
  String get journalCollection => 'Bộ sưu tập nhật ký';

  @override
  String get untitledJournal => 'Mục không có tiêu đề';

  @override
  String get journalNoEntries => 'Không tìm thấy mục nhật ký nào.';

  @override
  String get journalOperationFailed => 'Thao tác với nhật ký không thành công.';

  @override
  String get journalPendingRecovery =>
      'Mục nhật ký đang chờ này chứa các phiên bản xung đột của cùng một lần lặp. Hãy chọn một phiên bản cho mỗi lần lặp trước khi gửi. Bạn có thể xuất yêu cầu ban đầu dưới dạng gói khôi phục.';

  @override
  String get journalRecoveryUncertain =>
      'Yêu cầu ban đầu có thể đã đến máy chủ. Bạn có thể sửa sau khi máy chủ xác nhận rằng yêu cầu có thể được thay thế an toàn. Bạn vẫn có thể xuất gói khôi phục.';

  @override
  String get journalCheckRecovery => 'Kiểm tra máy chủ trước khi sửa';

  @override
  String get journalExportRecovery => 'Xuất gói khôi phục (JSON)';

  @override
  String get journalReapplyReviewedUpdate => 'Xếp hàng mục nhật ký đã xem xét';

  @override
  String get journalCollectionExportRecovery =>
      'Các mục đang chờ khôi phục không có trong bản xuất lịch. Hãy mở mục bị ảnh hưởng trong Nhật ký để xem xét hoặc xuất yêu cầu đang chờ.';

  @override
  String get journalDraftSaved => 'Đã lưu bản nháp trên thiết bị này';

  @override
  String get journalDraftWriteFailed =>
      'Không thể lưu bản nháp nhật ký trên thiết bị này.';

  @override
  String get journalDraftStale =>
      'Mục nhật ký đã thay đổi kể từ khi bạn bắt đầu bản nháp. Bạn có thể sao chép các chỉnh sửa trước khi bỏ bản nháp và mở lại mục.';

  @override
  String get journalEditOccurrence => 'Sửa lần lặp này';

  @override
  String get journalEditFuture => 'Sửa lần lặp này và các lần sau';

  @override
  String get journalDeleteOccurrence => 'Xóa lần lặp này';

  @override
  String get journalCancelFuture => 'Hủy lần lặp này và các lần sau';

  @override
  String get journalDeleteFuture => 'Xóa lần lặp này và các lần sau';

  @override
  String get journalMove => 'Di chuyển mục nhật ký';

  @override
  String get journalExportCollection => 'Xuất bộ sưu tập nhật ký';

  @override
  String get journalDeleteCollection => 'Xóa bộ sưu tập';

  @override
  String get journalDeleteCollectionConfirmation =>
      'Xóa vĩnh viễn bộ sưu tập này và toàn bộ nội dung?';

  @override
  String get journalCollectionHasDrafts =>
      'Hãy lưu hoặc bỏ bản nháp nhật ký trong bộ sưu tập trước khi xóa bộ sưu tập.';

  @override
  String get journalDetails => 'Chi tiết nhật ký';

  @override
  String get journalDetailField => 'Trường nhật ký';

  @override
  String get journalAddField => 'Thêm trường';

  @override
  String get journalAddParameter => 'Thêm tham số';

  @override
  String get journalParameterName => 'Tên tham số';

  @override
  String get journalParameterValues => 'Giá trị tham số, mỗi dòng một giá trị';

  @override
  String get journalPickDate => 'Chọn ngày';

  @override
  String get journalPickTime => 'Chọn giờ';

  @override
  String get journalDated => 'Mục có ngày';

  @override
  String get journalDate => 'Ngày';

  @override
  String get journalSeriesDateModeNotice =>
      'Đổi chế độ giờ của chuỗi sẽ giữ nguyên ngày và giờ địa phương. Với chuỗi cả ngày, giờ đã chọn sẽ được áp dụng cho từng ngày gốc.';

  @override
  String get journalEntry => 'Mục nhật ký';

  @override
  String get journalStatusDraft => 'Bản nháp';

  @override
  String get journalStatusFinal => 'Hoàn chỉnh';

  @override
  String get journalEditingUnavailable => 'Không thể chỉnh sửa mục này.';

  @override
  String get journalStatus => 'Trạng thái';

  @override
  String get journalAddDescription => 'Thêm mô tả';

  @override
  String get journalRemoveDescription => 'Xóa mô tả';

  @override
  String get journalDuplicate => 'Nhân đôi mục';

  @override
  String get journalDeleteSeries => 'Xóa toàn bộ mục và các lần lặp?';

  @override
  String get journalFloatingTime => 'Giờ địa phương';

  @override
  String get journalZonedTime => 'Giờ có múi giờ';

  @override
  String get journalRetainedDrafts => 'Bản nháp nhật ký trên thiết bị';

  @override
  String get journalDiscardConfirmation =>
      'Các thay đổi chưa lưu của mục nhật ký này sẽ bị hủy.';

  @override
  String get journalActionUsesSavedEntry =>
      'Thao tác này sử dụng mục đã lưu. Các thay đổi chưa lưu của bạn sẽ được giữ trong bản nháp trên thiết bị.';

  @override
  String get journalStatusUnspecified => 'Chưa xác định';

  @override
  String get journalStatusCancelled => 'Đã hủy';

  @override
  String get journalDescriptionSettings => 'Cài đặt mô tả';

  @override
  String get journalDescriptionLanguage => 'Ngôn ngữ';

  @override
  String get journalAlternateRepresentation => 'Cách biểu thị thay thế';

  @override
  String get journalRelatedItems => 'Mục liên quan';

  @override
  String get journalInspectOccurrences => 'Tìm một lần lặp';

  @override
  String get journalTechnicalDetails => 'Chi tiết kỹ thuật';

  @override
  String get journalStoredProperties => 'Thuộc tính đã lưu';

  @override
  String get journalAdditionalProperties => 'Thuộc tính bổ sung';

  @override
  String get journalAdditionalComponents => 'Thành phần có cấu trúc bổ sung';

  @override
  String get journalPropertyType => 'Loại thuộc tính';

  @override
  String get journalComponentType => 'Loại thành phần';

  @override
  String get journalAddProperty => 'Thêm thuộc tính';

  @override
  String get journalAddComponent => 'Thêm thành phần';

  @override
  String get journalPersonSearch => 'Tên hoặc email';

  @override
  String get journalParticipants => 'Người tham gia';

  @override
  String get participantName => 'Tên người tham gia';

  @override
  String get participantDescription => 'Mô tả người tham gia';

  @override
  String get participantUrl => 'URL của người tham gia';

  @override
  String get reportAssignmentProgress => 'Báo cáo tiến độ';

  @override
  String get assignmentProgressPercent => 'Tiến độ (0–100%)';

  @override
  String get participantCalendarAddress => 'Địa chỉ lịch';

  @override
  String get participantType => 'Loại người tham gia';

  @override
  String get invalidCalendarAddress => 'Nhập địa chỉ lịch hoặc địa chỉ email.';

  @override
  String get attendeeRole => 'Vai trò tham gia';

  @override
  String get attendeeChair => 'Chủ tọa';

  @override
  String get attendeeNonParticipant => 'Không tham gia';

  @override
  String get journalEditParticipant => 'Chỉnh sửa người tham gia';

  @override
  String get journalAddParticipant => 'Thêm người tham gia';

  @override
  String get journalTimeReference => 'Mốc tham chiếu thời gian';

  @override
  String get refreshJournal => 'Làm mới nhật ký';

  @override
  String get journalColor => 'Màu nhật ký';

  @override
  String get journalAddRelatedItem => 'Thêm mục liên quan';

  @override
  String get journalChangeRelatedItem => 'Thay đổi mục liên quan';

  @override
  String get journalResumeImport => 'Tiếp tục nhập';

  @override
  String get registrationPersonalOnboarding =>
      'Đối với người dùng cá nhân, hãy mở phần thiết lập Personal mode. Nếu bộ chọn dự án xuất hiện, chọn Create a new project. Google tự đặt tên cho dự án.';

  @override
  String get registrationPersonalClientForm =>
      'Chọn Desktop app và nhập tên ứng dụng khách. Không chọn Use this client for an AI-powered agent. Chấp nhận chính sách và chọn Continue.';

  @override
  String get registrationGoogleDownloadJson =>
      'Trong OAuth client created, chọn Download JSON trước khi đóng. Giữ tệp ở nơi riêng tư, ngoài hệ thống quản lý phiên bản. Google sẽ không hiển thị lại toàn bộ bí mật.';

  @override
  String get registrationGoogleApiChoices =>
      'Trong API Library, bật Google Calendar API cho lịch và Google Tasks API cho công việc. Chỉ bật People API cho danh bạ chỉ đọc tùy chọn.';

  @override
  String get registrationGoogleScopeSelection =>
      'Mở Data Access → Add or remove scopes. Giữ openid, email và profile (hai mục sau có thể hiện là userinfo.email và userinfo.profile). Thêm đúng phạm vi của dịch vụ cần dùng và contacts.readonly chỉ cho danh bạ. Filter cũng khớp một phần tên. Kiểm tra tên đầy đủ, chọn Update rồi Save.';

  @override
  String get registrationGoogleConnectServices =>
      'Trong BusyMax, nhập thông tin xác thực Google OAuth từ JSON. Chọn Lịch, Công việc hoặc cả hai rồi kết nối và chấp thuận trong trình duyệt. Bật danh bạ chỉ đọc riêng trong phần cài đặt tài khoản.';

  @override
  String get registrationGoogleAlternativeConfigurations =>
      'Cách thiết lập khác';

  @override
  String get registrationPersonalAccounts =>
      'Để kết nối nhiều tài khoản Google, đăng nhập từng tài khoản để tạo một dự án Personal và tệp Desktop OAuth JSON riêng. Trong BusyMax, thêm từng tài khoản, nhập đúng tệp và đăng nhập bằng tài khoản đã tạo dự án.';

  @override
  String get registrationPersonalExemptions =>
      'Personal mode không cần xác minh OAuth, xuất bản External hoặc đăng ký người dùng thử. Thời hạn bảy ngày của External Testing không áp dụng. Nếu Data Access hiển thị cảnh báo xác minh, kiểm tra dự án đang chọn rồi xác nhận loại người dùng Personal trong Google Auth Platform → Audience.';

  @override
  String get accountsAndSubscriptions => 'Tài khoản và đăng ký';

  @override
  String get contactAccountsHeading => 'Tài khoản danh bạ';

  @override
  String get addContactAccount => 'Thêm tài khoản danh bạ';

  @override
  String get subscribedCalendars => 'Lịch đã đăng ký';

  @override
  String get subscribeToCalendar => 'Đăng ký lịch';

  @override
  String get calendarLink => 'Liên kết lịch';

  @override
  String get showAllSources => 'Hiện tất cả';

  @override
  String get hideAllSources => 'Ẩn tất cả';

  @override
  String get generalSection => 'Chung';

  @override
  String get exportIcsFile => 'Xuất tệp .ics…';

  @override
  String get checkCalendarLink => 'Kiểm tra liên kết';

  @override
  String get subscriptionAutomaticReadOnly =>
      'Các lịch đã đăng ký tự động cập nhật. Nội dung của lịch chỉ đọc.';

  @override
  String get calendarColorCustom => 'Màu tùy chỉnh…';
}
