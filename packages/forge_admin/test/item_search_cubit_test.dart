import 'package:flutter_test/flutter_test.dart';
import 'package:forge_admin/src/announcements/announcements_setup.dart';
import 'package:forge_admin/src/announcements/presentation/announcement_text.dart';
import 'package:forge_admin/src/announcements/presentation/announcement_opens.dart';
import 'package:forge_admin/src/announcements/presentation/item_search_cubit.dart';
import 'package:forge_core/forge_core.dart';

void main() {
  const notebook = AnnouncementItem(id: 'notebook', label: 'Notebook');
  const pencil = AnnouncementItem(id: 'pencil', label: 'Pencil');

  test('searches at once, then after typing stops, the latest only', () async {
    final queries = <String>[];
    final cubit = ItemSearchCubit((query) async {
      queries.add(query);
      return Ok([
        for (final item in const [notebook, pencil])
          if (item.label.toLowerCase().contains(query)) item,
      ]);
    }, delay: const Duration(milliseconds: 20));
    addTearDown(cubit.close);
    await pumpEventQueue();
    expect(cubit.state.items, [notebook, pencil]);
    expect(cubit.state.loading, isFalse);

    cubit
      ..setQuery('n')
      ..setQuery('pe ');
    expect(cubit.state.loading, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(queries, ['', 'pe']);
    expect(cubit.state.items, [pencil]);
  });

  test('a failed search keeps the items it had', () async {
    var fail = false;
    final cubit = ItemSearchCubit(
      (_) async => fail ? const Err(NetworkFailure()) : const Ok([notebook]),
      delay: Duration.zero,
    );
    addTearDown(cubit.close);
    await pumpEventQueue();
    fail = true;
    cubit.setQuery('x');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(cubit.state.items, [notebook]);
    expect(cubit.state.failure, isA<NetworkFailure>());
  });

  group('labels', () {
    Future<Result<List<AnnouncementItem>>> none(String _) async => const Ok([]);
    final product = AnnouncementDestination.item(
      'A product',
      itemLabel: 'Product',
      search: none,
      path: (id) => '/products/$id',
    );
    final setup = AnnouncementsSetup(
      functionsRegion: 'r',
      sendFunction: 's',
      cancelFunction: 'c',
      languages: const {'en'},
      opens: 'Today',
      destinations: [
        const AnnouncementDestination('Programs', '/programs'),
        product,
      ],
    );

    test('the form names where it opens', () {
      expect(opensLabel(const OpensDefault(), setup), 'Today');
      expect(
        opensLabel(OpensDestination(setup.destinations.first), setup),
        'Programs',
      );
      expect(
        opensLabel(OpensDestination(product, item: notebook), setup),
        'Product: Notebook',
      );
      expect(opensLabel(const OpensPath(' /x '), setup), '/x');
    });

    test('the history names a fixed screen, else the path', () {
      expect(linkLabel(null, setup), 'Today');
      expect(linkLabel('/programs', setup), 'Programs');
      expect(linkLabel('/products/notebook', setup), '/products/notebook');
    });
  });
}
