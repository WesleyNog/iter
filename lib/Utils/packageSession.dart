/// A contagem de uma leitura de carga: o que a barra mostra enquanto o
/// entregador lê e o que a revisão grava ao finalizar.
///
/// Pura, como [readLabel]: a tela da câmera só chama [PackageSession.add] e
/// redesenha. As regras que quebrariam em silêncio moram aqui e têm teste — a
/// mesma etiqueta contada duas vezes, um tipo escolhido à mão sobrescrito pela
/// leitura seguinte, um bairro fora da lista entrando na rota, um conflito
/// entre a etiqueta e o CEP resolvido sozinho por uma releitura. Ver
/// `docs/specs/leitor-de-pacotes.md` e `docs/specs/leitor-de-pacotes-2.md`.
///
/// Vive só na memória da tela. O número do envio, o CEP, a rua, o número da
/// casa e a chave de parada existem para deduplicar, agrupar e decidir o
/// bairro, e morrem com ela: nada disso entra em [PackageLoad].
library;

import 'dart:ui';

import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/cepTable.dart';
import 'package:iter/Utils/insucessoBairro.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/text.dart';

/// Por que um pacote está em "A conferir". Um pacote tem no máximo uma razão
/// de bairro, e [semLetra] à parte.
enum CheckReason {
  /// Nenhum bairro: o endereço ilegível, ou um nome lido fora da lista.
  semBairro,

  /// Os lados discordam — a etiqueta e o CEP, duas leituras do nome, ou dois
  /// bairros pelo CEP. Nunca resolvido sozinho.
  conflito,

  /// O bairro veio só do CEP, sem a rua para conferir: conta, marcado (D3).
  cepSemConfirmacao,

  /// O nome lido é de outra cidade que a do CEP ([LabelRead.otherCityBairro]),
  /// ou as leituras trouxeram CEPs de duas cidades e o pacote ficou sem
  /// cidade.
  cidadeNaoBate,

  /// A letra não foi lida: o "?".
  semLetra,
}

/// Quem discorda de quem num conflito. A pergunta é sempre "X ou Y?", mas
/// duas leituras da etiqueta não discordam pelo mesmo motivo que a etiqueta
/// e o CEP, e o entregador confere cada caso de um jeito.
enum ConflictKind {
  /// Duas leituras da etiqueta, com nomes diferentes.
  labels,

  /// O nome lido na etiqueta e o bairro pelo CEP.
  labelAndCep,

  /// Dois CEPs lidos, de bairros diferentes.
  ceps,
}

/// De onde veio um dos dois nomes de um conflito — o que a lista escreve ao
/// lado de cada um.
enum CandidateOrigin {
  /// Lido na etiqueta: o nome da primeira leitura que trouxe um.
  label,

  /// Pelo CEP: o bairro da primeira leitura que trouxe um CEP.
  cep,

  /// Do mesmo lado que o outro candidato, numa leitura depois, que discordou
  /// dele — o segundo nome lido, ou o segundo CEP.
  otherFrame,
}

/// Um dos dois nomes de um conflito, com a sua origem.
typedef ConflictCandidate = ({String bairro, CandidateOrigin origin});

/// Um pacote lido nesta sessão.
///
/// Guarda a **evidência** — o que a etiqueta e o CEP disseram, cada lado da
/// primeira leitura que o trouxe — e a decisão sobre ela. A decisão é
/// refeita a cada leitura por [decideBairro], e não acumulada: uma segunda
/// olhada que traz o lado que faltava muda o bairro, mas só pela mesma
/// tabela que decidiria se os dois lados tivessem chegado juntos.
class PackageEntry {
  const PackageEntry._({
    required this.shipmentId,
    this.type,
    this.labelBairro,
    this.rawBairro,
    this.otherCityBairro,
    RegionCity? labelCity,
    this.cepBairro,
    this.streetConfirmed = false,
    this.cep,
    this.houseNumber,
    this.street,
    this.stopKey,
    String? printedBairro,
    Set<RegionCity> cepCities = const {},
    bool twoCeps = false,
    BairroDecision decision = const BairroDecision.none(),
    ConflictKind? conflictKind,
  }) : _labelCity = labelCity,
       _printedBairro = printedBairro,
       _cepCities = cepCities,
       _twoCeps = twoCeps,
       _decision = decision,
       _conflictKind = conflictKind;

  factory PackageEntry.fromRead(LabelRead read) {
    final decision = decideBairro(
      labelBairro: read.bairro,
      rawLabel: read.rawBairro,
      otherCityBairro: read.otherCityBairro,
      printedBairro: read.printedBairro,
      cepBairro: read.cepBairro,
      streetConfirmed: read.streetConfirmed,
    );
    return PackageEntry._(
      shipmentId: read.shipmentId,
      type: read.type,
      labelBairro: read.bairro,
      rawBairro: read.rawBairro,
      otherCityBairro: read.otherCityBairro,
      labelCity: _labelCityOf(read),
      cepBairro: read.cepBairro,
      streetConfirmed: read.streetConfirmed,
      cep: read.cep,
      houseNumber: read.houseNumber,
      street: read.street,
      stopKey: read.stopKey,
      printedBairro: read.printedBairro,
      cepCities: {?cityOfCep(read.cep)},
      decision: decision,
      conflictKind: _kindOf(decision),
    );
  }

  final String shipmentId;

  /// `null` = a letra não foi lida e ninguém escolheu ainda: o "?" da barra.
  final PackageType? type;

  // O lado da etiqueta.

  /// O nome da lista que o texto lido casou ([LabelRead.bairro]).
  final String? labelBairro;

