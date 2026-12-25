import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:iter/Utils/appScreen.dart';
import 'package:iter/Utils/fuelEconomy.dart';
import 'package:iter/controller/supplyController.dart';
import 'package:iter/controller/userController.dart';
import 'package:iter/controller/vehicleController.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/screens/addVehicle.dart';
import 'package:iter/services/appRoute.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/glassNavBar.dart' show GlassCircleButton;
import 'package:iter/widget/iconSlideAction.dart';
import 'package:iter/widget/notificationPush.dart';
import 'package:iter/widget/vehicleCard.dart';

/// Os veículos do entregador, e qual deles está em uso.
///
/// O veículo em uso é o que entra na conta da provisão de toda rota concluída,
/// então trocar aqui muda o custo das rotas **daqui para a frente** — as já
/// concluídas guardam o valor em reais e não se mexem.
///
/// As fontes e as ações são injetáveis para o teste montar a tela sem
/// Firestore — a costura de `AddMaintenance` e do extrato de gastos.
class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({
    super.key,
    required this.uid,
    this.vehicles,
    this.activeVehicleId,
    this.suppliesLoader,
    this.activator,
    this.deleter,
    this.formOpener,
  });

  final String uid;

  /// Os veículos. Em produção, `VehicleController.watchAll`.
  final Stream<List<Vehicle>>? vehicles;

  /// O id gravado em `user/{uid}.activeVehicleId`. Em produção, o perfil de
  /// `UserController.watch`.
  final Stream<String?>? activeVehicleId;

  /// Os abastecimentos, para o consumo medido. Em produção,
  /// `SupplyController.fetchAll`.
  final Future<List<Supply>> Function()? suppliesLoader;

  /// Põe o veículo em uso. Em produção, `VehicleController.setActive`.
  final Future<void> Function(String uid, String vehicleId)? activator;

  /// Exclui. Em produção, `VehicleController.delete`, que promove outro
  /// veículo se este era o em uso.
  final Future<void> Function(String uid, String vehicleId)? deleter;

  /// Abre o cadastro: `null` é veículo novo. Em produção, `AddVehicle`.
  final Future<void> Function(Vehicle? vehicle)? formOpener;

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  /// Criados uma vez: montar o stream dentro do build reinscreveria no
  /// Firestore a cada rebuild.
  late final Stream<List<Vehicle>> _vehicles =
      widget.vehicles ?? VehicleController.watchAll(widget.uid);
  late final Stream<String?> _activeId =
      widget.activeVehicleId ??
      UserController.watch(widget.uid).map((user) => user?.activeVehicleId);

  /// Leitura única, e não `watchAll`: o consumo medido muda quando um
  /// abastecimento é registrado — em outra tela, que fecha e volta para cá.
  /// Um listener permanente numa tela que se abre para trocar de carro seria
  /// escuta parada consumindo à toa.
  late final Future<List<Supply>> _supplies =
      widget.suppliesLoader?.call() ?? SupplyController.fetchAll(widget.uid);

  Future<void> _openForm([Vehicle? vehicle]) async {
    final opener = widget.formOpener;
    if (opener != null) return opener(vehicle);

    await Navigator.of(context).push(
      appRoute(
        AppScreen.veiculo,
        (_) => AddVehicle(uid: widget.uid, vehicle: vehicle),
      ),
    );
  }

  Future<void> _setActive(Vehicle vehicle, String? currentActive) async {
    if (vehicle.id == currentActive) return; // já é o de uso

    try {
      await (widget.activator ?? VehicleController.setActive)(
        widget.uid,
        vehicle.id,
      );
      if (!mounted) return;
      showNotification(
        context: context,
        type: 'success',
        msg: 'Usando ${vehicle.displayName}.',
      );
    } catch (e) {
      debugPrint('Erro ao trocar o veículo em uso: $e');
      if (!mounted) return;
      showNotification(
        context: context,
        type: 'error',
        msg: 'Não foi possível trocar de veículo.',
      );
    }
  }

  Future<void> _confirmDelete(Vehicle vehicle) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Excluir veículo?'),
        content: Text(
          '${vehicle.displayName} será apagado. Não dá para desfazer.\n\n'
          // Vale dizer: o medo natural é "vou perder o lucro que já calculei".
          'As rotas já concluídas mantêm a provisão que foi calculada com ele.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Excluir',
              style: TextStyle(color: Colors.red.shade600),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // O controller promove outro veículo se este era o em uso.
      await (widget.deleter ?? VehicleController.delete)(
        widget.uid,
        vehicle.id,
      );
      if (!mounted) return;
      showNotification(
        context: context,
        type: 'success',
        msg: 'Veículo excluído.',
      );
    } catch (e) {
      debugPrint('Erro ao excluir o veículo: $e');
      if (!mounted) return;
      showNotification(
        context: context,
        type: 'error',
        msg: kDebugMode
            ? 'Falha ao excluir: $e'
            : 'Não foi possível excluir o veículo.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Meus veículos')),
      // O mesmo botão do "+" da Home, e não um `FloatingActionButton`: o padrão
      // do Material herda o lilás que o tema semeia com `deepPurple`, que não é
      // cor de lugar nenhum do app.
      floatingActionButton: GlassCircleButton(
        key: const Key('vehicles-add'),
        icon: Icons.add_rounded,
        iconColor: Colors.green,
        tooltip: 'Cadastrar veículo',
        onTap: _openForm,
      ),
      // Um StreamBuilder para os dois: o card precisa saber qual é o em uso, e
      // o perfil é quem guarda isso.
      body: StreamBuilder<String?>(
        stream: _activeId,
        builder: (context, profileSnapshot) {
          if (profileSnapshot.hasError) {
            debugPrint('Erro ao ler o perfil: ${profileSnapshot.error}');
          }

          return _list(profileSnapshot.data);
        },
      ),
    );
  }

  Widget _list(String? activeId) {
    return StreamBuilder<List<Vehicle>>(
      stream: _vehicles,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint('Erro ao ler os veículos: ${snapshot.error}');
          return _message(
            icon: Icons.error_outline,
            title: 'Não foi possível carregar seus veículos.',
            subtitle: kDebugMode ? '${snapshot.error}' : 'Tente novamente.',
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final vehicles = snapshot.data ?? const <Vehicle>[];
        if (vehicles.isEmpty) {
          return _message(
            icon: Icons.directions_car_outlined,
            title: 'Nenhum veículo cadastrado.',
            subtitle:
                'Cadastre o seu para o app calcular o custo e o lucro '
                'de cada rota.',
          );
        }

        // A mesma resolução que a AppBar e o cálculo da provisão usam: sem
        // isso, a tela poderia marcar um carro e a conta usar outro.
        final active = VehicleController.activeFrom(vehicles, activeId);

        return FutureBuilder<List<Supply>>(
          future: _supplies,
          builder: (context, supplySnapshot) {
            if (supplySnapshot.hasError) {
              debugPrint(
                'Erro ao ler os abastecimentos: ${supplySnapshot.error}',
              );
            }
            // Sem os abastecimentos a lista continua inteira; só o consumo
            // medido não aparece.
            final supplies = supplySnapshot.data;

            return _cards(vehicles, active, supplies);
          },
        );
      },
    );
  }

  /// O veículo em uso na cabeça azul; os outros no cartão branco embaixo,
  /// na ordem em que chegaram. Com um só, a cabeça fica sozinha.
  Widget _cards(
    List<Vehicle> vehicles,
    Vehicle? active,
    List<Supply>? supplies,
  ) {
    Map<SupplyFuel, EconomyResult>? economyOf(Vehicle vehicle) =>
        supplies == null
        ? null
        : measuredEconomy(supplies, vehicleId: vehicle.id);
    final others = [
      for (final vehicle in vehicles)
        if (vehicle.id != active?.id) vehicle,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        if (active != null)
          _slidable(
            active,
            VehicleHeadCard(
              vehicle: active,
              economy: economyOf(active),
              onEdit: () => _openForm(active),
            ),
          ),
        if (others.isNotEmpty) ...[
          const FormSectionLabel(
            'Outros veículos',
            trailing: 'Toque para usar',
          ),
          FormDetailCard(
            key: const Key('vehicles-others'),
            indent: VehicleRow.textInset,
            rows: [
              for (final vehicle in others)
                _slidable(
                  vehicle,
                  VehicleRow(
                    vehicle: vehicle,
                    economy: economyOf(vehicle),
                    onTap: () => _setActive(vehicle, active?.id),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  /// Todo veículo desliza, o em uso inclusive: é por aí que ele se exclui.
  /// A pílula "Editar" da cabeça é só o atalho visível do mais comum.
  Widget _slidable(Vehicle vehicle, Widget child) {
    return Slidable(
      key: ValueKey(vehicle.id),
      // O mesmo gesto das rotas e do extrato de gastos, com o mesmo
      // `iconSlideAction`: só o ícone, sem bloco colorido.
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        extentRatio: 0.32,
        children: [
          iconSlideAction(
            keyName: 'veiculo-editar-${vehicle.id}',
            onPressed: () => _openForm(vehicle),
            icon: Icons.edit_outlined,
            color: Colors.blue.shade600,
            tooltip: 'Editar',
          ),
          iconSlideAction(
            keyName: 'veiculo-excluir-${vehicle.id}',
            onPressed: () => _confirmDelete(vehicle),
            icon: Icons.delete_outline,
            color: Colors.red.shade600,
            tooltip: 'Excluir',
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _message({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}
