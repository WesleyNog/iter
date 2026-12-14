/// Aparência compartilhada do leitor de pacotes: as cores, o destaque de cada
/// letra e as frases. Fica fora dos widgets porque o cartão, o painel, a
/// lista e a revisão dizem as mesmas coisas — duas cópias divergem no
/// primeiro ajuste, e a cor do A já tinha uma cópia no chip e outra no badge.
/// Ver `docs/specs/leitor-de-pacotes-2.md`.
library;

import 'package:flutter/material.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';

/// Quanto destaque cada tipo recebe.
///
/// Decisão de produto, não de estilo, e por isso tem nome e teste. O **A** é a
/// agência ou o Place, que às vezes está fechado e sai da rota: é o número que
/// o entregador confere antes de lançar o total no app do Mercado Livre. O
/// **C** é comércio, que tem horário — pede atenção, mas não sai da carga. O R
/// é o resto da carga e não disputa o olhar.
///
/// O destaque é **só de cor**, nunca de tamanho: no aparelho, o A maior que os
/// outros fazia a linha parecer desalinhada, e os quatro contadores dividem a
/// largura por igual.
enum ChipEmphasis { normal, alerta, forte }

ChipEmphasis emphasisOf(PackageType type) {
  switch (type) {
    case PackageType.residencial:
      return ChipEmphasis.normal;
    case PackageType.comercial:
      return ChipEmphasis.alerta;
    case PackageType.agencia:
      return ChipEmphasis.forte;
  }
}

/// O destaque do contador de [type] no painel, com [count] pacotes.
///
/// O zero não acende: "A 0" em vermelho cheio, visto no iPhone, pede atenção
/// para o que não existe — e um vermelho que acende sempre ensina a ignorá-lo
/// no dia em que ele importasse, o mesmo motivo de o "?" só aparecer quando
/// existe. Só a cor muda: o chip mantém o tamanho e o lugar, e a linha não
/// pula quando o primeiro A chega.
ChipEmphasis counterEmphasis(PackageType type, int count) =>
    count > 0 ? emphasisOf(type) : ChipEmphasis.normal;

/// Todas as cores do leitor.
///
/// As da câmera, da lista e da revisão são as de hoje, com o valor escrito
/// aqui: trocar a cor do widget por estas não muda nada na tela. As do vidro
/// claro são um conjunto novo, escolhido **junto** — a tinta, o laranja do A e
/// o âmbar do C foram medidos uns contra os outros e contra o branco. Trocar
/// uma sem as outras é o que faz uma cor sumir na vizinha.
///
/// Os tons do Material vão como hexadecimal, com o nome ao lado: `shade400`
/// não é constante.
abstract final class ReaderTone {
  // A câmera.

  /// O fundo da tela, enquanto a câmera não desenha.
  static const Color background = Colors.black;

  /// O fosco fora da mira — preto a 45%.
  static const Color frost = Color.from(alpha: 0.45, red: 0, green: 0, blue: 0);

  /// O contorno da mira — branco a 85%.
  static const Color windowBorder = Color.from(
    alpha: 0.85,
    red: 1,
    green: 1,
    blue: 1,
  );

  /// Verde é "deu certo": o ✓ de cada leitura e o Finalizar. Não o azul: no
  /// app, azul é Agendado — o status que a leitura deixa para trás.
  static const Color ok = Color(0xFF43A047); // green 600

  /// O ✗: lido, mas não contado.
  static const Color notCounted = Color(0xFFE53935); // red 600

  /// O que vai sobre uma cor cheia: o ✓, o ✗, o A, o Finalizar.
  static const Color onFilled = Colors.white;

  /// O texto direto sobre o preto da câmera — o título e os botões da tela
  /// de erro. Não é a [ink]: aquela é a do vidro claro, e preto sobre o
  /// preto da câmera some.
  static const Color cameraInk = Colors.white;

  /// A dica e o ícone da tela de erro: o branco a 70%, um passo abaixo do
  /// título e ainda texto sobre o preto.
  static const Color cameraInkSoft = Colors.white70;

  // A depuração: só retângulos, nunca texto.

  /// As caixas do OCR.
  static const Color debugOcr = Colors.yellowAccent;

  /// Os cantos do QR.
  static const Color debugQr = Colors.greenAccent;

  /// Os cantos do código de cima.
  static const Color debugLinear = Colors.pinkAccent;

  // A folha branca: a lista e a revisão.

  /// O fundo de deslizar para tirar da carga.
  static const Color remove = Color(0xFFE53935); // red 600

  /// O fundo do bloco do que falta conferir — `Colors.amber` a 15%.
  static const Color toCheckVeil = Color.from(
    alpha: 0.15,
    red: 1,
    green: 0xC1 / 0xFF,
    blue: 0x07 / 0xFF,
  );

