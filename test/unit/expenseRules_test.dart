import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/expenseRules.dart';
import 'package:iter/Utils/fuelEconomy.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/model/vehicle.dart';

Vehicle _flexFit({double? consumption = 10, FuelType fuel = FuelType.flex}) {
  return Vehicle(
    id: 'v1',
    type: VehicleType.carro,
    brandCode: '25',
    brandName: 'Honda',
    modelCode: '1',
    modelName: 'Fit EXL 1.5',
    nickname: 'Fit',
    fuel: fuel,
    fuelPrice: 7,
    consumption: consumption,
    parts: Vehicle.defaultParts(VehicleType.carro),
    createdAt: '2026-01-01T00:00:00.000',
  );
}

FuelEconomy _economy({
  SupplyFuel fuel = SupplyFuel.gasolina,
  double kmPerLiter = 10.96,
  int fills = 3,
}) {
  return (
    fuel: fuel,
    kmPerLiter: kmPerLiter,
    km: 800,
    liters: 800 / kmPerLiter,
    fills: fills,
  );
}

Vehicle _fit({List<MaintenancePart>? parts}) {
  return Vehicle(
    id: 'v1',
    type: VehicleType.carro,
    brandCode: '25',
    brandName: 'Honda',
    modelCode: '1',
    modelName: 'Fit EXL 1.5',
    nickname: 'Fit',
    fuel: FuelType.flex,
    fuelPrice: 7,
    consumption: 10,
    parts: parts ?? Vehicle.defaultParts(VehicleType.carro),
    createdAt: '2026-01-01T00:00:00.000',
  );
}

Maintenance _m({
  MaintenanceItem item = MaintenanceItem.pneu,
  MaintenanceAction action = MaintenanceAction.substituicao,
  double value = 2400,
}) {
  return Maintenance(
    id: 'm1',
    item: item,
    action: action,
    value: value,
    date: '2026-08-06T10:00:00.000',
    createdAt: '2026-08-06T10:00:00.000',
  );
}

