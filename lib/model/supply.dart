/// Um abastecimento: o dinheiro que saiu do bolso na bomba.
///
/// Não confundir com a provisão de combustível da rota. Aquela é **estimativa**
/// por quilômetro rodado, congelada dentro do lucro; isto aqui é o gasto real,
/// na data em que aconteceu. Somar os dois contaria a gasolina duas vezes — ver
/// `docs/specs/abastecimento.md`.
library;

import 'package:iter/Utils/dated.dart';
import 'package:iter/Utils/mapRead.dart';
import 'package:iter/Utils/text.dart';
import 'package:iter/model/vehicle.dart';

/// O que foi para o tanque.
///
/// Não tem `flex`, ao contrário de [FuelType]: flex é a capacidade do carro, não
/// o líquido da bomba. Quem abastece põe gasolina **ou** etanol, e é justamente
/// por o tipo não permitir "flex" que a tela é obrigada a perguntar.
enum SupplyFuel {
  gasolina,
  etanol,
  diesel,
  eletrico;

  /// O combustível que o veículo obriga, ou `null` quando só o motorista sabe.
  ///
  /// `null` é o tipo dizendo **"pergunte"**: é dele que o seletor da tela
  /// depende, e não de um `if (vehicle.fuel == FuelType.flex)` espalhado pelo
  /// formulário.
  static SupplyFuel? fromVehicle(FuelType? fuel) => switch (fuel) {
    FuelType.gasolina => SupplyFuel.gasolina,
    FuelType.etanol => SupplyFuel.etanol,
    FuelType.diesel => SupplyFuel.diesel,
    FuelType.eletrico => SupplyFuel.eletrico,
    FuelType.flex => null,
    null => null,
  };

  /// O que o seletor do flex oferece.
  static const flexChoices = [SupplyFuel.gasolina, SupplyFuel.etanol];

  /// O combustível do formulário depois de escolher um veículo de
  /// combustível [vehicle], vindo de [current].
  ///
  /// Combustível único decide sozinho. O flex mantém [current] só quando é
  /// um dos [flexChoices], e no resto volta para gasolina: do elétrico para
  /// um flex, manter o `eletrico` deixava o formulário em recarga com o
  /// seletor Gasolina/Etanol junto, e gravava recarga num carro a combustão.
  /// Sem veículo, nada muda.
  static SupplyFuel forVehicle(FuelType? vehicle, SupplyFuel current) {
    if (fromVehicle(vehicle) case final fixed?) return fixed;
    if (vehicle == null) return current;
    return flexChoices.contains(current) ? current : SupplyFuel.gasolina;
  }

  String get label => switch (this) {
    SupplyFuel.gasolina => 'Gasolina',
    SupplyFuel.etanol => 'Etanol',
    SupplyFuel.diesel => 'Diesel',
    SupplyFuel.eletrico => 'Elétrico',
  };

  /// A recarga do carro elétrico, e não um líquido de bomba.
  bool get isEnergy => this == SupplyFuel.eletrico;

  /// A unidade de [Supply.liters]: `L`, ou `kWh` na recarga.
  ///
  /// **A única fonte da unidade.** Todo texto que escreve litro, `/L` ou
  /// `km/l` pergunta aqui, e nunca ao nome do campo, que na recarga mente. Ver
  /// `docs/specs/recarga-eletrica.md`.
  String get unit => isEnergy ? 'kWh' : 'L';
}

/// O nome do posto da recarga feita em casa.
///
/// É um posto digitado, com id vazio, como o "Outro / não listado": o mesmo
/// caminho que já nunca relata preço. Em casa não há posto, e nenhuma conta
/// usa o local; o que "em casa" muda é a tela, que não abre a lista.
const homeStationName = 'Em casa';

/// Um posto, como o OpenStreetMap o conhece.
class FuelStation {
  const FuelStation({
    required this.id,
    required this.name,
    this.brand,
    this.suburb,
    this.address,
    required this.lat,
    required this.lng,
  });

  /// Id do OSM com o tipo junto: `way-123456`, `node-98765`.
  ///
  /// Vem da fonte, então dois usuários no mesmo posto escrevem no mesmo
  /// documento de `gastop` sem combinar nada.
  final String id;

  final String name;
  final String? brand;

  /// O bairro, de `addr:suburb`. Metade dos postos do OSM não tem — e então é
  /// `null`, nunca texto vazio: o card decide pela ausência se desenha a linha.
  final String? suburb;

  /// "Rua, número", de `addr:street` e `addr:housenumber`. É o título do card
  /// quando o OSM não tem nome — "o Shell da Antônio Sales" é como o posto é
  /// lembrado. `null` sem rua: número sozinho não localiza nada.
  final String? address;

  final double lat;
  final double lng;

  /// `Posto Vila III | BR` — nome e bandeira, quando há os dois.
  ///
  /// A bandeira vem junto na resposta da Overpass, então mostrar não custa
  /// requisição nenhuma. Foi por isso que ela ganhou do logo de verdade: aquele
  /// exigiria consultar o Wikidata e depois o Commons para **cada** marca, e a
  /// Petrobras — uma das maiores do Brasil — nem tem logo cadastrado lá.
  ///
  /// Muito posto no OSM não tem `name`, só `brand`; e alguns já trazem a
  /// bandeira dentro do próprio nome, que é o caso que [_mentions] evita
  /// duplicar.
  String get label {
    final stationName = name.trim();
    final brandName = brand?.trim() ?? '';

    if (stationName.isEmpty) {
      return brandName.isEmpty ? 'Posto sem nome' : brandName;
    }
    if (brandName.isEmpty || _mentions(stationName, brandName)) {
      return stationName;
    }

    return '$stationName | $brandName';
  }

