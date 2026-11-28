import 'dart:io';

import 'package:busymax/src/app/windows/windows_busymax_app.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/journal_workflow.dart';

void main() {
  for (final provider in ['caldav', 'nextcloud']) {
    runJournalWorkflow(
      platform: 'Windows',
      provider: provider,
      isNative: () => Platform.isWindows,
      fixture: () => desktopJournalFixture(provider),
      app: () => const WindowsBusyMaxApp(),
      openSchedule: (_, _) async => windowsAppRouter.go('/schedule'),
      input: (label) => label == 'Search'
          ? journalScheduleSearchInput()
          : find.descendant(
              of: find.byWidgetPredicate(
                (widget) =>
                    widget is InfoLabel && widget.label.toPlainText() == label,
              ),
              matching: find.byType(TextBox),
            ),
      button: (label, primary) => label == 'Journal details'
          ? find.text(label)
          : find.widgetWithText(
              primary ? FilledButton : Button,
              label == 'Close' &&
                      find
                          .widgetWithText(Button, 'Cancel')
                          .evaluate()
                          .isNotEmpty
                  ? 'Cancel'
                  : label,
            ),
    );
  }
}
