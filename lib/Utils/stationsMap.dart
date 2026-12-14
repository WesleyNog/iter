/// "Postos perto de você": as regras do mapa que não precisam de tela, de rede
/// nem de disco. Ver `docs/specs/mapa-de-postos.md`.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/services/overpass.dart';
import 'package:latlong2/latlong.dart';

/// O raio do mapa, em metros.
///
/// Medido em 2026-10-22: 3 km e 10 km levaram os mesmos ~30 s na Overpass. A
/// espera é fila do servidor, não tamanho da busca — diminuir o raio só
/// tiraria postos do mapa.
const mapRadiusMeters = 10000.0;

/// Quanto o mapa espera a Overpass — o dobro dos 20 s da lista.
///
/// Medido em 2026-10-22: as respostas boas levaram 27 a 31 s, e os 20 s da
/// lista teriam desistido de todas. O mapa pode esperar mais porque não trava
/// nada: ele já está na tela, e só os postos ainda não chegaram.
const overpassMapTimeout = Duration(seconds: 40);

// ---------------------------------------------------------------- A região

/// Onde o app roda: a bbox da região metropolitana de `postos-da-regiao.md`.
///
/// Com o GPS aqui dentro, os postos vêm do arquivo guardado no aparelho; fora,
/// de uma consulta `around` só daquele ponto.
const regionCore = (south: -3.95, west: -38.75, north: -3.68, east: -38.40);

/// O que se consulta e se guarda: o núcleo com 0,1° (~11 km) de cada lado.
///
/// A margem existe por quem está na borda do núcleo — Maracanaú, Caucaia: o
/// círculo de 10 km dele passa da borda, e sem ela os postos de fora sumiriam
/// do mapa sem aviso. Com a margem, todo círculo centrado no núcleo cabe aqui,
/// e a regra fica uma só: GPS no núcleo → arquivo.
const regionQueried = (south: -4.05, west: -38.85, north: -3.58, east: -38.30);

/// Por quanto tempo o arquivo da região vale.
///
/// Posto não abre nem fecha de uma semana para outra. O custo aceito é um posto
/// novo levar até 7 dias para aparecer, e um fechado para sumir.
const regionMaxAge = Duration(days: 7);

/// Se o ponto está dentro de [box], bordas incluídas.
bool insideBox(BBox box, double lat, double lng) =>
    lat >= box.south && lat <= box.north && lng >= box.west && lng <= box.east;

/// Se os postos deste ponto podem vir do arquivo da região.
bool insideCore(double lat, double lng) => insideBox(regionCore, lat, lng);

/// Se o arquivo guardado ainda vale.
///
/// A bbox gravada é comparada com a de agora: se uma versão futura mudar a
/// região, o arquivo antigo descreve outra área. Data no futuro — relógio do
/// aparelho acertado para trás — conta como vencido; senão o arquivo valeria
/// até o relógio alcançá-la.
bool regionFileFresh({
  required BBox box,
  required DateTime fetchedAt,
  required DateTime now,
}) {
  if (box != regionQueried) return false;

  final age = now.difference(fetchedAt);
  return !age.isNegative && age < regionMaxAge;
}

/// A linha da lista **vencida**, usada porque a atualização falhou — a mesma
/// frase no mapa e em "Postos da região".
///
/// A data é a do download, não a de hoje: esconder a idade seria apresentar a
/// lista de duas semanas atrás como a de hoje, a mentira do sol do
/// `getWeather`.
String staleListNote(DateTime fetchedAt) {
  final day = fetchedAt.day.toString().padLeft(2, '0');
  final month = fetchedAt.month.toString().padLeft(2, '0');
  return 'Lista de $day/$month · não foi possível atualizar';
}

/// Os postos até [radius] metros, **na ordem recebida**.
///
/// Quem ordena é `parseStations`, por distância — a mesma regra de
/// `filterStations`: reordenar aqui seria uma segunda noção de "mais próximo".
List<NearbyStation> withinRadius(
  List<NearbyStation> stations, {
  double radius = mapRadiusMeters,
}) => [
  for (final nearby in stations)
    if (nearby.meters <= radius) nearby,
];

// ------------------------------------------------------------- Marcadores

/// Como desenhar um posto no zoom atual.
enum StationMarkerKind {
  /// Um ponto: enquadrando os 10 km, os logos se sobrepõem no Centro.
  dot,

  /// O logo da bandeira, quando já há espaço para ele.
  logo,
}

/// A partir de que zoom o posto vira logo. Valor inicial, a ajustar no
/// aparelho.
const logoZoom = 14.0;

StationMarkerKind markerKindFor(double zoom) =>
    zoom < logoZoom ? StationMarkerKind.dot : StationMarkerKind.logo;

// ------------------------------------------------------ Perto do motorista

