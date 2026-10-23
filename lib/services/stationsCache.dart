/// De onde vêm os postos do mapa **e da lista do abastecimento**: o arquivo da
/// região guardado no aparelho ou a Overpass.
///
/// Existe porque a Overpass levou ~30 s por consulta nas medições, qualquer que
/// fosse o raio, e postos não mudam de uma semana para outra. Com o arquivo, a
/// espera acontece uma vez por semana e não a cada abertura. A lista usava a
/// Overpass direto, com 20 s de espera, e falhava justamente por isso — o
/// relato dos testadores. A tabela de casos está em "Os postos guardados no
/// aparelho", `docs/specs/mapa-de-postos.md`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:iter/Utils/stationsMap.dart';
import 'package:iter/services/overpass.dart';
import 'package:path_provider/path_provider.dart';

/// O nome do arquivo, na pasta de cache do app.
const regionFileName = 'postos_regiao.json';

/// O raio de "Postos da região", a lista do abastecimento: 25 a 60 postos no
/// Centro, o bastante para escolher de uma lista. O mapa usa
/// `mapRadiusMeters`. A margem da região guardada foi feita para os 10 km do
/// mapa, então qualquer raio menor também cabe nela.
const listRadiusMeters = 3000.0;

/// Os postos do mapa, ou o motivo de não tê-los.
///
/// [stations] `null` = **não deu para saber** — a regra do `getWeather`. Lista
/// vazia = não há posto no raio.
///
/// [staleFrom] só vem preenchido quando a lista é a do arquivo **vencido**,
/// usado porque a consulta nova falhou: é a data em que ele foi baixado, e a
/// tela a mostra ("Lista de 12/10 · não foi possível atualizar"). Esconder a
/// idade seria apresentar a lista de duas semanas atrás como a de hoje.
typedef MapStations = ({List<NearbyStation>? stations, DateTime? staleFrom});

/// O arquivo como foi lido.
typedef _Saved = ({BBox box, DateTime fetchedAt, String body});

/// Os parâmetros são opcionais pelo mesmo motivo de `StationsScreen`: em
/// produção ficam `null` e valem a pasta de cache, a Overpass e o relógio de
/// verdade; no teste, tudo roda sem disco do sistema e sem rede.
class StationsCache {
  StationsCache({
    Future<Directory> Function()? directory,
    Future<String?> Function(BBox box)? fetchRegion,
    Future<List<NearbyStation>?> Function(
      double lat,
      double lng,
      double radius,
    )?
    fetchAround,
    DateTime Function()? clock,
  }) : _directory = directory ?? getApplicationCacheDirectory,
       _fetchRegion =
           fetchRegion ??
           ((box) =>
               OverpassService.regionBody(box, timeout: overpassMapTimeout)),
       _fetchAround =
           fetchAround ??
           ((lat, lng, radius) => OverpassService.stationsNear(
             lat,
             lng,
             radius: radius.round(),
             timeout: overpassMapTimeout,
           )),
       _clock = clock ?? DateTime.now;

  final Future<Directory> Function() _directory;
  final Future<String?> Function(BBox box) _fetchRegion;
  final Future<List<NearbyStation>?> Function(
    double lat,
    double lng,
    double radius,
  )
  _fetchAround;
  final DateTime Function() _clock;

  /// Os postos até [radius] metros de ([lat], [lng]), do mais próximo ao mais
  /// distante — os 10 km do mapa por padrão, os 3 km da lista
  /// ([listRadiusMeters]) no abastecimento.
  ///
  /// As distâncias são sempre medidas **do GPS de agora**: o arquivo guarda a
  /// resposta da Overpass como veio, sem distância nenhuma, e cada leitura
  /// passa pelo `parseStations` com o centro da vez.
  Future<MapStations> around(
    double lat,
    double lng, {
    double radius = mapRadiusMeters,
  }) async {
    // Fora do núcleo, o círculo pode sair da região guardada: consulta só
    // daquele ponto, e nada é gravado.
    if (!insideCore(lat, lng)) {
      final stations = await _fetchAround(lat, lng, radius);
      return (
        stations: stations == null
            ? null
            : withinRadius(stations, radius: radius),
        staleFrom: null,
      );
    }

    final saved = await _read();
    final now = _clock();

    if (saved != null &&
        regionFileFresh(box: saved.box, fetchedAt: saved.fetchedAt, now: now)) {
      final stations = parseStations(saved.body, lat: lat, lng: lng);
      if (stations != null) {
        return (
          stations: withinRadius(stations, radius: radius),
          staleFrom: null,
        );
      }
      // Corpo ilegível dentro de um arquivo válido: conta como sem arquivo.
    }

    final body = await _fetchRegion(regionQueried);
    final fresh = body == null ? null : parseStations(body, lat: lat, lng: lng);
    if (fresh != null) {
      // Só se grava o que o parser aceitou: um HTML de 502 gravado aqui
      // envenenaria a semana inteira.
      await _write(body!);
      return (stations: withinRadius(fresh, radius: radius), staleFrom: null);
    }

    // A consulta falhou. O arquivo vencido segura, se for desta mesma região:
    // o de outra bbox pode não cobrir o círculo, e mostraria um mapa sem os
    // postos da borda como se não houvesse posto ali.
    if (saved != null && saved.box == regionQueried) {
      final stations = parseStations(saved.body, lat: lat, lng: lng);
      if (stations != null) {
        return (
          stations: withinRadius(stations, radius: radius),
          staleFrom: saved.fetchedAt,
        );
      }
    }

    return (stations: null, staleFrom: null);
  }

  Future<File> _file() async =>
      File('${(await _directory()).path}/$regionFileName');

  /// O arquivo, ou `null` quando não existe **ou não dá para ler**.
  ///
  /// Corrompido conta como ausente: a saída é baixar de novo, e um erro aqui
  /// tiraria o mapa de quem só precisava esperar a consulta.
  Future<_Saved?> _read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;

      final json = jsonDecode(await file.readAsString());
      if (json is! Map) return null;

      final box = json['bbox'];
      final fetchedAt = DateTime.tryParse(json['fetchedAt'] as String? ?? '');
      final body = json['body'];
      if (box is! List || box.length != 4 || fetchedAt == null) return null;
      if (body is! String) return null;

      final sides = [for (final side in box) (side as num).toDouble()];
      return (
        box: (south: sides[0], west: sides[1], north: sides[2], east: sides[3]),
        fetchedAt: fetchedAt,
        body: body,
      );
    } catch (e) {
      debugPrint('Postos da região: arquivo ilegível: $e');
      return null;
    }
  }

  /// Grava a resposta. Falhar aqui — disco cheio — não pode custar a lista
  /// que já chegou: a próxima abertura só consulta de novo.
  Future<void> _write(String body) async {
    try {
      final file = await _file();
      final content = jsonEncode({
        'fetchedAt': _clock().toIso8601String(),
        'bbox': [
          regionQueried.south,
          regionQueried.west,
          regionQueried.north,
          regionQueried.east,
        ],
        'body': body,
      });

      // Escreve ao lado e renomeia: o app morto no meio da escrita deixa o
      // arquivo antigo inteiro, e não um JSON pela metade.
      final partial = File('${file.path}.tmp');
      await partial.writeAsString(content, flush: true);
      await partial.rename(file.path);
    } catch (e) {
      debugPrint('Postos da região: não foi possível gravar: $e');
    }
  }
}
