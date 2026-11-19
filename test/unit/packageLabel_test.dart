import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/packageLabel.dart';

/// Converte a posição normalizada (topo, esquerda, largura, altura em fração
/// da imagem) para pixels, que é o espaço dos cantos do QR.
OcrLine Function(String, double, double, double, double) _on(Size size) =>
    (text, top, left, width, height) => OcrLine(
      text,
      Rect.fromLTWH(
        left * size.width,
        top * size.height,
        width * size.width,
        height * size.height,
      ),
    );

// As duas fotos do pedido, lidas em 2026-10-06 pelo Vision da Apple — OCR no
// aparelho, do mesmo tipo do app — depois da compressão do WhatsApp. O texto
// está como o OCR devolveu, com os erros dele ("CEF.", "Complemeato",
// "António"): é contra eles que o parser tem de funcionar.

/// Saco plástico, 720×1280. O bairro quebra para a linha de baixo.
const _foto1Size = Size(720, 1280);
const _foto1Qr = [
  Offset(465, 839),
  Offset(668, 849),
  Offset(670, 1060),
  Offset(460, 1047),
];
List<OcrLine> _foto1() {
  final l = _on(_foto1Size);
  return [
    l(
      'Bianca Aparecida Machado de de Alencar B #233106843',
      .12,
      .25,
      .59,
      .04,
    ),
    // O remetente também tem rua, vírgula e um bairro que está na lista.
    l('Rodovia Presidente Dutra 4674, Centro', .14, .25, .42, .04),
    l('São João de Meriti, BR-RJ - 25510000', .17, .25, .41, .03),
    l('Venda: 2000018013208702', .18, .24, .30, .03),
    l('FRJ02', .20, .19, .13, .03),
    l('Despachar: seg 24/ago, antes das 14:30', .22, .48, .48, .03),
    l('47806623578', .35, .52, .24, .03),
    l('3', .41, .17, .11, .09),
    l('SCE1', .42, .30, .46, .09),
    l('05:00', .46, .83, .12, .03),
    l('FRJ02 > XSP9 > SCE1 > 52', .54, .40, .41, .03),
    l('TER 01/09/2026', .60, .17, .30, .03),
    l('NF: 39106', .61, .49, .19, .03),
    l('IGOR LEAL ALBUQUERQUE DE PAULA', .63, .11, .45, .03),
    l('PESSOA (LEALIGOR75)', .65, .11, .27, .02),
    l('Endereço: Rua Pereira de Miranda 575,', .67, .10, .48, .03),
    l('Papicu', .69, .10, .08, .02),
    l('CEP: 60175045', .73, .09, .21, .02),
    l('Cidade de destino: Fortaleza, Ceará', .75, .09, .44, .03),
    l('Complemento: apto 72 torre 4', .79, .08, .38, .03),
    l('R', .85, .77, .03, .02),
  ];
}

/// Caixa de papelão, 899×1599, impressão gasta. Os cantos do QR vêm do
/// detector do OpenCV — ele achou o QR, mas não conseguiu decodificar.
const _foto2Size = Size(899, 1599);
const _foto2Qr = [
  Offset(680, 852),
  Offset(799, 842),
  Offset(810, 960),
  Offset(692, 968),
];
List<OcrLine> _foto2() {
  final l = _on(_foto2Size);
  return [
    l('Rubens', .11, .15, .08, .01),
    l('Momira 2081320053', .10, .23, .22, .02),
    l('Rodovia BR', .11, .15, .12, .01),
    l('-101 Sul 5275, Distrilo Industrial Diper', .10, .27, .39, .02),
    l('Cabo de Santo Agostinho, BR-PE 54503900', .12, .15, .47, .03),
    l('Venda: 2000018165336636', .14, .15, .28, .03),
    l('MLEPED1', .17, .05, .18, .03),
    l('47878868074', .28, .44, .23, .03),
    l('51 SCE1', .35, .08, .58, .10),
    l('06:00', .37, .76, .11, .02),
    l('FPEU1 > SCE1 > 11', .46, .41, .26, .03),
    l('NF: 993044', .49, .53, .19, .03),
    l('SEG 31/08/2026', .50, .17, .26, .03),
    l('Emilio Gress (EMILIOGRESS)', .52, .10, .42, .04),
    l('Endereço: Avenida António Justa 3330, Meireles', .55, .10, .55, .04),
    l('CEF. 60165090', .60, .11, .20, .03),
    l('Cidade de destino: Fortaleza, Ceara', .61, .11, .41, .03),
    l('R', .62, .82, .03, .02),
    l('Complemeato: apartamento 1700', .63, .11, .38, .04),
    l('DANFE', .71, .19, .02, .03),
    l('SIMPLIFICADO', .70, .20, .03, .07),
    l('Chaue', .77, .12, .06, .01),
  ];
}