  /// O texto lido, da mesma leitura que deu [labelBairro] ou
  /// [otherCityBairro].
  final String? rawBairro;

  /// O nome lido que é de outra cidade que a do CEP ([LabelRead.otherCityBairro]).
  ///
  /// Num pacote com CEPs de duas cidades, é também o nome que casou numa
  /// delas: o pacote não tem cidade onde ele case ([_inCity]).
  final String? otherCityBairro;

  /// A cidade com que o nome deste lado casou — a do CEP da leitura que o
  /// trouxe, ou de uma releitura do mesmo nome. `null` = casou sem cidade.
  ///
  /// É o que separa o "Centro" de um quadro que perdeu o CEP, que cede ao
  /// "Centro - Caucaia" de outro, do "Centro" que o CEP de Fortaleza deu, que
  /// discorda dele. O [cep] não serve: vem da primeira leitura que trouxe um
  /// CEP, que não precisa ser a que trouxe o nome.
  final RegionCity? _labelCity;

  /// Sem a âncora, o nome da lista que o bloco acima do CEP imprime
  /// ([LabelRead.printedBairro]), da primeira leitura que o trouxe — ou da
  /// primeira que o trouxe diferente de [cepBairro] ([_filledFrom]). Não é
  /// bairro, é marca: diferente de [cepBairro], o bairro do CEP fica no
  /// máximo [BairroSource.cepOnly] ([decideBairro]). Guardado no pacote, e
  /// não só no quadro: o quadro seguinte, que não leu a linha do bairro e
  /// leu a rua, não pode tirar a marca.
  final String? _printedBairro;

  // O lado do CEP: uma unidade. [cep], [cepBairro], [street] e
  // [streetConfirmed] vêm sempre da mesma leitura ([_filledFrom]).

  /// O bairro que a tabela de CEPs dá para [cep] ([LabelRead.cepBairro]).
  final String? cepBairro;

  /// A rua de [cep] apareceu no bloco do endereço da mesma leitura.
  final bool streetConfirmed;

  // Só na memória da sessão: a entrada que a roteirização vai pedir (D4).
  // Nunca vão para o banco.

  final String? cep;
  final String? houseNumber;

  /// O logradouro que a tabela dá para [cep].
  final String? street;

  final String? stopKey;

  /// As cidades dos CEPs lidos, de todas as leituras ([cityOfCep]). Um CEP
  /// fora das três faixas não entra: não tem cidade, como um CEP que não foi
  /// lido.
  ///
  /// É daqui que sai a cidade do pacote, e não do [cep], que é só o da
  /// primeira leitura: com o primeiro valendo, a ordem em que a câmera viu
  /// os quadros decidia o bairro. Duas cidades querem dizer que um dos CEPs
  /// está errado — o dígito da cidade lido errado, ou o CEP de uma etiqueta
  /// vizinha —, sem como saber qual, e aí o pacote fica sem cidade, em
  /// "cidade não bate" ([_twoCities]).
  final Set<RegionCity> _cepCities;

  /// As leituras trouxeram **dois valores** de CEP para o mesmo pacote, em
  /// qualquer ordem. Um deles está errado, e a rua de um não diz qual:
  ///
  /// - o bairro pelo CEP fica no máximo [BairroSource.cepOnly], com a
  ///   unidade que for — a do primeiro, ou a do segundo que tomou o lugar de
  ///   um primeiro fora da tabela;
  /// - [stopKey] fica `null`, e o pacote é parada própria: o erro vai para
  ///   mais paradas, nunca junta dois endereços.
  ///
  /// Não volta atrás: o mesmo CEP lido de novo não desfaz o outro.
  final bool _twoCeps;

  final BairroDecision _decision;

  /// Quem discorda de quem, quando [_decision] é um conflito; `null` fora
  /// dele.
  final ConflictKind? _conflictKind;

  /// O bairro decidido. Sempre um nome de `bairrosDaRegiao`, ou `null`: sem
  /// bairro, ou num conflito.
  String? get bairro => _decision.bairro;

  /// De onde veio [bairro]; [BairroSource.manual] é a escolha do entregador.
  BairroSource? get bairroSource => _decision.source;

  /// Os dois nomes de um conflito — o "X ou Y?". A ordem é a de
  /// [conflictCandidates]: o lado da etiqueta antes do CEP, e no mesmo lado a
  /// primeira leitura antes da que discordou dela.
  List<String> get candidates => _decision.candidates;

  /// Quem discorda de quem; `null` fora de um conflito.
  ConflictKind? get conflictKind => _conflictKind;

  /// Os dois nomes de um conflito, cada um com a sua origem, na ordem de
  /// [candidates]; vazio fora de um conflito.
  ///
  /// A origem sai do tipo, e não é guardada à parte: um conflito entre os
  /// lados põe a etiqueta antes do CEP ([BairroDecision.conflict]), e um do
  /// mesmo lado põe o que estava antes do que chegou. Guardada à parte, uma
  /// lista podia mudar sem a outra.
  List<ConflictCandidate> get conflictCandidates {
    final origins = switch (_conflictKind) {
      null => const <CandidateOrigin>[],
      ConflictKind.labels => const [
        CandidateOrigin.label,
        CandidateOrigin.otherFrame,
      ],
      ConflictKind.labelAndCep => const [
        CandidateOrigin.label,
        CandidateOrigin.cep,
      ],
      ConflictKind.ceps => const [
        CandidateOrigin.cep,
        CandidateOrigin.otherFrame,
      ],
    };
    return [
      for (final (i, bairro) in candidates.indexed)
        (bairro: bairro, origin: origins[i]),
    ];
  }

