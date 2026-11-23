/// O que uma etiqueta do Mercado Livre diz, a partir do QR e do texto lido
/// pela câmera.
///
/// Função pura, sem tipo de câmera nem de ML Kit na assinatura — o mesmo
/// desenho de `nicknameFromScan` no convite por QR. A tela entrega texto com
/// posição ([OcrLine]); as regras moram aqui e são testadas com as linhas
/// reais das fotos que motivaram a feature. Ver `docs/specs/leitor-de-pacotes.md`.
///
/// **O QR não traz endereço nem tipo.** O conteúdo inteiro é
/// `{"id":"47806623578","t":"lm"}` — o número do envio. Ele é a identidade do
/// pacote (o que impede contar a mesma etiqueta duas vezes); bairro e letra
/// vêm do texto impresso. Quando o QR não decodifica, o código de barras de
/// cima, que carrega o mesmo número, conta o pacote — ver [identityFrom].
///
/// A etiqueta carrega dados de **terceiros**: nome, rua, CEP e complemento de
/// quem vai receber. Daqui só sai o bairro e a letra; o CEP, a rua, o número
/// da casa e a chave de parada vivem na memória da sessão — nada disso vai
/// para log nem para o banco.
library;

import 'dart:convert';
import 'dart:ui' show Offset, Rect;

import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/cepTable.dart';
import 'package:iter/Utils/text.dart';

/// A letra na tarja preta abaixo do QR.
enum PackageType { residencial, comercial, agencia }

/// A letra como a etiqueta imprime — e como o entregador lança no app do
/// Mercado Livre.
String packageTypeLetter(PackageType type) {
  switch (type) {
    case PackageType.residencial:
      return 'R';
    case PackageType.comercial:
      return 'C';
    case PackageType.agencia:
      return 'A';
  }
}

String packageTypeLabel(PackageType type) {
  switch (type) {
    case PackageType.residencial:
      return 'Residencial';
    case PackageType.comercial:
      return 'Comercial';
    case PackageType.agencia:
      return 'Agência';
  }
}

/// Um trecho de texto com a posição dele no quadro, no mesmo sistema de
/// coordenadas dos cantos do QR.
///
/// Tipo próprio para o parser ser testado sem câmera. [elements] espelha as
/// palavras de uma linha do ML Kit: a letra do tipo pode chegar **grudada** na
/// linha vizinha da mesma altura (na foto 2 ela fica na altura de "Cidade de
/// destino"), e aí só a palavra tem a posição certa.
class OcrLine {
  const OcrLine(this.text, this.box, {this.elements = const []});

  final String text;
  final Rect box;
  final List<OcrLine> elements;
}

/// O que uma etiqueta disse, já sem nada que identifique quem vai receber.
class LabelRead {
  const LabelRead({
    required this.shipmentId,
    this.type,
    this.bairro,
    this.rawBairro,
    this.otherCityBairro,
    this.cep,
    this.houseNumber,
    this.stopKey,
    this.cepBairro,
    this.street,
    this.streetConfirmed = false,
    this.printedBairro,
    BairroSource? bairroSource,
  }) : bairroSource =
           bairroSource ?? (bairro == null ? null : BairroSource.label);

  final String shipmentId;

  /// `null` = a letra não foi lida. **Nunca um palpite**: um A contado como R
  /// é a agência fechada que ninguém tira da rota.
  final PackageType? type;

  /// Sempre um nome de `bairrosDaRegiao`, ou `null`.
  final String? bairro;

  /// O que o OCR leu depois da última vírgula do endereço, para a revisão
  /// mostrar o que não casou com a lista.
  final String? rawBairro;

  /// O nome da lista, de **outra** cidade, que [rawBairro] dizia exato — ou
  /// pelo apelido dos Correios — quando o CEP é de uma cidade diferente
  /// ([matchBairro]). Aí [bairro] fica `null`: um dígito da cidade lido
  /// errado levaria o nome a outro bairro sem marca, e a sessão mostra
  /// "cidade não bate" em vez de "fora da lista".
  final String? otherCityBairro;

  /// O CEP do destinatário, da linha rotulada "CEP". Só existe na memória da
  /// sessão, como [stopKey].
  ///
  /// Com a âncora "Endereço:", é o primeiro abaixo dela; sem a âncora, o único
  /// dentro da mira — ver [readLabel].
  final String? cep;

  /// O número da casa, tirado do bloco do endereço. Só na memória, como [cep].
  ///
  /// `null` sem a âncora: fora do endereço, um número solto na etiqueta é o
  /// horário, a Venda ou a NF.
  final String? houseNumber;

  /// CEP + número da casa: mesmo prédio, qualquer apartamento, é uma parada —
  /// como o app do Mercado Livre conta. Só existe na memória da sessão.
  ///
  /// `null` quando o CEP cobre a localidade inteira, mesmo com [cep] e
  /// [houseNumber]: o pacote vira parada própria. Quem diz é a tabela de
  /// CEPs (logradouro vazio); sem a linha dela, os distritos de Caucaia e o
  /// CEP geral de Itaitinga ([isDistrictCep]).
  final String? stopKey;

  /// O lado do CEP: o bairro que a tabela de CEPs dá para [cep] — sempre um
  /// nome de `bairrosDaRegiao`, ou `null`. Vazio sem a tabela, com um CEP
  /// fora dela, ou com um bairro dos Correios que não casa exato; aí
  /// [decideBairro] decide com o lado da etiqueta sozinho, como antes.
  final String? cepBairro;

  /// O logradouro que a tabela dá para [cep]. Só na memória da sessão, como
  /// [cep]: é a entrada que a roteirização vai pedir, nunca vai para o banco.
  final String? street;

  /// O logradouro de [street] aparece no bloco do endereço do destinatário
  /// ([streetSeen]). É o que tira o bairro do CEP da marca: um CEP lido
  /// errado aponta para outra rua, e a palavra não bate.
  final bool streetConfirmed;

  /// Sem a âncora "Endereço:": o nome da lista que o bloco acima do CEP
  /// imprime, na cidade do CEP ([readLabel]) — depois da última vírgula ou
  /// numa linha inteira, exato, pelo apelido ou pelo único parecido. Só na
  /// memória da sessão.
  ///
  /// Não é o bairro da etiqueta — sem a âncora, o texto não dá bairro, e
  /// [bairro] fica `null`. É só marca: diferente do bairro pela tabela
  /// ([cepBairro]), o bairro do CEP entra no máximo como
  /// [BairroSource.cepOnly], mesmo com a rua ([decideBairro]).
  final String? printedBairro;

  /// De onde veio o bairro **desta leitura**: a decisão de [decideBairro]
  /// sobre os dois lados que [readLabel] leu.
  ///
  /// Sem origem e com [bairro], é [BairroSource.label]: quem monta a leitura
  /// sem a tabela de CEPs não precisa dizer a origem, e o bairro dela é o
  /// lido na etiqueta. [bairro] continua sendo o que o **texto** diz — num
  /// conflito, o nome lido; com [BairroSource.cepOnly], nenhum. Quem guarda
  /// a decisão do pacote é a sessão, que a refaz sobre todas as leituras.
  final BairroSource? bairroSource;

