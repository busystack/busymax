import 'ical_document.dart';

String journalSearchText(IcalComponent component) => [
  for (final name in const [
    'SUMMARY',
    'DESCRIPTION',
    'COMMENT',
    'CONTACT',
    'CATEGORIES',
    'ORGANIZER',
    'ATTENDEE',
    'CLASS',
    'STATUS',
    'URL',
    'RELATED-TO',
    'CONCEPT',
    'REFID',
    'X-KEYWORDS',
  ])
    for (final property in component.propertiesNamed(name))
      property.decodedTextValue,
].join('\n').toLowerCase();
