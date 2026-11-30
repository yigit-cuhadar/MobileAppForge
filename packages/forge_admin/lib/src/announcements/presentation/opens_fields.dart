import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_ui/forge_ui.dart';

import '../../shell/admin_form.dart';
import '../../shell/admin_text.dart';
import '../announcements_setup.dart';
import 'announcement_opens.dart';
import 'announcements_cubit.dart';
import 'item_search_cubit.dart';

/// The "Opens" row: a choice of the app's default screen, its destinations
/// and a custom path, beside the item picker or the path field when the
/// choice needs one; under them the link it sends, or what is missing.
class OpensFields extends StatelessWidget {
  const OpensFields(this.setup, {super.key});

  final AnnouncementsSetup setup;

  /// The choices in order: the default screen (0), the destinations, the
  /// custom path (last).
  int _indexOf(AnnouncementOpens opens) => switch (opens) {
    OpensDefault() => 0,
    OpensDestination(:final destination) =>
      setup.destinations.indexOf(destination) + 1,
    OpensPath() => setup.destinations.length + 1,
  };

  /// A path of the app's, as the path field's hint.
  String get _examplePath {
    for (final destination in setup.destinations) {
      if (!destination.needsItem) return destination.linkTo();
    }
    return '/';
  }

  AnnouncementOpens _choice(int index) {
    if (index == 0) return const OpensDefault();
    if (index > setup.destinations.length) return const OpensPath();
    return OpensDestination(setup.destinations[index - 1]);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AnnouncementsCubit>();
    final state = context.watch<AnnouncementsCubit>().state;
    final colors = ForgeStyle.of(context).colors;
    final small = Theme.of(context).textTheme.bodySmall;
    final opens = state.opens;
    final locked = state.status == AnnouncementSendStatus.sending;
    final problem = opens.problem;
    final second = switch (opens) {
      OpensDestination(:final destination, :final item)
          when destination.needsItem =>
        _ItemField(destination, item: item, enabled: !locked),
      OpensPath(:final path) => TextFormField(
        key: ValueKey(('path', state.formVersion)),
        initialValue: path,
        enabled: !locked,
        decoration: InputDecoration(labelText: 'Path', hintText: _examplePath),
        onChanged: (path) => cubit.setOpens(OpensPath(path)),
      ),
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Gap.xs,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Gap.sm,
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey(('opens', state.formVersion)),
                initialValue: _indexOf(opens),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Opens'),
                items: [
                  DropdownMenuItem(value: 0, child: Text(setup.opens)),
                  for (final (i, destination) in setup.destinations.indexed)
                    DropdownMenuItem(
                      value: i + 1,
                      child: Text(destination.label),
                    ),
                  DropdownMenuItem(
                    value: setup.destinations.length + 1,
                    child: const Text('Custom path…'),
                  ),
                ],
                onChanged: locked
                    ? null
                    : (index) {
                        if (index != null && index != _indexOf(opens)) {
                          cubit.setOpens(_choice(index));
                        }
                      },
              ),
            ),
            Expanded(child: second ?? const SizedBox.shrink()),
          ],
        ),
        Text(
          problem ??
              switch (opens.link) {
                null =>
                  'Sends no link: every app version opens ${setup.opens}.',
                final link =>
                  'Sends the link $link. App versions before links, and '
                      'paths a version does not know, open ${setup.opens}.',
              },
          style: small?.copyWith(
            color: problem == null ? colors.inkMuted : colors.danger,
          ),
        ),
      ],
    );
  }
}

/// The picked item of [destination], opening the search for another.
class _ItemField extends StatelessWidget {
  const _ItemField(
    this.destination, {
    required this.item,
    required this.enabled,
  });

  final AnnouncementDestination destination;
  final AnnouncementItem? item;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final cubit = context.read<AnnouncementsCubit>();
    final picked = await showDialog<AnnouncementItem>(
      context: context,
      builder: (_) => BlocProvider(
        create: (_) => ItemSearchCubit(destination.search!),
        child: ItemSearchDialog(title: destination.itemLabel!),
      ),
    );
    if (picked != null) {
      cubit.setOpens(OpensDestination(destination, item: picked));
    }
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: enabled ? () => _pick(context) : null,
    child: InputDecorator(
      isEmpty: item == null,
      decoration: InputDecoration(
        labelText: destination.itemLabel,
        hintText: 'Search…',
        enabled: enabled,
        suffixIcon: const ForgeIcon(ForgeIcons.search),
      ),
      child: Text(
        item?.label ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}

/// Searches the items as the admin types and pops with the one tapped.
class ItemSearchDialog extends StatelessWidget {
  const ItemSearchDialog({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ItemSearchCubit>();
    final state = context.watch<ItemSearchCubit>().state;
    final colors = ForgeStyle.of(context).colors;
    final items = state.items;
    return AlertDialog(
      title: Text('Pick the ${title.toLowerCase()}'),
      content: SizedBox(
        width: maxFormWidth / 2,
        height: maxFormWidth / 2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Gap.sm,
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Search',
                prefixIcon: ForgeIcon(ForgeIcons.search),
              ),
              onChanged: cubit.setQuery,
            ),
            if (state.failure case final failure?)
              Text(
                adminFailureMessage(failure),
                style: TextStyle(color: colors.danger),
              ),
            Expanded(
              child: switch (items) {
                null when state.loading => const LoadingView(),
                // The first search failed: the failure says so above.
                null => const SizedBox.shrink(),
                [] when !state.loading => Text(
                  'Nothing found.',
                  style: TextStyle(color: colors.inkMuted),
                ),
                _ => ListView(
                  children: [
                    for (final item in items)
                      ListTile(
                        title: Text(item.label),
                        subtitle: item.detail == null
                            ? null
                            : Text(item.detail!),
                        onTap: () => Navigator.pop(context, item),
                      ),
                  ],
                ),
              },
            ),
          ],
        ),
      ),
      actions: [
        ForgeButton(
          label: 'Cancel',
          variant: ForgeButtonVariant.outline,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
