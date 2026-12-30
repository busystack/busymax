import 'dart:ui' show Brightness, Color;

import '../../../providers/busy_provider.dart';
import '../../../schedule/schedule_item.dart';

abstract final class ScheduleItemStyle {
  static String sourceLabelForScheduleItem(ScheduleItem item) {
    if (item is JournalScheduleItem) {
      return _cleanLabel(item.sourceName) ?? 'Journals';
    }
    if (item is CalendarScheduleItem) {
      return _cleanLabel(item.sourceName) ?? 'Calendar';
    }
    if (item is TaskScheduleItem) {
      final listName = _cleanLabel(item.sourceName) ?? 'Tasks';
      return switch (item.provider) {
        BusyProvider.google => _dedupeProvider('Google Tasks', listName),
        BusyProvider.microsoft => _dedupeProvider('Microsoft To Do', listName),
        BusyProvider.appleICloud => _dedupeProvider('Apple iCloud', listName),
        BusyProvider.nextcloud => _dedupeProvider('Nextcloud Tasks', listName),
        BusyProvider.caldav => _dedupeProvider('CalDAV', listName),
        BusyProvider.deviceCalendars || BusyProvider.webCal => listName,
      };
    }
    return 'BusyMax';
  }

  static Color colorForItem(ScheduleItem item, Brightness brightness) {
    if (item is JournalScheduleItem) {
      return sourceColor(item.sourceId, item.colorHex, brightness);
    }
    if (item is CalendarScheduleItem) {
      return sourceColor(item.sourceId, item.colorHex, brightness);
    }
    if (item is TaskScheduleItem && item.completed) {
      return brightness == Brightness.dark
          ? const Color(0xff949494)
          : const Color(0xff808080);
    }
    return brightness == Brightness.dark
        ? const Color(0xffc8c8c8)
        : const Color(0xff6b6b6b);
  }

  static Color sourceColor(
    String id,
    String? colorHex,
    Brightness brightness,
  ) => _colorFromHex(colorHex) ?? deterministicSourceColor(id, brightness);

  static Color deterministicSourceColor(String seed, Brightness brightness) {
    const lightPalette = <Color>[
      Color(0xff7b5f1c),
      Color(0xff5e7f3f),
      Color(0xff8f4e5b),
      Color(0xff7d6d8f),
      Color(0xff8a633e),
      Color(0xff6f7041),
      Color(0xff855c50),
      Color(0xff707070),
    ];
    const darkPalette = <Color>[
      Color(0xffd4b35f),
      Color(0xffa3c57a),
      Color(0xffd8999f),
      Color(0xffc5afd5),
      Color(0xffd3a87b),
      Color(0xffb4bd72),
      Color(0xffd28f75),
      Color(0xffc8c8c8),
    ];
    final palette = brightness == Brightness.dark ? darkPalette : lightPalette;
    return palette[seed.hashCode.abs() % palette.length];
  }
}

Color? _colorFromHex(String? value) {
  if (value == null) {
    return null;
  }
  final normalized = value.trim().replaceFirst('#', '');
  if (normalized.length != 6) {
    return null;
  }
  final parsed = int.tryParse(normalized, radix: 16);
  return parsed == null ? null : Color(0xff000000 | parsed);
}

String? _cleanLabel(String? label) {
  final value = label?.trim();
  if (value == null || value.isEmpty) {
    return null;
  }
  final lower = value.toLowerCase();
  if (lower.startsWith('google-') ||
      lower.startsWith('microsoft-') ||
      lower.startsWith('local-') ||
      lower.contains('@generated')) {
    return null;
  }
  return value;
}

String _dedupeProvider(String provider, String listName) {
  final lowerProvider = provider.toLowerCase();
  final lowerList = listName.toLowerCase();
  if (lowerList == lowerProvider ||
      lowerList == 'google' ||
      lowerList == 'microsoft') {
    return provider;
  }
  return '$provider · $listName';
}
