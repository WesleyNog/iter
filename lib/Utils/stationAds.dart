/// Onde entra anúncio na lista de "Postos da região". Ver
/// `docs/specs/anuncios-no-feed.md` ("Na lista de postos").
library;

/// De quantos em quantos postos entra um anúncio.
///
/// Fixo, e não irregular como o `kFeedCadence`: o feed é rolado sem destino,
/// e um ritmo que o olho aprende vira cenário. Aqui a pessoa veio **escolher
/// um posto**, e quase sempre escolhe entre os primeiros — a lista vem pela
/// distância. Cinco cards limpos antes do primeiro anúncio é o que deixa a
/// escolha comum sem anúncio nenhum na frente.
const int kStationsAdEvery = 5;

/// O anúncio que entra **depois** do item [index] de uma lista de [length]
/// itens: o número de ordem dele (0 para o primeiro), ou `null` quando ali não
/// entra nenhum.
///
/// O número de ordem é a âncora do banner, e **não** o id do posto que vem
/// antes. O filtro de texto refaz a lista a cada letra digitada: ancorado no
/// posto, cada letra pediria um banner novo, e pedido sem impressão é o que
/// derruba a taxa de preenchimento. Ancorado na ordem, "o primeiro anúncio"
/// continua o mesmo objeto seja qual for o quinto posto da vez — e o
/// `AdWidget` segue sem aparecer duas vezes, porque cada número de ordem
/// aparece uma vez só na lista.
///
/// **Nunca depois do último**: a regra 4 do feed. Ali o anúncio ficaria
/// colado no "Outro / não listado", um botão, e com menos conteúdo em volta. A
/// mesma conta dá a regra 1 de graça: lista com até [every] postos não tem
/// anúncio nenhum.
int? stationAdAfter(int index, int length, {int every = kStationsAdEvery}) {
  final position = index + 1;
  if (position % every != 0 || position >= length) return null;
  return position ~/ every - 1;
}
