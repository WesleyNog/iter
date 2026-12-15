import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/screens/vehiclesScreen.dart';

Vehicle _vehicle(
  String id,
  String nickname, {
  VehicleType type = VehicleType.carro,
  FuelType fuel = FuelType.flex,
  double? consumption = 10,
}) {
  return Vehicle(
    id: id,
    type: type,
    brandCode: '25',
    brandName: 'Honda',
    modelCode: '1',
    modelName: 'Fit EXL 1.5',
    year: 2012,
    nickname: nickname,
    fuel: fuel,
    fuelPrice: 7,
    consumption: consumption,
    parts: Vehicle.defaultParts(type, fuel: fuel),
    createdAt: '2026-01-01T00:00:00.000',
  );
}

final _fit = _vehicle('v1', 'Fit');
final _cg = _vehicle('v2', 'CG', type: VehicleType.moto);

Supply _fill(String id, double odometer, double liters) {
  return Supply(
    id: id,
    vehicleId: 'v1',
    fuel: SupplyFuel.gasolina,
    value: liters * 6,
    liters: liters,
    odometer: odometer,
    date: '2026-10-0${id.substring(1)}T08:00:00.000',
    createdAt: '2026-10-0${id.substring(1)}T08:00:00.000',
  );
}

/// O que a tela pediu para fazer.
class _Calls {
  final activated = <String>[];
  final deleted = <String>[];
  final opened = <Vehicle?>[];
}

Future<_Calls> _pump(
  WidgetTester tester, {
  Stream<List<Vehicle>>? vehicles,
  String? activeId = 'v1',
  Future<List<Supply>> Function()? supplies,
  Future<void> Function(String uid, String vehicleId)? activator,
}) async {
  final calls = _Calls();
  await tester.pumpWidget(
    MaterialApp(
      home: VehiclesScreen(
        uid: 'u1',
        vehicles: vehicles ?? Stream.value([_fit, _cg]),
        activeVehicleId: Stream.value(activeId),
        suppliesLoader: supplies ?? () async => const <Supply>[],
        activator: activator ?? (_, id) async => calls.activated.add(id),
        deleter: (_, id) async => calls.deleted.add(id),
        formOpener: (vehicle) async => calls.opened.add(vehicle),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return calls;
}

/// Abre o painel de ações do veículo [id].
Future<void> _reveal(WidgetTester tester, String id) async {
  await tester.drag(find.byKey(ValueKey(id)), const Offset(-300, 0));
  await tester.pumpAndSettle();
}

/// O aviso some sozinho; sem isto o timer dele fica pendente. Dois passos,
/// porque o timer de sumir só nasce quando a animação de entrada termina.
Future<void> _flushToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 10));
  await tester.pump(const Duration(seconds: 10));
}

/// O aviso é um `RichText`, que o `find.text` comum não enxerga.
Finder _toast(String message) => find.text(message, findRichText: true);

Finder _active() => find.byKey(const Key('vehicle-card-active'));