  /// Por que o pacote está em "A conferir", na ordem do enum.
  List<CheckReason> get checkReasons => [
    if (bairroSource == BairroSource.conflict)
      CheckReason.conflito
    else if (bairroSource == BairroSource.cepOnly)
      CheckReason.cepSemConfirmacao
    else if (bairro == null &&
        (otherCityBairro != null || _twoCities(_cepCities)))
      CheckReason.cidadeNaoBate
    else if (bairro == null)
      CheckReason.semBairro,
    if (type == null) CheckReason.semLetra,
  ];

  bool get needsCheck => checkReasons.isNotEmpty;

  /// Vale olhar a etiqueta de novo: falta a letra, falta o bairro fora de um
  /// conflito, ou o bairro é só do CEP, sem a rua — a próxima olhada pode
  /// achar o nome ou a rua.
  ///
  /// Um conflito não pede outra olhada pelo bairro, nem CEPs de duas
  /// cidades (7d): nenhuma leitura desfaz um ou outro, e reler seria OCR a
  /// cada segundo por nada. A letra que falta ainda pede.
  bool get wantsAnotherLook =>
      type == null ||
      (bairro == null &&
          bairroSource != BairroSource.conflict &&
          !_twoCities(_cepCities)) ||
      bairroSource == BairroSource.cepOnly;

  /// A mesma entrada com outra letra, ou outra decisão. Carrega toda a
  /// evidência: um campo que ficasse para trás sumiria em silêncio no toque
  /// que só deveria trocar a letra.
  ///
  /// Uma decisão nova é a do entregador, que nunca é conflito: o tipo some
  /// com os candidatos.
  PackageEntry _with({PackageType? type, BairroDecision? decision}) =>
      PackageEntry._(
        shipmentId: shipmentId,
        type: type ?? this.type,
        labelBairro: labelBairro,
        rawBairro: rawBairro,
        otherCityBairro: otherCityBairro,
        labelCity: _labelCity,
        cepBairro: cepBairro,
        streetConfirmed: streetConfirmed,
        cep: cep,
        houseNumber: houseNumber,
        street: street,
        stopKey: stopKey,
        printedBairro: _printedBairro,
        cepCities: _cepCities,
        twoCeps: _twoCeps,
        decision: decision ?? _decision,
        conflictKind: decision == null ? _conflictKind : null,
      );

