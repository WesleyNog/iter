import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/stationsMap.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/services/overpass.dart';
import 'package:iter/services/stationsCache.dart';

// Três postos em distâncias conhecidas do Centro: no ponto, a ~3 km e a ~12 km
// — este fora do círculo de 10 km de quem está no Centro.
const _centro = (lat: -3.7319, lng: -38.5267);
const _messejana = (lat: -3.8303, lng: -38.4920);

const _region = '''
{"elements":[
  {"type":"node","id":1,"lat":-3.7319,"lon":-38.5267,"tags":{"name":"Posto Centro"}},
  {"type":"node","id":2,"lat":-3.7400,"lon":-38.5000,"tags":{"name":"Posto Aldeota"}},
  {"type":"node","id":3,"lat":-3.8303,"lon":-38.4920,"tags":{"name":"Posto Messejana"}}
]}
''';

const _novo = '''
{"elements":[
  {"type":"node","id":4,"lat":-3.7320,"lon":-38.5268,"tags":{"name":"Posto Novo"}}
]}
''';

final _now = DateTime(2026, 10, 22, 12);

List<String> _names(MapStations result) =>
    result.stations!.map((s) => s.station.name).toList();

void main() {
  late Directory dir;
  late int regionCalls;
  late int aroundCalls;
  late List<double> aroundRadii;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('iter_postos_');
    regionCalls = 0;
    aroundCalls = 0;
    aroundRadii = [];
  });

  tearDown(() => dir.deleteSync(recursive: true));

  File file() => File('${dir.path}/$regionFileName');

  /// Grava o arquivo no formato que o app grava — escrito à mão, para o
  /// teste documentar o formato em vez de depender do próprio código.
  void seed({
    required DateTime fetchedAt,
    BBox box = regionQueried,
    String body = _region,
  }) {
    file().writeAsStringSync(
      jsonEncode({
        'fetchedAt': fetchedAt.toIso8601String(),
        'bbox': [box.south, box.west, box.north, box.east],
        'body': body,
      }),
    );
  }

  StationsCache cache({
    String? region,
    List<NearbyStation>? around,
    Directory? directory,
  }) => StationsCache(
    directory: () async => directory ?? dir,
    fetchRegion: (box) async {
      regionCalls++;
      expect(box, regionQueried);
      return region;
    },
    fetchAround: (lat, lng, radius) async {
      aroundCalls++;
      aroundRadii.add(radius);
      return around;
    },
    clock: () => _now,
  );

  group('dentro do núcleo', () {
    test('arquivo de 6 dias: usa o arquivo, sem consulta nenhuma', () async {
      seed(fetchedAt: DateTime(2026, 10, 16, 12));

      final result = await cache(
        region: _novo,
      ).around(_centro.lat, _centro.lng);

      expect(_names(result), ['Posto Centro', 'Posto Aldeota']);
      expect(result.staleFrom, isNull);
      expect(regionCalls, 0);
    });

    test('sem arquivo: consulta a região, grava e usa', () async {
      final result = await cache(
        region: _region,
      ).around(_centro.lat, _centro.lng);

      expect(_names(result), ['Posto Centro', 'Posto Aldeota']);
      expect(regionCalls, 1);

      final saved = jsonDecode(file().readAsStringSync()) as Map;
      expect(saved['body'], _region);
      expect(saved['fetchedAt'], _now.toIso8601String());
      expect(saved['bbox'], [-4.05, -38.85, -3.58, -38.30]);
    });

    test('arquivo de 8 dias: consulta, e a lista nova substitui', () async {
      seed(fetchedAt: DateTime(2026, 10, 14, 12));

      final result = await cache(
        region: _novo,
      ).around(_centro.lat, _centro.lng);

      expect(_names(result), ['Posto Novo']);
      expect(result.staleFrom, isNull);
      expect(regionCalls, 1);
      expect(jsonDecode(file().readAsStringSync())['body'], _novo);
    });

    test('arquivo de outra região: consulta, mesmo sendo de hoje', () async {
      seed(fetchedAt: _now, box: regionCore);

      final result = await cache(
        region: _novo,
      ).around(_centro.lat, _centro.lng);

      expect(_names(result), ['Posto Novo']);
      expect(regionCalls, 1);
    });

    test('consulta falhou e há arquivo vencido: usa, com a data', () async {
      final baixado = DateTime(2026, 10, 12, 9);
      seed(fetchedAt: baixado);

      final result = await cache(region: null).around(_centro.lat, _centro.lng);

      expect(_names(result), ['Posto Centro', 'Posto Aldeota']);
      expect(result.staleFrom, baixado);
    });

    test('consulta falhou e não há arquivo: não deu para saber', () async {
      final result = await cache(region: null).around(_centro.lat, _centro.lng);

      expect(result.stations, isNull);
      expect(result.staleFrom, isNull);
    });

    // Um arquivo de outra área pode não cobrir o círculo: mostraria um mapa
    // sem os postos da borda como se não houvesse posto ali.
    test('consulta falhou e o arquivo é de outra região: não usa', () async {
      seed(fetchedAt: DateTime(2026, 10, 12), box: regionCore);

      final result = await cache(region: null).around(_centro.lat, _centro.lng);

      expect(result.stations, isNull);
    });

    test('resposta que o parser recusa não é gravada', () async {
      final result = await cache(
        region: '<html>502</html>',
      ).around(_centro.lat, _centro.lng);

      expect(result.stations, isNull);
      expect(file().existsSync(), isFalse);
    });

    test('arquivo corrompido conta como ausente, sem erro', () async {
      file().writeAsStringSync('{"fetchedAt": 12, pela metade');

      final result = await cache(
        region: _region,
      ).around(_centro.lat, _centro.lng);

      expect(_names(result), ['Posto Centro', 'Posto Aldeota']);
      expect(regionCalls, 1);
    });

    // Disco cheio, no celular ou aqui no Mac: a lista que já chegou não pode
    // se perder porque não coube no disco.
    test('falhar ao gravar não perde a lista que chegou', () async {
      final result = await cache(
        region: _region,
        directory: Directory('${dir.path}/nao-existe'),
      ).around(_centro.lat, _centro.lng);

      expect(_names(result), ['Posto Centro', 'Posto Aldeota']);
    });

    test('as distâncias são do GPS de agora, não de quem baixou', () async {
      seed(fetchedAt: _now);

      final result = await cache().around(_messejana.lat, _messejana.lng);

      // De Messejana, o posto de lá vem primeiro, e o do Centro (~12 km)
      // fica fora do círculo.
      expect(_names(result).first, 'Posto Messejana');
      expect(_names(result), isNot(contains('Posto Centro')));
      expect(result.stations!.first.meters, lessThan(1));
    });
  });

  group('fora do núcleo', () {
    test('consulta só aquele ponto e não lê nem grava o arquivo', () async {
      seed(fetchedAt: _now);
      final antes = file().readAsStringSync();

      // Pecém: fora do núcleo, a oeste de Caucaia.
      final result = await cache(
        around: [
          (
            station: const FuelStation(
              id: 'node-9',
              name: 'Posto Pecém',
              lat: -3.55,
              lng: -38.83,
            ),
            meters: 400,
          ),
          (
            station: const FuelStation(
              id: 'node-8',
              name: 'Longe demais',
              lat: -3.6,
              lng: -38.9,
            ),
            meters: 10500,
          ),
        ],
      ).around(-3.55, -38.83);

      expect(_names(result), ['Posto Pecém']);
      expect(aroundCalls, 1);
      expect(regionCalls, 0);
      expect(file().readAsStringSync(), antes);
    });

    test('consulta falhou: não deu para saber', () async {
      final result = await cache(around: null).around(-3.55, -38.83);

      expect(result.stations, isNull);
      expect(result.staleFrom, isNull);
    });
  });

  // O mesmo arquivo serve ao mapa (10 km) e à lista do abastecimento (3 km):
  // a lista usava a Overpass direto, com 20 s de espera, e falhava.
  group('raio', () {
    test('a lista corta em 3 km — o mesmo arquivo, outro raio', () async {
      seed(fetchedAt: _now);

      final result = await cache().around(
        _centro.lat,
        _centro.lng,
        radius: listRadiusMeters,
      );

      // A Aldeota fica a ~3,1 km do Centro: entra no mapa, não na lista.
      expect(_names(result), ['Posto Centro']);
      expect(regionCalls, 0);
    });

    test('sem raio, vale o do mapa', () async {
      seed(fetchedAt: _now);

      final result = await cache().around(_centro.lat, _centro.lng);

      expect(_names(result), ['Posto Centro', 'Posto Aldeota']);
    });

    test(
      'fora do núcleo, a consulta leva o raio pedido e corta nele',
      () async {
        final result = await cache(
          around: [
            (
              station: const FuelStation(
                id: 'node-9',
                name: 'Posto Pecém',
                lat: -3.55,
                lng: -38.83,
              ),
              meters: 2500,
            ),
            (
              station: const FuelStation(
                id: 'node-8',
                name: 'Além dos 3 km',
                lat: -3.56,
                lng: -38.84,
              ),
              meters: 3500,
            ),
          ],
        ).around(-3.55, -38.83, radius: listRadiusMeters);

        expect(aroundRadii, [listRadiusMeters]);
        expect(_names(result), ['Posto Pecém']);
      },
    );
  });
}
