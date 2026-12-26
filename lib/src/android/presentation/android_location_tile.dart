import 'dart:async';

import 'package:busymax/src/ui/common/flutter_material.dart';

import '../../features/maps/application/external_location_launcher.dart';
import '../../features/schedule/application/saved_schedule_location.dart';
import '../../l10n/l10n.dart';
import '../../schedule/schedule_item.dart';

ExternalLocationPlatform _androidLocationPlatform() =>
    ExternalLocationPlatform.android;

class AndroidLocationTile extends StatelessWidget {
  const AndroidLocationTile({
    super.key,
    required this.item,
    required this.location,
  });
  final ScheduleItem item;
  final Future<ExternalLocationDestination?> location;

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<ExternalLocationDestination?>(
        future: location,
        initialData: projectedScheduleItemLocationDestination(item),
        builder: (context, snapshot) {
          final destination = snapshot.data;
          if (destination == null) {
            final text = scheduleItemLocationText(item);
            return text.trim().isEmpty ? const SizedBox.shrink() : Text(text);
          }
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.place),
            title: Text(savedScheduleLocationDisplayText(item, destination)),
            trailing: const Icon(Icons.open_in_new),
            onTap: () async {
              try {
                final resolved = await location;
                final result = await const ExternalLocationLauncher(
                  platform: _androidLocationPlatform,
                ).open(resolved);
                if (result == ExternalLocationLaunchResult.opened) {
                  return;
                }
              } on Object {
                /* Report failed external handoff below. */
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(context.l10n.externalLocationOpenFailed),
                  ),
                );
              }
            },
          );
        },
      );
}