  /// Soma uma leitura nova do mesmo pacote à evidência e refaz a decisão.
  ///
  /// Cada lado vem da **primeira** leitura que o trouxe. A câmera relê a
  /// etiqueta enquanto ela segue enquadrada, e uma segunda leitura pior não
  /// pode desfazer a primeira; o mesmo valor de novo só acrescenta o que
  /// faltava, como a rua que confirma. Um segundo valor **diferente** no
  /// mesmo lado — dois nomes lidos, ou dois bairros pelo CEP — é conflito
  /// entre os dois: uma das leituras errou, e não há como saber qual.
  ///
  /// O texto lido anda com o nome do mesmo lado, para a revisão nunca
  /// mostrar um bairro de uma leitura com o texto bruto de outra.
  ///
  /// **O lado do CEP é uma unidade**: [cep], [cepBairro], [street] e
  /// [streetConfirmed] vêm sempre da mesma leitura, a primeira que trouxe um
  /// CEP — nunca o CEP de uma ao lado da rua de outra. O mesmo CEP de novo
  /// só acrescenta o que faltava, como a rua que confirma. Outro CEP:
  ///
  /// - com outro bairro pela tabela, é conflito, como qualquer discordância
  ///   do mesmo lado;
  /// - com o mesmo bairro, ou sem bairro pela tabela, a unidade fica a do
  ///   primeiro;
  /// - se o primeiro não tinha bairro pela tabela e o novo tem, a unidade
  ///   inteira passa a ser a do novo.
  ///
  /// E em todos, nas duas ordens, o pacote fica no máximo
  /// [BairroSource.cepOnly] e sem chave de parada ([_twoCeps]): dois CEPs
  /// lidos para o mesmo pacote querem dizer que um deles está errado.
  ///
  /// O bairro impresso sem a âncora ([_printedBairro]) vem da primeira
  /// leitura que o trouxe, e fica: é marca, e um quadro que não leu a linha
  /// não a tira. Só um impresso que discorda de [cepBairro] toma o lugar de
  /// um que concorda — nunca o contrário —, em qualquer ordem.
  ///
  /// O nome de outra cidade conta como o mesmo nome lido sem cidade, e os
  /// dois ficam: [decideBairro] dá a vez ao de outra cidade, então a cidade
  /// que não bate não some porque outro quadro perdeu o CEP.
  ///
  /// Pela mesma razão, dois nomes da **mesma chave** — "Centro" e "Centro -
  /// Caucaia" — não são conflito quando só um deles casou com cidade: o
  /// texto impresso é um só, um quadro perdeu o CEP e casou com o de
  /// Fortaleza, e fica o que sabia a cidade. Se os dois casaram com cidade,
  /// e cidades diferentes, é o dígito da cidade lido errado num deles, e
  /// continua conflito.
  ///
  /// E o nome que casou **sem** cidade é recasado na cidade do pacote — a
  /// dos CEPs lidos, venham de que leitura vierem ([_inCity]) —, antes de
  /// qualquer comparação e nas duas ordens. Um quadro só com o CEP de
  /// Caucaia e outro só com "Centro" davam o Centro de Fortaleza, sem marca
  /// nenhuma.
  ///
  /// Com CEPs de **duas** cidades, o pacote fica sem cidade, e nenhum bairro
  /// entra sozinho: todo nome lido vai para o lado de outra cidade
  /// ([_inCity]), e o bairro pelo CEP é de um dos dois CEPs, sem como saber
  /// qual tem o dígito certo. O pacote fica em "cidade não bate", em
  /// qualquer ordem, até o toque do entregador. Um conflito continua
  /// conflito: já pede o toque, e com os dois candidatos.
  ///
  /// Num conflito, [conflictKind] diz quem discorda: o mesmo lado em duas
  /// leituras, ou a etiqueta e o CEP.
  ///
  /// Só [BairroSource.manual] e [BairroSource.conflict] ficam presos. A
  /// escolha do entregador é o que corrigir quer dizer; e o conflito
  /// guarda só o primeiro valor de cada lado, então refazer a decisão o
  /// resolveria sozinho — por uma releitura que só perdeu o outro nome.
  ///
  /// A letra segue a regra de sempre: a primeira, ou a do toque, nunca é
  /// trocada pela leitura seguinte — nem o "R" que finalmente apareceu
  /// depois de o entregador ter tocado em "A".
  PackageEntry _filledFrom(LabelRead read) {
    final cities = {..._cepCities, ?cityOfCep(read.cep)};
    final stored = _inCity((
      bairro: this.labelBairro,
      raw: this.rawBairro,
      otherCity: this.otherCityBairro,
      city: _labelCity,
    ), cities);
    final incoming = _inCity(_labelSideOf(read), cities);

    var labelBairro = stored.bairro;
    var rawBairro = stored.raw;
    var otherCityBairro = stored.otherCity;
    var labelCity = stored.city;
    final name = otherCityBairro ?? labelBairro;
    final readName = incoming.otherCity ?? incoming.bairro;
    final readCity = incoming.city;
    BairroDecision? clash;
    ConflictKind? clashKind;

    // Dois nomes da mesma chave, e só um deles casou com cidade.
    final citySettles =
        name != null &&
        readName != null &&
        (labelCity == null) != (readCity == null) &&
        _printedKey(name) == _printedKey(readName);

    if (readName == null) {
      if (name == null) rawBairro ??= incoming.raw;
    } else if (readName == name) {
      labelBairro ??= incoming.bairro;
      otherCityBairro ??= incoming.otherCity;
      rawBairro ??= incoming.raw;
      labelCity ??= readCity;
    } else if (name == null || (citySettles && readCity != null)) {
      labelBairro = incoming.bairro;
      rawBairro = incoming.raw;
      otherCityBairro = incoming.otherCity;
      labelCity = readCity;
    } else if (!citySettles) {
      clash = BairroDecision.conflict(name, readName);
      clashKind = ConflictKind.labels;
    }

    var cep = this.cep;
    var cepBairro = this.cepBairro;
    var street = this.street;
    var streetConfirmed = this.streetConfirmed;
    final otherCep = cep != null && read.cep != null && read.cep != cep;
    final twoCeps = _twoCeps || otherCep;
    final readCepBairro = read.cepBairro;
    if (cep == null && cepBairro == null && street == null) {
      // O primeiro CEP: a unidade inteira desta leitura.
      cep = read.cep;
      cepBairro = readCepBairro;
      street = read.street;
      streetConfirmed = read.streetConfirmed;
    } else if (cepBairro != null &&
        readCepBairro != null &&
        readCepBairro != cepBairro) {
      // Dois bairros pelo CEP: um dos CEPs errou, e não há como saber qual.
      if (clash == null) {
        clash = BairroDecision.conflict(cepBairro, readCepBairro);
        clashKind = ConflictKind.ceps;
      }
    } else if (!otherCep) {
      // O mesmo CEP de novo: só o que faltava, como a rua que confirma.
      cep ??= read.cep;
      cepBairro ??= readCepBairro;
      street ??= read.street;
      streetConfirmed = streetConfirmed || read.streetConfirmed;
    } else if (cepBairro == null && readCepBairro != null) {
      // Outro CEP, e só ele com bairro pela tabela: a unidade dele, marcada
      // por [twoCeps].
      cep = read.cep;
      cepBairro = readCepBairro;
      street = read.street;
      streetConfirmed = read.streetConfirmed;
    }
    // Outro CEP com o mesmo bairro, ou sem bairro pela tabela: a unidade
    // fica, marcada por [twoCeps].

    // O impresso que discorda do bairro pelo CEP fica, e um que concorda cede
    // ao que discorda: a marca nunca se perde pela ordem dos quadros, como
    // em [readLabel] não se perde pela ordem das linhas.
    final printedBairro = _printedBairro != null && _printedBairro != cepBairro
        ? _printedBairro
        : read.printedBairro ?? _printedBairro;

    final stuck =
        bairroSource == BairroSource.manual ||
        bairroSource == BairroSource.conflict;
    final decision = stuck
        ? _decision
        : clash ??
              _withoutCity(
                decideBairro(
                  labelBairro: labelBairro,
                  rawLabel: rawBairro,
                  otherCityBairro: otherCityBairro,
                  printedBairro: printedBairro,
                  cepBairro: cepBairro,
                  streetConfirmed: streetConfirmed && !twoCeps,
                ),
                cities: cities,
              );

    return PackageEntry._(
      shipmentId: shipmentId,
      type: type ?? read.type,
      labelBairro: labelBairro,
      rawBairro: rawBairro,
      otherCityBairro: otherCityBairro,
      labelCity: labelCity,
      cepBairro: cepBairro,
      streetConfirmed: streetConfirmed,
      cep: cep,
      houseNumber: houseNumber ?? read.houseNumber,
      street: street,
      // Dois CEPs: parada própria — juntar pela chave de um deles poria o
      // pacote no endereço errado.
      stopKey: twoCeps ? null : stopKey ?? read.stopKey,
      printedBairro: printedBairro,
      cepCities: cities,
      twoCeps: twoCeps,
      decision: decision,
      conflictKind: stuck
          ? _conflictKind
          : clash != null
          ? clashKind
          : _kindOf(decision),
    );
  }