  /// A mesma leitura com a letra que a segunda olhada achou — a da tarja
  /// recortada e ampliada ([letterIn]). `null` mantém a que já havia.
  ///
  /// Carrega **todos** os outros campos: um que ficasse para trás sumiria em
  /// silêncio na segunda olhada, que só deveria acrescentar a letra.
  LabelRead withType(PackageType? type) => LabelRead(
    shipmentId: shipmentId,
    type: type ?? this.type,
    bairro: bairro,
    rawBairro: rawBairro,
    otherCityBairro: otherCityBairro,
    cep: cep,
    houseNumber: houseNumber,
    stopKey: stopKey,
    cepBairro: cepBairro,
    street: street,
    streetConfirmed: streetConfirmed,
    printedBairro: printedBairro,
    bairroSource: bairroSource,
  );
}

final _shipmentId = RegExp(r'^\d{6,20}$');

/// O número do envio, ou `null` se o QR não for uma etiqueta do Mercado Livre.
///
/// Recusar é o caso comum de quem aponta a câmera para a caixa errada — o QR
/// do convite do iter, um cartaz, a DANFE. Quem chama diz o que o código
/// **é**, para ninguém concluir que o leitor está quebrado.
String? shipmentIdFromQr(String raw) {
  Object? decoded;
  try {
    decoded = jsonDecode(raw.trim());
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;

  final id = decoded['id'];
  final text = id is int ? id.toString() : id;
  if (text is! String || !_shipmentId.hasMatch(text)) return null;
  return text;
}

// ---------------------------------------------------------------------------
// Identidade: o QR, ou o código de cima

/// Os dois formatos que a câmera procura. `linear` é o Code 128 — o código de
/// barras de cima da etiqueta. Codabar, ITF e Code 39 ficam de fora: sem
/// dígito verificador obrigatório, abririam a porta a leitura falsa.
enum CodeKind { qr, linear }

/// Um código que a câmera decodificou, com os cantos no quadro.
///
/// Tipo próprio pelo mesmo motivo de [OcrLine]: [identityFrom] se testa sem
/// câmera, e nenhum tipo do plugin entra na assinatura.
class ScannedCode {
  const ScannedCode(this.raw, this.kind, {this.corners = const []});

  final String raw;
  final CodeKind kind;

  /// No mesmo sistema de coordenadas das [OcrLine] e da mira.
  final List<Offset> corners;
}

/// Uma etiqueta que a captura mostra.
class LabelIdentity {
  const LabelIdentity({
    required this.shipmentId,
    this.qrCorners = const [],
    required this.fromQr,
  });

  final String shipmentId;

  /// Os cantos do **QR**, que ancoram a janela da letra ([letterWindow]).
  ///
  /// Vazio quando o pacote veio só do código de cima — e então a letra fica
  /// "?". Os cantos do código 1D nunca vêm para cá: logo abaixo dele ficam as
  /// caixas pretas ("67 FSP02"), e a janela da letra leria letra onde não há.
  final List<Offset> qrCorners;

  /// `false` = contado pelo código de cima, sem QR.
  final bool fromQr;
}

/// O número do envio no código de cima: 11 dígitos nas etiquetas vistas.
/// Venda e Pack ID têm 16, a chave da DANFE 44 — nenhum deles é um envio.
final _linearShipmentId = RegExp(r'^\d{10,12}$');

/// O número do envio que um código carrega, ou `null`: o QR pelo JSON
/// ([shipmentIdFromQr]), o código de cima pelo formato do envio. A chave da
/// DANFE, a Venda e o Pack ID dão `null`. É o que diz, a `pickLabel`, quais
/// etiquetas encostam na mira.
String? shipmentIdOfCode(ScannedCode code) => switch (code.kind) {
  CodeKind.qr => shipmentIdFromQr(code.raw),
  CodeKind.linear =>
    _linearShipmentId.hasMatch(code.raw.trim()) ? code.raw.trim() : null,
};

/// Algum canto do código [code] dentro de [window] — encostar já basta.
bool codeTouches(ScannedCode code, Rect? window) =>
    window != null && code.corners.any(window.contains);

/// Quais etiquetas uma captura da câmera mostra.
///
/// - **O QR vence sempre.** Com algum QR do Mercado Livre na captura, nenhum
///   código 1D conta — nem um de outro número, que é a etiqueta vizinha.
/// - **Sem QR, o código de cima conta**, porque carrega o mesmo número do
///   envio, e as barras largas resistem ao desbotamento melhor que o QR
///   (20 de 20 contra 16 de 20, medido em 2026-11-18). Mas só um 1D com o
///   formato do envio, e só com **todos** os cantos dentro de [window] (a
///   mira, em coordenadas do quadro): no CD os pacotes ficam empilhados, e o
///   código de cima lê de longe. Sem [window], nenhum 1D conta.
/// - **Qualquer outro 1D é ignorado em silêncio** — a chave da DANFE, a Venda,
///   o Pack ID. Eles vêm na mesma captura da etiqueta, e "esse código não é
///   uma etiqueta" piscaria em todas.
///
/// `rejected` é o conteúdo de um QR que não é etiqueta (o convite do iter, um
/// cartaz), e só quando nada contou. `sameIdOnBoth` diz se o código de cima é
/// o número de algum QR da captura — o achado que a depuração confere no
/// aparelho. É `null` quando não há os dois para comparar: um QR do Mercado
/// Livre e um 1D no formato do envio. A chave ao lado do QR não é "diferente",
/// é outra coisa.
({List<LabelIdentity> labels, String? rejected, bool? sameIdOnBoth})
identityFrom(List<ScannedCode> codes, {Rect? window}) {
  // Mapas, para o mesmo número lido duas vezes no quadro virar um pacote.
  final byQr = <String, LabelIdentity>{};
  final byLinear = <String, LabelIdentity>{};
  final linearIds = <String>{};
  String? rejected;

  for (final code in codes) {
    final raw = code.raw.trim();
    if (raw.isEmpty) continue;

    if (code.kind == CodeKind.qr) {
      final id = shipmentIdFromQr(raw);
      if (id == null) {
        rejected ??= code.raw;
      } else {
        byQr.putIfAbsent(
          id,
          () => LabelIdentity(
            shipmentId: id,
            qrCorners: code.corners,
            fromQr: true,
          ),
        );
      }
    } else if (_linearShipmentId.hasMatch(raw)) {
      linearIds.add(raw);
      if (_allInside(code.corners, window)) {
        byLinear.putIfAbsent(
          raw,
          () => LabelIdentity(shipmentId: raw, fromQr: false),
        );
      }
    }
  }

  final labels = [...(byQr.isNotEmpty ? byQr : byLinear).values];
  return (
    labels: labels,
    rejected: labels.isEmpty ? rejected : null,
    sameIdOnBoth: byQr.isEmpty || linearIds.isEmpty
        ? null
        : linearIds.any(byQr.containsKey),
  );
}

/// Sem cantos não há como saber se o código é o da etiqueta na mira.
bool _allInside(List<Offset> corners, Rect? window) =>
    window != null && corners.isNotEmpty && corners.every(window.contains);

/// A mira que a leitura de [label] pode passar a [readLabel] — ou `null`, e
/// então o CEP só sai com a âncora, como antes da mira.
///
/// **A mira só serve ao CEP da etiqueta que está nela.** É ela que liga o CEP
/// sem a âncora, e o CEP que ela pega é o da etiqueta enquadrada. Se o pacote
/// for o de um QR fora dela — a vizinha da pilha, com o QR legível —, esse CEP
/// iria para o pacote errado: o QR vence em [identityFrom], e a etiqueta gasta
/// que está na mira, sem QR, emprestaria o CEP dela à vizinha.
///
/// - Código de cima: a mira, porque [identityFrom] só o conta com os cantos
///   dentro dela. Os cantos dele não ficam no [LabelIdentity].
/// - QR: a mira só com **todos** os cantos dentro — a mesma régua do código
///   de cima.
Rect? windowForRead(LabelIdentity label, Rect? window) {
  if (!label.fromQr) return window;
  return _allInside(label.qrCorners, window) ? window : null;
}

/// O que a etiqueta diz, a partir das linhas do OCR.
///
/// [window] é a mira, em coordenadas do quadro. Ela só decide o CEP quando a
/// âncora "Endereço:" sumiu ([_recipientCep]); sem [window], esse caminho fica
/// desligado e o CEP sem âncora é nenhum. Quem lê passa a mira por
/// [windowForRead]: ela só serve à etiqueta que está nela.
///
/// A cidade sai da faixa do CEP ([cityOfCep]) e restringe o casamento do
/// bairro à lista dela ([matchBairro]). Sem CEP, ou com um fora das
/// faixas, o casamento é o de sempre.
///
/// [ceps] é a tabela de CEPs, consultada sem rede. A linha do CEP lido dá
/// o lado do CEP — o bairro dela ([CepEntry.bairro]), a rua, e se a rua
/// está no bloco do endereço ([streetSeen]) —, e [decideBairro] dá a
/// origem desta leitura. Sem a tabela, ou com um CEP fora dela, a leitura
/// é a de antes da tabela.
///
/// Sem a âncora, o nome da lista que o bloco acima do CEP imprime vai para
/// [LabelRead.printedBairro] ([_printedBairroOf]): diferente do bairro pela
/// tabela, ele marca.
LabelRead readLabel({
  required String shipmentId,
  required List<Offset> qrCorners,
  required List<OcrLine> lines,
  Rect? window,
  CepTable? ceps,
}) {
  final address = _addressOf(lines);
  final cep = _recipientCep(address, lines, window);
  final bairro = address == null ? null : _bairroOf(address, cityOfCep(cep));
  final number = address == null ? null : _houseNumberOf(address);

  final entry = ceps?[cep];
  final cepBairro = entry?.bairro;
  final streetConfirmed = streetSeen(entry?.street, lines, window: window);
  final printedBairro = address == null
      ? _printedBairroOf(lines, window, cep: cep, cepBairro: cepBairro)
      : null;
  final decision = decideBairro(
    labelBairro: bairro?.name,
    rawLabel: bairro?.raw,
    otherCityBairro: bairro?.otherCity,
    printedBairro: printedBairro,
    cepBairro: cepBairro,
    streetConfirmed: streetConfirmed,
  );

  return LabelRead(
    shipmentId: shipmentId,
    type: _typeOf(qrCorners, lines),
    bairro: bairro?.name,
    rawBairro: bairro?.raw,
    otherCityBairro: bairro?.otherCity,
    cep: cep,
    houseNumber: number,
    stopKey: _stopKeyOf(cep, number, entry),
    cepBairro: cepBairro,
    street: entry?.street,
    streetConfirmed: streetConfirmed,
    printedBairro: printedBairro,
    bairroSource: decision.source,
  );
}

/// Por que uma leitura deu o que deu — **sem texto nenhum**: só posições,
/// contagens e sim/não.
///
/// Existe para o primeiro teste no aparelho, quando o parser recebe linhas
/// reais e não diz nada. O texto lido é o endereço de outra pessoa e não vai
/// para log nem em debug; a posição de uma caixa não identifica ninguém, e é
/// ela que distingue as duas causas possíveis: o eixo ou a escala trocados
/// entre os cantos do QR e as caixas do OCR, ou o motor quebrando a linha do
/// endereço de outro jeito.
String labelDiagnostics({
  required List<Offset> qrCorners,
  required List<OcrLine> lines,
  Rect? window,
}) {
  String box(Rect? r) => r == null
      ? '-'
      : '(${r.left.round()},${r.top.round()} '
            '${r.width.round()}x${r.height.round()})';

  final anchor = lines.where((line) => _isAnchor(line.text)).firstOrNull;
  final address = _addressOf(lines);
  final cep = lines.where((line) => _cepOf(line.text) != null).firstOrNull;
  final letters = [
    for (final line in lines)
      for (final piece in [line, ...line.elements])
        if (_letterOf(piece.text) != null) piece,
  ];

  // Quantos CEPs rotulados distintos, e quantos com o centro na mira — o que
  // decide o CEP sem a âncora ([_recipientCep]). Nunca o número.
  final labeled = _labeledCeps(lines).length;
  final inWindow = window == null
      ? 'sem mira'
      : '${_labeledCeps(lines, within: window).length} na mira';

  // A linha mais parecida com o rótulo, em letras trocadas — o número que diz
  // se a tolerância de 2 está curta, sem mostrar o que a linha dizia.
  final nearest = lines.isEmpty
      ? null
      : lines
            .map((line) => _headDistance(line.text, 'endereco'))
            .reduce((a, b) => a < b ? a : b);

  return [
    'qr ${box(qrCorners.length < 3 ? null : _bounds(qrCorners))}',
    'âncora ${anchor == null ? 'não (mais parecida a ${nearest ?? '-'})' : box(anchor.box)}',
    if (anchor != null)
      'rótulo sozinho ${_withoutLabel(anchor.text).isEmpty ? 'sim' : 'não'}',
    'bloco ${address?.lineCount ?? 0} linhas',
    'vírgula ${address != null && address.text.contains(',') ? 'sim' : 'não'}',
    'cep ${cep == null ? 'não' : box(cep.box)}',
    'ceps rotulados $labeled, $inWindow',
    'letras soltas ${letters.isEmpty ? 'nenhuma' : letters.map((p) => box(p.box)).join(' ')}',
  ].join('; ');
}

// ---------------------------------------------------------------------------
// Letra

/// Até onde, abaixo do QR, a tarja pode estar — em alturas do QR.
///
/// Nas duas fotos o centro da letra fica a ~0,2 e ~0,3 alturas da borda de
/// baixo. 0,6 dá folga para a câmera inclinada sem alcançar o código de barras
/// da DANFE, que fica bem mais abaixo.
const _letterReach = 0.6;

const _letters = {
  'R': PackageType.residencial,
  'C': PackageType.comercial,
  'A': PackageType.agencia,
};

/// A letra é a que está **logo abaixo do QR** — e só ela.
///
/// Sem a âncora geométrica, qualquer letra solta na etiqueta viraria tipo. Duas
/// letras diferentes na janela é ambiguidade, e ambiguidade é `null`.
PackageType? _typeOf(List<Offset> corners, List<OcrLine> lines) {
  final window = letterWindow(corners);
  if (window == null) return null;

  final found = <PackageType>{};
  for (final line in lines) {
    for (final piece in [line, ...line.elements]) {
      final type = _letterOf(piece.text);
      if (type != null && window.contains(piece.box.center)) found.add(type);
    }
  }

  return found.length == 1 ? found.single : null;
}

/// Onde fica a tarja da letra: logo abaixo do QR, da largura dele. `null` sem
/// os cantos.
///
/// É também o recorte da segunda olhada. No aparelho, com a etiqueta a um
/// palmo, o QR ocupa ~100 px de um quadro de 1080×1920 e a tarja fica com
/// ~12 px de altura, branca sobre preto — pequena demais para o OCR achar na
/// imagem inteira (medido em 2026-10-06). Recortada, ampliada e invertida, ela
/// vira uma letra preta de ~50 px.
///
/// [reach] é até onde ela desce, em alturas do QR. A janela larga (0,6) é a
/// que filtra a letra na leitura inteira; a **faixa** (0,4, [stripeReach]) é o
/// recorte que se binariza — com mais saco preto embaixo, o limiar escolhido
/// pela binarização vai para o fundo e a letra some. Medido na foto de um A:
/// 0,3 corta a letra, 0,4 lê com confiança 1,0, 0,5 com 0,5.
Rect? letterWindow(List<Offset> qrCorners, {double reach = _letterReach}) {
  if (qrCorners.length < 3) return null;

  final qr = _bounds(qrCorners);
  final side = reach < _letterReach ? 0.05 : 0.1;
  return Rect.fromLTRB(
    qr.left - qr.width * side,
    qr.bottom - qr.height * 0.05,
    qr.right + qr.width * side,
    qr.bottom + qr.height * reach,
  );
}

/// A faixa justa da tarja — ver [letterWindow].
const stripeReach = 0.4;

/// A letra lida no recorte da tarja ([letterWindow]). Ali só deveria haver
/// ela: duas diferentes é ambiguidade, e ambiguidade é `null`.
PackageType? letterIn(List<OcrLine> lines) {
  final found = <PackageType>{
    for (final line in lines)
      for (final piece in [line, ...line.elements]) ?_letterOf(piece.text),
  };
  return found.length == 1 ? found.single : null;
}

/// `R`, `R.`, `|R|` — a borda da tarja às vezes vira pontuação no OCR.
PackageType? _letterOf(String text) {
  final letters = text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return letters.length == 1 ? _letters[letters] : null;
}

Rect _bounds(List<Offset> points) {
  var left = points.first.dx, right = left;
  var top = points.first.dy, bottom = top;
  for (final point in points) {
    if (point.dx < left) left = point.dx;
    if (point.dx > right) right = point.dx;
    if (point.dy < top) top = point.dy;
    if (point.dy > bottom) bottom = point.dy;
  }
  return Rect.fromLTRB(left, top, right, bottom);
}

// ---------------------------------------------------------------------------
// Endereço

class _Address {
  const _Address(this.lines, this.anchor, this.block);

  /// As linhas do bloco, a primeira já sem o rótulo "Endereço:".
  final List<String> lines;

  /// O endereço com as linhas quebradas já juntadas ([_joined]).
  String get text => _joined(lines);

  /// A linha do rótulo — o CEP do destinatário é o primeiro **abaixo** dela.
  final OcrLine anchor;

  /// As linhas do OCR que entraram no bloco, o rótulo incluído, com a
  /// posição: é só nelas que a rua do CEP é conferida ([streetSeen]).
  final List<OcrLine> block;

  /// Quantas linhas entraram no bloco, o rótulo incluído.
  int get lineCount => lines.length;
}

/// O bloco do endereço: a linha que começa com "Endereço:" e as que seguem
/// alinhadas à esquerda, até o CEP.
///
/// Bloco e não linha porque o bairro quebra: na foto 1 o endereço termina em
/// "575," e "Papicu" está na linha de baixo. Linhas de outra coluna (a letra,
/// o horário) não interrompem o bloco — são puladas.
///
/// Sem a âncora não há endereço: o remetente também tem rua, vírgula e bairro
/// ("Rodovia Presidente Dutra 4674, Centro"), e "Centro" está na lista.
_Address? _addressOf(List<OcrLine> lines) {
  final sorted = [...lines]..sort((a, b) => a.box.top.compareTo(b.box.top));

  final start = sorted.indexWhere((line) => _isAnchor(line.text));
  if (start < 0) return null;

  final anchor = sorted[start];
  final lineHeight = anchor.box.height;
  final parts = [_withoutLabel(anchor.text)];
  final block = [anchor];
  var bottom = anchor.box.bottom;

  for (final line in sorted.skip(start + 1)) {
    final aligned = (line.box.left - anchor.box.left).abs() <= lineHeight * 1.5;
    if (!aligned) continue;
    if (_isTerminator(line.text)) break;
    if (line.box.top > bottom + lineHeight * 1.2) break;

    parts.add(line.text.trim());
    block.add(line);
    bottom = line.box.bottom;
  }

  return _Address(parts, anchor, block);
}

/// O bairro do bloco: o nome da lista e o texto de onde ele saiu.
///
/// Primeiro o que vem depois da última vírgula. Se aquilo não casar com a
/// lista — ou se não houver vírgula —, cada linha do bloco abaixo do rótulo é
/// tentada inteira. A vírgula é o caractere que o OCR mais perde (no aparelho
/// ela veio como ponto), e o bairro que quebrou de linha está sozinho na linha
/// de baixo. O risco de inventar não cresce: só nome da lista passa.
///
/// Sem casamento, `raw` é o texto mais provável de ser o bairro — o depois da
/// vírgula, ou a linha logo abaixo do rótulo —, nunca a última linha do bloco,
/// que pode ser um CEP ilegível que não encerrou o endereço.
///
/// Com [city], um texto que é o nome exato, ou o apelido, de **outra** cidade
/// também encerra a busca, sem nome e com `otherCity`
/// ([matchBairroOrOtherCity]): a etiqueta disse um bairro, e procurar outro
/// nas linhas de baixo seria escolher contra ela.
({String? name, String? raw, String? otherCity}) _bairroOf(
  _Address address,
  RegionCity? city,
) {
  for (final text in _bairroTexts(
    address.lines,
    whole: address.lines.skip(1),
  )) {
    final match = matchBairroOrOtherCity(text, city: city);
    if (match.name != null || match.otherCity != null) {
      return (name: match.name, raw: text, otherCity: match.otherCity);
    }
  }

  final below = address.lines.length > 1 ? address.lines[1] : null;
  return (name: null, raw: _bairroText(address.text) ?? below, otherCity: null);
}

/// Os textos de um bloco de endereço em que o bairro pode estar, na ordem
/// em que são tentados: o que vem depois da última vírgula de [lines]
/// juntadas ([_joined], [_bairroText]), e depois cada linha de [whole]
/// inteira.
///
/// É a mesma ordem com e sem a âncora — [_bairroOf] e [_printedBairroOf]: o
/// bairro da etiqueta real vem depois da vírgula, na linha da rua, e quebra
/// para a de baixo ("…, Rodolfo" / "Teófilo"), e só juntando as linhas ele
/// sai inteiro.
List<String> _bairroTexts(
  List<String> lines, {
  required Iterable<String> whole,
}) => [?_bairroText(_joined(lines)), ...whole];

/// As linhas de um bloco, de cima para baixo, numa linha só: é assim que o
/// bairro quebrado volta a ser um nome.
String _joined(Iterable<String> lines) => lines.join(' ');

/// O que vem depois da **última** vírgula: "Rua Pereira de Miranda 575,
/// Papicu" → "Papicu".
String? _bairroText(String address) {
  final comma = address.lastIndexOf(',');
  if (comma < 0) return null;

  final text = address
      .substring(comma + 1)
      .replaceAll(RegExp(r'[\s.,;:]+$'), '')
      .trim();
  return text.isEmpty ? null : text;
}

/// CEP + número da casa. Faltando um dos dois, `null` — e o pacote vira parada
/// própria: o erro vai para o lado de **mais** paradas, que a revisão mostra,
/// em vez de juntar dois endereços diferentes num só.
///
/// Sem a âncora nunca há número ([_houseNumberOf]), então o CEP lido só pela
/// mira não faz parada: sozinho, juntaria casas diferentes numa parada só.
///
/// Pelo mesmo motivo, um CEP que cobre a localidade inteira não faz parada:
/// o mesmo número em ruas diferentes viraria uma parada só — **menos**
/// paradas, o lado que esconde. Quem diz é a linha da tabela de CEPs
/// ([CepEntry.coversLocality], o logradouro vazio); sem ela, os distritos de
/// Caucaia e o CEP geral de Itaitinga ([isDistrictCep]).
String? _stopKeyOf(String? cep, String? number, CepEntry? entry) =>
    cep == null ||
        number == null ||
        (entry?.coversLocality ?? isDistrictCep(cep))
    ? null
    : '$cep $number';

/// O número da casa: o último número antes da vírgula do bairro.
///
/// Sem a vírgula, é o último da linha do rótulo — que é onde ele fica quando o
/// bairro quebrou para a linha de baixo, o caso em que a vírgula some.
String? _houseNumberOf(_Address address) {
  final comma = address.text.lastIndexOf(',');
  final street = comma < 0
      ? address.lines.first
      : address.text.substring(0, comma);

  final digits = RegExp(r'\d+').allMatches(street);
  return digits.isEmpty ? null : digits.last.group(0);
}

/// O CEP do destinatário.
///
/// - **Com a âncora**, o primeiro CEP abaixo dela ([_cepBelow]), como sempre
///   foi — um CEP acima dela nunca conta, e a mira não filtra: o bloco do
///   endereço já diz de qual etiqueta é.
/// - **Sem a âncora**, o CEP rotulado com o centro dentro da mira. O CEP, só
///   dígito e negrito, resiste ao desbotamento mais que a linha do endereço
///   (19 contra 18 de 20 variações, medido em 2026-11-18), e perder o
///   endereço não pode levar o CEP junto. Contado por valor: o mesmo CEP em
///   duas linhas é um só, e dois valores é a etiqueta vizinha no quadro — aí
///   nenhum, porque o CEP nunca é chutado.
/// - **Sem âncora e sem mira, nenhum**: sem saber onde a etiqueta está, o CEP
///   da pilha ao lado é tão provável quanto o dela.
///
/// O CEP do remetente não tem rótulo ([_cepOf]) e fica de fora nos dois
/// caminhos.
String? _recipientCep(_Address? address, List<OcrLine> lines, Rect? window) {
  if (address != null) return _cepBelow(address.anchor, lines);
  if (window == null) return null;

  final found = _labeledCeps(lines, within: window);
  return found.length == 1 ? found.single : null;
}

/// Os CEPs rotulados distintos de [lines]; com [within], só os das linhas
/// com o centro dentro dele.
Set<String> _labeledCeps(List<OcrLine> lines, {Rect? within}) => {
  for (final line in lines)
    if (within == null || within.contains(line.box.center)) ?_cepOf(line.text),
};

/// Rótulo de até 3 letras colado a 8 dígitos, depois de [normalizeKey]:
/// "CEP: 60175045" e "CEF. 60165090" viram `cep60175045` e `cef60165090`.
final _cepLine = RegExp(r'^([a-z]{2,3})(\d{8})');

/// O CEP, se [text] for a linha do CEP.
///
/// Exige os 8 dígitos logo depois do rótulo, e não só o rótulo parecido: com
/// uma letra de tolerância, "Cen" de "Centro" passaria por "CEP" — e um bairro
/// quebrado na linha de baixo encerraria o próprio endereço.
String? _cepOf(String text) {
  final match = _cepLine.firstMatch(normalizeKey(text));
  if (match == null || _distance(match.group(1)!, 'cep') > 1) return null;
  return match.group(2);
}

/// O CEP do destinatário: a primeira linha de CEP abaixo do endereço. Abaixo
/// porque o remetente também tem CEP, sem rótulo, no topo da etiqueta.
String? _cepBelow(OcrLine anchor, List<OcrLine> lines) {
  final below = lines.where((line) => line.box.top > anchor.box.top).toList()
    ..sort((a, b) => a.box.top.compareTo(b.box.top));

  for (final line in below) {
    final cep = _cepOf(line.text);
    if (cep != null) return cep;
  }
  return null;
}

/// "Endereço:", e também "Endereco" e "Enderego" — a cedilha é o primeiro
/// caractere que a impressão térmica gasta come.
bool _isAnchor(String text) => _startsLike(text, 'endereco', 2);

/// O que vem depois do endereço. "CEF." é CEP (foto 2), "Complemeato" é
/// Complemento.
///
/// "Cidade de destino" é comparado **inteiro**: só "Cidade" encerraria o
/// endereço de quem mora na Cidade 2000 ou na Cidade dos Funcionários, com o
/// bairro quebrado na linha de baixo.
bool _isTerminator(String text) =>
    _cepOf(text) != null ||
    _startsLike(text, 'cidadededestino', 3) ||
    _startsLike(text, 'complemento', 2);

/// [text] começa com [phrase] (já normalizada), tolerando [maxDistance] letras
/// trocadas.
///
/// Compara o começo do texto **normalizado** com o tamanho da frase, e não a
/// primeira palavra: assim "Cidade de destino" vale como uma frase só, e um
/// rótulo colado ao valor ("CEP60175045") não escapa.
bool _startsLike(String text, String phrase, int maxDistance) {
  final key = normalizeKey(text);
  if (key.length < phrase.length - maxDistance) return false;
  return _headDistance(text, phrase) <= maxDistance;
}

/// Quantas letras separam o começo de [text] (normalizado, do tamanho de
/// [phrase]) de [phrase].
int _headDistance(String text, String phrase) {
  final key = normalizeKey(text);
  final head = key.substring(
    0,
    key.length < phrase.length ? key.length : phrase.length,
  );
  return _distance(head, phrase);
}

String _withoutLabel(String anchorText) {
  final colon = anchorText.indexOf(':');
  if (colon >= 0) return anchorText.substring(colon + 1).trim();

  // Sem os dois-pontos, o rótulo é a primeira palavra.
  final space = anchorText.indexOf(' ');
  return space < 0 ? '' : anchorText.substring(space + 1).trim();
}

// ---------------------------------------------------------------------------
// A rua do CEP

/// A rua [street] — o logradouro que a tabela de CEPs dá para o CEP lido —
/// aparece no bloco do endereço do destinatário.
///
/// É o que tira o bairro do CEP da marca ([decideBairro]): um CEP lido errado
/// num dígito costuma ser outro CEP válido, de outra rua, e as palavras dela
/// não estão na etiqueta.
///
/// **Só no bloco do endereço do destinatário**, por geometria, e nunca no
/// quadro inteiro: o nome de quem recebe, o remetente e a etiqueta vizinha
/// também têm palavras, e um sobrenome que é nome de rua confirmaria o CEP
/// errado.
///
/// - Com a âncora "Endereço:", as linhas do bloco dela ([_addressOf]).
/// - Sem a âncora, as linhas logo acima da linha do CEP rotulado
///   ([_linesAboveCep]).
/// - Nos dois, linha com o centro fora de [window] não conta.
///
/// A rua confirma com **duas** palavras distintas dela, de 4 letras ou mais
/// depois de [normalizeKey], encontradas inteiras no bloco. As do molde da
/// etiqueta, do tipo do logradouro e de título não contam
/// ([_neverConfirms]). Uma rua com menos de duas palavras que contam —
/// "Rua Ceará", "Rua Paula Ney" — nunca confirma: o bairro fica marcado, o
/// lado de mais marca.
bool streetSeen(String? street, List<OcrLine> lines, {Rect? window}) {
  if (street == null) return false;
  final words = _streetWords(street);
  if (words.length < 2) return false;

  final address = _addressOf(lines);
  final block = address?.block ?? _linesAboveCep(lines, window);
  final seen = {
    for (final line in _inWindow(block, window)) ..._wordsOf(line.text),
  };
  return words.where(seen.contains).length >= 2;
}

/// As linhas de [block] que contam: as com o centro dentro de [window]. Sem
/// [window], todas.
Iterable<OcrLine> _inWindow(List<OcrLine> block, Rect? window) => window == null
    ? block
    : block.where((line) => window.contains(line.box.center));

/// Sem a âncora, o nome da lista que o bloco acima do CEP imprime. As
/// linhas são juntadas como as da âncora, e os textos tentados são os de
/// [_bairroOf] ([_bairroTexts]): o depois da última vírgula — "…, Rodolfo"
/// / "Teófilo" é "Rodolfo Teófilo" —, e cada linha inteira, como "Papicu"
/// sozinho logo acima do CEP. Sem a linha do rótulo, todas as linhas são
/// tentadas inteiras.
///
/// Cada texto é casado na cidade do [cep] ([_printedIn]): o nome exato, o
/// apelido dos Correios e, por último, o parecido que é o **único** da
/// cidade na tolerância ([_onlyNear]) — a mesma do caminho com a âncora. O
/// OCR que lê "Hentque Jorge" ainda leu o Henrique Jorge impresso. Um "casa
/// 2" ou "apto 101" depois da vírgula não chega perto de nome nenhum, e não
/// marca nada.
///
/// O parecido cabe aqui porque o impresso **só marca**: nunca vira o bairro
/// do pacote nem um conflito ([LabelRead.printedBairro]). O pior que ele faz
/// é segurar em "sem confirmação" um pacote certo — o lado de mais marca.
///
/// As linhas são as mesmas que [streetSeen] lê sem a âncora
/// ([_linesAboveCep], só as com o centro na mira). É ali que o bairro fica,
/// e onde a rua que leva o nome de um bairro confirmaria um CEP lido errado.
///
/// Com dois textos que dizem nomes diferentes, vale o que discorda de
/// [cepBairro]: a marca nunca se perde pela ordem das linhas. Sem cidade
/// pelo CEP, nenhum: a tabela só tem CEPs das faixas de [cityOfCep].
String? _printedBairroOf(
  List<OcrLine> lines,
  Rect? window, {
  required String? cep,
  required String? cepBairro,
}) {
  final city = cityOfCep(cep);
  if (city == null) return null;

  // [_linesAboveCep] vem de baixo para cima; o endereço se lê de cima.
  final block = [
    for (final line in _inWindow(_linesAboveCep(lines, window), window))
      line.text.trim(),
  ].reversed.toList();

  final names = [
    for (final text in _bairroTexts(block, whole: block))
      ?_printedIn(city, normalizeKey(text)),
  ];
  return names.where((name) => name != cepBairro).firstOrNull ??
      names.firstOrNull;
}

/// O nome de [city] que o texto impresso [key] diz, para a marca de
/// [_printedBairroOf]: o exato, o apelido ([_exactIn]) e, sem eles, o único
/// parecido entre os nomes da cidade ([_onlyNear]).
///
/// Não passa pelo passo de outra cidade de [matchBairroOrOtherCity]: aqui o
/// nome não grava nada, e parar num nome de outra cidade só tiraria marca.
String? _printedIn(RegionCity city, String key) => key.isEmpty
    ? null
    : _exactIn(city, key) ?? _onlyNear(key, bairroKeysOf(city));

/// Sem a âncora, o bloco do endereço é o que fica logo acima da linha do CEP
/// do destinatário — o CEP rotulado que [_recipientCep] leu na mira: até
/// três linhas, alinhadas à esquerda dela e contíguas, com as tolerâncias de
/// [_addressOf]. Uma linha de outra coluna é pulada; um vão, ou o fim de
/// outro bloco (outro CEP, "Complemento"), encerra.
///
/// Logo acima do CEP pode estar o nome do destinatário. A contiguidade e a
/// exigência de duas palavras contêm o risco: sem as linhas do endereço, o
/// nome fica a algumas alturas de linha do CEP e não entra.
List<OcrLine> _linesAboveCep(List<OcrLine> lines, Rect? window) {
  if (window == null) return const [];
  final cep = _recipientCep(null, lines, window);
  if (cep == null) return const [];

  // De baixo para cima. Com o mesmo CEP em duas linhas, a de cima.
  final sorted = [...lines]..sort((a, b) => b.box.top.compareTo(a.box.top));
  final cepLine = sorted.lastWhere(
    (line) => window.contains(line.box.center) && _cepOf(line.text) == cep,
  );

  final lineHeight = cepLine.box.height;
  final block = <OcrLine>[];
  var top = cepLine.box.top;
  for (final line in sorted) {
    if (line.box.top >= cepLine.box.top) continue;
    final aligned =
        (line.box.left - cepLine.box.left).abs() <= lineHeight * 1.5;
    if (!aligned) continue;
    if (_isTerminator(line.text)) break;
    if (line.box.bottom < top - lineHeight * 1.2) break;

    block.add(line);
    top = line.box.top;
    if (block.length == 3) break;
  }
  return block;
}

/// As palavras do logradouro que podem confirmá-lo: de 4 letras ou mais
/// depois de [normalizeKey], sem dígito, fora de [_neverConfirms].
Set<String> _streetWords(String street) => {
  for (final word in _wordsOf(street))
    if (_countingWord.hasMatch(word) && !_neverConfirms.contains(word)) word,
};

final _countingWord = RegExp(r'^[a-z]{4,}$');

/// As palavras de [text], cada uma por [normalizeKey]. Separa em tudo que
/// não é letra nem dígito — espaço, vírgula, ponto, hífen, parêntese —, para
/// "Mata," e "(Mata)" serem "mata", e o OCR que come o espaço depois da
/// vírgula não grudar duas palavras.
Iterable<String> _wordsOf(String text) =>
    text.split(_wordBreak).map(normalizeKey).where((word) => word.isNotEmpty);

final _wordBreak = RegExp(r'[^0-9A-Za-zÀ-ÖØ-öø-ÿ]+');

/// Palavras que nunca confirmam a rua, já por [normalizeKey]. A lista só
/// tira confirmação: a mais, deixa um pacote marcado, nunca um bairro
/// errado sem marca.
///
/// - **O molde da etiqueta**: os rótulos e a cidade que toda etiqueta
///   imprime perto do endereço. Uma "Rua Ceará" nunca é confirmada pelo
///   "Ceará" de "Cidade de destino", mesmo quando o OCR junta as linhas de
///   outro jeito.
/// - **O tipo do logradouro**: "Rua" e "Avenida" estão em ruas de todos os
///   bairros, e o CEP com um dígito errado também é de uma "Avenida".
/// - **O título**: "Doutor", "Padre" e "Senador" abrem o nome de muitas
///   ruas, e o CEP errado acharia outro Doutor.
final Set<String> _neverConfirms = {
  // O molde da etiqueta.
  ...'endereco complemento cidade destino fortaleza caucaia maracanau '
          'itaitinga ceara despachar venda retira referencia'
      .split(' '),
  // O tipo do logradouro.
  ...'rua avenida travessa alameda rodovia estrada praca largo ladeira beco '
          'vila viela passagem acesso via viaduto vereda caminho quadra '
          'conjunto loteamento residencial condominio parque jardim setor '
          'trecho trevo anel contorno marginal servidao sitio chacara fazenda '
          'projetada'
      .split(' '),
  // O título.
  ...'doutor doutora padre senador presidente coronel general governador '
          'deputado vereador prefeito professor professora marechal almirante '
          'brigadeiro capitao tenente major sargento comandante desembargador '
          'ministro monsenhor conselheiro engenheiro dona frei irma madre '
          'santo santa nossa senhora papa bispo cardeal dom juiz prof'
      .split(' '),
};

// ---------------------------------------------------------------------------
// Bairro

/// Chave normalizada → nome como está em `bairrosDaRegiao`.
final Map<String, String> _bairroKeys = {
  for (final bairro in bairrosDaRegiao) normalizeKey(bairro): bairro,
};

/// O nome da lista que [raw] quer dizer, ou `null`.
///
/// Um nome fora da lista **nunca** sai daqui: os rankings agrupam bairro por
/// texto exato, e um "Meirelles" viraria um bairro novo no gráfico.
///
/// Primeiro o igual depois de [normalizeKey]; depois o parecido — até 1 letra
/// de diferença em nome de até 6 letras, até 2 acima. E o parecido tem de ser
/// **o único** dentro dessa tolerância, não só o mais perto: vários pares da
/// lista ficam a 1 ou 2 letras um do outro (Praia do Futuro I/II, Conjunto
/// Ceará I/II, Jereissati I/II, Bela Vista/Boa Vista, Damas/Dunas, Pici/Picuí,
/// Itaperi/Vila Peri). Com "o mais perto", um "Praia do Futuro" sem o numeral
/// virava "Praia do Futuro I" — que é chutar metade das vezes.
///
/// A regra só protege quando os dois vizinhos estão na lista: "Distrito
/// Industrial" sem o numeral vira "Distrito Industrial I", porque o III fica a
/// 3 letras e a lista não tem o II.
///
/// **Com [city]** — a cidade da faixa do CEP —, o casamento fica restrito à
/// lista dela, nesta ordem:
///
/// 1. o igual entre os nomes da cidade, sem o sufixo ([bairroKeysOf]): um
///    "Centro" com CEP de Caucaia é "Centro - Caucaia";
/// 2. o apelido dos Correios naquela cidade ([correiosAliases]);
/// 3. o igual, ou o apelido, de **outra** cidade → `null`, sem casamento
///    automático;
/// 4. o parecido, com a mesma regra do único, só entre os nomes da cidade.
///
/// O 3 vem antes do 4 de propósito: um dígito da cidade lido errado (616 ×
/// 615) levaria um nome lido **limpo** a outro bairro, sem marca nenhuma —
/// Cocó a Toco, Pici a Picuí, Genibaú a Genipabu, Bela Vista à Boa Vista de
/// Maracanaú. O nome lido inteiro é prova mais forte que um dígito do CEP.
///
/// **Sem [city]** é o casamento de antes, exatamente, e sem apelido nenhum:
/// um apelido descreve como os Correios chamam um lugar de **uma** cidade, e
/// sem o CEP não há prova de qual cidade a etiqueta fala.
String? matchBairro(String raw, {RegionCity? city}) =>
    matchBairroOrOtherCity(raw, city: city).name;

/// O casamento de [matchBairro], dizendo também o nome de outra cidade que o
/// parou no passo 3 — a sessão mostra esse caso como "cidade não bate", e não
/// como um nome fora da lista.
///
/// Num nome que existe em duas outras cidades ("Siqueira" com CEP de
/// Caucaia), vale a primeira na ordem de [RegionCity], Fortaleza antes. Nada
/// se grava por ele: o pacote fica sem bairro do mesmo jeito.
///
/// A sessão o usa também, para recasar na cidade do pacote um nome que um
/// quadro sem CEP casou sem cidade (`PackageSession`): o resultado tem de ser
/// o mesmo que a etiqueta lida inteira daria.
({String? name, String? otherCity}) matchBairroOrOtherCity(
  String raw, {
  RegionCity? city,
}) {
  final key = normalizeKey(raw);
  if (key.isEmpty) return (name: null, otherCity: null);

  if (city == null) {
    return (
      name: _bairroKeys[key] ?? _onlyNear(key, _bairroKeys),
      otherCity: null,
    );
  }

  final here = _exactIn(city, key);
  if (here != null) return (name: here, otherCity: null);

  for (final other in RegionCity.values) {
    if (other == city) continue;
    final there = _exactIn(other, key);
    if (there != null) return (name: null, otherCity: there);
  }

  return (name: _onlyNear(key, bairroKeysOf(city)), otherCity: null);
}

/// O nome de [city] cuja chave é [key]: primeiro o da lista, depois o
/// apelido dos Correios. `bairros_test` garante que nenhum apelido é chave
/// exata da mesma cidade, então a ordem nunca esconde um dos dois.
String? _exactIn(RegionCity city, String key) =>
    bairroKeysOf(city)[key] ?? _aliasKeys[city]?[key];

/// [correiosAliases] por chave normalizada: "Sapiranga-Coité" e "SAPIRANGA
/// COITE" são o mesmo apelido.
final Map<RegionCity, Map<String, String>> _aliasKeys = {
  for (final MapEntry(key: city, value: aliases) in correiosAliases.entries)
    city: {
      for (final MapEntry(key: correios, value: name) in aliases.entries)
        normalizeKey(correios): name,
    },
};

/// O único nome de [keys] dentro da tolerância de [key] — até 1 letra em
/// chave de até 6, até 2 acima —, ou `null` se nenhum ou mais de um.
String? _onlyNear(String key, Map<String, String> keys) {
  final limit = key.length <= 6 ? 1 : 2;
  String? match;
  for (final entry in keys.entries) {
    if (_distance(key, entry.key) > limit) continue;
    if (match != null) return null;
    match = entry.value;
  }
  return match;
}

/// Distância de edição (Levenshtein): quantas letras inserir, apagar ou trocar
/// para ir de [a] a [b].
int _distance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);

  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final swap = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      final delete = previous[j] + 1;
      final insert = current[j - 1] + 1;
      current[j] = [swap, delete, insert].reduce((x, y) => x < y ? x : y);
    }
    previous = current;
  }

  return previous[b.length];
}

