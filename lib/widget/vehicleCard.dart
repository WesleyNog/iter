import 'package:flutter/material.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/Utils/fuelEconomy.dart';
import 'package:iter/Utils/vehicleCost.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/widget/chartCard.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/vehicleThumb.dart';

/// Um veículo na lista: imagem, nome, ficha e quanto ele custa por quilômetro.
///
/// A taxa aparece aqui e não só no formulário porque é o número que decide o
/// lucro de cada rota — quem troca de veículo precisa ver o que está trocando.
class VehicleCard extends StatelessWidget {
  const VehicleCard({
    super.key,
    required this.vehicle,
    this.isActive = false,
    this.onTap,
    this.economy,
  });

  final Vehicle vehicle;
  final bool isActive;
  final VoidCallback? onTap;

  /// Consumo medido, por combustível. `null` quando a tela ainda não calculou.
  ///
  /// Vem pronto de fora para o card continuar burro e testável: quem lê os
  /// abastecimentos é a tela.
  final Map<SupplyFuel, EconomyResult>? economy;

  @override
  Widget build(BuildContext context) {
    final rate = totalRatePerKm(vehicle);

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          // A borda azul é o que diferencia o ativo de longe, sem depender de
          // ler o selo.
          color: isActive ? Colors.blue : Colors.grey.shade300,
          width: isActive ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              VehicleThumb(vehicle: vehicle),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            vehicle.displayName,
                            key: const Key('vehicle-card-name'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        if (isActive) const _ActiveBadge(),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      vehicle.subtitle,
                      key: const Key('vehicle-card-subtitle'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      // `—` quando falta o consumo: dizer "R$ 0,1193" seria
                      // anunciar um sétimo do custo real do carro.
                      rate == null ? '—' : '${formatRate(rate)} /km',
                      key: const Key('vehicle-card-rate'),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: rate == null
                            ? Colors.grey
                            : Colors.blue.shade700,
                      ),
                    ),
                    if (consumptionLine(vehicle, economy) case final line?) ...[
                      const SizedBox(height: 2),
                      Text(
                        line,
                        key: const Key('vehicle-card-consumption'),
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A ficha do veículo na lista: `Honda Fit EXL 1.5 · 2012 · Flex`.
///
/// O ano fica, ao contrário da linha dos formulários
/// ([FormVehicleRow.lineOf]): na lista, ele é o que separa dois carros do
/// mesmo modelo.
String vehicleListLine(Vehicle vehicle) =>
    '${vehicle.subtitle} · ${vehicle.fuel.label}';

/// O custo por km e a rota de 50 km, e o aviso da peça que ficou fora da
/// conta — a mesma peça na cabeça do cadastro e na da lista de veículos.
///
/// O aviso vem junto do número, sempre: sem ele, um carro com o Pneu sem
/// preço mostra um custo menor do que tem, e o lucro de cada rota sai maior.
class VehicleCostSummary extends StatelessWidget {
  const VehicleCostSummary({super.key, required this.vehicle, this.detail});

  final Vehicle vehicle;

  /// O que vem entre o custo e o aviso: na lista, a linha de consumo.
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    final total = totalRatePerKm(vehicle);
    final missing = unpricedParts(vehicle);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _CostPair(
                'Custo por km',
                // Sem consumo o total é `null`, e mostrar só as peças diria
                // R$ 0,119/km de um carro que gasta R$ 0,819.
                total == null ? '—' : formatRate(total),
                total == null ? '' : '/km',
                textKey: const Key('vehicle-total-rate'),
              ),
            ),
            Container(width: 1, height: 40, color: Colors.white24),
            const SizedBox(width: 16),
            Expanded(
              child: _CostPair(
                'Rota de 50 km',
                total == null
                    ? '—'
                    : CurrencyFormatterHelper.formatMoney(total * 50),
                '',
                textKey: const Key('vehicle-route-50'),
              ),
            ),
          ],
        ),
        if (detail case final detail?) ...[const SizedBox(height: 12), detail],
        if (missing.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    // Peça descartada em silêncio é custo que ele acha que
                    // provisionou e não provisionou.
                    'Fora da conta, faltam dados: ${missing.join(', ')}',
                    key: const Key('vehicle-missing-parts'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Um número da cabeça com o rótulo em cima: "CUSTO POR KM / R$ 0,8193/km".
class _CostPair extends StatelessWidget {
  const _CostPair(this.caption, this.number, this.unit, {this.textKey});

  final String caption;
  final String number;
  final String unit;

  /// Vai no texto, onde os testes do cadastro sempre procuraram o número.
  final Key? textKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FormHeadLabel(caption),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            key: textKey,
            TextSpan(
              children: [
                TextSpan(
                  text: number,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (unit.isNotEmpty)
                  TextSpan(
                    text: unit,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70,
                    ),
                  ),
              ],
            ),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

/// O veículo em uso, na cabeça azul da lista: o que ele é e quanto custa.
class VehicleHeadCard extends StatelessWidget {
  const VehicleHeadCard({
    super.key,
    required this.vehicle,
    this.economy,
    this.onEdit,
  });

  final Vehicle vehicle;

  /// Consumo medido, por combustível; o mesmo de [VehicleCard.economy].
  final Map<SupplyFuel, EconomyResult>? economy;

  /// Abre o cadastro. Sem ele, a pílula "Editar" não aparece.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withValues(alpha: 0.8);
    final line = consumptionLine(vehicle, economy);

    return FormHeadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: FormHeadLabel('Em uso', key: Key('vehicle-card-active')),
              ),
              if (onEdit case final onEdit?)
                FormHeadPill(
                  key: const Key('vehicle-head-edit'),
                  label: 'Editar',
                  icon: Icons.edit_outlined,
                  onTap: onEdit,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              VehicleThumb(
                vehicle: vehicle,
                size: 64,
                radius: 16,
                background: Colors.white,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vehicle.displayName,
                      key: const Key('vehicle-card-name'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    // Sem limite de linhas, como a linha do veículo nos
                    // formulários: o combustível vem no fim, que é a parte
                    // que as reticências cortam.
                    Text(
                      vehicleListLine(vehicle),
                      key: const Key('vehicle-card-subtitle'),
                      style: TextStyle(color: soft, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(height: 1, color: Colors.white24),
          const SizedBox(height: 14),
          VehicleCostSummary(
            vehicle: vehicle,
            detail: line == null
                ? null
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.speed, color: soft, size: 16),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          line,
                          key: const Key('vehicle-card-consumption'),
                          style: TextStyle(color: soft, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Um veículo que não está em uso, numa linha do cartão branco da lista.
/// Tocar põe ele em uso.
class VehicleRow extends StatelessWidget {
  const VehicleRow({
    super.key,
    required this.vehicle,
    this.economy,
    this.onTap,
  });

  final Vehicle vehicle;
  final Map<SupplyFuel, EconomyResult>? economy;
  final VoidCallback? onTap;

  /// Onde o texto começa: a divisória do cartão recua até aqui.
  static const textInset = 14.0 + 44 + 12;

  @override
  Widget build(BuildContext context) {
    final rate = totalRatePerKm(vehicle);
    final missing = unpricedParts(vehicle);
    final line = consumptionLine(vehicle, economy);
    final grey = Colors.grey.shade600;
    final rateColor = rate == null ? Colors.grey : Colors.blue.shade700;
    final alerta = ChartPalette.alerta.gradient.first;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VehicleThumb(vehicle: vehicle, size: 44, radius: 12),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Num `Wrap`, e não numa `Row`: com a fonte a 2×, a taxa ao
                  // lado espremia o nome, e "Dolphin" quebrava no meio. Aqui
                  // ela desce para baixo do nome quando não cabe.
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      key: const Key('vehicle-row-title'),
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          vehicle.displayName,
                          key: const Key('vehicle-card-name'),
                          style: FormDetailRow.valueStyle,
                        ),
                        Text.rich(
                          key: const Key('vehicle-card-rate'),
                          TextSpan(
                            children: [
                              TextSpan(
                                // `—` quando falta o consumo: dizer
                                // "R$ 0,1193" seria anunciar um sétimo do
                                // custo real do carro.
                                text: rate == null ? '—' : formatRate(rate),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (rate != null)
                                const TextSpan(
                                  text: '/km',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                          style: TextStyle(color: rateColor),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    vehicleListLine(vehicle),
                    key: const Key('vehicle-card-subtitle'),
                    style: TextStyle(fontSize: 12, color: grey),
                  ),
                  if (line != null)
                    Text(
                      line,
                      key: const Key('vehicle-card-consumption'),
                      style: TextStyle(fontSize: 11.5, color: grey),
                    ),
                  // Trocar para este veículo é justamente quando importa saber
                  // que a taxa ao lado deixa uma peça de fora.
                  if (missing.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: alerta,
                          size: 15,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'Fora da conta: ${missing.join(', ')}',
                            key: const Key('vehicle-row-missing'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: alerta,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveBadge extends StatelessWidget {
  const _ActiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('vehicle-card-active'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'EM USO',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: Colors.blue.shade700,
        ),
      ),
    );
  }
}

/// A linha de consumo do card: o que está no cadastro e o que foi medido.
///
/// `10,0 km/l no cadastro · 10,96 medido` — os dois lado a lado, porque o
/// ponto é justamente ver a diferença. O cadastro é o número que alimenta a
/// provisão de toda rota; o medido é o que o carro faz de verdade. No elétrico,
/// `6,50 km/kWh no cadastro · 6,80 medido`.
///
/// Devolve `null` quando não há o que dizer: sem consumo cadastrado e sem
/// abastecimento nenhum, a linha seria ruído.
String? consumptionLine(Vehicle vehicle, Map<SupplyFuel, EconomyResult>? economy) {
  final registered = vehicle.consumption;
  // A unidade do cadastro vem do combustível do veículo; flex é litro.
  final fuel = SupplyFuel.fromVehicle(vehicle.fuel) ?? SupplyFuel.gasolina;
  // O número sem a unidade, que aparece uma vez só, no cadastro.
  String bare(double kmPerLiter) => formatEconomy(kmPerLiter).split(' ').first;
  final measured = <String>[
    for (final entry in (economy ?? const {}).entries)
      if (entry.value.economy case final e?)
        // Com um combustível só, o nome dele seria repetição do óbvio.
        (economy!.length == 1)
            ? bare(e.kmPerLiter)
            : '${entry.key.label.toLowerCase()} ${bare(e.kmPerLiter)}',
  ];

  if (registered == null && measured.isEmpty) {
    // Há abastecimento, mas ainda não dá para medir: vale dizer o que destrava.
    final temAbastecimento = (economy ?? const {}).isNotEmpty;
    if (!temAbastecimento) return null;
    return fuel.isEnergy
        ? 'Informe o KM ao recarregar para medir o consumo'
        : 'Informe o KM ao abastecer para medir o consumo';
  }

  return [
    if (registered != null)
      '${formatEconomy(registered, fuel: fuel)} no cadastro',
    if (measured.isNotEmpty) '${measured.join(' · ')} medido',
  ].join(' · ');
}