  /// A leitura não trouxe nada de novo para quem lê: o "Já lido".
  ///
  /// As duas marcas que só abaixam a origem — [_twoCeps] e [_printedBairro]
  /// — ficam de fora. Um segundo CEP com o mesmo bairro, sobre um pacote já
  /// sem confirmação, não muda nada à vista; mas a marca vale para as
  /// leituras seguintes, e [PackageSession.add] guarda a entrada assim mesmo.
  bool _sameAs(PackageEntry other) =>
      type == other.type &&
      labelBairro == other.labelBairro &&
      rawBairro == other.rawBairro &&
      otherCityBairro == other.otherCityBairro &&
      _labelCity == other._labelCity &&
      cepBairro == other.cepBairro &&
      streetConfirmed == other.streetConfirmed &&
      cep == other.cep &&
      houseNumber == other.houseNumber &&
      street == other.street &&
      stopKey == other.stopKey &&
      _cepCities.length == other._cepCities.length &&
      _cepCities.containsAll(other._cepCities) &&
      bairro == other.bairro &&
      bairroSource == other.bairroSource &&
      _sameList(candidates, other.candidates) &&
      _conflictKind == other._conflictKind;
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A cidade com que o nome desta leitura casou: a faixa do CEP, a mesma que
/// [readLabel] passa ao casamento. Sem nome lido, nenhuma — a cidade é do
/// nome, não do pacote.
RegionCity? _labelCityOf(LabelRead read) =>
    read.otherCityBairro == null && read.bairro == null
    ? null
    : cityOfCep(read.cep);

/// O lado da etiqueta, de um pacote ou de uma leitura: o nome da lista que
/// casou, o texto lido, o nome de outra cidade e a cidade com que o nome
/// casou (`null` = sem cidade).
typedef _LabelSide = ({
  String? bairro,
  String? raw,
  String? otherCity,
  RegionCity? city,
});

_LabelSide _labelSideOf(LabelRead read) => (
  bairro: read.bairro,
  raw: read.rawBairro,
  otherCity: read.otherCityBairro,
  city: _labelCityOf(read),
);

/// [side] na cidade do pacote — a dos CEPs lidos, [cities] —, quando o nome
/// dele casou **sem** cidade.
///
/// Um quadro que perdeu o CEP casa o nome com a região inteira — o "Centro"
/// de Fortaleza —, e o CEP que outro quadro leu diz de qual cidade a
/// etiqueta fala. O texto lido é recasado por [matchBairroOrOtherCity], o
/// mesmo casamento de [readLabel], para sair o que a etiqueta lida inteira
/// num quadro só daria: o nome da cidade, o de outra cidade (a "cidade não
/// bate") ou nenhum.
///
/// Só o nome que casou sem cidade. O que casou com o CEP do próprio quadro
/// já disse a cidade, e o de outra cidade já foi parado por ela.
///
/// Com CEPs de **duas** cidades, o pacote não tem cidade onde nome nenhum
/// case, e todo nome lido — com cidade ou sem — vai para o lado de outra
/// cidade, como o que [matchBairro] para no passo 3: não entra sozinho, e a
/// lista diz 'lido "X", de outra cidade', em vez de "lido na etiqueta". A
/// cidade com que ele casou fica, para a regra da mesma chave comparar como
/// antes.
_LabelSide _inCity(_LabelSide side, Set<RegionCity> cities) {
  final bairro = side.bairro;
  if (bairro == null || cities.isEmpty) return side;

  if (_twoCities(cities)) {
    return (
      bairro: null,
      raw: side.raw,
      otherCity: side.otherCity ?? bairro,
      city: side.city,
    );
  }

  if (side.city != null || side.otherCity != null) return side;

  final city = cities.single;
  final match = matchBairroOrOtherCity(side.raw ?? bairro, city: city);
  final matched = match.name != null || match.otherCity != null;
  return (
    bairro: match.name,
    raw: side.raw,
    otherCity: match.otherCity,
    city: matched ? city : null,
  );
}

/// CEPs de duas cidades no mesmo pacote: ele fica sem cidade. Um CEP fora
/// das três faixas não conta como cidade ([PackageEntry._cepCities]).
bool _twoCities(Set<RegionCity> cities) => cities.length > 1;

/// [decision] num pacote com CEPs de [cities]: com duas cidades, nenhum
/// bairro entra sozinho.
///
/// O nome lido já chega aqui do lado de outra cidade ([_inCity]); o que
/// sobra é o bairro pelo CEP, que é de um dos dois CEPs — e a rua que o
/// confirma protege de um dígito errado da rua, não diz qual dos dois tem o
/// dígito da cidade certo. Um conflito fica: já pede o toque, e com os
/// candidatos.
BairroDecision _withoutCity(
  BairroDecision decision, {
  required Set<RegionCity> cities,
}) => _twoCities(cities) && decision.source != BairroSource.conflict
    ? const BairroDecision.none()
    : decision;

/// O tipo do conflito que [decideBairro] dá: ela só decide entre os dois
/// lados, então um conflito dela é sempre da etiqueta com o CEP.
ConflictKind? _kindOf(BairroDecision decision) =>
    decision.source == BairroSource.conflict ? ConflictKind.labelAndCep : null;

/// Nome da lista → a chave dele sem o sufixo de cidade: "Centro" e "Centro -
/// Caucaia" dão "centro", o mesmo texto impresso. Sai de [bairroKeysOf], para
/// a regra da chave morar num lugar só.
final Map<String, String> _printedKeys = {
  for (final city in RegionCity.values)
    for (final MapEntry(:key, :value) in bairroKeysOf(city).entries) value: key,
};

String _printedKey(String bairro) =>
    _printedKeys[bairro] ?? normalizeKey(bairro);

/// O que aconteceu com uma leitura.
enum ReadOutcome {
  /// Pacote novo: conta, vibra, mostra o cartão.
  added,

