import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/collectionRead.dart';
import 'package:iter/model/newRouteModal.dart';

Map<String, dynamic> _route(String id) => NewRouteModal(
  id: id,
  company: Company.amazon,
  dateRoute: '01/08/2026',
  weekday: 6,
  status: StatusRoute.pago,
  value: 100,
  startAt: DateTime(2026, 8, 1, 8),
  createdAt: '2026-08-01T09:00:00.000',
).toMap();

void main() {
  test('o documento fora do formato é contado, e não derruba os outros', () {
    final read = parseDocs(
      [
        (id: 'a', data: _route('a')),
        // Empresa que o enum não conhece: `NewRouteModal.fromMap` lança.
        (id: 'b', data: {..._route('b'), 'company': 'magalu'}),
        (id: 'c', data: _route('c')),
      ],
      NewRouteModal.fromMap,
      label: 'Rota',
    );

    expect(read.items.map((route) => route.id), ['a', 'c']);
    expect(read.ignored, 1);
  });

  test('coleção vazia não tem nada ignorado', () {
    final read = parseDocs(const [], NewRouteModal.fromMap, label: 'Rota');

    expect(read.items, isEmpty);
    expect(read.ignored, 0);
  });
}
