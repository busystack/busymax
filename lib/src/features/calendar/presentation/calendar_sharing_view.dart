import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_bootstrap.dart';
import '../../../providers/busy_provider.dart';
import '../application/cloud_calendar_sharing_session.dart';
import '../data/calendar_source.dart';
import '../data/cloud_calendar_sharing_service.dart';

abstract class CalendarSharingView extends ConsumerStatefulWidget {
  const CalendarSharingView({
    super.key,
    required this.sources,
    this.serviceFactory,
  });

  final List<CalendarSourceEntity> sources;
  final CloudCalendarSharingService Function(CalendarSourceEntity)?
  serviceFactory;
}

abstract class CalendarSharingViewState<T extends CalendarSharingView>
    extends ConsumerState<T> {
  final recipient = TextEditingController();
  late final session = CloudCalendarSharingSession(_createService);
  String? newRole;

  @override
  void initState() {
    super.initState();
    session.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(session.syncSources(widget.sources));
    });
  }

  void _changed() => setState(() {});

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    unawaited(session.syncSources(widget.sources));
  }

  @override
  void dispose() {
    session.dispose();
    recipient.dispose();
    super.dispose();
  }

  CloudCalendarSharingService _createService(CalendarSourceEntity source) {
    final service =
        widget.serviceFactory?.call(source) ??
        CloudCalendarSharingService(
          source: source,
          google: source.provider == BusyProvider.google
              ? ref.read(
                  googleCalendarApiClientForAccountProvider(source.accountId),
                )
              : null,
          microsoft: source.provider == BusyProvider.microsoft
              ? ref.read(
                  microsoftCalendarApiClientForAccountProvider(
                    source.accountId,
                  ),
                )
              : null,
        );
    newRole = service.newGrantRoles.first;
    return service;
  }
}
