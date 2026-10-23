import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/favoriteStations.dart';
import 'package:iter/controller/favoriteStationController.dart';
import 'package:iter/model/supply.dart';

const _maraponga = FuelStation(
  id: 'way-1',
  name: 'Posto Maraponga',
  brand: 'BR',
  suburb: 'Maraponga',
  lat: -3.7891,
  lng: -38.5872,
);

const _centro = FuelStation(
  id: 'node-2',
  name: 'Posto Centro',
  lat: -3.7319,
  lng: -38.5267,
);

const _aguaFria = FuelStation(
  id: 'way-3',
  name: 'Água Fria',
  lat: -3.7800,
  lng: -38.4800,
);

String _title(FuelStation station) => station.name;

List<String> _ids(List<FavoriteEntry> entries) =>
    entries.map((e) => e.station.id).toList();

void main() {
  group('o documento', () {
    test('é a cópia do posto mais a data do servidor', () {
      final fields = FavoriteStationController.favoriteFields(_maraponga);

      expect(fields['id'], 'way-1');
      expect(fields['name'], 'Posto Maraponga');
      expect(fields['brand'], 'BR');
      expect(fields['suburb'], 'Maraponga');
      expect(fields['lat'], -3.7891);
      expect(fields['lng'], -38.5872);
      expect(fields['favoritedAt'], isA<FieldValue>());
    });

    test('ida e volta devolve o mesmo posto', () {
      final volta = favoriteFrom('way-1', _maraponga.toMap())!;

      expect(volta.toMap(), _maraponga.toMap());
    });

    // O id do documento é o do OSM pela forma do dado: se o campo divergir,
    // é o campo que está errado.
    test('o id vem do documento, não do campo', () {
      final volta = favoriteFrom('way-1', {
        ..._maraponga.toMap(),
        'id': 'outro',
      })!;

      expect(volta.id, 'way-1');
    });

    test('sem coordenada é pulado, e não vira um posto no Atlântico', () {
      expect(favoriteFrom('way-1', {'name': 'Sem lugar'}), isNull);
      expect(
        favoriteFrom('way-1', {'name': 'x', 'lat': '-3.7', 'lng': 1}),
        isNull,
      );
    });

    test('fora do formato é pulado, sem derrubar a lista', () {
      expect(
        favoriteFrom('way-1', {'name': 42, 'lat': -3.7, 'lng': -38.5}),
        isNull,
      );
    });
  });

  group('a ordem', () {
    final favoritos = [_maraponga, _aguaFria, _centro];

    test('com GPS, do mais perto ao mais longe, com a distância', () {
      final ordem = orderFavorites(
        favoritos,
        lat: -3.7319,
        lng: -38.5267,
        titleOf: _title,
      );

      expect(_ids(ordem), ['node-2', 'way-3', 'way-1']);
      expect(ordem.first.meters, lessThan(1));
      expect(ordem.last.meters, greaterThan(5000));
    });

    test('sem GPS, pelo título, sem acento nem caixa, e sem distância', () {
      final ordem = orderFavorites(favoritos, titleOf: _title);

      // "Água Fria" antes de "Posto…": o acento não joga o Á para o fim.
      expect(_ids(ordem), ['way-3', 'node-2', 'way-1']);
      expect(ordem.every((e) => e.meters == null), isTrue);
    });

    test('meia coordenada conta como sem GPS', () {
      final ordem = orderFavorites(favoritos, lat: -3.73, titleOf: _title);

      expect(ordem.every((e) => e.meters == null), isTrue);
    });

    test('título igual: o id desempata, e a ordem não dança', () {
      const a = FuelStation(id: 'way-9', name: 'Shell', lat: 0, lng: 0);
      const b = FuelStation(id: 'node-1', name: 'Shell', lat: 0, lng: 0);

      expect(_ids(orderFavorites([a, b], titleOf: _title)), [
        'node-1',
        'way-9',
      ]);
    });

    test('o título é o de quem chama, não o nome cru', () {
      final ordem = orderFavorites([
        _maraponga,
        _centro,
      ], titleOf: (s) => s.id == 'way-1' ? 'A primeiro' : 'Z depois');

      expect(_ids(ordem), ['way-1', 'node-2']);
    });
  });
}
