import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/cepTable.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/Utils/text.dart';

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

// As duas fotos do leitor 2 (`docs/specs/leitor-de-pacotes-2.md`), lidas em
// 2026-11-19 pelo Vision da Apple no Mac com os ajustes do canal do iOS
// (`TextReader.swift`: preciso, pt-BR, sem correção de idioma, com as
// palavras), e os códigos pelo detector do Vision, só QR e Code 128, na mesma
// imagem das linhas. O texto está como o OCR devolveu ("Pue" por "Rua",
// "Hentque", "Fortalezo", "Envle"). As palavras entram quando a linha tem mais
// de uma, e as posições têm três casas, não duas: 0,01 de 1052 px são 10 px.
//
// **Anonimizadas.** Nome e apelido do destinatário, rua, número, complemento,
// referência e CEP, o remetente, a NF, a chave da DANFE e o número do envio
// são fictícios do mesmo tamanho, nas mesmas caixas. O envio falso é o mesmo
// no JSON do QR, no código de cima e no número impresso. O CEP falso fica na
// faixa de Fortaleza, e a rua falsa tem duas palavras de 4 letras ou mais,
// para a conferência pela rua. Ficam os bairros e a letra. A lista dos
// valores reais trocados fica fora do repositório, junto das fotos.

/// O [_on] com as palavras da linha, como o canal do iOS entrega.
OcrLine Function(String, double, double, double, double, [List<OcrLine>])
_onWords(Size size) {
  final on = _on(size);
  return (text, top, left, width, height, [words = const []]) =>
      OcrLine(text, on(text, top, left, width, height).box, elements: words);
}

/// Saco amarelo, 620×1052. O bairro quebra para a linha de baixo, e a chave
/// da DANFE também decodifica.
const _etiqueta1Size = Size(620, 1052);
const _etiqueta1Envio = '48000000001';
const _etiqueta1Cep = '60999011';
const _etiqueta1Qr = [
  Offset(494.4, 499.1),
  Offset(574.2, 499.3),
  Offset(584.9, 568.4),
  Offset(500.9, 575.3),
];

/// Os três códigos da captura, na ordem do Vision: a chave da DANFE, o
/// código de cima e o QR.
const _etiqueta1Codigos = [
  ScannedCode(
    '35261100000000000000550020000100011000000000',
    CodeKind.linear,
    corners: [
      Offset(207.1, 639.8),
      Offset(571.1, 639.8),
      Offset(572.7, 732.3),
      Offset(208.7, 732.3),
    ],
  ),
  ScannedCode(
    _etiqueta1Envio,
    CodeKind.linear,
    corners: [
      Offset(223.2, 147.3),
      Offset(519.0, 136.9),
      Offset(520.6, 226.9),
      Offset(224.8, 235.3),
    ],
  ),
  ScannedCode(
    '{"id":"$_etiqueta1Envio","t":"lm"}',
    CodeKind.qr,
    corners: _etiqueta1Qr,
  ),
];

List<OcrLine> _etiqueta1() {
  final l = _onWords(_etiqueta1Size);
  return [
    l('FSP02', .123, .167, .144, .024),
    l('48000000001', .216, .516, .223, .026),
    l('67 FSP02 XF BA1 1 17:00', .238, .137, .784, .061, [
      l('67', .251, .137, .154, .048),
      l('FSP02', .246, .298, .258, .050),
      l('XF', .244, .563, .088, .046),
      l('BA1', .242, .657, .097, .047),
      l('1', .241, .762, .050, .046),
      l('17', .238, .818, .102, .047),
      l('00', .238, .818, .102, .047),
    ]),
    l('16 SCE3', .312, .157, .543, .069, [
      l('16', .312, .157, .221, .069),
      l('SCE3', .312, .393, .308, .069),
    ]),
    l('17:00', .335, .816, .111, .025, [
      l('17', .335, .816, .111, .025),
      l('00', .335, .816, .111, .025),
    ]),
    l('FSP02 > FBA01 > SCE3 > 6', .401, .410, .371, .019, [
      l('FSP02', .401, .410, .085, .019),
      l('FBA01', .401, .527, .089, .019),
      l('SCE3', .401, .652, .073, .019),
      l('6', .401, .752, .028, .019),
    ]),
    l('SEX 20/11/2026', .422, .235, .250, .027, [
      l('SEX', .423, .235, .060, .026),
      l('20', .422, .300, .184, .027),
      l('11', .422, .300, .184, .027),
      l('2026', .422, .300, .184, .027),
    ]),
    l('NF: 10001', .422, .574, .178, .028, [
      l('NF', .422, .574, .068, .027),
      l('10001', .422, .647, .104, .027),
    ]),
    l(
      'Clara luana Monteiro de carvalho (CL20250101000000)',
      .451,
      .154,
      .601,
      .023,
      [
        l('Clara', .455, .154, .065, .019),
        l('luana', .454, .223, .069, .019),
        l('Monteiro', .453, .296, .096, .019),
        l('de', .453, .396, .027, .018),
        l('carvalho', .453, .426, .096, .019),
        l('CL20250101000000', .451, .526, .229, .020),
      ],
    ),
    l(
      'Endereço: Rua Dom Exemplo da Mata 258, Rodolfo',
      .486,
      .145,
      .585,
      .026,
      [
        l('Endereço', .491, .145, .123, .022),
        l('Rua', .490, .272, .047, .020),
        l('Dom', .490, .323, .056, .020),
        l('Exemplo', .489, .382, .098, .021),
        l('da', .488, .483, .034, .020),
        l('Mata', .488, .522, .060, .020),
        l('258', .487, .585, .051, .020),
        l('Rodolfo', .486, .640, .089, .021),
      ],
    ),
    l('Teófilo', .508, .142, .087, .017),
    l('CEP: 60999011', .529, .138, .210, .020, [
      l('CEP', .529, .138, .073, .020),
      l('60999011', .529, .215, .134, .020),
    ]),
    l('Cidade de destino: Fortaleza, Ceará', .547, .138, .424, .024, [
      l('Cidade', .551, .138, .089, .020),
      l('de', .550, .230, .035, .018),
      l('destino', .549, .268, .100, .019),
      l('Fortaleza', .548, .372, .112, .019),
      l('Ceará', .547, .487, .075, .020),
    ]),
    l('Complemento: Apto', .569, .138, .247, .023, [
      l('Complemento', .570, .138, .181, .022),
      l('Apto', .569, .322, .063, .020),
    ]),
    l('R', .563, .852, .029, .017),
    l('DANFE', .644, .208, .025, .034),
    l('SIMPLIFICADO', .623, .228, .027, .069),
    l('Chave de acceso', .695, .115, .202, .022, [
      l('Chave', .700, .115, .077, .017),
      l('de', .699, .193, .035, .016),
      l('acceso', .695, .229, .088, .018),
    ]),
    l('35261100000000000000550020000100011000000000', .682, .344, .566, .031),
  ];
}

/// Saco preto, 574×1026, a foto inclinada. A tarja não sai na leitura
/// inteira: é a segunda olhada que a acha ([_etiqueta2Faixa]).
const _etiqueta2Size = Size(574, 1026);
const _etiqueta2Envio = '48000000002';
const _etiqueta2Cep = '60999012';
const _etiqueta2Qr = [
  Offset(273.3, 562.2),
  Offset(378.5, 575.1),
  Offset(370.7, 681.3),
  Offset(263.2, 670.9),
];

/// Os dois códigos da captura, na ordem do Vision: o código de cima e o QR.
const _etiqueta2Codigos = [
  ScannedCode(
    _etiqueta2Envio,
    CodeKind.linear,
    corners: [
      Offset(200.0, 300.4),
      Offset(399.5, 335.1),
      Offset(394.0, 387.3),
      Offset(193.2, 364.5),
    ],
  ),
  ScannedCode(
    '{"id":"$_etiqueta2Envio","t":"lm"}',
    CodeKind.qr,
    corners: _etiqueta2Qr,
  ),
];