/// Quantos postos o mapa enquadra quando a busca volta.
///
/// Três dão escolha sem afastar a câmera até o bairro vizinho. Com um só, o
/// mapa abriria em cima de um posto que pode estar fechado.
const nearbyFrameCount = 3;

/// O zoom mais perto a que o mapa chega sozinho: o de rua, o dos apps de
/// navegação. Mais perto que isso, o motorista vê o quarteirão e nenhum posto.
const nearbyMaxZoom = 16.0;

/// Quanto dura a descida da câmera até o motorista.
const nearbyFlight = Duration(milliseconds: 800);

/// Os pontos que a câmera enquadra quando os postos chegam: o motorista, os
/// [count] postos mais perto dele e o **reflexo** de cada um através dele.
///
/// O reflexo é o que põe o motorista no centro. `CameraFit` centra no meio do
/// retângulo dos pontos, e com cada posto espelhado o retângulo fica simétrico
/// em volta dele — sem isso, o ponto azul abriria encostado na borda, do lado
/// oposto aos postos. Sem posto, só o motorista: quem chama não aproxima.
///
/// Ordena uma cópia: [stations] chega ordenada da busca, mas a regra não
/// depende disso.
List<LatLng> nearbyFrame(
  LatLng me,
  List<NearbyStation> stations, {
  int count = nearbyFrameCount,
}) {
  final nearest = [...stations]..sort((a, b) => a.meters.compareTo(b.meters));
  return [
    me,
    for (final nearby in nearest.take(count)) ...[
      LatLng(nearby.station.lat, nearby.station.lng),
      LatLng(
        2 * me.latitude - nearby.station.lat,
        2 * me.longitude - nearby.station.lng,
      ),
    ],
  ];
}

// ------------------------------------------------------------ Como chegar

/// Os links do "Como chegar", na ordem de tentativa.
///
/// No Android, `geo:` primeiro: o sistema oferece todo app de navegação
/// instalado — o Waze incluído, que muito entregador usa no lugar do Maps. O
/// link `https` do Google Maps é o que sobra no iOS e quando nada atende o
/// `geo:`. As coordenadas são sempre as **do posto**, nunca as do motorista.
///
/// [label] vem de quem chama (`stationTitle`), para o rótulo no app de
/// navegação ser o mesmo título do card.
List<Uri> directionsUris(
  FuelStation station, {
  required String label,
  required TargetPlatform platform,
}) {
  final at = '${station.lat},${station.lng}';
  final web = Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': at,
  });
  if (platform != TargetPlatform.android) return [web];

  // No `geo:` o parêntese fecha o rótulo: um no nome cortaria o resto dele.
  final name = label.replaceAll(RegExp(r'[()]'), '').trim();
  final query = name.isEmpty ? at : '$at(${Uri.encodeComponent(name)})';
  return [Uri.parse('geo:0,0?q=$query'), web];
}

// ------------------------------------------------------------------ Tiles

/// Os tiles do OpenStreetMap.
///
/// Numa constante porque a política de uso recomenda poder trocar de
/// servidor — e para a produção com muita gente vai ser preciso. Exatamente
/// esta URL, sem subdomínio `{s}`: a política pede assim.
const osmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// A atribuição que a licença exige **visível** no mapa, nunca atrás de um
/// botão ou de outro elemento.
///
/// Desenhada pela própria tela, e não pelos widgets do `flutter_map`: o
/// `RichAttributionWidget` recolhe o crédito atrás de um ícone, que a política
/// proíbe, e o `SimpleAttributionWidget` é um `Row` que nunca quebra linha —
/// "flutter_map | © OpenStreetMap contributors" com a fonte grande do sistema,
/// num celular estreito, estoura a tela.
const osmAttribution = '© OpenStreetMap contributors';

/// O `flutter_map` manda `flutter_map (com.mna.iter)`. Sem isso vai o padrão
/// da biblioteca, que a política do OSM bloqueia.
const tileUserAgentPackage = 'com.mna.iter';

/// Teto do cache de tiles: 100 MB, e não o 1 GB padrão do `flutter_map`.
///
/// Celular de entregador costuma ter pouco espaço, e 100 MB são milhares de
/// tiles — mais do que a cidade vista de perto.
const tileCacheMaxBytes = 100 * 1000 * 1000;

/// A camada de tiles do OSM, com o cache que a política exige.
///
/// Crie **uma vez por tela**, num campo do `State`, e não no `build`: cada
/// chamada cria um cliente HTTP.
///
/// [caching] existe para o teste: o cache de verdade procura a pasta do
/// sistema assim que é criado, e num teste unitário ela não existe.
TileLayer osmTileLayer({MapCachingProvider? caching}) => TileLayer(
  urlTemplate: osmTileUrl,
  userAgentPackageName: tileUserAgentPackage,
  tileProvider: NetworkTileProvider(
    cachingProvider:
        caching ??
        BuiltInMapCachingProvider.getOrCreateInstance(
          maxCacheSize: tileCacheMaxBytes,
        ),
  ),
);