/// Etiqueta A (agência), 654×1112, print de uma foto comprimida: a primeira
/// de agência e o primeiro endereço em **três** linhas — o bairro quebra no
/// meio ("Engenheiro Luciano" / "Cavalcante"). O QR foi localizado pelo
/// OpenCV mas não decodificado, e a letra A da tarja **não** sai na leitura
/// inteira: é a segunda olhada que a acha.
const _fotoASize = Size(654, 1112);
const _fotoAQr = [
  Offset(395, 774),
  Offset(540, 770),
  Offset(525, 901),
  Offset(384, 916),
];
List<OcrLine> _fotoA() {
  final l = _on(_fotoASize);
  return [
    l('Z6A173190 02/10/2026 08:42:26', .17, .17, .36, .02),
    l('ORION COMERCIO EXTERIOR L #124171341', .20, .29, .39, .03),
    l('Avenida Orlandn Beroamo 800 Cumo Ch-Co', .21, .29, .41, .05),
    l('Guarulhos BR-SP 07232151', .25, .29, .25, .02),
    l('Pack ID: 2000015278002521', .28, .29, .32, .01),
    l('481363 67852', .46, .39, .21, .02),
    l('45 SCE3_A 01:30', .53, .18, .66, .07),
    l('QUI 08/10/2026', .64, .33, .20, .02),
    l('Retira na DON PEDRON BARBEARIA', .66, .17, .40, .02),
    l('FRANCÉLIO MAIA', .69, .17, .21, .02),
    l('(FRANCELIOMAIA)', .70, .16, .23, .03),
    l('Endereço: RUA DOUTOR THOMPSON', .72, .17, .35, .02),
    l('BULCÃO 707, Engenheiro Luciano', .73, .16, .32, .02),
    l('Cavalcante', .75, .17, .11, .01),
    l('CEP: 60810460', .76, .16, .19, .02),
    l('Cidede de destino : Fortnleza. Ceará', .78, .16, .34, .01),
    l('Complemento : DON PEDRON BARBEARIA', .79, .16, .39, .01),
  ];
}

List<OcrLine> _without(List<OcrLine> lines, String text) =>
    lines.where((line) => line.text != text).toList();

List<OcrLine> _replacing(List<OcrLine> lines, String text, String by) => [
  for (final line in lines) line.text == text ? OcrLine(by, line.box) : line,
];

LabelRead _read(List<OcrLine> lines, {List<Offset> qr = _foto1Qr}) =>
    readLabel(shipmentId: '47806623578', qrCorners: qr, lines: lines);

// Uma captura inventada num quadro de 720×1280, no leiaute da foto 1: o
// código de cima no alto, o QR embaixo à direita. Os números são fictícios —
// nenhum envio, venda ou chave de etiqueta real.

/// O número do envio: o mesmo no JSON do QR e no código de cima.
const _envio = '12345678901';

/// Um envio de 11 dígitos que não é o desta etiqueta.
const _outroEnvio = '10987654321';

/// A chave da DANFE, 44 dígitos.
final _chave = '35${'1' * 42}';

/// Venda e Pack ID: 16 dígitos, começando com 2000.
final _venda = '2000${'0' * 11}7';

const _codigoDeCima = Rect.fromLTRB(300, 380, 560, 430);
const _qrBox = Rect.fromLTRB(465, 840, 670, 1060);

/// A mira, em coordenadas do quadro.
const _mira = Rect.fromLTRB(60, 300, 680, 1100);

List<Offset> _cantos(Rect r) => [
  r.topLeft,
  r.topRight,
  r.bottomRight,
  r.bottomLeft,
];

ScannedCode _qr(String id, {Rect box = _qrBox}) =>
    ScannedCode('{"id":"$id","t":"lm"}', CodeKind.qr, corners: _cantos(box));

ScannedCode _linear(String raw, {Rect box = _codigoDeCima}) =>
    ScannedCode(raw, CodeKind.linear, corners: _cantos(box));

// CEP sem a âncora. Os testes daqui só escrevem valores fictícios: o CEP das
// fotos antigas é trocado por [_replacing] antes de qualquer conta, e o envio
// é o [_envio] inventado acima.

/// O CEP fictício da etiqueta na mira.
const _cep = '60999001';

/// O CEP fictício de uma etiqueta vizinha na pilha.
const _cepVizinha = '60999002';

bool _isCepLine(OcrLine line) => line.text.startsWith(RegExp('CE[PF]'));

/// A foto com [cep] no lugar do CEP dela. O rótulo fica como o OCR leu —
/// "CEF." inclusive.
List<OcrLine> _withCep(List<OcrLine> lines, String cep) {
  final line = lines.firstWhere(_isCepLine);
  return _replacing(
    lines,
    line.text,
    line.text.replaceFirst(RegExp(r'\d{8}'), cep),
  );
}

/// A foto sem o bloco do endereço — da linha "Endereço:" até antes da do
/// CEP —, que é o que a impressão gasta leva primeiro. A linha do CEP fica.
List<OcrLine> _withoutAddress(List<OcrLine> lines) {
  final anchor = lines.firstWhere((line) => line.text.startsWith('Endereço'));
  final cep = lines.firstWhere(_isCepLine);
  return [
    for (final line in lines)
      if (line.box.top < anchor.box.top || line.box.top >= cep.box.top) line,
  ];
}

/// A leitura com a mira, para um envio fictício.
LabelRead _readIn(
  List<OcrLine> lines, {
  List<Offset> qr = _foto1Qr,
  Rect? window,
}) =>
    readLabel(shipmentId: _envio, qrCorners: qr, lines: lines, window: window);