void main() {
  group('o que a lista mostra', () {
    testWidgets('um card por veículo, na ordem que chegou', (tester) async {
      await _pump(tester);

      final names = tester
          .widgetList<Text>(find.byKey(const Key('vehicle-card-name')))
          .map((text) => text.data)
          .toList();
      expect(names, ['Fit', 'CG']);
    });

    testWidgets('o em uso é o do perfil', (tester) async {
      await _pump(tester, activeId: 'v2');

      expect(_active(), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('v2')),
          matching: _active(),
        ),
        findsOneWidget,
      );
    });

    // `activeFrom`: a mesma resolução da AppBar e da provisão. Um id que não
    // existe mais cai no primeiro, nunca em "nenhum em uso".
    testWidgets('id órfão: o primeiro fica em uso', (tester) async {
      await _pump(tester, activeId: 'apagado');

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('v1')),
          matching: _active(),
        ),
        findsOneWidget,
      );
    });

    testWidgets('sem id gravado: o primeiro fica em uso', (tester) async {
      await _pump(tester, activeId: null);

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('v1')),
          matching: _active(),
        ),
        findsOneWidget,
      );
    });

    testWidgets('enquanto carrega, um indicador', (tester) async {
      final pending = StreamController<List<Vehicle>>();
      addTearDown(pending.close);
      await tester.pumpWidget(
        MaterialApp(
          home: VehiclesScreen(
            uid: 'u1',
            vehicles: pending.stream,
            activeVehicleId: Stream.value('v1'),
            suppliesLoader: () async => const <Supply>[],
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('sem veículo, diz como começar', (tester) async {
      await _pump(tester, vehicles: Stream.value(const <Vehicle>[]));

      expect(find.text('Nenhum veículo cadastrado.'), findsOneWidget);
    });

    // "Não carregou" não é "não tem": a regra do `getWeather`.
    testWidgets('erro de leitura não vira lista vazia', (tester) async {
      await _pump(tester, vehicles: Stream.error(Exception('sem rede')));

      expect(
        find.text('Não foi possível carregar seus veículos.'),
        findsOneWidget,
      );
      expect(find.text('Nenhum veículo cadastrado.'), findsNothing);
    });
  });

  group('o consumo medido', () {
    testWidgets('com abastecimentos, aparece ao lado do cadastro', (
      tester,
    ) async {
      await _pump(
        tester,
        supplies: () async => [_fill('s1', 10000, 40), _fill('s2', 10400, 40)],
      );

      final line = tester
          .widgetList<Text>(find.byKey(const Key('vehicle-card-consumption')))
          .first
          .data;
      expect(line, contains('no cadastro'));
      expect(line, contains('medido'));
    });

    // Sem os abastecimentos a lista continua inteira; só o medido some.
    testWidgets('abastecimentos que não carregam não derrubam a lista', (
      tester,
    ) async {
      await _pump(tester, supplies: () async => throw Exception('sem rede'));

      expect(find.byKey(const Key('vehicle-card-name')), findsNWidgets(2));
      expect(find.textContaining('medido'), findsNothing);
    });
  });

  group('trocar o veículo em uso', () {
    testWidgets('tocar em outro põe ele em uso e avisa', (tester) async {
      final calls = await _pump(tester);

      await tester.tap(find.byKey(const ValueKey('v2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(calls.activated, ['v2']);
      expect(_toast('Usando CG.'), findsOneWidget);
      await _flushToast(tester);
    });

    testWidgets('tocar no que já está em uso não grava nada', (tester) async {
      final calls = await _pump(tester);

      await tester.tap(find.byKey(const ValueKey('v1')));
      await tester.pump();

      expect(calls.activated, isEmpty);
    });

    testWidgets('falha ao gravar avisa, sem fingir que trocou', (tester) async {
      await _pump(
        tester,
        activator: (_, _) async => throw Exception('sem rede'),
      );

      await tester.tap(find.byKey(const ValueKey('v2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(_toast('Não foi possível trocar de veículo.'), findsOneWidget);
      expect(_toast('Usando CG.'), findsNothing);
      await _flushToast(tester);
    });
  });

  group('editar, excluir e cadastrar', () {
    testWidgets('deslizar mostra editar e excluir', (tester) async {
      await _pump(tester);
      await _reveal(tester, 'v2');

      expect(find.byKey(const ValueKey('veiculo-editar-v2')), findsOneWidget);
      expect(find.byKey(const ValueKey('veiculo-excluir-v2')), findsOneWidget);
    });

    testWidgets('editar abre o cadastro com aquele veículo', (tester) async {
      final calls = await _pump(tester);
      await _reveal(tester, 'v2');

      await tester.tap(find.byKey(const ValueKey('veiculo-editar-v2')));
      await tester.pumpAndSettle();

      expect(calls.opened, [_cg]);
    });

    testWidgets('o "+" abre o cadastro vazio', (tester) async {
      final calls = await _pump(tester);

      await tester.tap(find.byKey(const Key('vehicles-add')));
      await tester.pumpAndSettle();

      expect(calls.opened, [null]);
    });

    testWidgets('excluir pergunta antes, e cancelar não apaga', (tester) async {
      final calls = await _pump(tester);
      await _reveal(tester, 'v2');

      await tester.tap(find.byKey(const ValueKey('veiculo-excluir-v2')));
      await tester.pumpAndSettle();

      expect(find.text('Excluir veículo?'), findsOneWidget);
      // O medo natural é perder o lucro já calculado: o diálogo responde.
      expect(
        find.textContaining('mantêm a provisão que foi calculada com ele'),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(calls.deleted, isEmpty);
    });

    testWidgets('confirmar exclui aquele veículo', (tester) async {
      final calls = await _pump(tester);
      await _reveal(tester, 'v2');

      await tester.tap(find.byKey(const ValueKey('veiculo-excluir-v2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir'));
      await tester.pump();

      expect(calls.deleted, ['v2']);
      await _flushToast(tester);
    });
  });
}