  // O vidro claro: o cartão de cima e o painel de baixo.

  /// O texto sobre o vidro — o mesmo preto a 87% dos rótulos dos outros
  /// componentes de vidro do app. Branco ali some.
  static const Color ink = Colors.black87;

  /// O texto de apoio: as paradas, a origem do bairro.
  static const Color inkSoft = Colors.black54;

  /// O contorno do que não tem destaque — o espelho do `white38` do painel
  /// preto de antes.
  static const Color inkLine = Colors.black38;

  /// O A. Um tom mais fundo que o do painel preto de antes: aquele laranja
  /// sob letra branca, sobre o vidro claro, não chega ao contraste de texto.
  static const Color forte = Color(0xFFBF360C); // deepOrange 900

  /// O C sobre o vidro: contorno e texto. O âmbar do painel preto some no
  /// branco; este é o mesmo matiz escurecido até ler como texto.
  static const Color alerta = Color(0xFF8A5A00);

  /// O âmbar cheio: o quadrado do C e, translúcido, o véu dele.
  static const Color alertaFill = Color(0xFFFFB300); // amber 600

  /// O quadrado do R: escuro, a letra branca por cima.
  static const Color neutral = Color(0xFF424242); // grey 800

  /// O quadrado do "?": mais claro que o R, para "não lido" não parecer uma
  /// letra, e ainda com a letra branca legível.
  static const Color unknown = Color(0xFF757575); // grey 600

  /// O fundo do que não responde ao toque sobre o vidro — o Finalizar sem
  /// pacote. O preto a 12% que o Material usa para desabilitado: escrito
  /// aqui, o painel não depende do tema do app para se ler sobre o vidro.
  static const Color disabledFill = Color.from(
    alpha: 0.12,
    red: 0,
    green: 0,
    blue: 0,
  );

  /// O texto e o ícone do que não responde ao toque — o Finalizar sem
  /// pacote, a lanterna sem câmera. O preto a 38% do Material.
  static const Color disabledInk = Colors.black38;
}

/// Sobre o que o chip é desenhado. As cores de um chip só valem sobre o
/// fundo para o qual foram escolhidas: o âmbar e o R branco do painel preto
/// de antes sumiam no vidro claro.
///
/// Hoje é um só — o painel preto saiu, e o chip só existe no painel. O
/// parâmetro fica porque diz, em cada chamada, para qual fundo as cores
/// foram escolhidas: um fundo novo é um valor novo, com o conjunto dele
/// escolhido junto.
enum ReaderSurface {
  /// O vidro claro: o cartão de cima e o painel de baixo.
  glass,
}

typedef ChipColors = ({Color fill, Color border, Color text});

/// As cores de um contador da barra.
///
/// O forte é cheio; o alerta, só contorno e um véu da cor; o normal não tem
/// cor nenhuma. Três níveis que se distinguem até sem ver cor.
ChipColors chipColors(ChipEmphasis emphasis, {required ReaderSurface surface}) {
  switch (surface) {
    case ReaderSurface.glass:
      return switch (emphasis) {
        ChipEmphasis.normal => (
          fill: Colors.transparent,
          border: ReaderTone.inkLine,
          text: ReaderTone.ink,
        ),
        ChipEmphasis.alerta => (
          fill: ReaderTone.alertaFill.withValues(alpha: 0.28),
          border: ReaderTone.alerta,
          text: ReaderTone.alerta,
        ),
        ChipEmphasis.forte => (
          fill: ReaderTone.forte,
          border: ReaderTone.forte,
          text: ReaderTone.onFilled,
        ),
      };
  }
}

typedef BadgeColors = ({Color fill, Color text});

/// A letra do tipo num quadrado cheio, como a tarja da etiqueta. `null` é o
/// "?".
///
/// Um conjunto só: o quadrado é opaco, então a letra se lê contra ele, e não
/// contra o que está atrás — o vidro claro, a câmera ou a folha branca.
BadgeColors badgeColors(PackageType? type) {
  if (type == null) {
    return (fill: ReaderTone.unknown, text: ReaderTone.onFilled);
  }
  return switch (emphasisOf(type)) {
    ChipEmphasis.normal => (
      fill: ReaderTone.neutral,
      text: ReaderTone.onFilled,
    ),
    ChipEmphasis.alerta => (fill: ReaderTone.alertaFill, text: ReaderTone.ink),
    ChipEmphasis.forte => (fill: ReaderTone.forte, text: ReaderTone.onFilled),
  };
}