  /// Se o nome já cita a bandeira, comparando **palavra a palavra**.
  ///
  /// Palavra inteira e não trecho: com `contains`, a bandeira "BR" casaria
  /// dentro de "Posto **Br**asil" e a informação sumiria justamente onde ela
  /// era nova.
  static bool _mentions(String stationName, String brandName) {
    final wanted = normalizeKey(brandName);
    if (wanted.isEmpty) return false;

    return stationName
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .map(normalizeKey)
        .contains(wanted);
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'brand': brand,
    'suburb': suburb,
    'address': address,
    'lat': lat,
    'lng': lng,
  };

  factory FuelStation.fromMap(Map<String, dynamic> map) => FuelStation(
    id: map['id'] as String? ?? '',
    name: map['name'] as String? ?? '',
    brand: map['brand'] as String?,
    suburb: map['suburb'] as String?,
    address: map['address'] as String?,
    lat: readDouble(map['lat']) ?? 0,
    lng: readDouble(map['lng']) ?? 0,
  );
}

class Supply implements Dated {
  const Supply({
    required this.id,
    this.vehicleId,
    required this.value,
    this.liters,
    this.fuel = SupplyFuel.gasolina,
    this.odometer,
    this.station,
    this.lat,
    this.lng,
    this.hasInvoice = false,
    required this.date,
    required this.createdAt,
  });

  @override
  final String id;

  /// Qual veículo foi abastecido. `null` quando não havia nenhum cadastrado.
  final String? vehicleId;

  /// Quanto saiu do bolso. Único campo obrigatório do formulário.
  final double value;

  /// Litros da bomba, ou **kWh na recarga** ([SupplyFuel.unit]). Opcional — e
  /// sem ele não há preço do litro para conferir, nem preço para relatar ao
  /// posto.
  ///
  /// Os kWh moram aqui, e não num campo próprio, porque as recargas gravadas
  /// antes de a recarga existir já os puseram no campo "Litros": um elétrico
  /// não tem litro nenhum para digitar ali. Um campo `kwh` deixaria essas
  /// recargas sem quantidade.
  final double? liters;

  final SupplyFuel fuel;

  /// KM do painel no momento do abastecimento.
  ///
  /// É a semente do consumo real: com o hodômetro de dois abastecimentos
  /// seguidos e os litros do segundo sai o km/l de verdade — o dado que
  /// nenhuma API brasileira fornece.
  final double? odometer;

  /// `null` quando não deu para saber o posto ou quando foi digitado à mão.
  final FuelStation? station;

  /// Onde o usuário estava. Serve para reconstruir o contexto depois.
  final double? lat;
  final double? lng;

  /// O motorista tem a nota ou o cupom deste gasto.
  ///
  /// É o que separa o gasto que entra no Imposto de Renda do que não se
  /// comprova, no Relatório do MEI. Ausente lê `false`: ninguém afirmou que a
  /// nota existe. Ver `docs/specs/relatorio-mei.md`.
  final bool hasInvoice;

  /// Data do abastecimento — pode ser anterior a [createdAt], para quem
  /// registra depois.
  @override
  final String date;

  final String createdAt;

  /// O número que ele confere com o painel da bomba — ou, na recarga, o
  /// preço do kWh: a divisão não sabe a unidade.
  ///
  /// **Derivado, nunca gravado**: `value / liters` é uma linha, e valor
  /// derivado que se grava um dia discorda da origem. `null` — não zero e nunca
  /// infinito — quando não há litros.
  double? get pricePerLiter {
    final l = liters;
    if (l == null || l <= 0) return null;
    return value / l;
  }

  /// O mesmo abastecimento com a marca da nota trocada.
  ///
  /// Passa pelo mapa, e não por um construtor repetido: a lista de campos fica
  /// num lugar só, e um campo novo não tem como sumir aqui.
  Supply withInvoice(bool value) =>
      Supply.fromMap({...toMap(), 'hasInvoice': value});

  Map<String, dynamic> toMap() => {
    'id': id,
    'vehicleId': vehicleId,
    'value': value,
    'liters': liters,
    'fuel': fuel.name,
    'odometer': odometer,
    'station': station?.toMap(),
    'lat': lat,
    'lng': lng,
    'hasInvoice': hasInvoice,
    'date': date,
    'createdAt': createdAt,
  };

  factory Supply.fromMap(Map<String, dynamic> map) {
    final rawStation = map['station'];

    return Supply(
      id: map['id'] as String? ?? '',
      vehicleId: map['vehicleId'] as String?,
      value: readDouble(map['value']) ?? 0,
      liters: readDouble(map['liters']),
      fuel: readEnum(SupplyFuel.values, map['fuel'], SupplyFuel.gasolina),
      odometer: readDouble(map['odometer']),
      // `is Map` segura um documento corrompido sem derrubar o abastecimento
      // inteiro — o posto é o pedaço mais frágil, porque vem de fora.
      station: rawStation is Map
          ? FuelStation.fromMap(Map<String, dynamic>.from(rawStation))
          : null,
      lat: readDouble(map['lat']),
      lng: readDouble(map['lng']),
      hasInvoice: map['hasInvoice'] == true,
      date: map['date'] as String? ?? '',
      createdAt: map['createdAt'] as String? ?? '',
    );
  }
}
