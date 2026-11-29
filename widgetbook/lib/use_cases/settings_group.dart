import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Groups of a page', type: SettingsGroup)
Widget settingsGroups(BuildContext context) => ListView(
  padding: const EdgeInsets.all(Gap.md),
  children: [
    SettingsColumn(
      children: [
        SettingsGroup(
          title: context.knobs.string(
            label: 'Title',
            initialValue: 'Section title',
          ),
          rows: [
            ListRow(title: 'Item title', value: '[VALUE]', onTap: () {}),
            ListRow(title: 'Item title', value: '[VALUE]', onTap: () {}),
          ],
        ),
        SettingsGroup(
          title: 'Section title',
          rows: [ListRow(title: 'Item title', onTap: () {})],
        ),
      ],
    ),
  ],
);

@widgetbook.UseCase(name: 'With a notice', type: SettingsGroup)
Widget settingsGroupNotice(BuildContext context) => ListView(
  padding: const EdgeInsets.all(Gap.md),
  children: [
    SettingsGroup(
      title: 'Section title',
      notice: NoticeBanner(
        icon: ForgeIcons.warning,
        title: 'Notice title',
        message: 'Notice text',
        action: ForgeButton(
          label: 'Action',
          variant: ForgeButtonVariant.secondary,
          onPressed: () {},
        ),
      ),
      rows: [
        ListRow(title: 'Item title', value: '[VALUE]', onTap: () {}),
        ListRow(title: 'Item title', value: '[VALUE]', onTap: () {}),
      ],
    ),
  ],
);