  /// Pacote já contado, mas a leitura trouxe o que faltava (a letra, o
  /// bairro, a rua que confirma o CEP). Não conta de novo.
  completed,

  /// Nada de novo: o "Já lido".
  repeated,
}

class PackageSession {
  /// Ordem de inserção: a lista da sessão mostra do mais recente para o mais
  /// antigo. A ordem não escolhe a quem os botões R/C/A dão a letra: eles
  /// respondem só pelo pacote do cartão, que a tela decide — nunca pelo
  /// "último lido sem letra", que pode já ter saído da mão.
  final Map<String, PackageEntry> _entries = {};

  /// A ordem de chegada de cada pacote, contada desde o primeiro da sessão —
  /// para [restore] devolvê-lo ao mesmo lugar. Um índice no mapa não
  /// serviria: tirar outro pacote mais antigo o desloca, e o devolvido
  /// acabaria depois do que veio depois dele.
  final Map<String, int> _arrival = {};
  int _arrivals = 0;

  /// A chegada de cada pacote tirado por [remove]. Um "Contar de novo" dá ao
  /// pacote uma chegada nova; o "Desfazer" volta à de antes.
  final Map<String, int> _removedAt = {};

  ReadOutcome add(LabelRead read) {
    final current = _entries[read.shipmentId];
    if (current == null) {
      _entries[read.shipmentId] = PackageEntry.fromRead(read);
      _arrival[read.shipmentId] = _arrivals++;
      return ReadOutcome.added;
    }

    // Guarda sempre, mesmo no "Já lido": a leitura pode ter armado uma marca
    // que não aparece agora e vale para as próximas ([PackageEntry._sameAs]).
    final filled = current._filledFrom(read);
    _entries[read.shipmentId] = filled;
    return filled._sameAs(current)
        ? ReadOutcome.repeated
        : ReadOutcome.completed;
  }

  /// A escolha do entregador — nos botões R/C/A do painel, pelo pacote do
  /// cartão, ou na lista. Sobrescreve a leitura, que é o que corrigir quer
  /// dizer.
  void setType(String shipmentId, PackageType type) {
    final current = _entries[shipmentId];
    if (current == null) return;
    _entries[shipmentId] = current._with(type: type);
  }

  /// O bairro escolhido pelo entregador — um dos dois de um conflito, o do
  /// CEP confirmado, ou outro da lista. A origem vira
  /// [BairroSource.manual], os candidatos somem, e nenhuma leitura depois o
  /// desfaz.
  ///
  /// Só aceita um nome de `bairrosDaRegiao`, escrito como lá: é o texto que
  /// a rota grava e que os gráficos agrupam. Devolve se aceitou.
  bool setBairro(String shipmentId, String bairro) {
    final current = _entries[shipmentId];
    if (current == null || !bairrosDaRegiao.contains(bairro)) return false;
    _entries[shipmentId] = current._with(
      decision: BairroDecision(bairro, BairroSource.manual),
    );
    return true;
  }

  /// A agência fechada saindo da carga, ou uma leitura que não era deste
  /// pacote. Devolve o que tirou, e guarda a posição para [restore].
  PackageEntry? remove(String shipmentId) {
    final removed = _entries.remove(shipmentId);
    if (removed == null) return null;
    _removedAt[shipmentId] = _arrival[shipmentId]!;
    return removed;
  }

  /// O "Desfazer" de [remove]: o pacote volta como estava, com a letra e o
  /// bairro corrigidos, e **no mesmo lugar**. No fim do mapa ele subiria
  /// para o topo da lista, como se tivesse acabado de ser lido.
  ///
  /// O lugar é a ordem de chegada, não um índice: nem os pacotes lidos
  /// depois de tirar, nem outro pacote tirado antes do "Desfazer", o
  /// deslocam. Se o mesmo pacote já voltou por uma leitura nova, o desfeito
  /// fica no lugar de antes: desfazer é voltar ao que era.
  void restore(PackageEntry entry) {
    final id = entry.shipmentId;
    final arrival = _removedAt.remove(id) ?? _arrival[id] ?? _arrivals++;
    _arrival[id] = arrival;
    final kept = [..._entries.values.where((e) => e.shipmentId != id)];
    final later = kept.indexWhere((e) => _arrival[e.shipmentId]! > arrival);
    kept.insert(later < 0 ? kept.length : later, entry);
    _entries
      ..clear()
      ..addEntries([for (final e in kept) MapEntry(e.shipmentId, e)]);
  }

  PackageEntry? operator [](String shipmentId) => _entries[shipmentId];

  /// Do mais recente para o mais antigo.
  List<PackageEntry> get entries => _entries.values.toList().reversed.toList();

  bool get isEmpty => _entries.isEmpty;

  int get total => _entries.length;

  int count(PackageType type) =>
      _entries.values.where((entry) => entry.type == type).length;

  /// Os "?": contam no total e em nenhum tipo.
  int get untyped =>
      _entries.values.where((entry) => entry.type == null).length;

