import 'package:fluent_ui/fluent_ui.dart';

Widget windowsEditorTitleField(
  String label,
  TextEditingController controller, {
  ValueChanged<String>? onChanged,
}) => InfoLabel(
  label: label,
  child: TextBox(controller: controller, autofocus: true, onChanged: onChanged),
);

Widget windowsEditorDescriptionField(
  String label,
  TextEditingController controller, {
  Key? key,
  ValueChanged<String>? onChanged,
}) => InfoLabel(
  key: key,
  label: label,
  child: TextBox(controller: controller, maxLines: 4, onChanged: onChanged),
);