// ---------------------------------------------------------------------------
// Decisão: o bairro sobre o que cada lado disse

/// De onde veio o bairro. A revisão conta cada origem separada, porque "lido
/// na etiqueta" e "deduzido do CEP" não erram do mesmo jeito.
///
/// - [label]: só o nome lido na etiqueta, como sempre foi;
/// - [both]: o nome lido e o CEP dizem o mesmo;
/// - [cepStreet]: só o CEP, com a rua dele no texto lido;
/// - [cepOnly]: só o CEP, sem a rua para conferir — conta, mas **marcado**;
/// - [conflict]: os dois lados discordam, e nenhum vence sozinho;
/// - [manual]: o entregador escolheu. Só a sessão usa; [decideBairro] nunca
///   devolve.
enum BairroSource { label, both, cepStreet, cepOnly, conflict, manual }

/// O bairro decidido, a origem dele e, num conflito, os dois nomes.
class BairroDecision {
  /// Um bairro com a origem dele. Conflito não tem bairro: é
  /// [BairroDecision.conflict].
  const BairroDecision(String this.bairro, BairroSource this.source)
    : assert(source != BairroSource.conflict),
      candidates = const [];

  /// Nenhum bairro, e nada a escolher.
  const BairroDecision.none()
    : bairro = null,
      source = null,
      candidates = const [];