// A cidade pela faixa do CEP. CEPs fictícios, um em cada faixa — nenhum é o
// de uma etiqueta.

/// Um CEP fictício de Caucaia (61600000–61699999), fora dos distritos.
const _cepCaucaia = '61609001';

/// Um CEP fictício de Maracanaú (61900000–61939999).
const _cepMaracanau = '61909001';

/// O CEP de um distrito de Caucaia inteiro: 61677000–61699999, terminado em
/// 000.
const _cepDistrito = '61680000';

/// A foto 1 com [bairro] na linha de baixo do endereço, no lugar de "Papicu",
/// e [cep] no lugar do CEP dela.
List<OcrLine> _foto1Em(String bairro, String cep) =>
    _withCep(_replacing(_foto1(), 'Papicu', bairro), cep);

void main() {
  group('shipmentIdFromQr', () {
    test('o QR da etiqueta dá o número do envio', () {
      expect(shipmentIdFromQr('{"id":"47806623578","t":"lm"}'), '47806623578');
    });

    test('id numérico também vale', () {
      expect(shipmentIdFromQr('{"id":47806623578}'), '47806623578');
    });

    test('o QR do convite do iter não é etiqueta', () {
      expect(shipmentIdFromQr('iter://amigo/meu-yzwy'), isNull);
    });

    test('JSON sem id, com id que não é número, ou que não é objeto', () {
      expect(shipmentIdFromQr('{"t":"lm"}'), isNull);
      expect(shipmentIdFromQr('{"id":"abc123"}'), isNull);
      expect(shipmentIdFromQr('[47806623578]'), isNull);
      expect(shipmentIdFromQr(''), isNull);
    });
  });

  group('identityFrom — o QR vence, o código de cima conta sem ele', () {
    test('só o QR: um pacote, com os cantos do QR', () {
      final result = identityFrom([_qr(_envio)], window: _mira);

      final label = result.labels.single;
      expect(label.shipmentId, _envio);
      expect(label.fromQr, isTrue);
      expect(label.qrCorners, _cantos(_qrBox));
      expect(result.rejected, isNull);
      expect(result.sameIdOnBoth, isNull);
    });

    test('QR e código de cima com o mesmo id: um pacote só', () {
      final result = identityFrom([
        _linear(_envio),
        _qr(_envio),
      ], window: _mira);

      expect(result.labels.map((label) => label.shipmentId), [_envio]);
      expect(result.labels.single.fromQr, isTrue);
      expect(result.sameIdOnBoth, isTrue);
    });

    test('só o código de cima, dentro da mira: conta, com a letra "?"', () {
      final result = identityFrom([_linear(_envio)], window: _mira);

      final label = result.labels.single;
      expect(label.shipmentId, _envio);
      expect(label.fromQr, isFalse);
      // Sem os cantos de um QR não há onde procurar a tarja: a letra fica
      // para os botões R/C/A.
      expect(label.qrCorners, isEmpty);
      expect(letterWindow(label.qrCorners), isNull);
      expect(result.rejected, isNull);
      expect(result.sameIdOnBoth, isNull);
    });

    test('só o código de cima, fora da mira: não conta', () {
      // A etiqueta de cima da pilha, lida de longe.
      final result = identityFrom([
        _linear(_envio, box: const Rect.fromLTRB(300, 100, 560, 150)),
      ], window: _mira);

      expect(result.labels, isEmpty);
      expect(result.rejected, isNull);
    });

    test('com um canto só fora da mira também não conta', () {
      final result = identityFrom([
        _linear(_envio, box: const Rect.fromLTRB(300, 280, 560, 330)),
      ], window: _mira);

      expect(result.labels, isEmpty);
    });

    test('sem mira, nenhum código de cima conta', () {
      expect(identityFrom([_linear(_envio)]).labels, isEmpty);
    });

    test('a chave da DANFE é ignorada em silêncio — sem rejeitar', () {
      final result = identityFrom([
        _linear(_chave, box: const Rect.fromLTRB(100, 900, 400, 960)),
      ], window: _mira);

      expect(result.labels, isEmpty);
      expect(result.rejected, isNull);
      expect(result.sameIdOnBoth, isNull);
    });

    test('Venda e Pack ID (16 dígitos, começando com 2000) são ignorados', () {
      final result = identityFrom([_linear(_venda)], window: _mira);

      expect(result.labels, isEmpty);
      expect(result.rejected, isNull);
    });

    test('QR e código de cima com ids diferentes: vale o QR', () {
      // Duas etiquetas no quadro: o QR de uma, o código de cima da outra.
      final result = identityFrom([
        _linear(_outroEnvio),
        _qr(_envio),
      ], window: _mira);

      expect(result.labels.map((label) => label.shipmentId), [_envio]);
      expect(result.labels.single.fromQr, isTrue);
      expect(result.sameIdOnBoth, isFalse);
    });

    test('os cantos do código de cima nunca chegam à janela da letra', () {
      final soCodigo = identityFrom([_linear(_envio)], window: _mira);
      final osDois = identityFrom([
        _linear(_envio),
        _qr(_envio),
      ], window: _mira);

      expect(soCodigo.labels.single.qrCorners, isEmpty);
      // Com os dois, os cantos são os do QR — nunca os do código de cima,
      // que tem as caixas pretas logo abaixo.
      expect(osDois.labels.single.qrCorners, _cantos(_qrBox));
    });

    test('QR que não é etiqueta é rejeitado só quando nada conta', () {
      const convite = ScannedCode('iter://amigo/meu-yzwy', CodeKind.qr);

      expect(identityFrom([convite], window: _mira).rejected, convite.raw);

      final comQr = identityFrom([convite, _qr(_envio)], window: _mira);
      expect(comQr.labels.map((label) => label.shipmentId), [_envio]);
      expect(comQr.rejected, isNull);

      final comCodigo = identityFrom([convite, _linear(_envio)], window: _mira);
      expect(comCodigo.labels.map((label) => label.shipmentId), [_envio]);
      expect(comCodigo.rejected, isNull);
    });

    test('o mesmo id duas vezes na captura vira um', () {
      final doisQr = identityFrom([_qr(_envio), _qr(_envio)], window: _mira);
      final doisCodigos = identityFrom([
        _linear(_envio),
        _linear(_envio, box: const Rect.fromLTRB(300, 500, 560, 550)),
      ], window: _mira);

      expect(doisQr.labels, hasLength(1));
      expect(doisCodigos.labels, hasLength(1));
    });

    test('código de cima sem cantos não conta', () {
      const semCantos = ScannedCode(_envio, CodeKind.linear);

      expect(identityFrom([semCantos], window: _mira).labels, isEmpty);
    });

    test('"1D=QR" só compara o código no formato do envio', () {
      // A chave junto do QR: não há o que comparar — nulo, nunca falso.
      expect(
        identityFrom([
          _qr(_envio),
          _linear(_chave),
        ], window: _mira).sameIdOnBoth,
        isNull,
      );
      expect(
        identityFrom([
          _qr(_envio),
          _linear(_venda),
        ], window: _mira).sameIdOnBoth,
        isNull,
      );
      // A comparação não depende da mira: é o achado do código de cima ser
      // o id do QR, medido no aparelho.
      expect(identityFrom([_qr(_envio), _linear(_envio)]).sameIdOnBoth, isTrue);
    });

    test('readLabel com os cantos vazios de um código de cima: um "A" logo '
        'abaixo dele não vira letra', () {
      const letra = OcrLine('A', Rect.fromLTRB(420, 440, 440, 465));
      // Se os cantos do código de cima fossem os do QR, o "A" estaria na
      // janela da letra — é isso que o teste impede.
      expect(
        letterWindow(_cantos(_codigoDeCima))!.contains(letra.box.center),
        isTrue,
      );

      final label = identityFrom([
        _linear(_envio),
      ], window: _mira).labels.single;
      final read = readLabel(
        shipmentId: label.shipmentId,
        qrCorners: label.qrCorners,
        lines: const [letra],
      );

      expect(read.type, isNull);
    });
  });

  group('foto 1 — bairro na linha de baixo', () {
    test('Papicu, residencial, parada pelo CEP e pelo número', () {
      final read = _read(_foto1());

      expect(read.bairro, 'Papicu');
      expect(read.rawBairro, 'Papicu');
      expect(read.type, PackageType.residencial);
      expect(read.stopKey, '60175045 575');
    });

    test('sem a letra, o tipo é nulo — nunca residencial', () {
      expect(_read(_without(_foto1(), 'R')).type, isNull);
    });

    test('letra solta fora da tarja não vira tipo', () {
      final l = _on(_foto1Size);
      // Na altura do "3" da caixa preta, longe do QR.
      final read = _read([..._foto1(), l('A', .41, .20, .03, .03)]);

      expect(read.type, PackageType.residencial);
    });

    test('duas letras diferentes na tarja é ambiguidade', () {
      final l = _on(_foto1Size);
      final read = _read([..._foto1(), l('A', .85, .82, .03, .02)]);

      expect(read.type, isNull);
    });

    test('borda da tarja lida como pontuação ainda é a letra', () {
      final read = _read(_replacing(_foto1(), 'R', '|R.'));

      expect(read.type, PackageType.residencial);
    });

    test('sem os cantos do QR não há onde procurar a letra', () {
      expect(_read(_foto1(), qr: const []).type, isNull);
    });

    test(
      'sem o rótulo "Endereço", o endereço do remetente não vira bairro',
      () {
        final lines = _foto1()
            .where((line) => !line.text.startsWith('Endereço'))
            .toList();
        final read = _read(_without(lines, 'Papicu'));

        // "Rodovia Presidente Dutra 4674, Centro" tem vírgula e "Centro" está
        // na lista — e não é para onde o pacote vai.
        expect(read.bairro, isNull);
        expect(read.rawBairro, isNull);
        expect(read.stopKey, isNull);
      },
    );
  });

  group('foto 2 — impressão gasta', () {
    test('Meireles, residencial, CEP lido mesmo como "CEF."', () {
      final read = _read(_foto2(), qr: _foto2Qr);

      expect(read.bairro, 'Meireles');
      expect(read.type, PackageType.residencial);
      expect(read.stopKey, '60165090 3330');
    });

    test('letra grudada na linha vizinha vale pela posição da palavra', () {
      final l = _on(_foto2Size);
      final letter = l('R', .62, .82, .03, .02);
      final lines = [
        for (final line in _without(_foto2(), 'R'))
          if (line.text.startsWith('Cidade de destino'))
            OcrLine(
              'Cidade de destino: Fortaleza, Ceara R',
              Rect.fromLTRB(
                line.box.left,
                line.box.top,
                letter.box.right,
                letter.box.bottom,
              ),
              elements: [l('Cidade', .61, .11, .08, .03), letter],
            )
          else
            line,
      ];

      expect(_read(lines, qr: _foto2Qr).type, PackageType.residencial);
    });
  });

  group('foto A — agência, endereço em três linhas', () {
    test('o bairro que quebra no meio sai inteiro', () {
      final read = _read(_fotoA(), qr: _fotoAQr);

      expect(read.bairro, 'Engenheiro Luciano Cavalcante');
      expect(read.stopKey, '60810460 707');
    });

    test('sem a tarja na leitura inteira, a letra é nula — nunca palpite', () {
      expect(_read(_fotoA(), qr: _fotoAQr).type, isNull);
    });
  });

  group('CEP sem a âncora, só dentro da mira', () {
    for (final (name, foto, size, qr) in [
      ('foto 1', _foto1, _foto1Size, _foto1Qr),
      ('foto 2', _foto2, _foto2Size, _foto2Qr),
      ('foto A', _fotoA, _fotoASize, _fotoAQr),
    ]) {
      test('$name sem o endereço, mira no quadro todo: o CEP é lido', () {
        final read = _readIn(
          _withoutAddress(_withCep(foto(), _cep)),
          qr: qr,
          window: Offset.zero & size,
        );

        expect(read.cep, _cep);
        // Sem o endereço não há bairro nem número — e sem número, nenhuma
        // parada: o CEP sozinho juntaria casas diferentes numa parada só.
        expect(read.bairro, isNull);
        expect(read.houseNumber, isNull);
        expect(read.stopKey, isNull);
      });

      test('$name sem o endereço e sem mira: nenhum CEP', () {
        final read = _readIn(_withoutAddress(_withCep(foto(), _cep)), qr: qr);

        expect(read.cep, isNull);
        expect(read.stopKey, isNull);
      });
    }

    test(
      'dois CEPs rotulados sem a âncora: nenhum — o CEP nunca é chutado',
      () {
        final l = _on(_foto1Size);
        final read = _readIn([
          ..._withoutAddress(_withCep(_foto1(), _cep)),
          l('CEP: $_cepVizinha', .90, .09, .21, .02),
        ], window: Offset.zero & _foto1Size);

        expect(read.cep, isNull);
      },
    );

    test('o mesmo CEP em duas linhas é um CEP só', () {
      final l = _on(_foto1Size);
      final read = _readIn([
        ..._withoutAddress(_withCep(_foto1(), _cep)),
        l('CEP: $_cep', .90, .09, .21, .02),
      ], window: Offset.zero & _foto1Size);

      expect(read.cep, _cep);
    });

    test('com a âncora, um CEP rotulado acima dela não conta', () {
      final l = _on(_foto1Size);
      // Sem o CEP de baixo, o de cima é o único da etiqueta — e ainda assim
      // não é o do destinatário, que fica abaixo do endereço.
      final read = _readIn([
        for (final line in _foto1())
          if (!_isCepLine(line)) line,
        l('CEP: $_cep', .50, .09, .21, .02),
      ], window: Offset.zero & _foto1Size);

      expect(read.bairro, 'Papicu');
      expect(read.cep, isNull);
      expect(read.stopKey, isNull);
    });

    test(
      'com a âncora, a mira não filtra: o CEP abaixo dela vale fora dela',
      () {
        final lines = _withCep(_foto1(), _cep);
        // Uma mira que só pega o alto da etiqueta, longe do CEP.
        final read = _readIn(
          lines,
          window: const Rect.fromLTRB(0, 0, 720, 600),
        );

        expect(read.cep, _cep);
        expect(read.stopKey, isNotNull);
        expect(read.stopKey, _readIn(lines).stopKey);
      },
    );

    test('a vizinha fora da mira: sem o próprio CEP, o dela não entra', () {
      final l = _on(_foto1Size);
      final lines = [
        // A base da etiqueta de cima da pilha, no alto do quadro: a rua, sem
        // o rótulo que a impressão gastou, e o CEP.
        l('Rua das Flores Ficticias 120, Centro', .02, .10, .48, .03),
        l('CEP: $_cepVizinha', .05, .09, .21, .02),
        for (final line in _withoutAddress(_foto1()))
          if (!_isCepLine(line)) line,
      ];

      // A mira começa abaixo da vizinha.
      final read = _readIn(
        lines,
        window: const Rect.fromLTRB(0, 128, 720, 1280),
      );
      expect(read.cep, isNull);
      expect(read.bairro, isNull);

      // Com a mira no quadro todo, o CEP da vizinha seria lido: é a mira que
      // o barra.
      expect(_readIn(lines, window: Offset.zero & _foto1Size).cep, _cepVizinha);
    });

    test('a vizinha fora da mira não atrapalha: o CEP de dentro é lido', () {
      final l = _on(_foto1Size);
      // A pilha do CD: o CEP da vizinha aparece no alto do quadro, e o da
      // etiqueta na mira está dentro dela. Só o de fora fica de fora.
      final read = _readIn([
        l('CEP: $_cepVizinha', .05, .09, .21, .02),
        ..._withoutAddress(_withCep(_foto1(), _cep)),
      ], window: const Rect.fromLTRB(0, 128, 720, 1280));

      expect(read.cep, _cep);
      expect(read.stopKey, isNull);
    });

    test('a contagem do diagnóstico, sem o número', () {
      final l = _on(_foto1Size);
      final lines = [
        l('CEP: $_cepVizinha', .05, .09, .21, .02),
        ..._withoutAddress(_withCep(_foto1(), _cep)),
      ];

      final comMira = labelDiagnostics(
        qrCorners: _foto1Qr,
        lines: lines,
        window: const Rect.fromLTRB(0, 128, 720, 1280),
      );
      expect(comMira, contains('ceps rotulados 2, 1 na mira'));
      expect(comMira, isNot(contains(_cep)));
      expect(comMira, isNot(contains(_cepVizinha)));

      final semMira = labelDiagnostics(qrCorners: _foto1Qr, lines: lines);
      expect(semMira, contains('ceps rotulados 2, sem mira'));
    });
  });

  group('endereço', () {
    List<OcrLine> withAddress(String first, String? second) {
      final l = _on(_foto1Size);
      final lines = _foto1()
          .where((line) => line.text != 'Papicu')
          .map(
            (line) => line.text.startsWith('Endereço')
                ? l(first, .67, .10, .48, .03)
                : line,
          )
          .toList();
      return [if (second != null) l(second, .69, .10, .20, .02), ...lines];
    }

    test('bairro fora da lista fica nulo, e o lido vai para a revisão', () {
      final read = _read(
        withAddress('Endereço: Rua Pereira de Miranda 575,', 'Água Fria'),
      );

      expect(read.bairro, isNull);
      expect(read.rawBairro, 'Água Fria');
    });

    test(
      '"Cidade 2000" na linha de baixo é o bairro, não o fim do endereço',
      () {
        final read = _read(
          withAddress('Endereço: Rua Tal 100,', 'Cidade 2000'),
        );

        expect(read.bairro, 'Cidade 2000');
      },
    );

    test('"Centro" na linha de baixo não é confundido com "CEP"', () {
      final read = _read(withAddress('Endereço: Rua Tal 100,', 'Centro'));

      expect(read.bairro, 'Centro');
    });

    test('rótulo sem a cedilha ainda abre o endereço', () {
      final read = _read(
        withAddress('Enderego: Rua Pereira de Miranda 575, Papicu', null),
      );

      expect(read.bairro, 'Papicu');
      expect(read.stopKey, '60175045 575');
    });

    test('endereço sem número não agrupa parada', () {
      final read = _read(withAddress('Endereço: Rua Sem Saída S/N,', 'Papicu'));

      expect(read.bairro, 'Papicu');
      expect(read.stopKey, isNull);
    });

    test('sem a linha do CEP não agrupa parada', () {
      final read = _read(_without(_foto1(), 'CEP: 60175045'));

      expect(read.bairro, 'Papicu');
      expect(read.stopKey, isNull);
    });

    test('com endereço, o número da casa e o CEP fazem a parada', () {
      final read = _readIn(
        _withCep(withAddress('Endereço: Rua Tal 100,', 'Papicu'), _cep),
      );

      expect(read.houseNumber, '100');
      expect(read.cep, _cep);
      expect(read.stopKey, '$_cep 100');
    });

    test('sem a linha do CEP, o número da casa continua lido', () {
      final read = _readIn([
        for (final line in withAddress('Endereço: Rua Tal 100,', 'Papicu'))
          if (!_isCepLine(line)) line,
      ]);

      expect(read.houseNumber, '100');
      expect(read.cep, isNull);
      expect(read.stopKey, isNull);
    });

    test('sem o número, o CEP continua lido — só a parada some', () {
      final read = _readIn(
        _withCep(withAddress('Endereço: Rua Sem Saída S/N,', 'Papicu'), _cep),
      );

      expect(read.cep, _cep);
      expect(read.houseNumber, isNull);
      expect(read.stopKey, isNull);
    });
  });

  group('matchBairro', () {
    test('igual depois de normalizar', () {
      expect(matchBairro('PAPICU'), 'Papicu');
      expect(matchBairro('Dionisio Torres'), 'Dionísio Torres');
    });

    test('uma letra trocada pelo OCR', () {
      expect(matchBairro('Meirelles'), 'Meireles');
    });

    test('dois bairros dentro da tolerância é nenhum', () {
      // Praia do Futuro I e II ficam a uma letra um do outro.
      expect(matchBairro('Praia do Futuro Il'), isNull);
      // Sem o numeral, o I está mais perto — e escolher seria chutar.
      expect(matchBairro('Praia do Futuro'), isNull);
      // Damas e Dunas.
      expect(matchBairro('Dumas'), isNull);
    });

    test('fora da lista, ou vazio', () {
      expect(matchBairro('Água Fria'), isNull);
      expect(matchBairro(''), isNull);
      expect(matchBairro(' , '), isNull);
    });
  });

  group('casamento restrito à cidade do CEP', () {
    test('"Centro" é o Centro da cidade do CEP', () {
      expect(
        matchBairro('Centro', city: RegionCity.caucaia),
        'Centro - Caucaia',
      );
      expect(
        matchBairro('Centro', city: RegionCity.maracanau),
        'Centro - Maracanaú',
      );
      expect(matchBairro('Centro', city: RegionCity.fortaleza), 'Centro');
    });

    test('"Siqueira" e "Boa Vista" com Maracanaú são os de Maracanaú', () {
      expect(
        matchBairro('Siqueira', city: RegionCity.maracanau),
        'Siqueira - Maracanaú',
      );
      expect(
        matchBairro('Boa Vista', city: RegionCity.maracanau),
        'Boa Vista - Maracanaú',
      );
    });

    test('nome exato de outra cidade não casa — nem com o parecido daqui', () {
      // Cada um está a 1 ou 2 letras de um nome da cidade do CEP. Um dígito
      // da cidade lido errado (616 × 615) levaria um nome lido limpo a outro
      // bairro, sem marca nenhuma.
      for (final (lido, cidade) in [
        ('Cocó', RegionCity.caucaia), // Toco
        ('Pici', RegionCity.caucaia), // Picuí
        ('Genibaú', RegionCity.caucaia), // Genipabu
        ('Bela Vista', RegionCity.maracanau), // Boa Vista - Maracanaú
        ('Picuí', RegionCity.fortaleza), // Pici
        ('Jurema', RegionCity.caucaia),
      ]) {
        expect(matchBairro(lido, city: cidade), isNull, reason: lido);
      }
    });

    test('apelido dos Correios só vale na cidade dele', () {
      expect(matchBairro('Ellery', city: RegionCity.fortaleza), 'Vila Ellery');
      expect(
        matchBairro('Sapiranga-Coité', city: RegionCity.fortaleza),
        'Sapiranga',
      );
      // Sem cidade não há prova de qual lugar os Correios querem dizer: é o
      // casamento de hoje, sem apelido nenhum.
      expect(matchBairro('Ellery'), isNull);
      // E o apelido de outra cidade para o casamento, como o nome exato.
      expect(matchBairro('Ellery', city: RegionCity.caucaia), isNull);
    });

    test('o parecido só entre os nomes da cidade', () {
      // Sem cidade, "Picu" fica a uma letra de Pici e de Picuí: nenhum.
      expect(matchBairro('Picu'), isNull);
      // Com a cidade, só sobra um vizinho.
      expect(matchBairro('Picu', city: RegionCity.fortaleza), 'Pici');
      expect(matchBairro('Picu', city: RegionCity.caucaia), 'Picuí');
      // E o erro de OCR de sempre continua corrigido.
      expect(matchBairro('Meirelles', city: RegionCity.fortaleza), 'Meireles');
    });

    test('critério 2: "Centro" com CEP de Caucaia ou de Maracanaú', () {
      final caucaia = _readIn(_foto1Em('Centro', _cepCaucaia));
      expect(caucaia.bairro, 'Centro - Caucaia');
      expect(caucaia.rawBairro, 'Centro');
      expect(caucaia.otherCityBairro, isNull);
      expect(caucaia.stopKey, '$_cepCaucaia 575');

      final maracanau = _readIn(_foto1Em('Centro', _cepMaracanau));
      expect(maracanau.bairro, 'Centro - Maracanaú');
      expect(maracanau.otherCityBairro, isNull);

      // Com CEP de Fortaleza, o de sempre.
      expect(_readIn(_foto1Em('Centro', _cep)).bairro, 'Centro');
    });

    test('"Cocó" com CEP de Caucaia: nenhum bairro, nunca Toco', () {
      final read = _readIn(_foto1Em('Cocó', _cepCaucaia));

      expect(read.bairro, isNull);
      expect(read.rawBairro, 'Cocó');
      // O nome que parou o casamento vai junto, para a sessão mostrar
      // "cidade não bate" em vez de "fora da lista".
      expect(read.otherCityBairro, 'Cocó');
      // O CEP e a parada não dependem do bairro.
      expect(read.cep, _cepCaucaia);
      expect(read.stopKey, '$_cepCaucaia 575');
    });

    test('o nome de outra cidade guardado é o da lista, não o lido', () {
      final read = _readIn(_foto1Em('ELLERY', _cepCaucaia));

      expect(read.bairro, isNull);
      expect(read.rawBairro, 'ELLERY');
      expect(read.otherCityBairro, 'Vila Ellery');
    });

    test('nome que existe em duas outras cidades: guarda o de Fortaleza', () {
      final read = _readIn(_foto1Em('Siqueira', _cepCaucaia));

      expect(read.bairro, isNull);
      expect(read.otherCityBairro, 'Siqueira');
    });

    test('sem o CEP, ou com CEP fora das três faixas, o casamento de hoje', () {
      final semCep = _readIn([
        for (final line in _foto1Em('Cocó', _cep))
          if (!_isCepLine(line)) line,
      ]);
      expect(semCep.bairro, 'Cocó');
      expect(semCep.otherCityBairro, isNull);

      // Um CEP do interior do Ceará, fora das três faixas.
      final foraDaRegiao = _readIn(_foto1Em('Centro', '62099001'));
      expect(foraDaRegiao.bairro, 'Centro');
      expect(foraDaRegiao.otherCityBairro, isNull);
    });

    test('CEP de distrito de Caucaia: parada própria, com CEP e número', () {
      final read = _readIn(_foto1Em('Cumbuco', _cepDistrito));

      expect(read.bairro, 'Cumbuco');
      expect(read.cep, _cepDistrito);
      expect(read.houseNumber, '575');
      // Um CEP cobre o distrito inteiro: o mesmo número em ruas diferentes
      // contaria menos paradas.
      expect(read.stopKey, isNull);
    });

    test('withType não apaga o nome de outra cidade', () {
      final read = _readIn(
        _without(_foto1Em('Cocó', _cepCaucaia), 'R'),
      ).withType(PackageType.agencia);

      expect(read.type, PackageType.agencia);
      expect(read.rawBairro, 'Cocó');
      expect(read.otherCityBairro, 'Cocó');
    });
  });

  test('cada tipo tem a sua letra', () {
    expect(PackageType.values.map(packageTypeLetter).toSet(), {'R', 'C', 'A'});
  });

  group('quando o OCR do aparelho perde a vírgula', () {
    test('vírgula lida como ponto: o bairro da linha de baixo vale', () {
      final read = _read(
        _replacing(
          _foto1(),
          'Endereço: Rua Pereira de Miranda 575,',
          'Endereço: Rua Pereira de Miranda 575.',
        ),
      );

      expect(read.bairro, 'Papicu');
      // O número sai da linha do rótulo.
      expect(read.stopKey, '60175045 575');
    });

    test('depois da vírgula não casa, mas a linha de baixo casa', () {
      // O Vision partiu a linha: a vírgula ficou junto de um pedaço do QR.
      final read = _read(
        _replacing(
          _foto1(),
          'Endereço: Rua Pereira de Miranda 575,',
          'Endereço: Rua Pereira de Miranda 575, Q8Zx',
        ),
      );

      expect(read.bairro, 'Papicu');
      expect(read.rawBairro, 'Papicu');
    });

    test('CEP ilegível dentro do bloco não vira o bairro bruto', () {
      final read = _read(
        _replacing(
          _replacing(
            _foto1(),
            'Endereço: Rua Pereira de Miranda 575,',
            'Endereço: Rua Pereira de Miranda 575.',
          ),
          'Papicu',
          'Papicuu Zx',
        ),
      );

      // Nada casa; o bruto é a linha logo abaixo do rótulo, não o "CEP" que
      // não encerrou o bloco.
      expect(read.bairro, isNull);
      expect(read.rawBairro, 'Papicuu Zx');
    });
  });

  group('a segunda olhada na tarja', () {
    test('a janela fica logo abaixo do QR e pega a tarja das duas fotos', () {
      final l1 = _on(_foto1Size);
      final l2 = _on(_foto2Size);

      expect(
        letterWindow(
          _foto1Qr,
        )!.contains(l1('R', .85, .77, .03, .02).box.center),
        isTrue,
      );
      expect(
        letterWindow(
          _foto2Qr,
        )!.contains(l2('R', .62, .82, .03, .02).box.center),
        isTrue,
      );
      expect(letterWindow(const []), isNull);
    });

    test('a faixa justa é mais baixa e ainda pega a letra das duas fotos', () {
      // Na foto 2 o centro do R fica a 0,31 altura do QR abaixo dele: a
      // faixa não pode descer menos que isso.
      final l1 = _on(_foto1Size);
      final l2 = _on(_foto2Size);
      final stripe1 = letterWindow(_foto1Qr, reach: stripeReach)!;
      final stripe2 = letterWindow(_foto2Qr, reach: stripeReach)!;

      expect(stripe1.height, lessThan(letterWindow(_foto1Qr)!.height));
      expect(stripe1.contains(l1('R', .85, .77, .03, .02).box.center), isTrue);
      expect(stripe2.contains(l2('R', .62, .82, .03, .02).box.center), isTrue);
    });

    test('no recorte, uma letra só é o tipo', () {
      const box = Rect.fromLTWH(0, 0, 40, 50);
      expect(letterIn(const [OcrLine('R', box)]), PackageType.residencial);
      expect(letterIn(const [OcrLine('|A.', box)]), PackageType.agencia);
    });

    test('no recorte, duas letras diferentes ou nenhuma é nulo', () {
      const box = Rect.fromLTWH(0, 0, 40, 50);
      expect(letterIn(const [OcrLine('R', box), OcrLine('A', box)]), isNull);
      expect(letterIn(const [OcrLine('RA', box)]), isNull);
      expect(letterIn(const []), isNull);
    });

    test('withType preenche a letra e não apaga o resto', () {
      final read = _read(_without(_foto1(), 'R')).withType(PackageType.agencia);

      expect(read.type, PackageType.agencia);
      expect(read.bairro, 'Papicu');
      expect(read.stopKey, '60175045 575');
    });

    test('withType também não apaga o CEP nem o número da casa', () {
      final read = _readIn(
        _withCep(_without(_foto1(), 'R'), _cep),
      ).withType(PackageType.agencia);

      expect(read.type, PackageType.agencia);
      expect(read.cep, _cep);
      expect(read.houseNumber, isNotNull);
    });
  });
}