List<OcrLine> _etiqueta2() {
  final l = _onWords(_etiqueta2Size);
  return [
    // O teclado da maquininha de cartão, ao lado da etiqueta.
    l('MENU', .058, .599, .057, .029),
    l('Lojista Amostra #1000001', .195, .303, .193, .016, [
      l('Lojista', .195, .303, .057, .010),
      l('Amostra', .197, .360, .059, .010),
      l('1000001', .200, .420, .076, .011),
    ]),
    l('MXArlt os C120 01000e', .225, .298, .167, .022, [
      l('MXArlt', .225, .298, .049, .015),
      l('os', .228, .347, .015, .012),
      l('C120', .229, .363, .044, .014),
      l('01000e', .232, .407, .058, .015),
    ]),
    l('Envle: 28000000002', .240, .292, .149, .019, [
      l('Envle', .240, .292, .045, .013),
      l('28000000002', .242, .337, .104, .016),
    ]),
    l('XSP10', .260, .252, .081, .020),
    l('Despachar: quinta 12/1o', .282, .528, .184, .021, [
      l('Despachar', .282, .528, .088, .016),
      l('quinta', .286, .616, .049, .014),
      l('12', .289, .666, .046, .014),
      l('1o', .289, .666, .046, .014),
    ]),
    l('37', .376, .202, .073, .029),
    l('9', .427, .188, .070, .035),
    l('48 000:00002', .373, .444, .140, .022, [
      l('48', .373, .444, .021, .015),
      l('000', .374, .466, .119, .021),
      l('00002', .374, .466, .119, .021),
    ]),
    l('XSP10', .386, .321, .114, .030),
    l('XSP9_2 05:30', .392, .460, .223, .052, [
      l('XSP9_2', .392, .460, .141, .046),
      l('05', .402, .600, .083, .041),
      l('30', .402, .600, .083, .041),
    ]),
    l('SCE3', .424, .311, .220, .057),
    l('20:00', .455, .548, .134, .032, [
      l('20', .455, .548, .134, .032),
      l('00', .455, .548, .134, .032),
    ]),
    l('XSP10 > XSP9 > SCE3 > 7', .480, .308, .224, .027, [
      l('XSP10', .480, .308, .058, .019),
      l('XSP9', .484, .377, .051, .018),
      l('SCE3', .487, .443, .048, .018),
      l('7', .490, .506, .026, .017),
    ]),
    l('SEX 20/11/2026', .503, .288, .150, .021, [
      l('SEX', .503, .288, .041, .014),
      l('20', .506, .329, .108, .018),
      l('11', .506, .329, .108, .018),
      l('2026', .506, .329, .108, .018),
    ]),
    l('NF: 10002', .513, .451, .108, .018, [
      l('NF', .513, .451, .040, .014),
      l('10002', .516, .492, .067, .015),
    ]),
    l('Helena Souza de Lopes (HELENA123)', .527, .155, .300, .032, [
      l('Helena', .527, .155, .056, .016),
      l('Souza', .531, .211, .050, .016),
      l('de', .534, .262, .025, .014),
      l('Lopes', .536, .287, .056, .016),
      l('HELENA123', .539, .343, .112, .020),
    ]),
    l('Endereço: Pue Modelo Ensaio 552, Hentque', .541, .151, .303, .029, [
      l('Endereço', .541, .151, .074, .016),
      l('Pue', .545, .225, .028, .012),
      l('Modelo', .547, .254, .050, .013),
      l('Ensaio', .550, .304, .047, .013),
      l('552', .553, .352, .031, .012),
      l('Hentque', .555, .382, .072, .016),
    ]),
    l('Jorge', .554, .153, .042, .010),
    l('CEP: 60999012', .560, .147, .148, .025, [
      l('CEP', .560, .147, .045, .018),
      l('60999012', .563, .193, .102, .022),
    ]),
    l('Cidade de destino : Fortalezo, Ceará', .576, .141, .258, .027, [
      l('Cidade', .576, .141, .055, .015),
      l('de', .580, .196, .019, .012),
      l('destino', .581, .215, .057, .014),
      l('Fortalezo', .585, .279, .071, .015),
      l('Ceará', .589, .351, .048, .014),
    ]),
    l('Complemento : Bloco b7 opto 305', .587, .141, .240, .025, [
      l('Complemento', .587, .141, .102, .017),
      l('Bloco', .594, .251, .043, .013),
      l('b7', .596, .294, .019, .012),
      l('opto', .597, .313, .035, .013),
      l('305', .599, .348, .033, .013),
    ]),
    l('Referenca Próx ao poco do sapo', .598, .137, .227, .025, [
      l('Referenca', .598, .137, .078, .016),
      l('Próx', .603, .216, .035, .013),
      l('ao', .605, .252, .021, .012),
      l('poco', .606, .273, .035, .013),
      l('do', .608, .309, .021, .012),
      l('sapo', .610, .330, .034, .013),
    ]),
    l(
      'DANFE:35261100000000000000550030000100021000000000',
      .720,
      .075,
      .571,
      .045,
      [
        l('DANFE', .720, .075, .571, .045),
        l(
          '35261100000000000000550030000100021000000000',
          .720,
          .075,
          .571,
          .045,
        ),
      ],
    ),
  ];
}

/// A segunda olhada na etiqueta 2, a primeira tentativa de `_lookAtStripe`:
/// a faixa justa ([stripeReach]) ampliada 4× e binarizada. As posições são
/// do recorte ampliado, como o canal devolve.
const _etiqueta2Faixa = [OcrLine('R', Rect.fromLTRB(212, 54, 254, 102))];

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

/// Um CEP fictício de Itaitinga (61880000–61889999), fora do CEP geral.
const _cepItaitinga = '61889001';

/// O CEP geral de Itaitinga, que cobre a cidade inteira.
const _cepGeralItaitinga = '61880000';

/// A foto 1 com [bairro] na linha de baixo do endereço, no lugar de "Papicu",
/// e [cep] no lugar do CEP dela.
List<OcrLine> _foto1Em(String bairro, String cep) =>
    _withCep(_replacing(_foto1(), 'Papicu', bairro), cep);

// A evidência do CEP: a tabela e a rua. As tabelas são TSV escrito em cada
// teste, no formato do asset, com CEPs fictícios e ruas inventadas — nas
// etiquetas do leitor 2, o CEP e a rua fictícios dos fixtures delas.

/// A leitura com a tabela [ceps], para um envio fictício.
LabelRead _readWith(
  List<OcrLine> lines,
  CepTable ceps, {
  List<Offset> qr = _foto1Qr,
  Rect? window,
}) => readLabel(
  shipmentId: _envio,
  qrCorners: qr,
  lines: lines,
  window: window,
  ceps: ceps,
);