  /// Os dois lados discordam: nenhum bairro automático. [candidates] leva o
  /// nome da etiqueta primeiro e o do CEP depois — o "X ou Y?" da revisão.
  BairroDecision.conflict(String fromLabel, String fromCep)
    : assert(fromLabel != fromCep),
      bairro = null,
      source = BairroSource.conflict,
      candidates = List.unmodifiable([fromLabel, fromCep]);

  /// Sempre um nome de `bairrosDaRegiao`, ou `null`: sem bairro, ou num
  /// conflito.
  final String? bairro;

  /// `null` só quando não há bairro nem conflito.
  final BairroSource? source;

  /// Os dois nomes de um conflito; vazio em qualquer outra origem.
  final List<String> candidates;
}

/// O bairro de um pacote a partir do que cada lado disse — a tabela da
/// seção 1 de `docs/specs/leitor-de-pacotes-2.md`.
///
/// O nome lido falha para `null`; o CEP falha para o lado que engana — um
/// dígito errado é outro CEP válido, de outro bairro, sem aviso. Por isso o
/// CEP sozinho nunca vence o nome lido, e sem a rua para conferir entra
/// marcado:
///
/// | lido na etiqueta | pelo CEP     | resultado                        |
/// |------------------|--------------|----------------------------------|
/// | X                | X            | X, [BairroSource.both]           |
/// | X                | —            | X, [BairroSource.label]          |
/// | —                | Y, com a rua | Y, [BairroSource.cepStreet]      |
/// | —                | Y, sem a rua | Y, [BairroSource.cepOnly]        |
/// | X                | Y ≠ X        | nenhum, [BairroSource.conflict]  |
///
/// E mais duas regras:
///
/// - **O nome antigo.** Com [rawLabel] lido, sem casar com a lista e
///   diferente do nome do CEP, o bairro do CEP entra no máximo como
///   [BairroSource.cepOnly], mesmo com a rua. A tabela do CEP Aberto parou
///   antes da redivisão de Maracanaú e traz Acaracuzinho onde a etiqueta diz
///   Santo Sátiro: a rua protege de dígito errado, não de tabela velha.
///   Sem a âncora, vale o mesmo para [printedBairro] — o nome da lista que o
///   bloco acima do CEP imprime ([LabelRead.printedBairro]) — diferente do
///   nome do CEP. Ele fecha também a rua que leva o nome de um bairro: o
///   bairro impresso na linha de baixo confirmaria a rua de um CEP lido
///   errado.
/// - **Outra cidade.** [otherCityBairro] — o nome que [matchBairro] parou
///   por ser de outra cidade — contra um [cepBairro] diferente é conflito
///   entre os dois; sem [cepBairro], ou com o mesmo nome, nenhum, que a
///   sessão mostra como "cidade não bate". Ele vem antes de
///   [labelBairro]: o mesmo nome lido sem cidade, num quadro que perdeu o
///   CEP, não apaga a cidade que não bate.
///
/// Função pura sobre a evidência: não lê tabela nem linha de OCR. Quem
/// guarda a decisão é a sessão, que a refaz a cada leitura.
BairroDecision decideBairro({
  String? labelBairro,
  String? rawLabel,
  String? otherCityBairro,
  String? printedBairro,
  String? cepBairro,
  bool streetConfirmed = false,
}) {
  if (otherCityBairro != null) {
    // O mesmo nome dos dois lados só se encontra na sessão, com o CEP de dois
    // quadros diferentes: não há conflito com o CEP, e a cidade que não bate
    // continua — nada se grava sozinho, e nunca um "X ou X?".
    return cepBairro == null || cepBairro == otherCityBairro
        ? const BairroDecision.none()
        : BairroDecision.conflict(otherCityBairro, cepBairro);
  }

  if (labelBairro != null) {
    if (cepBairro == null) {
      return BairroDecision(labelBairro, BairroSource.label);
    }
    return labelBairro == cepBairro
        ? BairroDecision(labelBairro, BairroSource.both)
        : BairroDecision.conflict(labelBairro, cepBairro);
  }

  if (cepBairro == null) return const BairroDecision.none();

  final oldName =
      (rawLabel != null && !_saysName(rawLabel, cepBairro)) ||
      (printedBairro != null && printedBairro != cepBairro);
  return streetConfirmed && !oldName
      ? BairroDecision(cepBairro, BairroSource.cepStreet)
      : BairroDecision(cepBairro, BairroSource.cepOnly);
}

/// [raw] diz o nome [name] da lista sem aproximação nenhuma: igual depois de
/// [normalizeKey], com ou sem o sufixo da cidade ("Centro" e "Centro -
/// Caucaia"), ou pelo apelido dos Correios ("Ellery" e "Vila Ellery").
///
/// Nunca pelo parecido: um nome a uma letra do outro pode ser outro bairro
/// (Bela Vista e Boa Vista), e na dúvida a marca fica.
bool _saysName(String raw, String name) {
  final key = normalizeKey(raw);
  return key == normalizeKey(name) ||
      RegionCity.values.any((city) => _exactIn(city, key) == name);
}
