import '../dav/ical/ical_document.dart';
import 'ical_named_colors.dart';
import 'webcal_uri.dart';

final class WebCalMetadata {
  const WebCalMetadata({
    required this.name,
    required this.description,
    required this.color,
    required this.publisherHost,
  });

  factory WebCalMetadata.fromCalendar(
    IcalDocument calendar, {
    required String languageTag,
    required NormalizedWebCalUri endpoint,
    required IcalDocument original,
  }) {
    final color = calendar.root.firstProperty('COLOR')?.rawValue.trim();
    final source = Uri.tryParse(
      original.root.firstProperty('SOURCE')?.rawValue.trim() ?? '',
    );
    return WebCalMetadata(
      name:
          _text(calendar.root, 'NAME', languageTag, maxLength: 200) ??
          _text(calendar.root, 'X-WR-CALNAME', languageTag, maxLength: 200) ??
          '${endpoint.safeOrigin.host} · ${endpoint.fingerprint.substring(0, 8)}',
      description:
          _text(calendar.root, 'DESCRIPTION', languageTag) ??
          _text(calendar.root, 'X-WR-CALDESC', languageTag),
      color: color == null
          ? null
          : icalNamedColors[color.toLowerCase()] ??
                (RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(color)
                    ? color.toUpperCase()
                    : null),
      publisherHost:
          source != null &&
              source.scheme == 'https' &&
              source.userInfo.isEmpty &&
              source.host.isNotEmpty
          ? source.host
          : null,
    );
  }

  final String name;
  final String? description;
  final String? color;
  final String? publisherHost;
}

String? _text(
  IcalComponent calendar,
  String property,
  String languageTag, {
  int maxLength = 4000,
}) {
  final preferred = languageTag.toLowerCase();
  final language = preferred.split('-').first;
  String? result;
  var best = -1;
  for (final candidate in calendar.propertiesNamed(property)) {
    final text = candidate.decodedTextValue.trim();
    if (text.isEmpty || text.length > maxLength) continue;
    final tag = candidate.parameterValue('LANGUAGE')?.toLowerCase();
    final rank = switch (tag) {
      null || '' => 2,
      _ when tag == preferred => 4,
      _ when tag.split('-').first == language => 3,
      _ => 1,
    };
    if (rank > best) {
      result = text;
      best = rank;
    }
  }
  return result;
}
