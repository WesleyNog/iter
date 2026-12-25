/// As telas do iter, com o nome que cada uma tem no console do Analytics.
///
/// O [id] é contrato: renomear um separa a história da tela em duas linhas, sem
/// aviso. Folhas e diálogos não estão aqui de propósito. Ver
/// `docs/specs/telemetria.md`.
library;

enum AppScreen {
  login('login'),

  // As abas da Home e as de Amigos, que não são rotas.
  graficos('graficos'),
  lista('lista'),
  resumo('resumo'),
  amigos('amigos'),
  ranking('ranking'),
  mural('mural'),

  novaRota('nova_rota'),
  editarRota('editar_rota'),
  leitorPacotes('leitor_pacotes'),
  abastecimento('abastecimento'),
  manutencao('manutencao'),
  gastos('gastos'),
  veiculos('veiculos'),
  veiculo('veiculo'),
  postosRegiao('postos_regiao'),
  buscarLocal('buscar_local'),
  mapaPostos('mapa_postos'),
  postosFavoritos('postos_favoritos'),
  historicoPrecos('historico_precos'),
  tabelaFipe('tabela_fipe'),
  relatorioMei('relatorio_mei'),
  adicionarAmigo('adicionar_amigo'),
  lerQrAmigo('ler_qr_amigo'),
  novaPublicacao('nova_publicacao'),
  excluirConta('excluir_conta');

  const AppScreen(this.id);

  final String id;
}
