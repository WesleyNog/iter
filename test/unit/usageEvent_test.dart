import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/appScreen.dart';
import 'package:iter/Utils/periodSelection.dart';
import 'package:iter/Utils/usageEvent.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/model/vehicle.dart';

/// Todos os eventos, com todas as combinações de parâmetro.
List<UsageEvent> _all() => [
  UsageEvent.login,
  for (final mode in SaveMode.values) ...[
    for (final company in Company.values)
      for (final status in StatusRoute.values)
        UsageEvent.rotaSalva(mode: mode, company: company, status: status),
    for (final fuel in SupplyFuel.values)
      UsageEvent.abastecimentoSalvo(mode: mode, fuel: fuel),
    for (final action in MaintenanceAction.values)
      UsageEvent.manutencaoSalva(mode: mode, action: action),
    for (final type in VehicleType.values)
      UsageEvent.veiculoSalvo(mode: mode, type: type),
  ],
  for (final status in StatusRoute.values) UsageEvent.rotaStatus(status),
  UsageEvent.pacotesSalvos,
  for (final origin in StationOrigin.values) UsageEvent.postoEscolhido(origin),
  UsageEvent.postoFavoritado,
  UsageEvent.comoChegar,
  for (final kind in PeriodKind.values) UsageEvent.periodoTrocado(kind),
  for (final type in VehicleType.values)
    for (final outcome in FipeOutcome.values)
      UsageEvent.fipeConsultada(type: type, outcome: outcome),
  UsageEvent.meiPdf,
  UsageEvent.postPublicado,
  UsageEvent.comentarioEnviado,
  UsageEvent.curtida,
  UsageEvent.conviteEnviado,
  UsageEvent.conviteAceito,
];

final _valid = RegExp(r'^[a-z][a-z_]{0,39}$');

void main() {
  // Escritos à mão de propósito: renomear um separa a história dele no console
  // em duas, e isso tem de ser uma decisão, não um efeito colateral.
  test('os nomes e os valores dos eventos são contrato', () {
    final found = <String, Map<String, Set<Object>>>{};
    for (final event in _all()) {
      final params = found.putIfAbsent(event.name, () => {});
      event.parameters.forEach(
        (key, value) => params.putIfAbsent(key, () => {}).add(value),
      );
    }

    const modo = {'criar', 'editar'};
    const status = {'agendado', 'andamento', 'concluido', 'pago', 'semRota'};
    expect(found, {
      'login': <String, Set<Object>>{},
      'rota_salva': {
        'modo': modo,
        'empresa': {'mercadolivre', 'amazon', 'shopee'},
        'status': status,
      },
      'rota_status': {'status': status},
      'pacotes_salvos': <String, Set<Object>>{},
      'abastecimento_salvo': {
        'modo': modo,
        'tipo': {'combustivel', 'recarga'},
      },
      'manutencao_salva': {
        'modo': modo,
        'tipo': {'reparo', 'substituicao'},
      },
      'veiculo_salvo': {
        'modo': modo,
        'tipo': {'carro', 'moto'},
      },
      'posto_escolhido': {
        'origem': {'perto', 'outro_local', 'favoritos'},
      },
      'posto_favoritado': <String, Set<Object>>{},
      'como_chegar': <String, Set<Object>>{},
      'periodo_trocado': {
        'periodo': {'mes', 'semana', 'personalizado'},
      },
      'fipe_consultada': {
        'tipo': {'carro', 'moto'},
        'resultado': {'preco', 'sem_preco', 'falha'},
      },
      'mei_pdf': <String, Set<Object>>{},
      'post_publicado': <String, Set<Object>>{},
      'comentario_enviado': <String, Set<Object>>{},
      'curtida': <String, Set<Object>>{},
      'convite_enviado': <String, Set<Object>>{},
      'convite_aceito': <String, Set<Object>>{},
    });
  });

  test('os nomes das telas são contrato', () {
    expect(
      [for (final screen in AppScreen.values) screen.id].join(' '),
      'login graficos lista resumo amigos ranking mural nova_rota editar_rota '
      'leitor_pacotes abastecimento manutencao gastos veiculos veiculo '
      'postos_regiao buscar_local mapa_postos postos_favoritos '
      'historico_precos tabela_fipe relatorio_mei adicionar_amigo ler_qr_amigo '
      'nova_publicacao excluir_conta',
    );
  });

  // Fora do formato o SDK descarta o evento e só avisa no log nativo.
  test('nomes no formato do Analytics, sem prefixo reservado', () {
    final names = [
      for (final screen in AppScreen.values) screen.id,
      for (final event in _all()) ...[event.name, ...event.parameters.keys],
    ];
    for (final name in names) {
      expect(name, matches(_valid));
      expect(name, isNot(matches(RegExp('^(firebase_|google_|ga_)'))));
    }
  });

  // A promessa da política de privacidade, lida no fonte: um construtor público
  // que receba texto ou número é a porta para valor, bairro ou nome.
  test('nenhum construtor de evento recebe texto ou número', () {
    final source = File('lib/Utils/usageEvent.dart').readAsStringSync();
    final body = source.substring(source.indexOf('class UsageEvent {'));
    final constructors = RegExp(
      r'^  UsageEvent\.[a-z]\w*\(([^)]*)\)',
      multiLine: true,
    ).allMatches(body).toList();

    expect(constructors, hasLength(8));
    for (final constructor in constructors) {
      expect(
        constructor[1],
        isNot(matches(RegExp(r'\b(String|int|double|num|Object|dynamic)\b'))),
      );
    }
  });

  // Rota sem nome some do relatório sem aviso nenhum.
  test('toda tela abre por appRoute', () {
    final loose = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.endsWith('services/appRoute.dart') &&
            RegExp(
              r'(Material|Cupertino)PageRoute(<.*>)?\(|PageRouteBuilder',
            ).hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(loose, isEmpty);
  });
}