/// De onde veio o bairro de [entry], numa linha — e se ela pede conferência.
///
/// [warn] é exatamente "o bairro tem razão para estar em A conferir"
/// ([PackageEntry.checkReasons], fora a letra): duas regras para a mesma marca
/// divergem no primeiro ajuste.
///
/// O texto lido aparece entre aspas como veio, para o entregador o achar na
/// etiqueta.
///
/// Num conflito, a frase diz quem discorda ([PackageEntry.conflictKind]).
({String text, bool warn}) bairroSourceLine(PackageEntry entry) {
  switch (entry.bairroSource) {
    case BairroSource.label:
      return (text: 'lido na etiqueta', warn: false);
    case BairroSource.both:
      return (text: 'etiqueta e CEP · confirmado', warn: false);
    case BairroSource.cepStreet:
      return (text: 'pelo CEP · confirmado pela rua', warn: false);
    case BairroSource.cepOnly:
      return (text: 'pelo CEP · sem confirmação', warn: true);
    case BairroSource.conflict:
      final text = switch (entry.conflictKind) {
        ConflictKind.labels => 'dois bairros lidos na etiqueta',
        ConflictKind.ceps => 'dois CEPs lidos',
        // Sem tipo não acontece: todo conflito da sessão nasce com um.
        ConflictKind.labelAndCep || null => 'etiqueta e CEP discordam',
      };
      return (text: text, warn: true);
    case BairroSource.manual:
      return (text: 'escolhido por você', warn: false);
    case null:
      final raw = entry.rawBairro ?? entry.otherCityBairro;
      if (raw == null) return (text: 'endereço ilegível', warn: true);
      return entry.otherCityBairro != null
          ? (text: 'lido "$raw", de outra cidade', warn: true)
          : (text: 'lido "$raw", fora da lista', warn: true);
  }
}

/// De onde veio um dos nomes de um conflito, para ir ao lado dele: "Papicu ·
/// na etiqueta", "Pici · pelo CEP".
String candidateOriginLabel(CandidateOrigin origin) => switch (origin) {
  CandidateOrigin.label => 'na etiqueta',
  CandidateOrigin.cep => 'pelo CEP',
  CandidateOrigin.otherFrame => 'lido em outro quadro',
};

/// O final do número do envio — os dígitos impressos embaixo do código de
/// barras. É como achar na mão o pacote que a linha descreve.
String shipmentTail(String shipmentId) {
  final tail = shipmentId.length > 5
      ? shipmentId.substring(shipmentId.length - 5)
      : shipmentId;
  return '…$tail';
}

/// A linha de cada grupo de "A conferir": quantos pacotes têm a razão
/// [reason].
String checkReasonLabel(CheckReason reason, int count) {
  final packages = count == 1 ? '1 pacote' : '$count pacotes';
  switch (reason) {
    case CheckReason.semBairro:
      return '$packages sem bairro reconhecido';
    case CheckReason.conflito:
      return '$packages com bairro em conflito';
    case CheckReason.cepSemConfirmacao:
      return '$packages pelo CEP, sem confirmação';
    case CheckReason.cidadeNaoBate:
      return '$packages com bairro de outra cidade';
    case CheckReason.semLetra:
      return '$packages sem letra';
  }
}

// A tela de erro da câmera.

/// O que a tela de erro da câmera diz: o que houve e, quando há, o que fazer.
///
/// Nunca a mensagem do plugin (`errorDetails.message`): ela é inglês e
/// técnico, e "Camera permission denied." não diz ao entregador onde tocar.
typedef CameraMessage = ({String title, String? hint});

/// A câmera negada. A dica muda com o sistema, porque o caminho nos ajustes
/// muda: no Android a câmera fica dentro de Permissões; no iPhone o
/// interruptor está na própria página do iter — e mudar a permissão ali
/// encerra o app, então o leitor é aberto de novo, e não religado.
CameraMessage cameraDeniedMessage(TargetPlatform platform) => (
  title: 'Sem acesso à câmera',
  hint: switch (platform) {
    TargetPlatform.iOS =>
      'Nos ajustes do iter, ligue a Câmera e abra o leitor de novo.',
    _ => 'Nos ajustes do iter, toque em Permissões e permita a Câmera.',
  },
);

/// O aparelho sem câmera que o leitor consiga usar: nem os ajustes nem uma
/// nova tentativa resolvem.
const CameraMessage cameraUnsupportedMessage = (
  title: 'Câmera indisponível',
  hint: 'Este aparelho não tem uma câmera que o leitor consiga usar.',
);

/// Qualquer outro erro. Sem dica: a causa não se sabe, e o botão já diz o
/// que fazer.
const CameraMessage cameraFailedMessage = (
  title: 'A câmera não abriu',
  hint: null,
);

/// Os botões da tela de erro.
const cameraOpenSettingsLabel = 'Abrir ajustes';
const cameraRetryLabel = 'Tentar de novo';
const cameraBackLabel = 'Voltar';
