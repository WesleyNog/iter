/// As ações que a telemetria conta. Ver `docs/specs/telemetria.md`.
///
/// **A lista é fechada pela forma, não pela disciplina.** O construtor é
/// privado, e os públicos só recebem enums: não há como mandar valor, KM,
/// bairro, posto, nome ou texto digitado, nem por engano. Um construtor com
/// `String` ou número aqui desfaz a promessa da política de privacidade.
///
/// Os nomes são contrato, como os enums gravados no Firestore: renomear um
/// perde a história dele no console.
library;

import 'package:iter/Utils/periodSelection.dart' show PeriodKind;
import 'package:iter/model/maintenance.dart' show MaintenanceAction;
import 'package:iter/model/newRouteModal.dart' show Company, StatusRoute;
import 'package:iter/model/supply.dart' show SupplyFuel;
import 'package:iter/model/vehicle.dart' show VehicleType;

/// Criar e editar são o mesmo formulário em todo o app.
enum SaveMode {
  criar,
  editar;

  static SaveMode of({required bool isEditing}) => isEditing ? editar : criar;
}

/// De qual lista saiu o posto do abastecimento.
enum StationOrigin {
  perto('perto'),
  outroLocal('outro_local'),
  favoritos('favoritos');

  const StationOrigin(this.id);

  final String id;
}

enum FipeOutcome {
  preco('preco'),
  semPreco('sem_preco'),
  falha('falha');

  const FipeOutcome(this.id);

  final String id;
}

class UsageEvent {
  const UsageEvent._(this.name, [this.parameters = const {}]);

  static const login = UsageEvent._('login');

  UsageEvent.rotaSalva({
    required SaveMode mode,
    required Company company,
    required StatusRoute status,
  }) : this._('rota_salva', {
         'modo': mode.name,
         'empresa': company.name,
         'status': status.name,
       });

  UsageEvent.rotaStatus(StatusRoute status)
    : this._('rota_status', {'status': status.name});

  static const pacotesSalvos = UsageEvent._('pacotes_salvos');

  /// Só interessa se foi bomba ou tomada; o combustível exato fica de fora.
  UsageEvent.abastecimentoSalvo({
    required SaveMode mode,
    required SupplyFuel fuel,
  }) : this._('abastecimento_salvo', {
         'modo': mode.name,
         'tipo': fuel.isEnergy ? 'recarga' : 'combustivel',
       });

  UsageEvent.manutencaoSalva({
    required SaveMode mode,
    required MaintenanceAction action,
  }) : this._('manutencao_salva', {'modo': mode.name, 'tipo': action.name});

  UsageEvent.veiculoSalvo({required SaveMode mode, required VehicleType type})
    : this._('veiculo_salvo', {'modo': mode.name, 'tipo': type.name});

  UsageEvent.postoEscolhido(StationOrigin origin)
    : this._('posto_escolhido', {'origem': origin.id});

  static const postoFavoritado = UsageEvent._('posto_favoritado');
  static const comoChegar = UsageEvent._('como_chegar');

  UsageEvent.periodoTrocado(PeriodKind kind)
    : this._('periodo_trocado', {'periodo': kind.name});

  UsageEvent.fipeConsultada({
    required VehicleType type,
    required FipeOutcome outcome,
  }) : this._('fipe_consultada', {'tipo': type.name, 'resultado': outcome.id});

  static const meiPdf = UsageEvent._('mei_pdf');
  static const postPublicado = UsageEvent._('post_publicado');
  static const comentarioEnviado = UsageEvent._('comentario_enviado');
  static const curtida = UsageEvent._('curtida');
  static const conviteEnviado = UsageEvent._('convite_enviado');
  static const conviteAceito = UsageEvent._('convite_aceito');

  final String name;
  final Map<String, Object> parameters;
}