void main() {
  group('matchingPart — achar a peça do cadastro', () {
    test('acha pelo nome exato', () {
      expect(matchingPart(_fit(), MaintenanceItem.pneu)!.name, 'Pneu');
      expect(matchingPart(_fit(), MaintenanceItem.oleoMotor)!.name, 'Óleo');
      expect(matchingPart(_fit(), MaintenanceItem.pastilhaFreio)!.name, 'Freio');
      expect(matchingPart(_fit(), MaintenanceItem.bateria)!.name, 'Bateria');
    });

    test('ignora acento e caixa — a lista de peças é editável', () {
      // Quem criou a peça digitando "OLEO" continua sendo entendido.
      final v = _fit(
        parts: const [MaintenancePart(name: 'OLEO', price: 200, lifeKm: 10000)],
      );

      expect(matchingPart(v, MaintenanceItem.oleoMotor)!.price, 200);
    });

    test('item sem peça correspondente devolve null', () {
      expect(matchingPart(_fit(), MaintenanceItem.funilaria), isNull);
      expect(matchingPart(_fit(), MaintenanceItem.revisao), isNull);
      expect(matchingPart(_fit(), MaintenanceItem.outros), isNull);
    });

    test('peça renomeada quebra o vínculo, e é o certo', () {
      // "Freio" virou "Pastilha": são nomes diferentes, e adivinhar seria pior
      // do que não oferecer nada.
      final v = _fit(
        parts: const [MaintenancePart(name: 'Pastilha', price: 200, lifeKm: 50000)],
      );

      expect(matchingPart(v, MaintenanceItem.pastilhaFreio), isNull);
    });

    test('veículo sem peça nenhuma devolve null', () {
      expect(matchingPart(_fit(parts: const []), MaintenanceItem.pneu), isNull);
    });
  });

  group('unitPriceFor — o valor dividido pela quantidade', () {
    test('R\$ 2.400 de pneu num carro de 4 rodas dá R\$ 600 cada', () {
      expect(unitPriceFor(_fit(), _m())!, closeTo(600, 1e-9));
    });

    test('peça de quantidade 1 não divide', () {
      expect(
        unitPriceFor(_fit(), _m(item: MaintenanceItem.bateria, value: 900))!,
        closeTo(900, 1e-9),
      );
    });

    test('moto divide por 2', () {
      final moto = _fit(parts: Vehicle.defaultParts(VehicleType.moto));
      expect(unitPriceFor(moto, _m(value: 800))!, closeTo(400, 1e-9));
    });

    test('sem peça correspondente devolve null', () {
      expect(unitPriceFor(_fit(), _m(item: MaintenanceItem.funilaria)), isNull);
    });

    test('valor zero devolve null', () {
      expect(unitPriceFor(_fit(), _m(value: 0)), isNull);
    });
  });

  group('shouldOfferPartUpdate — quando vale perguntar', () {
    test('substituição com preço diferente, oferece', () {
      // Pneu do cadastro está em R$ 500; a troca saiu a R$ 600 por unidade.
      expect(shouldOfferPartUpdate(_fit(), _m()), isTrue);
    });

    test('REPARO nunca oferece', () {
      // O motivo do toggle existir: consertar um pneu por R$ 80 não é o preço
      // de um pneu novo, e aceitar isso destruiria a provisão.
      expect(
        shouldOfferPartUpdate(
          _fit(),
          _m(action: MaintenanceAction.reparo, value: 80),
        ),
        isFalse,
      );
    });

    test('reparo caro também não oferece', () {
      expect(
        shouldOfferPartUpdate(
          _fit(),
          _m(action: MaintenanceAction.reparo, value: 5000),
        ),
        isFalse,
      );
    });

    test('item sem peça correspondente não oferece', () {
      expect(
        shouldOfferPartUpdate(_fit(), _m(item: MaintenanceItem.funilaria)),
        isFalse,
      );
      expect(
        shouldOfferPartUpdate(_fit(), _m(item: MaintenanceItem.revisao)),
        isFalse,
      );
    });

    test('sem veículo não oferece', () {
      expect(shouldOfferPartUpdate(null, _m()), isFalse);
    });

    test('preço praticamente igual não incomoda', () {
      // R$ 2.000 ÷ 4 = R$ 500, que é exatamente o que está no cadastro.
      expect(shouldOfferPartUpdate(_fit(), _m(value: 2000)), isFalse);
    });

    test('peça sem preço no cadastro, oferece', () {
      final v = _fit(
        parts: const [MaintenancePart(name: 'Pneu', lifeKm: 50000, quantity: 4)],
      );

      expect(shouldOfferPartUpdate(v, _m()), isTrue);
    });

    test('valor zero não oferece', () {
      expect(shouldOfferPartUpdate(_fit(), _m(value: 0)), isFalse);
    });
  });

  group('shouldOfferConsumptionUpdate — a terceira das três', () {
    test('com três abastecimentos e valor diferente, oferece', () {
      expect(shouldOfferConsumptionUpdate(_flexFit(), _economy()), isTrue);
    });

    test('com dois abastecimentos ainda não oferece', () {
      // O número já **aparece** na tela com dois; mudar a provisão de toda
      // rota futura com uma leitura só seria decidir no ruído.
      expect(
        shouldOfferConsumptionUpdate(_flexFit(), _economy(fills: 2)),
        isFalse,
      );
    });

    test('veículo sem consumo cadastrado, oferece', () {
      expect(
        shouldOfferConsumptionUpdate(_flexFit(consumption: null), _economy()),
        isTrue,
      );
    });

    test('valor praticamente igual não incomoda', () {
      // O medido varia na terceira casa a cada abastecimento; sem a folga o
      // app perguntaria sempre.
      expect(
        shouldOfferConsumptionUpdate(
          _flexFit(consumption: 10.98),
          _economy(kmPerLiter: 10.96),
        ),
        isFalse,
      );
    });

    test('flex oferece para gasolina e para etanol', () {
      // Só o motorista sabe qual dos dois o consumo do cadastro representa.
      final flex = _flexFit();

      expect(shouldOfferConsumptionUpdate(flex, _economy()), isTrue);
      expect(
        shouldOfferConsumptionUpdate(
          flex,
          _economy(fuel: SupplyFuel.etanol, kmPerLiter: 8),
        ),
        isTrue,
      );
    });

    test('combustível único não aceita medição de outro líquido', () {
      // O consumo com etanol não descreve um carro que roda a gasolina.
      expect(
        shouldOfferConsumptionUpdate(
          _flexFit(fuel: FuelType.gasolina),
          _economy(fuel: SupplyFuel.etanol, kmPerLiter: 8),
        ),
        isFalse,
      );
    });

    test('combustível único aceita a medição do próprio líquido', () {
      expect(
        shouldOfferConsumptionUpdate(
          _flexFit(fuel: FuelType.gasolina),
          _economy(),
        ),
        isTrue,
      );
    });

    test('sem veículo não oferece', () {
      expect(shouldOfferConsumptionUpdate(null, _economy()), isFalse);
    });

    test('consumo zerado não oferece', () {
      expect(
        shouldOfferConsumptionUpdate(_flexFit(), _economy(kmPerLiter: 0)),
        isFalse,
      );
    });
  });

  // O preço do kWh oferecido ao veículo é a média dos últimos 30 dias, e não
  // o da última recarga: em casa o kWh custa perto de R$ 1, no carregador
  // rápido passa de R$ 2. Ver docs/specs/recarga-eletrica.md, regra 4.
  group('averageEnergyPrice', () {
    final now = DateTime(2026, 12, 14, 10);

    Supply recarga(
      String id,
      String date, {
      double value = 30,
      double? kwh = 30,
      String? vehicleId = 'ev',
      SupplyFuel fuel = SupplyFuel.eletrico,
    }) => Supply(
      id: id,
      vehicleId: vehicleId,
      value: value,
      liters: kwh,
      fuel: fuel,
      date: date,
      createdAt: date,
    );

    final tres = [
      recarga('a', '2026-12-01T21:00:00.000'),
      recarga('b', '2026-12-05T21:00:00.000'),
      recarga('c', '2026-12-10T12:00:00.000', value: 75),
    ];

    test('é ponderada: total pago ÷ kWh total', () {
      final average = averageEnergyPrice(tres, vehicleId: 'ev', now: now)!;

      expect(average.price, closeTo(135 / 90, 1e-9));
      expect(average.recharges, 3);
    });

    test('com menos de 3 recargas com kWh, não há média', () {
      expect(
        averageEnergyPrice(tres.take(2), vehicleId: 'ev', now: now),
        isNull,
      );
    });

    test('a recarga grátis entra, e puxa a média para baixo', () {
      final average = averageEnergyPrice(
        [...tres, recarga('d', '2026-12-12T21:00:00.000', value: 0, kwh: 45)],
        vehicleId: 'ev',
        now: now,
      )!;

      expect(average.price, closeTo(135 / 135, 1e-9));
      expect(average.recharges, 4);
    });

    test('sem kWh não entra, nem na contagem', () {
      expect(
        averageEnergyPrice(
          [...tres.take(2), recarga('d', '2026-12-12T21:00:00.000', kwh: null)],
          vehicleId: 'ev',
          now: now,
        ),
        isNull,
      );
    });

    test('a janela começa 30 dias antes, à meia-noite, e inclui a borda', () {
      final average = averageEnergyPrice(
        [
          ...tres,
          recarga('borda', '2026-11-14T08:00:00.000', value: 60),
          recarga('fora', '2026-11-13T23:00:00.000', value: 300),
        ],
        vehicleId: 'ev',
        now: now,
      )!;

      expect(average.recharges, 4);
      expect(average.price, closeTo(195 / 120, 1e-9));
    });

    test('outro veículo e combustível líquido ficam de fora', () {
      expect(
        averageEnergyPrice(
          [
            ...tres.take(2),
            recarga('outro', '2026-12-12T21:00:00.000', vehicleId: 'v2'),
            recarga(
              'gasolina',
              '2026-12-12T21:00:00.000',
              fuel: SupplyFuel.gasolina,
            ),
          ],
          vehicleId: 'ev',
          now: now,
        ),
        isNull,
      );
    });

    test('data ilegível fica de fora em vez de lançar', () {
      expect(
        averageEnergyPrice(
          [...tres.take(2), recarga('corrompida', '')],
          vehicleId: 'ev',
          now: now,
        ),
        isNull,
      );
    });
  });

  group('shouldOfferEnergyPrice — a média do kWh no cadastro', () {
    final dolphin = _flexFit(fuel: FuelType.eletrico);

    test('oferece a média que difere do cadastro', () {
      expect(shouldOfferEnergyPrice(dolphin, 1.5), isTrue);
    });

    test('não oferece o que o cadastro já tem', () {
      expect(shouldOfferEnergyPrice(dolphin, 7.001), isFalse);
    });

    // Só recargas grátis dariam R$ 0 por kWh, e uma provisão zerada.
    test('não oferece média zero', () {
      expect(shouldOfferEnergyPrice(dolphin, 0), isFalse);
    });

    test('só para veículo elétrico', () {
      expect(shouldOfferEnergyPrice(_flexFit(), 1.5), isFalse);
      expect(shouldOfferEnergyPrice(null, 1.5), isFalse);
    });

    // O preço de uma recarga só nunca vai ao cadastro: em casa e no
    // carregador rápido o kWh difere pelo dobro.
    test('o preço de uma recarga só não é oferecido', () {
      final recarga = Supply(
        id: 'r1',
        vehicleId: 'v1',
        value: 75,
        liters: 30,
        fuel: SupplyFuel.eletrico,
        date: '2026-12-14T21:00:00.000',
        createdAt: '2026-12-14T21:00:00.000',
      );

      expect(shouldOfferPriceUpdate(dolphin, recarga), isFalse);
    });
  });
}
