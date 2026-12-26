#ifndef RUNNER_GTK_NATIVE_DIALOGS_H_
#define RUNNER_GTK_NATIVE_DIALOGS_H_

#include <flutter_linux/flutter_linux.h>

constexpr char kNativeDialogStyleClass[] = "busymax-native-dialog";
constexpr char kNativeTimeZoneDialogStyleClass[] =
    "busymax-time-zone-dialog";

FlMethodChannel* create_native_date_time_picker_channel(FlView* view,
                                                        GtkWindow* window);
FlMethodChannel* create_native_dialog_channel(FlView* view, GtkWindow* window);

#endif  // RUNNER_GTK_NATIVE_DIALOGS_H_