  /// Pacotes em "A conferir", cada um uma vez, mesmo com duas razões.
  int get toCheck => _entries.values.where((entry) => entry.needsCheck).length;

  /// Pacotes com a razão [reason] — a linha de cada grupo na revisão.
  int countReason(CheckReason reason) => _entries.values
      .where((entry) => entry.checkReasons.contains(reason))
      .length;

  /// Algum pacote tem bairro pelo CEP: é quando o crédito da tabela aparece.
  bool get usedCepTable =>
      _entries.values.any((entry) => entry.cepBairro != null);

  /// Mesmo prédio é uma parada. Pacote sem chave é parada própria — o erro
  /// vai para o lado de **mais** paradas, que a revisão mostra e deixa
  /// corrigir, em vez de juntar dois endereços num só.
  int get stops {
    final keys = <String>{};
    var alone = 0;
    for (final entry in _entries.values) {
      final key = entry.stopKey;
      if (key == null) {
        alone++;
      } else {
        keys.add(key);
      }
    }
    return keys.length + alone;
  }

  /// Bairro → pacotes, do que mais recebeu para o que menos recebeu; empate
  /// pelo nome, para a ordem não dançar entre dois redesenhos.
  ///
  /// É a ordem que vai para `adress`: `reconcileDistribution` corta a partir
  /// do **fim** quando precisa, e o fim é o bairro de menos pacotes.
  ///
  /// O bairro só pelo CEP entra, marcado na revisão (D3); o conflito não
  /// tem bairro, e não entra.
  Map<String, int> get pacotesPorBairro {
    final counts = <String, int>{};
    for (final entry in _entries.values) {
      final bairro = entry.bairro;
      if (bairro == null) continue;
      counts.update(bairro, (value) => value + 1, ifAbsent: () => 1);
    }

    final ordered = counts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    return {for (final entry in ordered) entry.key: entry.value};
  }

  List<String> get bairros => pacotesPorBairro.keys.toList();

  /// Pacotes que contam e não têm bairro da lista.
  int get withoutBairro =>
      _entries.values.where((entry) => entry.bairro == null).length;

  /// O que o OCR leu e não casou com a lista, com quantos pacotes cada — para
  /// a revisão dizer "2 pacotes em 'Água Fria'" em vez de esconder o buraco.
  /// Quando o leiaute da etiqueta mudar, é este número que avisa.
  ///
  /// Só o "fora da lista" de verdade ([CheckReason.semBairro]). Conflito e
  /// cidade que não bate têm razão própria, e '"Cocó", que não está na
  /// lista' seria falso.
  Map<String, int> get unmatchedBairros {
    final counts = <String, int>{};
    for (final entry in _entries.values) {
      final raw = entry.rawBairro;
      if (raw == null || !entry.checkReasons.contains(CheckReason.semBairro)) {
        continue;
      }
      counts.update(raw, (value) => value + 1, ifAbsent: () => 1);
    }
    return counts;
  }
}

/// O que a revisão manda gravar na rota.
class PackageLoad {
  const PackageLoad({
    required this.packages,
    required this.stops,
    required this.bairros,
    required this.pacotesPorBairro,
  });

  final int packages;
  final int stops;

  /// Vai para `adress` e **substitui** os bairros do agendamento.
  final List<String> bairros;

  final Map<String, int> pacotesPorBairro;
}

/// A carga como a revisão a deixou: os números que o entregador conferiu e os
/// bairros que ele manteve.
///
/// A contagem por bairro passa por [reconcileDistribution], a mesma regra que
/// o formulário aplica depois: bairro tirado na revisão leva a parte dele para
/// o rateio, e um total corrigido para baixo corta a partir do bairro de menos
/// pacotes. Sem isso, a rota sairia daqui gravando 87 pacotes "medidos" numa
/// carga que o entregador acabou de dizer que tem 85.
PackageLoad loadOf(
  PackageSession session, {
  required int packages,
  required int stops,
  required List<String> bairros,
}) => PackageLoad(
  packages: packages,
  stops: stops,
  bairros: List.unmodifiable(bairros),
  pacotesPorBairro: reconcileDistribution(
    distribution: session.pacotesPorBairro,
    bairros: bairros,
    total: packages,
  ),
);

/// Quando um pacote já lido, e ainda com algo faltando, ganha outra olhada.
///
/// Logo depois da leitura, até [burst] olhadas seguidas dentro de
/// [burstWindow]: os quadros seguintes do mesmo enquadramento costumam
/// completar a letra. Passada a rajada, **uma olhada a cada [interval]**
/// enquanto faltar algo ([PackageEntry.wantsAnotherLook]) — o entregador que
/// ajusta a etiqueta para pegar outro ângulo está pedindo outra leitura, e
/// antes disso o pacote virava "Já lido" para sempre.
///
/// Passada a rajada, **só a etiqueta apresentada** é relida: a única com o
/// QR inteiro dentro da mira ([pickLabel]). No CD os pacotes ficam
/// empilhados, e o QR da vizinha incompleta decodifica no canto do quadro;
/// relida, ela levaria o endereço da etiqueta que está na mão — o OCR acha
/// o endereço no quadro, não ao lado do QR.
///
/// O custo é por pacote: uma olhada por [interval], e uma olhada sem a
/// letra são até cinco OCRs (o quadro e os recortes da tarja). Só a
/// etiqueta apresentada passa da rajada, então é um pacote por vez.
///
/// Só decide **se** olha. O que a olhada traz passa pela mesma
/// [PackageSession.add] de sempre: preenche o que falta, nunca troca o que
/// já foi lido, e a escolha do entregador vence.
class LookBudget {
  LookBudget({
    this.burst = 3,
    this.burstWindow = const Duration(milliseconds: 1500),
    this.interval = const Duration(seconds: 1),
  });

