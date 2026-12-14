import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/stationsMap.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/services/overpass.dart';
import 'package:latlong2/latlong.dart';

NearbyStation _at(String id, double meters) => (
  station: FuelStation(id: id, name: '', lat: -3.73, lng: -38.52),
  meters: meters,
);

const _maraponga = FuelStation(
  id: 'way-1',
  name: 'Posto Maraponga',
  lat: -3.7891,
  lng: -38.5872,
);

void main() {
  group('região', () {
    test('Centro, Caucaia e Maracanaú ficam no núcleo', () {
      expect(insideCore(-3.7319, -38.5267), isTrue);
      expect(insideCore(-3.7361, -38.6531), isTrue);
      expect(insideCore(-3.8770, -38.6256), isTrue);
    });

    test('as quatro bordas contam como dentro; um passo além, não', () {
      const lat = -3.80;
      const lng = -38.55;

      expect(insideCore(regionCore.south, lng), isTrue);
      expect(insideCore(regionCore.north, lng), isTrue);
      expect(insideCore(lat, regionCore.west), isTrue);
      expect(insideCore(lat, regionCore.east), isTrue);

      expect(insideCore(regionCore.south - 0.001, lng), isFalse);
      expect(insideCore(regionCore.north + 0.001, lng), isFalse);
      expect(insideCore(lat, regionCore.west - 0.001), isFalse);
      expect(insideCore(lat, regionCore.east + 0.001), isFalse);
    });

    // A garantia que a margem existe para dar: quem está na borda do núcleo vê
    // o círculo inteiro. Os cantos são o pior caso — nenhum ponto do núcleo
    // fica mais perto de um lado da região consultada do que eles.
    test('todo círculo de 10 km centrado no núcleo cabe na região', () {
      final corners = [
        (lat: regionCore.south, lng: regionCore.west),
        (lat: regionCore.south, lng: regionCore.east),
        (lat: regionCore.north, lng: regionCore.west),
        (lat: regionCore.north, lng: regionCore.east),
      ];

      for (final c in corners) {
        final toSides = [
          distanceMeters(c.lat, c.lng, regionQueried.south, c.lng),
          distanceMeters(c.lat, c.lng, regionQueried.north, c.lng),
          distanceMeters(c.lat, c.lng, c.lat, regionQueried.west),
          distanceMeters(c.lat, c.lng, c.lat, regionQueried.east),
        ];

        for (final meters in toSides) {
          expect(meters, greaterThanOrEqualTo(mapRadiusMeters), reason: '$c');
        }
      }
    });
  });

  group('arquivo da região', () {
    final now = DateTime(2026, 10, 22, 12);

    bool fresh(DateTime fetchedAt, {BBox box = regionQueried}) =>
        regionFileFresh(box: box, fetchedAt: fetchedAt, now: now);

    test('de 6 dias vale', () {
      expect(fresh(DateTime(2026, 10, 16, 12)), isTrue);
    });

    test('de 8 dias não vale', () {
      expect(fresh(DateTime(2026, 10, 14, 12)), isFalse);
    });

    test('com 7 dias exatos já venceu', () {
      expect(fresh(DateTime(2026, 10, 15, 12)), isFalse);
    });

    test('de outra região não vale, mesmo sendo de hoje', () {
      expect(fresh(now, box: regionCore), isFalse);
    });

    test('com data no futuro conta como vencido', () {
      expect(fresh(DateTime(2026, 10, 23, 12)), isFalse);
    });
  });

  group('corte em 10 km', () {
    test('inclui até 10 km, exclui além, e mantém a ordem', () {
      final cut = withinRadius([
        _at('a', 300),
        _at('b', 9999),
        _at('c', 10000),
        _at('d', 10001),
      ]);

      expect(cut.map((s) => s.station.id), ['a', 'b', 'c']);
    });
  });

  group('marcador', () {
    test('ponto abaixo do zoom 14, logo a partir dele', () {
      expect(markerKindFor(11), StationMarkerKind.dot);
      expect(markerKindFor(13.99), StationMarkerKind.dot);
      expect(markerKindFor(14), StationMarkerKind.logo);
      expect(markerKindFor(17), StationMarkerKind.logo);
    });
  });

  group('perto do motorista', () {
    const me = LatLng(-3.7319, -38.5267);

    NearbyStation posto(String id, double lat, double lng, double meters) => (
      station: FuelStation(id: id, name: '', lat: lat, lng: lng),
      meters: meters,
    );

    // `CameraFit` centra no meio do retângulo: o motorista tem de ser ele.
    test('o motorista fica no centro do enquadramento', () {
      final frame = nearbyFrame(me, [
        posto('a', -3.7400, -38.5000, 3100),
        posto('b', -3.7250, -38.5400, 1700),
      ]);

      // 1e-5° é um metro: o centro do `LatLngBounds` é o da esfera, e não a
      // média dos graus, e difere dela em centímetros.
      final center = LatLngBounds.fromPoints(frame).center;
      expect(center.latitude, closeTo(me.latitude, 1e-5));
      expect(center.longitude, closeTo(me.longitude, 1e-5));
    });

    test('só os três mais perto, em qualquer ordem de chegada', () {
      final frame = nearbyFrame(me, [
        posto('longe', -3.80, -38.60, 9000),
        posto('perto', -3.7330, -38.5270, 150),
        posto('médio', -3.7400, -38.5300, 900),
        posto('meio', -3.7360, -38.5200, 600),
      ]);

      expect(frame, hasLength(1 + 3 * 2));
      expect(frame, isNot(contains(const LatLng(-3.80, -38.60))));
      expect(frame, contains(const LatLng(-3.7330, -38.5270)));
    });

    test('sem posto, só o motorista', () {
      expect(nearbyFrame(me, const []), [me]);
    });
  });

  group('Como chegar', () {
    test('no Android tenta o geo: e depois o Google Maps', () {
      final uris = directionsUris(
        _maraponga,
        label: 'Posto Maraponga',
        platform: TargetPlatform.android,
      );

      expect(uris, hasLength(2));
      expect(
        uris.first.toString(),
        'geo:0,0?q=-3.7891,-38.5872(Posto%20Maraponga)',
      );
      expect(uris.last.host, 'www.google.com');
    });

    test('no iOS vai direto ao Google Maps', () {
      final uris = directionsUris(
        _maraponga,
        label: 'Posto Maraponga',
        platform: TargetPlatform.iOS,
      );

      expect(uris, hasLength(1));
      expect(uris.single.queryParameters, {
        'api': '1',
        'destination': '-3.7891,-38.5872',
      });
    });

    test('parêntese no nome não fecha o rótulo antes da hora', () {
      final geo = directionsUris(
        _maraponga,
        label: 'Posto (antigo Ipiranga)',
        platform: TargetPlatform.android,
      ).first;

      expect(geo.toString(), endsWith('(Posto%20antigo%20Ipiranga)'));
    });

    test('sem título, só as coordenadas', () {
      final geo = directionsUris(
        _maraponga,
        label: '  ',
        platform: TargetPlatform.android,
      ).first;

      expect(geo.toString(), 'geo:0,0?q=-3.7891,-38.5872');
    });
  });

  group('tiles', () {
    test('a URL exata da política, sem subdomínio', () {
      final layer = osmTileLayer(caching: const DisabledMapCachingProvider());

      expect(
        layer.urlTemplate,
        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      );
    });

    // O padrão do flutter_map é `flutter_map (unknown)`, que o OSM bloqueia.
    test('User-Agent identifica o app', () {
      final layer = osmTileLayer(caching: const DisabledMapCachingProvider());

      expect(
        layer.tileProvider.headers['User-Agent'],
        'flutter_map (com.mna.iter)',
      );
    });
  });
}
