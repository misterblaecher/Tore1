import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tore/features/events/presentation/venue_picker_screen.dart';
import 'package:tore/features/home/presentation/home_providers.dart';

const _known = PickedVenue(
  name: 'Le Carré',
  address: '',
  city: 'Liège',
  lat: 50.641269,
  lng: 5.568888,
);

Future<PickedVenue? Function()> _open(
  WidgetTester tester,
  PhotonFetch photon,
) async {
  PickedVenue? result;
  await tester.pumpWidget(ProviderScope(
    overrides: [
      mapTilesEnabledProvider.overrideWithValue(false),
      photonProvider.overrideWithValue(photon),
      venuesProvider.overrideWith((ref, structure) async => [_known]),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await Navigator.of(context).push<PickedVenue>(
              MaterialPageRoute(
                builder: (_) => const VenuePickerScreen(
                  initial: PickedVenue(name: '', address: ''),
                ),
              ),
            );
          },
          child: const Text('ouvrir'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('ouvrir'));
  await tester.pumpAndSettle();
  return () => result;
}

void main() {
  test('lit une adresse Photon', () {
    final venue = PickedVenue.fromPhoton({
      'geometry': {
        'coordinates': [5.5697, 50.6411],
      },
      'properties': {
        'osm_key': 'place',
        'street': 'Rue d’Amay',
        'housenumber': '4',
        'postcode': '4000',
        'city': 'Liège',
      },
    })!;
    expect(venue.address, 'Rue d’Amay 4, 4000 Liège');
    expect((venue.lat, venue.lng), (50.6411, 5.5697));
  });

  testWidgets('un lieu connu donne sa position', (tester) async {
    final result = await _open(tester, (_, __) async => const []);
    await tester.tap(find.text('Le Carré'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(result()?.name, 'Le Carré');
    expect(result()?.lat, 50.641269);
  });

  testWidgets('toucher la carte suffit même sans recherche d’adresse',
      (tester) async {
    final result =
        await _open(tester, (_, __) async => throw Exception('hors ligne'));
    await tester.tap(find.byType(FlutterMap));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(result()?.lat, closeTo(50.6412, 0.01));
    expect(result()?.address, '');
  });
}