  final int burst;
  final Duration burstWindow;
  final Duration interval;

  final _looks = <String, _Looks>{};

  /// Se o pacote [entry], visto de novo em [now], ganha outra leitura.
  ///
  /// [presented]: ele é a etiqueta apresentada — sozinha, com o QR inteiro
  /// na mira, e nenhum outro código encostando nela. [cardPackage]: ele é o
  /// pacote do cartão, e nenhuma **outra** etiqueta está apresentada.
  ///
  /// A rajada vale para os dois — ela existe porque o pacote acabou de ser
  /// lido e ainda estaria na mão, e o do cartão é esse. Passada a rajada, só
  /// o apresentado. Sem olhada registrada — o pacote que voltou pelo
  /// "Desfazer", depois de [forget] — só o apresentado, e a olhada abre uma
  /// rajada nova.
  bool allows(
    PackageEntry entry,
    DateTime now, {
    required bool presented,
    bool cardPackage = false,
  }) {
    if (!entry.wantsAnotherLook) return false;

    final looks = _looks[entry.shipmentId];
    if (looks == null) return presented;
    if (looks.count < burst && now.difference(looks.first) < burstWindow) {
      return presented || cardPackage;
    }
    return presented && now.difference(looks.last) >= interval;
  }

  /// Uma leitura do pacote [id] terminou em [now].
  void spend(String id, DateTime now) {
    final looks = _looks.putIfAbsent(id, () => _Looks(now));
    looks.count++;
    looks.last = now;
  }

  /// O pacote saiu da carga: o que ele gastou não vale para quando voltar.
  void forget(String id) => _looks.remove(id);
}

class _Looks {
  _Looks(this.first) : last = first;

  final DateTime first;
  DateTime last;
  int count = 0;
}

/// Qual etiqueta da captura ler agora — no máximo uma, porque o OCR é um
/// por vez —, ou o que o cartão diz quando nenhuma.
///
/// **A etiqueta apresentada** é a que está na mão: a única da captura com o
/// QR inteiro dentro da mira ([windowForRead]), e nenhum outro código de
/// envio encostando nela ([codes], [codeTouches]). Duas na mira, ou o código
/// de cima de outra encostando, e nenhuma é apresentada — o QR da etiqueta
/// na mão pode não ter decodificado naquele quadro.
///
/// Nesta ordem:
/// 1. **Pacote novo**, o apresentado antes dos outros. Uma releitura nunca
///    ocupa o OCR enquanto há pacote por contar no quadro.
/// 2. **Outra olhada** num já lido, pelo [LookBudget]: o apresentado, ou,
///    na rajada logo depois da leitura, o pacote do cartão ([cardId]) quando
///    nenhum outro está apresentado. No CD os pacotes ficam empilhados, e o
///    QR da vizinha decodifica no canto do quadro; relida, ela levaria o
///    endereço da etiqueta que está na mão — o OCR acha o endereço no
///    quadro, não ao lado do QR.
/// 3. O que o cartão diz, **pelo apresentado** primeiro: "tirado da carga"
///    ou "Já lido". Sem apresentado, o pacote do cartão, se está na captura;
///    senão o primeiro tirado, ou o primeiro já lido. Um tirado da carga
///    ainda à vista nunca toma o cartão do pacote na mão.
({LabelIdentity? read, bool presented, String? removed, String? repeated})
pickLabel(
  List<LabelIdentity> labels, {
  required PackageSession session,
  required Set<String> removed,
  required LookBudget budget,
  required Rect? window,
  required DateTime now,
  List<ScannedCode> codes = const [],
  String? cardId,
}) {
  final inWindow = [
    for (final label in labels)
      if (windowForRead(label, window) != null) label.shipmentId,
  ];
  final touching = {
    for (final code in codes)
      if (codeTouches(code, window)) ?shipmentIdOfCode(code),
  };
  final presentedId =
      inWindow.length == 1 && touching.every((id) => id == inWindow.single)
      ? inWindow.single
      : null;

  final ordered = [
    ...labels.where((label) => label.shipmentId == presentedId),
    ...labels.where((label) => label.shipmentId != presentedId),
  ];

  ({LabelIdentity? read, bool presented, String? removed, String? repeated})
  read(LabelIdentity label) => (
    read: label,
    presented: label.shipmentId == presentedId,
    removed: null,
    repeated: null,
  );

  for (final label in ordered) {
    final id = label.shipmentId;
    if (!removed.contains(id) && session[id] == null) return read(label);
  }

  for (final label in ordered) {
    final id = label.shipmentId;
    final entry = session[id];
    if (entry == null || removed.contains(id)) continue;
    final allowed = budget.allows(
      entry,
      now,
      presented: id == presentedId,
      cardPackage: id == cardId && (presentedId == null || presentedId == id),
    );
    if (allowed) return read(label);
  }

  ({LabelIdentity? read, bool presented, String? removed, String? repeated})
  card(String id) => (
    read: null,
    presented: false,
    removed: removed.contains(id) ? id : null,
    repeated: removed.contains(id) ? null : id,
  );

  final ids = [for (final label in labels) label.shipmentId];
  if (presentedId != null) return card(presentedId);
  if (cardId != null && ids.contains(cardId)) return card(cardId);
  for (final id in ids) {
    if (removed.contains(id)) return card(id);
  }
  for (final id in ids) {
    if (session[id] != null) return card(id);
  }
  return (read: null, presented: false, removed: null, repeated: null);
}