/// A foto sem o rótulo "Endereço:" — a linha fica, na mesma caixa, só com o
/// que vinha depois dele. A impressão gasta levou a âncora, não a rua.
List<OcrLine> _withoutAnchorLabel(List<OcrLine> lines) => [
  for (final line in lines)
    line.text.startsWith('Endereço')
        ? OcrLine(
            line.text.replaceFirst(RegExp(r'^Endereço:\s*'), ''),
            line.box,
          )
        : line,
];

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

  group('as duas etiquetas do leitor 2', () {
    test('etiqueta 1: Rodolfo Teófilo, residencial, parada pelo CEP', () {
      final read = readLabel(
        shipmentId: _etiqueta1Envio,
        qrCorners: _etiqueta1Qr,
        lines: _etiqueta1(),
        window: Offset.zero & _etiqueta1Size,
      );

      expect(read.bairro, 'Rodolfo Teófilo');
      expect(read.otherCityBairro, isNull);
      expect(read.type, PackageType.residencial);
      expect(read.cep, _etiqueta1Cep);
      expect(read.houseNumber, '258');
      expect(read.stopKey, '$_etiqueta1Cep 258');
    });

    test('etiqueta 2: Henrique Jorge, com o "Hentque" que o OCR leu', () {
      final read = readLabel(
        shipmentId: _etiqueta2Envio,
        qrCorners: _etiqueta2Qr,
        lines: _etiqueta2(),
        window: Offset.zero & _etiqueta2Size,
      );

      expect(read.bairro, 'Henrique Jorge');
      expect(read.rawBairro, 'Hentque Jorge');
      expect(read.otherCityBairro, isNull);
      expect(read.cep, _etiqueta2Cep);
      expect(read.houseNumber, '552');
      expect(read.stopKey, '$_etiqueta2Cep 552');
      // Na leitura inteira o Vision não devolve a tarja: nulo, nunca palpite.
      expect(read.type, isNull);
    });

    test('etiqueta 2: a letra impressa sai na segunda olhada', () {
      final read = readLabel(
        shipmentId: _etiqueta2Envio,
        qrCorners: _etiqueta2Qr,
        lines: _etiqueta2(),
        window: Offset.zero & _etiqueta2Size,
      ).withType(letterIn(_etiqueta2Faixa));

      // Como na tela: a leitura inteira, e a letra do recorte por cima.
      expect(read.type, PackageType.residencial);
      expect(read.bairro, 'Henrique Jorge');
    });

    for (final (name, foto, size, qr, codigos, envio, bairro) in [
      (
        'etiqueta 1',
        _etiqueta1,
        _etiqueta1Size,
        _etiqueta1Qr,
        _etiqueta1Codigos,
        _etiqueta1Envio,
        'Rodolfo Teófilo',
      ),
      (
        'etiqueta 2',
        _etiqueta2,
        _etiqueta2Size,
        _etiqueta2Qr,
        _etiqueta2Codigos,
        _etiqueta2Envio,
        'Henrique Jorge',
      ),
    ]) {
      final soCodigos = [
        for (final code in codigos)
          if (code.kind == CodeKind.linear) code,
      ];

      test('$name: o QR e o código de cima dão o mesmo envio', () {
        final result = identityFrom(codigos, window: Offset.zero & size);

        final label = result.labels.single;
        expect(label.shipmentId, envio);
        expect(label.fromQr, isTrue);
        expect(label.qrCorners, qr);
        // O achado de 2026-11-18, agora num fixture: o código de cima é o id
        // do QR.
        expect(result.sameIdOnBoth, isTrue);
        expect(result.rejected, isNull);
      });

      test('$name: sem o QR, o código de cima dentro da mira conta', () {
        final result = identityFrom(soCodigos, window: Offset.zero & size);

        final label = result.labels.single;
        expect(label.shipmentId, envio);
        expect(label.fromQr, isFalse);
        expect(label.qrCorners, isEmpty);
        expect(result.rejected, isNull);

        // A mira só nos 60% de baixo, onde fica o QR: o código de cima fica
        // de fora. A chave da DANFE da etiqueta 1 fica dentro, e não conta
        // nem rejeita.
        final embaixo = Rect.fromLTRB(
          0,
          size.height * .4,
          size.width,
          size.height,
        );
        final fora = identityFrom(soCodigos, window: embaixo);
        expect(fora.labels, isEmpty);
        expect(fora.rejected, isNull);
      });

      test('$name: pelo código de cima, letra "?" e o bairro do texto', () {
        final label = identityFrom(
          soCodigos,
          window: Offset.zero & size,
        ).labels.single;
        final read = readLabel(
          shipmentId: label.shipmentId,
          qrCorners: label.qrCorners,
          lines: foto(),
          window: Offset.zero & size,
        );

        expect(read.type, isNull);
        expect(read.bairro, bairro);
      });
    }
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

  group('windowForRead — a mira só serve à etiqueta que está nela', () {
    test('QR com os quatro cantos dentro: a mira', () {
      final label = identityFrom([_qr(_envio)], window: _mira).labels.single;

      expect(windowForRead(label, _mira), _mira);
    });

    test('QR com um canto só fora: nenhuma mira', () {
      // O QR visto um pouco de lado, como a câmera vê: três cantos dentro, e
      // só o de baixo à direita passa da borda direita da mira (680).
      const corners = [
        Offset(465, 840),
        Offset(670, 840),
        Offset(690, 1060),
        Offset(465, 1060),
      ];
      expect(corners.where(_mira.contains), hasLength(3));

      final label = identityFrom([
        const ScannedCode(
          '{"id":"$_envio","t":"lm"}',
          CodeKind.qr,
          corners: corners,
        ),
      ], window: _mira).labels.single;

      expect(windowForRead(label, _mira), isNull);
    });

    test('QR inteiro fora: nenhuma mira', () {
      final label = identityFrom([
        _qr(_envio, box: const Rect.fromLTRB(465, 10, 670, 220)),
      ], window: _mira).labels.single;

      expect(windowForRead(label, _mira), isNull);
    });

    test('código de cima: a mira, porque ele só conta dentro dela', () {
      final label = identityFrom([
        _linear(_envio),
      ], window: _mira).labels.single;

      expect(label.fromQr, isFalse);
      expect(windowForRead(label, _mira), _mira);
    });

    test('sem mira, nenhuma — nem para o QR', () {
      final label = identityFrom([_qr(_envio)]).labels.single;

      expect(windowForRead(label, null), isNull);
    });

    test('o QR legível da vizinha, fora da mira, não leva o CEP da etiqueta '
        'gasta que está nela', () {
      // A etiqueta na mira perdeu o endereço e o QR; a de cima da pilha tem
      // o QR inteiro, no alto do quadro, fora da mira.
      const mira = Rect.fromLTRB(0, 300, 720, 1280);
      final lines = _withoutAddress(_withCep(_foto1(), _cep));
      final vizinha = identityFrom([
        _qr(_outroEnvio, box: const Rect.fromLTRB(465, 20, 670, 240)),
      ], window: mira).labels.single;

      LabelRead read(Rect? window) => readLabel(
        shipmentId: vizinha.shipmentId,
        qrCorners: vizinha.qrCorners,
        lines: lines,
        window: window,
      );

      expect(read(windowForRead(vizinha, mira)).cep, isNull);
      // Com a mira passada direto, o CEP da etiqueta gasta iria para o
      // pacote da vizinha.
      expect(read(mira).cep, _cep);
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

  // A 21: os nomes que o D5 trouxe para a lista, lidos na etiqueta.
  group('a lista do D5 na etiqueta', () {
    test('o apelido da cidade do CEP vem antes do exato de outra cidade', () {
      // "Parque Santa Maria" é exato em Maracanaú, mas em Fortaleza é o nome
      // que o CEP Aberto dá a CEPs de Santa Maria: o apelido daqui decide
      // antes de a regra de outra cidade parar o casamento.
      final fortaleza = matchBairroOrOtherCity(
        'Parque Santa Maria',
        city: RegionCity.fortaleza,
      );
      expect(fortaleza.name, 'Santa Maria');
      expect(fortaleza.otherCity, isNull);

      expect(
        matchBairro('Parque Santa Maria', city: RegionCity.maracanau),
        'Parque Santa Maria',
      );
    });

    test('"Parque Santa Maria" com CEP de Fortaleza é Santa Maria; com CEP '
        'de Maracanaú, o Parque Santa Maria de lá', () {
      final fortaleza = _readIn(_foto1Em('Parque Santa Maria', _cep));
      expect(fortaleza.bairro, 'Santa Maria');
      expect(fortaleza.rawBairro, 'Parque Santa Maria');
      expect(fortaleza.otherCityBairro, isNull);

      final maracanau = _readIn(_foto1Em('Parque Santa Maria', _cepMaracanau));
      expect(maracanau.bairro, 'Parque Santa Maria');
      expect(maracanau.otherCityBairro, isNull);
    });

    test('"Parque Santa Maria" na etiqueta e na tabela, em Fortaleza: os '
        'dois lados dizem Santa Maria', () {
      // Sem o apelido, a etiqueta parava em "cidade não bate" e a tabela
      // ficava sem bairro.
      final read = _readWith(
        _foto1Em('Parque Santa Maria', _cep),
        CepTable.parse('$_cep\tFortaleza\tParque Santa Maria\tRua Exemplo'),
      );

      expect(read.bairro, 'Santa Maria');
      expect(read.cepBairro, 'Santa Maria');
      expect(read.bairroSource, BairroSource.both);
    });

    test('os nomes que a etiqueta imprime casam na cidade deles', () {
      for (final (lido, cep, cidade) in [
        ('Carrapicho', _cepCaucaia, RegionCity.caucaia),
        ('Santa Edwiges', _cepCaucaia, RegionCity.caucaia),
        ('Santo Sátiro', _cepMaracanau, RegionCity.maracanau),
        ('Pajuçara Park', _cepMaracanau, RegionCity.maracanau),
        ('Parque Tropical', _cepMaracanau, RegionCity.maracanau),
        ('Senador José Afonso Sancho', _cepMaracanau, RegionCity.maracanau),
      ]) {
        expect(matchBairro(lido, city: cidade), lido, reason: lido);
        // Sem o CEP, o casamento de sempre, sobre a lista inteira.
        expect(matchBairro(lido), lido, reason: lido);

        final read = _readIn(_foto1Em(lido, cep));
        expect(read.bairro, lido, reason: lido);
        expect(read.otherCityBairro, isNull, reason: lido);

        // Com CEP de Fortaleza, o nome é de outra cidade: nenhum bairro.
        final fortaleza = _readIn(_foto1Em(lido, _cep));
        expect(fortaleza.bairro, isNull, reason: lido);
        expect(fortaleza.otherCityBairro, lido, reason: lido);
      }
    });
  });

  // A 21b: Itaitinga, a quarta cidade.
  group('Itaitinga na etiqueta', () {
    test('"Ancuri": o de Fortaleza com CEP de Fortaleza, o de Itaitinga com '
        'CEP de lá', () {
      final fortaleza = _readIn(_foto1Em('Ancuri', _cep));
      expect(fortaleza.bairro, 'Ancuri');
      expect(fortaleza.otherCityBairro, isNull);

      final itaitinga = _readIn(_foto1Em('Ancuri', _cepItaitinga));
      expect(itaitinga.bairro, 'Ancuri - Itaitinga');
      expect(itaitinga.rawBairro, 'Ancuri');
      expect(itaitinga.otherCityBairro, isNull);
      expect(itaitinga.stopKey, '$_cepItaitinga 575');
    });

    test('"Centro" com CEP de Itaitinga → "Centro - Itaitinga"', () {
      expect(
        _readIn(_foto1Em('Centro', _cepItaitinga)).bairro,
        'Centro - Itaitinga',
      );
    });

    test('com CEP de Itaitinga, só a lista de Itaitinga', () {
      // Antes, um CEP de Itaitinga não tinha cidade e casava com a lista
      // inteira: o "Papicu" lido era o de Fortaleza, sem marca.
      final read = _readIn(_foto1Em('Papicu', _cepItaitinga));

      expect(read.bairro, isNull);
      expect(read.otherCityBairro, 'Papicu');
    });

    test('o CEP geral 61880-000 cobre a cidade: parada própria', () {
      final read = _readIn(_foto1Em('Gereraú', _cepGeralItaitinga));

      expect(read.bairro, 'Gereraú');
      expect(read.cep, _cepGeralItaitinga);
      expect(read.houseNumber, '575');
      // Quase toda Itaitinga é esse CEP: o mesmo número em ruas diferentes
      // contaria menos paradas.
      expect(read.stopKey, isNull);
    });

    test('o CEP geral com a tabela: a linha sem logradouro, parada própria', () {
      final read = _readWith(
        _foto1Em('Gereraú', _cepGeralItaitinga),
        CepTable.parse('$_cepGeralItaitinga\tItaitinga\t\t'),
      );

      expect(read.bairro, 'Gereraú');
      expect(read.houseNumber, '575');
      expect(read.stopKey, isNull);
    });

    test('sem CEP, e com o CEP das três de antes, nada muda', () {
      // Itaitinga é a última de RegionCity. Sem CEP, o nome que ela divide
      // com outra cidade casa com o que já casava — o dela leva o sufixo —, e
      // o "de outra cidade" das três de antes aponta o mesmo nome de antes.
      final semCep = _readIn([
        for (final line in _foto1Em('Boa Esperança', _cep))
          if (!_isCepLine(line)) line,
      ]);
      expect(semCep.bairro, 'Boa Esperança');
      expect(semCep.otherCityBairro, isNull);
      expect(matchBairro('Ancuri'), 'Ancuri');
      expect(matchBairro('Pedras'), 'Pedras');

      for (final (lido, cidade) in [
        ('Boa Esperança', RegionCity.fortaleza),
        ('Boa Esperança', RegionCity.caucaia),
        ('Ancuri', RegionCity.caucaia),
        ('Ancuri', RegionCity.maracanau),
        ('Pedras', RegionCity.maracanau),
      ]) {
        expect(
          matchBairroOrOtherCity(lido, city: cidade),
          (name: null, otherCity: lido),
          reason: '$lido, ${cidade.label}',
        );
      }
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

  // A tabela da seção 1 de docs/specs/leitor-de-pacotes-2.md, linha por
  // linha. Só nomes da lista: nenhum CEP, rua ou envio de etiqueta.
  group('decideBairro — a tabela da seção 1', () {
    test('X lido e X pelo CEP: confirmado pelos dois lados', () {
      final decision = decideBairro(
        labelBairro: 'Henrique Jorge',
        rawLabel: 'Henrique Jorge',
        cepBairro: 'Henrique Jorge',
      );

      expect(decision.bairro, 'Henrique Jorge');
      expect(decision.source, BairroSource.both);
      expect(decision.candidates, isEmpty);
    });

    test('X lido e nenhum pelo CEP: como hoje, lido na etiqueta', () {
      final decision = decideBairro(
        labelBairro: 'Henrique Jorge',
        rawLabel: 'Henrique Jorge',
      );

      expect(decision.bairro, 'Henrique Jorge');
      expect(decision.source, BairroSource.label);
      expect(decision.candidates, isEmpty);
    });

    test(
      'nenhum lido e Y pelo CEP, com a rua no texto: confirmado pela rua',
      () {
        final decision = decideBairro(
          cepBairro: 'Rodolfo Teófilo',
          streetConfirmed: true,
        );

        expect(decision.bairro, 'Rodolfo Teófilo');
        expect(decision.source, BairroSource.cepStreet);
        expect(decision.candidates, isEmpty);
      },
    );

    test(
      'nenhum lido e Y pelo CEP, sem a rua para conferir: entra marcado',
      () {
        final decision = decideBairro(cepBairro: 'Rodolfo Teófilo');

        expect(decision.bairro, 'Rodolfo Teófilo');
        expect(decision.source, BairroSource.cepOnly);
        expect(decision.candidates, isEmpty);
      },
    );

    test('X lido e Y ≠ X pelo CEP: nenhum automático, nem com a rua', () {
      // O CEP de Henrique Jorge com um dígito trocado é um CEP de Pici: o
      // CEP falha para o lado que engana, e nunca vence o nome lido.
      for (final street in [false, true]) {
        final decision = decideBairro(
          labelBairro: 'Henrique Jorge',
          rawLabel: 'Hentque Jorge',
          cepBairro: 'Pici',
          streetConfirmed: street,
        );

        expect(decision.bairro, isNull);
        expect(decision.source, BairroSource.conflict);
        expect(decision.candidates, ['Henrique Jorge', 'Pici']);
      }
    });

    test('nada lido e nada pelo CEP: nenhum, sem origem', () {
      final decision = decideBairro(rawLabel: 'Bairro Inventado');

      expect(decision.bairro, isNull);
      expect(decision.source, isNull);
      expect(decision.candidates, isEmpty);
    });

    test('o nome antigo: lido sem casar e diferente do CEP, no máximo '
        'sem confirmação — mesmo com a rua', () {
      // A tabela parou antes da redivisão de Maracanaú: a etiqueta diz um
      // nome que a lista ainda não tem, e o CEP diz o antigo. A rua protege
      // de dígito errado, não de tabela velha.
      for (final street in [false, true]) {
        final decision = decideBairro(
          rawLabel: 'Santo Sátiro',
          cepBairro: 'Acaracuzinho',
          streetConfirmed: street,
        );

        expect(decision.bairro, 'Acaracuzinho');
        expect(decision.source, BairroSource.cepOnly);
        expect(decision.candidates, isEmpty);
      }
    });

    test('o nome antigo não vale para o mesmo nome escrito de outro jeito', () {
      // "Ellery" sem cidade não casa (apelido só com o CEP), e "Centro" pode
      // ter vindo sem o sufixo da cidade: os dois são o nome do CEP.
      expect(
        decideBairro(
          rawLabel: 'Ellery',
          cepBairro: 'Vila Ellery',
          streetConfirmed: true,
        ).source,
        BairroSource.cepStreet,
      );
      expect(
        decideBairro(
          rawLabel: 'CENTRO',
          cepBairro: 'Centro - Caucaia',
          streetConfirmed: true,
        ).source,
        BairroSource.cepStreet,
      );
    });

    test('nome de outra cidade com CEP: conflito entre os dois', () {
      for (final street in [false, true]) {
        final decision = decideBairro(
          rawLabel: 'Cocó',
          otherCityBairro: 'Cocó',
          cepBairro: 'Toco',
          streetConfirmed: street,
        );

        expect(decision.bairro, isNull);
        expect(decision.source, BairroSource.conflict);
        expect(decision.candidates, ['Cocó', 'Toco']);
      }
    });

    test('nome de outra cidade sem CEP: nenhum — "cidade não bate" é da '
        'sessão', () {
      final decision = decideBairro(rawLabel: 'Cocó', otherCityBairro: 'Cocó');

      expect(decision.bairro, isNull);
      expect(decision.source, isNull);
      expect(decision.candidates, isEmpty);
    });

    test('nome de outra cidade igual ao do CEP: nenhum, nunca um conflito '
        '"X ou X?"', () {
      // Só a sessão junta os dois: um quadro leu "Cocó" com um CEP de
      // Caucaia fora da tabela, outro leu o CEP de Fortaleza que a tabela dá
      // como Cocó. O CEP não discorda do nome, então não há conflito com
      // ele; a cidade que não bate continua, e nada se grava sozinho.
      for (final street in [false, true]) {
        final decision = decideBairro(
          labelBairro: 'Cocó',
          rawLabel: 'Cocó',
          otherCityBairro: 'Cocó',
          cepBairro: 'Cocó',
          streetConfirmed: street,
        );

        expect(decision.bairro, isNull);
        expect(decision.source, isNull);
        expect(decision.candidates, isEmpty);
      }
    });

    test('nome de outra cidade vence o mesmo nome lido sem cidade', () {
      final decision = decideBairro(
        labelBairro: 'Cocó',
        rawLabel: 'Cocó',
        otherCityBairro: 'Cocó',
      );

      expect(decision.bairro, isNull);
      expect(decision.source, isNull);
    });
  });

  group('LabelRead — a origem e o lado do CEP', () {
    test('com bairro e sem origem, conta como lida na etiqueta', () {
      expect(
        const LabelRead(shipmentId: _envio, bairro: 'Papicu').bairroSource,
        BairroSource.label,
      );
      expect(_read(_foto1()).bairroSource, BairroSource.label);
    });

    test('sem bairro e sem origem, nenhuma origem — e o lado do CEP vazio', () {
      const read = LabelRead(shipmentId: _envio, rawBairro: 'Fora da Lista');

      expect(read.bairroSource, isNull);
      expect(read.cepBairro, isNull);
      expect(read.street, isNull);
      expect(read.streetConfirmed, isFalse);
    });

    test('a origem dada vence a derivada', () {
      const read = LabelRead(
        shipmentId: _envio,
        bairro: 'Papicu',
        cepBairro: 'Papicu',
        bairroSource: BairroSource.both,
      );

      expect(read.bairroSource, BairroSource.both);
    });

    test('withType não apaga nenhum campo novo', () {
      const read = LabelRead(
        shipmentId: _envio,
        rawBairro: 'Cocó',
        otherCityBairro: 'Cocó',
        cep: _cepCaucaia,
        houseNumber: '575',
        stopKey: '$_cepCaucaia 575',
        cepBairro: 'Toco',
        street: 'Rua Inventada Qualquer',
        streetConfirmed: true,
        bairroSource: BairroSource.conflict,
      );

      final typed = read.withType(PackageType.agencia);

      expect(typed.type, PackageType.agencia);
      expect(typed.shipmentId, _envio);
      expect(typed.bairro, isNull);
      expect(typed.rawBairro, 'Cocó');
      expect(typed.otherCityBairro, 'Cocó');
      expect(typed.cep, _cepCaucaia);
      expect(typed.houseNumber, '575');
      expect(typed.stopKey, '$_cepCaucaia 575');
      expect(typed.cepBairro, 'Toco');
      expect(typed.street, 'Rua Inventada Qualquer');
      expect(typed.streetConfirmed, isTrue);
      expect(typed.bairroSource, BairroSource.conflict);
    });
  });

  // docs/specs/leitor-de-pacotes-2.md, tarefa 19. O CEP das fotos antigas é
  // trocado por [_cep] antes de qualquer conta; as etiquetas do leitor 2 já
  // têm CEP e rua fictícios.
  group('a evidência do CEP — a tabela e a rua', () {
    final fotos = [
      (
        'foto 1',
        () => _withCep(_foto1(), _cep),
        _foto1Size,
        _foto1Qr,
        _cep,
        'Papicu',
        'Rua Inventada Qualquer',
      ),
      (
        'foto 2',
        () => _withCep(_foto2(), _cep),
        _foto2Size,
        _foto2Qr,
        _cep,
        'Meireles',
        'Rua Inventada Qualquer',
      ),
      (
        'etiqueta 1',
        _etiqueta1,
        _etiqueta1Size,
        _etiqueta1Qr,
        _etiqueta1Cep,
        'Rodolfo Teófilo',
        'Rua Dom Exemplo da Mata',
      ),
      (
        'etiqueta 2',
        _etiqueta2,
        _etiqueta2Size,
        _etiqueta2Qr,
        _etiqueta2Cep,
        'Henrique Jorge',
        'Rua Modelo Ensaio',
      ),
    ];

    for (final (name, foto, size, qr, cep, bairro, rua) in fotos) {
      final tabela = CepTable.parse('$cep\tFortaleza\t$bairro\t$rua');
      final mira = Offset.zero & size;

      test('critério 1: $name sem as linhas do endereço, com a do CEP e a '
          'mira — $bairro pelo CEP, sem confirmação', () {
        final read = _readWith(
          _withoutAddress(foto()),
          tabela,
          qr: qr,
          window: mira,
        );

        // O texto não disse bairro nenhum: ele sai da tabela, marcado.
        expect(read.bairro, isNull);
        expect(read.cep, cep);
        expect(read.cepBairro, bairro);
        expect(read.street, rua);
        expect(read.streetConfirmed, isFalse);
        expect(read.bairroSource, BairroSource.cepOnly);
        expect(PackageEntry.fromRead(read).bairro, bairro);
      });

      test('critério 1: $name com o endereço inteiro — os dois lados', () {
        final read = _readWith(foto(), tabela, qr: qr, window: mira);

        expect(read.bairro, bairro);
        expect(read.cepBairro, bairro);
        expect(read.bairroSource, BairroSource.both);
        expect(PackageEntry.fromRead(read).bairro, bairro);
      });
    }

    for (final (name, foto, size, qr, cep, bairro, rua) in fotos.where(
      (foto) => foto.$1.startsWith('etiqueta'),
    )) {
      test('$name sem o rótulo "Endereço:", com a rua fictícia dela na '
          'tabela: confirmado pela rua', () {
        final read = _readWith(
          _withoutAnchorLabel(foto()),
          CepTable.parse('$cep\tFortaleza\t$bairro\t$rua'),
          qr: qr,
          window: Offset.zero & size,
        );

        // Sem a âncora não há endereço, e o texto não diz bairro; a rua do
        // CEP está nas linhas logo acima da linha do CEP.
        expect(read.bairro, isNull);
        expect(read.rawBairro, isNull);
        expect(read.cep, cep);
        expect(read.streetConfirmed, isTrue);
        expect(read.bairroSource, BairroSource.cepStreet);
        expect(PackageEntry.fromRead(read).bairro, bairro);
      });
    }

    test('o dígito errado: "Henrique Jorge" lido com o CEP vizinho, que a '
        'tabela dá como Pici, é conflito', () {
      // Duas linhas feitas à mão, soltas de qualquer etiqueta: o CEP n e o
      // n + 10, que é o n com um dígito lido errado.
      final tabela = CepTable.parse(
        '60999040\tFortaleza\tHenrique Jorge\tRua Alfa Beta\n'
        '60999050\tFortaleza\tPici\tRua Gama Delta\n',
      );

      final certo = _readWith(_foto1Em('Henrique Jorge', '60999040'), tabela);
      expect(certo.bairroSource, BairroSource.both);

      final vizinho = _readWith(_foto1Em('Henrique Jorge', '60999050'), tabela);
      expect(vizinho.bairro, 'Henrique Jorge');
      expect(vizinho.cepBairro, 'Pici');
      expect(vizinho.bairroSource, BairroSource.conflict);

      final entry = PackageEntry.fromRead(vizinho);
      expect(entry.bairro, isNull);
      expect(entry.candidates, ['Henrique Jorge', 'Pici']);
    });

    test('foto 1 sem o endereço, contra "Rua Ceará" e "Rua Paula Ney": sem '
        'confirmação, nunca pela rua', () {
      // As duas caem pela regra das duas palavras: "Ceará" é do molde da
      // etiqueta, e "Ney" tem três letras.
      final lines = _withoutAddress(_withCep(_foto1(), _cep));

      for (final rua in ['Rua Ceará', 'Rua Paula Ney']) {
        final read = _readWith(
          lines,
          CepTable.parse('$_cep\tFortaleza\tPapicu\t$rua'),
          window: Offset.zero & _foto1Size,
        );

        expect(read.cepBairro, 'Papicu', reason: rua);
        expect(read.streetConfirmed, isFalse, reason: rua);
        expect(read.bairroSource, BairroSource.cepOnly, reason: rua);
      }
    });

    test('foto 1 sem o endereço: duas palavras do sobrenome do destinatário, '
        'dentro da mira e fora do bloco, não confirmam', () {
      final foto = _foto1();
      // As duas linhas logo acima do rótulo são o nome do destinatário, que
      // quebrou em duas. As palavras vêm do fixture e não são escritas aqui;
      // o primeiro nome e o apelido entre parênteses ficam de fora.
      final rotulo = foto.indexWhere(
        (line) => line.text.startsWith('Endereço'),
      );
      final nome = [
        for (final line in foto.sublist(rotulo - 2, rotulo))
          ...line.text.split(' '),
      ];
      final sobrenome = [
        for (final word in nome.skip(1))
          if (RegExp(r'^[a-z]{4,}$').hasMatch(normalizeKey(word))) word,
      ];
      expect(sobrenome.length, greaterThanOrEqualTo(2));
      final [a, b] = sobrenome.sublist(sobrenome.length - 2);

      final tabela = CepTable.parse('$_cep\tFortaleza\tPapicu\tRua $a $b');
      final mira = Offset.zero & _foto1Size;
      final lines = _withoutAddress(_withCep(foto, _cep));

      // As duas estão no quadro, dentro da mira: ler o quadro inteiro
      // confirmaria o CEP pelo nome de quem recebe.
      final naMira = [
        for (final line in lines)
          if (mira.contains(line.box.center)) normalizeKey(line.text),
      ].join(' ');
      expect(naMira, contains(normalizeKey(a)));
      expect(naMira, contains(normalizeKey(b)));

      // Sem as linhas do endereço, a linha do nome fica a ~3 alturas de
      // linha do CEP: não é contígua, e não é o bloco.
      final read = _readWith(lines, tabela, window: mira);
      expect(read.streetConfirmed, isFalse);
      expect(read.bairroSource, BairroSource.cepOnly);

      // As mesmas palavras numa linha colada acima do CEP confirmam: é a
      // geometria do bloco que barra o nome, não a regra das palavras.
      final l = _on(_foto1Size);
      final colada = _readWith(
        [...lines, l('$a $b', .70, .09, .40, .02)],
        tabela,
        window: mira,
      );
      expect(colada.bairroSource, BairroSource.cepStreet);
    });

    test('a rua de uma vizinha fora da mira não confirma', () {
      final l = _on(_foto1Size);
      // A etiqueta na mira perdeu o endereço. Colada acima da linha do CEP,
      // alinhada e fora da mira, a última linha da etiqueta de cima da
      // pilha, com a rua que a tabela dá para o CEP lido.
      final lines = [
        l('Rua Alfa Beta 120, Centro', .70, .09, .45, .02),
        ..._withoutAddress(_withCep(_foto1(), _cep)),
      ];
      final tabela = CepTable.parse('$_cep\tFortaleza\tPapicu\tRua Alfa Beta');

      // A mira começa logo acima da linha do CEP (0,73).
      final read = _readWith(
        lines,
        tabela,
        window: const Rect.fromLTRB(0, .725 * 1280, 720, 1280),
      );
      expect(read.cep, _cep);
      expect(read.streetConfirmed, isFalse);
      expect(read.bairroSource, BairroSource.cepOnly);

      // Quadro inteiro: a rua confirma, e o "Centro" depois da vírgula marca.
      final inteiro = _readWith(
        lines,
        tabela,
        window: Offset.zero & _foto1Size,
      );
      expect(inteiro.streetConfirmed, isTrue);
      expect(inteiro.bairroSource, BairroSource.cepOnly);
    });

    test('com a âncora, só as linhas do endereço contam, e só dentro da '
        'mira', () {
      final l = _on(_foto1Size);
      // Um endereço inventado de uma linha só, sem vírgula nem bairro: o
      // texto não diz bairro nenhum, e é a rua que decide a marca.
      List<OcrLine> comRua(String endereco) => [
        for (final line in _withCep(_foto1(), _cep))
          if (line.text.startsWith('Endereço'))
            OcrLine(endereco, line.box)
          else if (line.text != 'Papicu')
            line,
      ];
      final tabela = CepTable.parse('$_cep\tFortaleza\tPapicu\tRua Alfa Beta');

      final read = _readWith(comRua('Endereço: Rua Alfa Beta 100'), tabela);
      expect(read.bairro, isNull);
      expect(read.rawBairro, isNull);
      expect(read.cep, _cep);
      expect(read.bairroSource, BairroSource.cepStreet);

      // A mira que deixa a linha do endereço de fora: a rua não conta.
      final foraDaMira = _readWith(
        comRua('Endereço: Rua Alfa Beta 100'),
        tabela,
        window: const Rect.fromLTRB(0, .72 * 1280, 720, 1280),
      );
      expect(foraDaMira.cep, _cep);
      expect(foraDaMira.bairroSource, BairroSource.cepOnly);

      // A rua numa linha acima do rótulo, fora do bloco, não conta.
      final acima = _readWith([
        ...comRua('Endereço: Rua Gama Delta 100'),
        l('Alfa Beta Inventada', .58, .10, .30, .02),
      ], tabela);
      expect(acima.bairroSource, BairroSource.cepOnly);
    });

    test('a rua confirma com duas palavras distintas dela, de 4 letras ou '
        'mais, fora do molde, do tipo e do título', () {
      // Um quadro feito à mão, sem a âncora: uma linha colada acima do CEP
      // com todas as palavras que as ruas abaixo procuram. Só a regra das
      // palavras decide.
      final l = _on(_foto1Size);
      final quadro = [
        l(
          'Rua Paula Ney Ceará Fortaleza Senador Pompeu Doutor Alfa Beta 100',
          .70,
          .09,
          .80,
          .02,
        ),
        l('CEP: $_cep', .73, .09, .21, .02),
      ];
      BairroSource? origem(String rua) => _readWith(
        quadro,
        CepTable.parse('$_cep\tFortaleza\tBenfica\t$rua'),
        window: Offset.zero & _foto1Size,
      ).bairroSource;

      expect(origem('Rua Alfa Beta'), BairroSource.cepStreet);
      // O tipo e o título não contam, nem atrapalham.
      expect(origem('Travessa Doutor Alfa Beta'), BairroSource.cepStreet);

      // Uma palavra só que conta nunca confirma.
      expect(origem('Rua Paula Ney'), BairroSource.cepOnly);
      expect(origem('Rua Senador Pompeu'), BairroSource.cepOnly);
      expect(origem('Rua Alfa Alfa'), BairroSource.cepOnly);
      // Duas que contam, mas só uma no bloco.
      expect(origem('Rua Alfa Gama'), BairroSource.cepOnly);
      // Nenhuma que conta: o molde da etiqueta, o tipo e o título.
      expect(origem('Rua Ceará'), BairroSource.cepOnly);
      expect(origem('Avenida Fortaleza Ceará'), BairroSource.cepOnly);
      expect(origem('Rua Doutor Senador'), BairroSource.cepOnly);
    });

    test('o nome de Itaitinga é do molde, como o das outras três cidades', () {
      // A 21b: a etiqueta de Itaitinga imprime a cidade perto do endereço,
      // e "Itaitinga" mais uma palavra da rua não pode virar duas.
      final l = _on(_foto1Size);
      final quadro = [
        l('Rua Alfa Itaitinga Caucaia 100', .70, .09, .80, .02),
        l('CEP: $_cep', .73, .09, .21, .02),
      ];
      BairroSource? origem(String rua) => _readWith(
        quadro,
        CepTable.parse('$_cep\tFortaleza\tBenfica\t$rua'),
        window: Offset.zero & _foto1Size,
      ).bairroSource;

      expect(origem('Rua Alfa Itaitinga'), BairroSource.cepOnly);
      expect(origem('Rua Alfa Caucaia'), BairroSource.cepOnly);
    });

    test('sem a âncora, o bloco é o das linhas logo acima do CEP: '
        'alinhadas, contíguas e no máximo três', () {
      final l = _on(_foto1Size);
      final tabela = CepTable.parse('$_cep\tFortaleza\tBenfica\tRua Alfa Beta');
      final cep = l('CEP: $_cep', .73, .09, .21, .02);
      BairroSource? origem(List<OcrLine> acima) => _readWith(
        [...acima, cep],
        tabela,
        window: Offset.zero & _foto1Size,
      ).bairroSource;

      // Colada acima do CEP e alinhada com ele.
      expect(
        origem([l('Rua Alfa Beta 100', .70, .09, .40, .02)]),
        BairroSource.cepStreet,
      );
      // Em outra coluna: pulada.
      expect(
        origem([l('Rua Alfa Beta 100', .70, .50, .40, .02)]),
        BairroSource.cepOnly,
      );
      // A três alturas de linha: não é contígua.
      expect(
        origem([l('Rua Alfa Beta 100', .65, .09, .40, .02)]),
        BairroSource.cepOnly,
      );

      // Quatro linhas coladas, a rua numa delas: a terceira acima do CEP
      // ainda é o bloco, a quarta já não.
      List<OcrLine> pilha(int rua) => [
        for (var i = 0; i < 4; i++)
          l(
            i == rua ? 'Rua Alfa Beta 100' : 'Linha Qualquer $i',
            .70 - .025 * i,
            .09,
            .40,
            .02,
          ),
      ];
      expect(origem(pilha(2)), BairroSource.cepStreet);
      expect(origem(pilha(3)), BairroSource.cepOnly);
    });

    test('um CEP de logradouro vazio na tabela vira parada própria', () {
      final lines = _withCep(_foto1(), _cep);

      final semRua = _readWith(
        lines,
        CepTable.parse('$_cep\tFortaleza\tPapicu\t'),
      );
      expect(semRua.cep, _cep);
      expect(semRua.houseNumber, isNotNull);
      expect(semRua.street, isNull);
      // O CEP cobre a localidade inteira: CEP + número juntaria ruas
      // diferentes numa parada só.
      expect(semRua.stopKey, isNull);

      // Com a rua, o CEP e o número fazem a parada, como sem a tabela.
      final comRua = _readWith(
        lines,
        CepTable.parse('$_cep\tFortaleza\tPapicu\tRua Inventada Qualquer'),
      );
      expect(comRua.stopKey, isNotNull);
      expect(comRua.stopKey, _readIn(lines).stopKey);

      // A tabela decide antes da faixa: um CEP de distrito que ela dá com
      // rua faz parada, e sem ela, pela faixa, não faz.
      final distrito = _foto1Em('Cumbuco', _cepDistrito);
      expect(_readIn(distrito).stopKey, isNull);
      expect(
        _readWith(
          distrito,
          CepTable.parse(
            '$_cepDistrito\tCaucaia\tCumbuco\tRua Inventada Qualquer',
          ),
        ).stopKey,
        isNotNull,
      );
    });

    test('com ceps nulo, ou com um CEP fora da tabela, todos os fixtures '
        'saem como antes', () {
      final semEles = CepTable.parse(
        '60999099\tFortaleza\tPapicu\tRua Inventada Qualquer',
      );

      for (final (name, foto, size, qr) in [
        ('foto 1', _foto1, _foto1Size, _foto1Qr),
        ('foto 2', _foto2, _foto2Size, _foto2Qr),
        ('foto A', _fotoA, _fotoASize, _fotoAQr),
        ('etiqueta 1', _etiqueta1, _etiqueta1Size, _etiqueta1Qr),
        ('etiqueta 2', _etiqueta2, _etiqueta2Size, _etiqueta2Qr),
      ]) {
        for (final lines in [foto(), _withoutAddress(foto())]) {
          for (final window in [null, Offset.zero & size]) {
            LabelRead read([CepTable? ceps]) => readLabel(
              shipmentId: _envio,
              qrCorners: qr,
              lines: lines,
              window: window,
              ceps: ceps,
            );
            final antes = read();

            for (final ceps in [null, semEles]) {
              final depois = read(ceps);
              expect(
                (
                  depois.bairro,
                  depois.rawBairro,
                  depois.otherCityBairro,
                  depois.type,
                  depois.cep,
                  depois.houseNumber,
                  depois.stopKey,
                  depois.bairroSource,
                ),
                (
                  antes.bairro,
                  antes.rawBairro,
                  antes.otherCityBairro,
                  antes.type,
                  antes.cep,
                  antes.houseNumber,
                  antes.stopKey,
                  antes.bairroSource,
                ),
                reason: name,
              );
              expect(depois.cepBairro, isNull, reason: name);
              expect(depois.street, isNull, reason: name);
              expect(depois.streetConfirmed, isFalse, reason: name);
              // `antes` também passa por readLabel, então a comparação acima
              // não pega uma origem nova sem a tabela. A da 7 era o padrão
              // de LabelRead: a etiqueta quando ela disse um bairro, senão
              // nenhuma.
              expect(
                depois.bairroSource,
                depois.bairro == null ? isNull : BairroSource.label,
                reason: name,
              );
            }
          }
        }
      }
    });
  });

  // docs/specs/leitor-de-pacotes-2.md, tarefa 19b. Quadros feitos à mão no
  // leiaute da foto 1, sem a âncora: uma rua inventada, o bairro sozinho na
  // linha de baixo e o CEP fictício. A rua confirma em todos; é o bairro
  // impresso que decide a marca.
  group('o bairro impresso sem a âncora', () {
    final l = _on(_foto1Size);
    final mira = Offset.zero & _foto1Size;

    /// Sem "Endereço:": a rua, [bairro] sozinho logo abaixo dela e colado
    /// acima do CEP, e o CEP.
    List<OcrLine> semAncora(String bairro, {String cep = _cep}) => [
      l('Rua Alfa Beta 100,', .67, .10, .48, .03),
      l(bairro, .69, .10, .08, .02),
      l('CEP: $cep', .73, .09, .21, .02),
    ];

    CepTable tabela(
      String bairro, {
      String cep = _cep,
      String cidade = 'Fortaleza',
      String rua = 'Rua Alfa Beta',
    }) => CepTable.parse('$cep\t$cidade\t$bairro\t$rua');

    test('"Papicu" impresso acima do CEP e a tabela diz Aldeota, com a rua '
        'confirmada: no máximo sem confirmação', () {
      final read = _readWith(
        semAncora('Papicu'),
        tabela('Aldeota'),
        window: mira,
      );

      // Sem a âncora, o texto não dá bairro: o impresso só marca. Nem é o
      // nome lido, que seria um conflito.
      expect(read.bairro, isNull);
      expect(read.rawBairro, isNull);
      expect(read.printedBairro, 'Papicu');
      expect(read.cepBairro, 'Aldeota');
      expect(read.streetConfirmed, isTrue);
      expect(read.bairroSource, BairroSource.cepOnly);

      final entry = PackageEntry.fromRead(read);
      expect(entry.bairro, 'Aldeota');
      expect(entry.bairroSource, BairroSource.cepOnly);
      // O quadro feito à mão não tem a tarja: o "?" vem junto.
      expect(entry.checkReasons, contains(CheckReason.cepSemConfirmacao));
    });

    test('o bairro impresso igual ao da tabela: confirmado pela rua', () {
      final read = _readWith(
        semAncora('Papicu'),
        tabela('Papicu'),
        window: mira,
      );

      expect(read.printedBairro, 'Papicu');
      expect(read.bairroSource, BairroSource.cepStreet);
      expect(PackageEntry.fromRead(read).bairroSource, BairroSource.cepStreet);
    });

    test('a rua com nome de bairro não confirma um CEP lido errado', () {
      // A etiqueta diz Papicu, e o CEP saiu com um dígito errado: o vizinho
      // é de Aldeota, numa rua que leva o nome do bairro impresso. As duas
      // palavras dela estão no bloco, e a rua sozinha confirmaria o CEP
      // errado.
      final lines = semAncora('Papicu', cep: _cepVizinha);
      final vizinho = tabela(
        'Aldeota',
        cep: _cepVizinha,
        rua: 'Rua Papicu Alfa',
      );
      expect(streetSeen('Rua Papicu Alfa', lines, window: mira), isTrue);

      final read = _readWith(lines, vizinho, window: mira);
      expect(read.cep, _cepVizinha);
      expect(read.streetConfirmed, isTrue);
      expect(read.printedBairro, 'Papicu');
      expect(read.bairroSource, BairroSource.cepOnly);
    });

    test('um nome parecido, o único da cidade na tolerância, também marca', () {
      final read = _readWith(
        semAncora('Papicv'),
        tabela('Aldeota'),
        window: mira,
      );

      expect(read.printedBairro, 'Papicu');
      expect(read.bairroSource, BairroSource.cepOnly);
    });

    test('o apelido dos Correios conta como o nome', () {
      expect(
        _readWith(
          semAncora('Ellery'),
          tabela('Vila Ellery'),
          window: mira,
        ).bairroSource,
        BairroSource.cepStreet,
      );

      final outro = _readWith(
        semAncora('Ellery'),
        tabela('Aldeota'),
        window: mira,
      );
      expect(outro.printedBairro, 'Vila Ellery');
      expect(outro.bairroSource, BairroSource.cepOnly);
    });

    test('na lista da cidade do CEP: "Centro" com CEP de Caucaia', () {
      String? origem(String bairro) => _readWith(
        semAncora('Centro', cep: _cepCaucaia),
        tabela(bairro, cep: _cepCaucaia, cidade: 'Caucaia'),
        window: mira,
      ).bairroSource?.name;

      expect(origem('Centro'), BairroSource.cepStreet.name);
      expect(origem('Icaraí'), BairroSource.cepOnly.name);
    });

    test('só as linhas que streetSeen lê: em outra coluna, longe do CEP ou '
        'fora da mira, o impresso não marca', () {
      // A rua colada acima do CEP, sozinha no bloco.
      final rua = l('Rua Alfa Beta 100,', .70, .10, .40, .02);
      final cep = l('CEP: $_cep', .73, .09, .21, .02);
      LabelRead read(List<OcrLine> lines, {Rect? window}) =>
          _readWith(lines, tabela('Aldeota'), window: window ?? mira);

      // Em outra coluna, logo acima da rua.
      final coluna = read([l('Papicu', .67, .50, .08, .02), rua, cep]);
      expect(coluna.printedBairro, isNull);
      expect(coluna.bairroSource, BairroSource.cepStreet);

      // Alinhada, mas acima de um vão: fora do bloco.
      final longe = read([l('Papicu', .60, .10, .08, .02), rua, cep]);
      expect(longe.printedBairro, isNull);
      expect(longe.bairroSource, BairroSource.cepStreet);

      // No bloco, com o centro fora da mira, que deixa a rua e o CEP dentro.
      final foraDaMira = read(
        semAncora('Papicu'),
        window: const Rect.fromLTRB(120, 0, 720, 1280),
      );
      expect(foraDaMira.cep, _cep);
      expect(foraDaMira.streetConfirmed, isTrue);
      expect(foraDaMira.printedBairro, isNull);
      expect(foraDaMira.bairroSource, BairroSource.cepStreet);
    });

    test('com a âncora, o bairro lido decide, como antes: o impresso é só '
        'do caso sem ela', () {
      final read = _readWith(_foto1Em('Papicu', _cep), tabela('Aldeota'));

      expect(read.printedBairro, isNull);
      expect(read.bairro, 'Papicu');
      expect(read.bairroSource, BairroSource.conflict);
    });

    test('withType leva o impresso: a letra da tarja não tira a marca', () {
      final read = _readWith(
        semAncora('Papicu'),
        tabela('Aldeota'),
        window: mira,
      ).withType(PackageType.agencia);

      expect(read.type, PackageType.agencia);
      expect(read.printedBairro, 'Papicu');
      expect(PackageEntry.fromRead(read).bairroSource, BairroSource.cepOnly);
    });

    test('sem a tabela, o impresso não muda nada: nenhum bairro, nenhuma '
        'origem', () {
      final read = _readIn(semAncora('Papicu'), window: mira);

      expect(read.cep, _cep);
      expect(read.bairro, isNull);
      expect(read.rawBairro, isNull);
      expect(read.bairroSource, isNull);
      expect(PackageEntry.fromRead(read).bairro, isNull);
    });
  });

  // No leiaute real, o bairro vem depois da vírgula, na linha da rua, e
  // quebra para a linha de baixo ("…, Rodolfo" / "Teófilo"): nenhuma linha
  // inteira é o nome. As linhas acima do CEP são juntadas como as da âncora,
  // e o texto depois da última vírgula casa na cidade do CEP — exato, pelo
  // apelido ou, só para a marca, pelo parecido único: na etiqueta 2 o OCR
  // leu "Hentque Jorge".
  group('o bairro impresso sem a âncora, depois da vírgula', () {
    final etiquetas = [
      (
        'etiqueta 1',
        _etiqueta1,
        _etiqueta1Size,
        _etiqueta1Qr,
        _etiqueta1Cep,
        'Rodolfo Teófilo',
        'Rua Dom Exemplo da Mata',
      ),
      (
        'etiqueta 2',
        _etiqueta2,
        _etiqueta2Size,
        _etiqueta2Qr,
        _etiqueta2Cep,
        'Henrique Jorge',
        'Rua Modelo Ensaio',
      ),
    ];

    for (final (name, foto, size, qr, cep, bairro, rua) in etiquetas) {
      LabelRead read(String tabela) => _readWith(
        _withoutAnchorLabel(foto()),
        CepTable.parse('$cep\tFortaleza\t$tabela\t$rua'),
        qr: qr,
        window: Offset.zero & size,
      );

      test('$name sem o rótulo "Endereço:" e a tabela dizendo Aldeota, com '
          'a rua confirmada: o $bairro impresso marca', () {
        final aldeota = read('Aldeota');

        // Sem a âncora, o texto continua sem dar bairro: o impresso só marca,
        // nunca vira o bairro lido nem um conflito.
        expect(aldeota.bairro, isNull);
        expect(aldeota.rawBairro, isNull);
        expect(aldeota.cepBairro, 'Aldeota');
        expect(aldeota.streetConfirmed, isTrue);
        expect(aldeota.printedBairro, bairro);
        expect(aldeota.bairroSource, BairroSource.cepOnly);

        final entry = PackageEntry.fromRead(aldeota);
        expect(entry.bairro, 'Aldeota');
        expect(entry.bairroSource, BairroSource.cepOnly);
        expect(entry.candidates, isEmpty);
      });

      test('$name sem o rótulo "Endereço:" e a tabela dizendo o $bairro '
          'impresso: confirmado pela rua', () {
        final mesmo = read(bairro);

        expect(mesmo.printedBairro, bairro);
        expect(mesmo.bairroSource, BairroSource.cepStreet);
        expect(
          PackageEntry.fromRead(mesmo).bairroSource,
          BairroSource.cepStreet,
        );
      });
    }

    // As fotos antigas também, só pelo impresso: a rua delas é real e não
    // entra numa tabela de teste. Na foto 1 o bairro está sozinho na linha
    // de baixo; na foto 2, na linha da rua, depois da vírgula.
    for (final (name, foto, size, bairro) in [
      ('foto 1', _foto1, _foto1Size, 'Papicu'),
      ('foto 2', _foto2, _foto2Size, 'Meireles'),
    ]) {
      test('$name sem o rótulo "Endereço:": o $bairro impresso', () {
        final read = _readWith(
          _withoutAnchorLabel(_withCep(foto(), _cep)),
          CepTable.parse('$_cep\tFortaleza\tAldeota\tRua Alfa Beta'),
          window: Offset.zero & size,
        );

        expect(read.bairro, isNull);
        expect(read.printedBairro, bairro);
      });
    }

    final l = _on(_foto1Size);
    final mira = Offset.zero & _foto1Size;
    CepTable tabela(String bairro) =>
        CepTable.parse('$_cep\tFortaleza\t$bairro\tRua Alfa Beta');

    test('o bairro quebrado em duas linhas depois da vírgula casa', () {
      final lines = [
        l('Rua Alfa Beta 100, Rodolfo', .67, .10, .48, .03),
        l('Teófilo', .69, .10, .08, .02),
        l('CEP: $_cep', .73, .09, .21, .02),
      ];

      final outro = _readWith(lines, tabela('Aldeota'), window: mira);
      expect(outro.streetConfirmed, isTrue);
      expect(outro.printedBairro, 'Rodolfo Teófilo');
      expect(outro.bairroSource, BairroSource.cepOnly);

      final mesmo = _readWith(lines, tabela('Rodolfo Teófilo'), window: mira);
      expect(mesmo.printedBairro, 'Rodolfo Teófilo');
      expect(mesmo.bairroSource, BairroSource.cepStreet);
    });

    test('o apelido dos Correios depois da vírgula conta como o nome', () {
      final lines = [
        l('Rua Alfa Beta 100, Ellery', .70, .10, .48, .02),
        l('CEP: $_cep', .73, .09, .21, .02),
      ];

      final read = _readWith(lines, tabela('Aldeota'), window: mira);
      expect(read.printedBairro, 'Vila Ellery');
      expect(read.bairroSource, BairroSource.cepOnly);
    });

    test('depois da vírgula, um parecido marca, mas nunca vira o bairro do '
        'pacote nem um conflito', () {
      final read = _readWith(
        [
          l('Rua Alfa Beta 100, Rodolfo', .67, .10, .48, .03),
          l('Teofilv', .69, .10, .08, .02),
          l('CEP: $_cep', .73, .09, .21, .02),
        ],
        tabela('Aldeota'),
        window: mira,
      );

      expect(read.bairro, isNull);
      expect(read.rawBairro, isNull);
      expect(read.printedBairro, 'Rodolfo Teófilo');
      expect(read.bairroSource, BairroSource.cepOnly);

      final entry = PackageEntry.fromRead(read);
      expect(entry.bairro, 'Aldeota');
      expect(entry.candidates, isEmpty);
    });

    test('o parecido só vale sendo o único da cidade: "Praia do Futuro" sem '
        'o numeral não marca', () {
      // A 1 e a 2 letras ficam o I e o II: dois candidatos, nenhum.
      final read = _readWith(
        [
          l('Rua Alfa Beta 100, Praia do Futuro', .70, .10, .48, .02),
          l('CEP: $_cep', .73, .09, .21, .02),
        ],
        tabela('Aldeota'),
        window: mira,
      );

      expect(read.streetConfirmed, isTrue);
      expect(read.printedBairro, isNull);
      expect(read.bairroSource, BairroSource.cepStreet);
    });

    test('dois textos que dão nomes diferentes: vale o que discorda da '
        'tabela, nas duas ordens', () {
      // O depois da vírgula diz Aldeota; a linha de cima, inteira, Papicu.
      final lines = [
        l('Papicu', .67, .10, .08, .02),
        l('Rua Alfa Beta 100, Aldeota', .70, .10, .48, .02),
        l('CEP: $_cep', .73, .09, .21, .02),
      ];

      final aldeota = _readWith(lines, tabela('Aldeota'), window: mira);
      expect(aldeota.streetConfirmed, isTrue);
      expect(aldeota.printedBairro, 'Papicu');
      expect(aldeota.bairroSource, BairroSource.cepOnly);

      final papicu = _readWith(lines, tabela('Papicu'), window: mira);
      expect(papicu.printedBairro, 'Aldeota');
      expect(papicu.bairroSource, BairroSource.cepOnly);
    });

    test('texto depois da vírgula que não chega perto de nome nenhum: '
        'nenhuma marca nova', () {
      for (final resto in ['casa 2', 'apto 101']) {
        final read = _readWith(
          [
            l('Rua Alfa Beta 100, $resto', .70, .10, .48, .02),
            l('CEP: $_cep', .73, .09, .21, .02),
          ],
          tabela('Aldeota'),
          window: mira,
        );

        expect(read.printedBairro, isNull, reason: resto);
        expect(read.rawBairro, isNull, reason: resto);
        expect(read.bairroSource, BairroSource.cepStreet, reason: resto);
      }
    });

    test('a vírgula numa linha fora da mira não conta', () {
      // O bairro depois da vírgula está numa linha com o centro fora da mira;
      // a rua e o CEP ficam dentro.
      final read = _readWith(
        [
          l('Rua Alfa Beta 100, Papicu', .67, .10, .48, .03),
          l('Alfa Beta', .70, .10, .20, .02),
          l('CEP: $_cep', .73, .09, .21, .02),
        ],
        tabela('Aldeota'),
        window: const Rect.fromLTRB(0, 880, 720, 1280),
      );

      expect(read.cep, _cep);
      expect(read.printedBairro, isNull);
    });
  });
}
