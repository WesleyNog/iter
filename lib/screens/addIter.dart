import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/Utils/dated.dart';
import 'package:iter/Utils/insucessoBairro.dart';
import 'package:iter/Utils/routeTime.dart';
import 'package:iter/Utils/bairros.dart';
import 'package:iter/Utils/noRouteRule.dart';
import 'package:iter/Utils/routeStyle.dart';
import 'package:iter/Utils/vehicleCost.dart';
import 'package:iter/controller/noRouteRuleController.dart';
import 'package:iter/controller/profileController.dart';
import 'package:iter/controller/routeController.dart';
import 'package:iter/controller/vehicleController.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/services/openWeather.dart';
import 'package:iter/Utils/weather.dart';
import 'package:iter/widget/dataPicker.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/notificationPush.dart';
import 'package:iter/widget/selectAdress.dart';
import 'package:iter/widget/selectInsucessoBairro.dart';
import 'package:iter/widget/weatherPicker.dart';
import 'package:uuid/uuid.dart';

class AddIter extends StatefulWidget {
  const AddIter({
    super.key,
    required this.uid,
    this.route,
    this.ruleLoader,
    this.saver,
    this.weatherLoader,
  });

  /// Só o `uid` é usado aqui — nunca o resto do `User`.
  ///
  /// Mesmo formato de `AddSupply`, e pela mesma razão: um `User` do
  /// FirebaseAuth é classe abstrata com dezenas de membros, e exigi-lo tornava
  /// esta tela impossível de pumpar num teste. Ela é a que carrega a armadilha
  /// do valor cheio × valor líquido, e era a única sem teste nenhum.
  final String uid;

  /// Rota existente = modo edição. `null` = cadastro novo.
  final NewRouteModal? route;

  /// De onde vem o percentual de `norouterule`. `null` = do Firestore.
  ///
  /// Injetável só para o teste alcançar as quatro frases da Sem Rota —
  /// encontrada, ausente, carregando e falhou — sem emulador.
  final Future<int?> Function(Company company)? ruleLoader;

  /// Para onde a rota é gravada. `null` = `RouteController.save`.
  ///
  /// Existe porque o caminho de salvamento não tinha **um** teste, e é onde
  /// mora a invariante mais cara da feature: `value` recebe o líquido e
  /// `noRoutePayment` vai junto. Uma revisão adversarial trocou
  /// `payment?.paid ?? gross` por `gross` neste arquivo e a suíte inteira
  /// continuou verde — 871 testes sem tocar em `_saveRoute`.
  final Future<void> Function(String uid, NewRouteModal route)? saver;

  /// De onde vem o tempo de agora. `null` = `getWeather` em Fortaleza.
  ///
  /// Injetável para o teste alcançar as regras do tempo sem rede: só a rota
  /// nova busca, `null` nunca vira sol, e a escolha manual vence uma resposta
  /// que chega depois dela.
  final Future<CurrentWeather?> Function()? weatherLoader;

  bool get isEditing => route != null;

  @override
  State<AddIter> createState() => _AddIterState();
}

/// Em que pé está a busca de `norouterule/{empresa}`.
///
/// Quatro estados e não um `int?`, porque **"sem regra cadastrada" e "não
/// consegui ler" pedem coisas opostas ao usuário**: um manda cadastrar no
/// console, o outro manda tentar de novo. E a primeira leitura desta coleção num
/// aparelho nunca vem do cache, então offline é o caso comum, não o raro.
enum _RuleState { ocioso, carregando, encontrada, ausente, falhou }

class _AddIterState extends State<AddIter> {
  final _formKey = GlobalKey<FormState>();
  List<String> bairros = bairrosDaRegiao;
  List<String> selectedBairros = [];
  int selectedCompanyIndex = 0;

  /// O enum, e não o nome dele em texto.
  ///
  /// Antes era `String`, e isso formava um contrato de três pontas em texto
  /// puro — o `value` do dropdown, o `route.status.name` da edição e um
  /// `firstWhere` sem `orElse` no salvamento. Qualquer grafia diferente só
  /// estourava no clique de Salvar, com o formulário inteiro preenchido, e caía
  /// no catch genérico virando "Não foi possível salvar a rota".
  StatusRoute status = StatusRoute.agendado;

  DateTime selectedDate = DateTime.now();

  /// O percentual da empresa escolhida, quando a busca encontrou.
  int? _noRoutePercent;
  _RuleState _ruleState = _RuleState.ocioso;

  /// Descarta resposta de busca que chegou depois de outra mais nova.
  ///
  /// Trocar de empresa duas vezes rápido dispara duas leituras, e a primeira
  /// pode voltar por último — gravando o percentual da empresa errada no
  /// documento, sem erro nenhum.
  int _ruleRequest = 0;

  /// `null` = ainda não sei (carregando, sem rede, sem chave). Só o tempo de
  /// verdade preenche isto — antes o valor nascia como `clear` e o sol aparecia
  /// mesmo quando a consulta falhava.
  WeatherType? currentWeather;

  /// Escolha manual manda. Sem isto, a consulta de rede — que pode voltar
  /// depois de o usuário já ter escolhido — desfaria a escolha dele.
  bool _weatherChosenByUser = false;

  /// Se a busca do tempo já voltou — com um céu ou sem saber. Separa
  /// "Consultando…" de "Não deu para saber", que sem isto seriam o mesmo
  /// `null`.
  bool _weatherAnswered = false;

  /// O que a busca automática trouxe, guardado **inteiro**.
  ///
  /// A busca roda ao abrir a tela, quando a rota ainda não tem hora — o usuário
  /// escolhe data e horário depois. Só o `WeatherType` não bastaria: ele
  /// descreve o instante da consulta, e foi assim que uma rota das 08h às 14h,
  /// cadastrada às 21h, ganhou um ícone de lua ao lado do próprio horário que a
  /// desmentia. Com o nascer e o pôr do sol junto, `CurrentWeather.at` responde
  /// sobre o horário da rota.
  CurrentWeather? _fetched;

  /// Quantos pacotes voltaram. Zero é "nenhum": não há um interruptor à
  /// parte, que obrigava a ligar antes de contar e era uma segunda forma de
  /// dizer a mesma coisa.
  int insucessoQnt = 0;

  bool get isInsucessoSelected => insucessoQnt > 0;

  /// Em quais bairros os insucessos aconteceram. Pode cobrir só parte deles —
  /// o que sobra é rateado pelo gráfico.
  Map<String, int> insucessoPorBairro = {};

  /// Quantos pacotes o leitor contou em cada bairro. O formulário **não mostra**
  /// isto e não deixa editar: só carrega de volta o que estava gravado, para o
  /// `set` do save não apagar a medição — ver [_packagesToSave].
  Map<String, int> pacotesPorBairro = {};

  TextEditingController valueController = TextEditingController();
  TextEditingController kmInicialController = TextEditingController();
  TextEditingController kmFinalController = TextEditingController();
  TextEditingController pctInicialController = TextEditingController();
  TextEditingController pctFinalController = TextEditingController();
  TextEditingController searchBairroController = TextEditingController();
  TextEditingController hrInicioController = TextEditingController();
  TextEditingController hrFimController = TextEditingController();

  initState() {
    super.initState();
    // Só busca o tempo em rota nova. Editando, vale o que ficou gravado: a
    // consulta só sabe o céu de agora, e sobrescrever com ele a rota de semana
    // passada seria trocar um dado certo por um errado.
    if (widget.isEditing) {
      _fillFromRoute(widget.route!);
      // Editar uma ida já gravada **não depende** desta busca: o bloco
      // congelado já responde qual percentual vale. Ela existe para o caso de o
      // documento ter vindo sem bloco, e para a linha de baixo poder dizer algo
      // se ele mudar de empresa. Falhar aqui não impede salvar.
      if (status == StatusRoute.semRota) _loadNoRouteRule();
    } else {
      _loadWeather();
    }
  }

  /// Busca `norouterule/{empresa}` para a empresa que está selecionada.
  ///
  /// Só é chamada quando o status é Sem Rota — nenhum outro precisa da regra, e
  /// uma leitura por rascunho salvo seria consulta jogada fora.
  Future<void> _loadNoRouteRule() async {
    final request = ++_ruleRequest;
    final company = Company.values[selectedCompanyIndex];

    setState(() {
      _ruleState = _RuleState.carregando;
      _noRoutePercent = null;
    });

    try {
      final loader = widget.ruleLoader ?? NoRouteRuleController.fetchPercent;
      final percent = await loader(company);
      // `_ruleRequest` mudou: outra empresa foi escolhida enquanto esta
      // resposta vinha, e gravá-la agora carimbaria o percentual errado.
      if (!mounted || request != _ruleRequest) return;

      setState(() {
        _noRoutePercent = percent;
        _ruleState = percent == null
            ? _RuleState.ausente
            : _RuleState.encontrada;
      });
    } catch (e) {
      // A leitura falhou — sem rede, sem permissão, regra não deployada. É
      // **diferente** de não haver regra, e a frase na tela é outra.
      debugPrint('norouterule: não foi possível ler a regra: $e');
      if (!mounted || request != _ruleRequest) return;

      setState(() {
        _noRoutePercent = null;
        _ruleState = _RuleState.falhou;
      });
    }
  }

  /// Troca a empresa selecionada.
  ///
  /// Um método e não `setState` copiado nos três `GestureDetector` do seletor:
  /// instrumentar dois e esquecer um deixaria o percentual da empresa anterior
  /// na tela **e no documento gravado**.
  void _selectCompany(int index) {
    if (index == selectedCompanyIndex) return;

    setState(() => selectedCompanyIndex = index);
    if (status == StatusRoute.semRota) _loadNoRouteRule();
  }

  /// A empresa escolhida agora.
  Company get _company => Company.values[selectedCompanyIndex];

  bool get _isNoRoute => status == StatusRoute.semRota;

  /// O valor cheio digitado — o que a rota pagaria se tivesse rodado.
  double get _grossValue =>
      CurrencyFormatterHelper.parseMoneyToDouble(valueController.text);

  /// O pagamento que **será gravado**, calculado pela mesma função do save.
  ///
  /// Uma função só para a prévia e para a gravação: uma segunda implementação
  /// para a linha da tela mostraria um número e gravaria outro, e o `paid` é
  /// comparado com igualdade exata contra `value`.
  NoRoutePayment? get _noRoutePreview => resolveNoRoutePayment(
    status: status,
    company: _company,
    grossValue: _grossValue,
    existing: widget.route?.noRoutePayment,
    existingCompany: widget.route?.company,
    currentPercent: _noRoutePercent,
  );

  /// Reidrata o formulário com a rota que está sendo editada.
  void _fillFromRoute(NewRouteModal route) {
    final weather = route.weather;
    currentWeather = weather == null || weather.isEmpty
        ? null
        : WeatherType.fromString(weather);

    selectedCompanyIndex = Company.values.indexOf(route.company);
    status = route.status;
    selectedDate = route.startAt;
    selectedBairros = [...?route.adress];
    // Uma rota gravada com insucesso e sem quantidade reabre com 1, como
    // reabria com o interruptor ligado.
    insucessoQnt = (route.isInsucesso ?? false) ? (route.insucessoQnt ?? 1) : 0;
    insucessoPorBairro = {...route.insucessoPorBairro};
    pacotesPorBairro = {...route.pacotesPorBairro};

    // O campo espera o texto já formatado, igual ao que o formatador produz.
    //
    // Numa Sem Rota, `route.value` é o **líquido**: reabrir uma rota de R$ 250
    // mostraria R$ 100 e salvar sem tocar em nada gravaria R$ 40 — composto,
    // uma vez por edição, sem exceção e sem log. O campo fala sempre em valor
    // cheio, e o líquido aparece na linha de baixo.
    valueController.text = CurrencyFormatterHelper.formatDoubleToMoney(
      route.noRoutePayment?.grossValue ?? route.value,
    );
    kmInicialController.text = _kmText(route.kmInitial);
    kmFinalController.text = _kmText(route.kmFinal);
    pctInicialController.text = route.packages?.toString() ?? '';
    pctFinalController.text = route.stops?.toString() ?? '';
    hrInicioController.text = RouteTime.formatTime(route.startAt);
    hrFimController.text = route.endAt == null
        ? ''
        : RouteTime.formatTime(route.endAt!);
  }

  /// Mantém a distribuição coerente com o que a rota tem **agora**.
  ///
  /// Ela fica inválida sem o usuário tocar nela: basta remover um bairro de
  /// "Bairros" ou baixar a quantidade de insucessos depois de distribuir. Por
  /// isso roda a cada mudança nos dois, e não só ao salvar.
  void _syncInsucessoPorBairro() {
    insucessoPorBairro = reconcileDistribution(
      distribution: insucessoPorBairro,
      bairros: selectedBairros,
      total: isInsucessoSelected ? insucessoQnt : 0,
    );
  }

  /// O que vai para o banco.
  ///
  /// Com um bairro só não há escolha a fazer: todos os insucessos são dele.
  /// Gravar isso dá atribuição exata sem custar um toque ao usuário — é por
  /// isso que o campo nem aparece nesse caso.
  Map<String, int> _distributionToSave() {
    if (!isInsucessoSelected) return const {};

    if (selectedBairros.length == 1) {
      return {selectedBairros.first: insucessoQnt};
    }

    return reconcileDistribution(
      distribution: insucessoPorBairro,
      bairros: selectedBairros,
      total: insucessoQnt,
    );
  }

  /// A medição do leitor, ajustada ao que a tela tem agora.
  ///
  /// O save é um `set` do documento inteiro, então o que não for carregado
  /// aqui é **apagado** — e esta tela é por onde a rota lida vira Concluída,
  /// que é quando ela entra no gráfico. A reconciliação é a mesma do
  /// insucesso: bairro tirado da lista leva a parte dele para o rateio, e
  /// baixar Pacotes abaixo do que foi lido corta a partir do último bairro
  /// (o de menos pacotes, pela ordem que o leitor grava).
  Map<String, int> _packagesToSave() => reconcileDistribution(
    distribution: pacotesPorBairro,
    bairros: selectedBairros,
    total: int.tryParse(pctInicialController.text) ?? 0,
  );

  void _loadWeather() async {
    double lat = -3.71722;
    double lon = -38.5434;

    final weather =
        await (widget.weatherLoader ?? () => getWeather(lat, lon))();

    // A consulta é de rede: a tela pode ter saído — ou o usuário já ter
    // escolhido o tempo na mão — antes de ela voltar.
    if (!mounted || _weatherChosenByUser) return;

    setState(() {
      _weatherAnswered = true;
      _fetched = weather;
      currentWeather = weather?.at(_routeStart);
    });
  }

  /// O início da rota como está na tela agora, ou o dia escolhido quando a hora
  /// ainda não foi preenchida — a mesma conta que o salvamento faz.
  DateTime get _routeStart =>
      RouteTime.combine(selectedDate, hrInicioController.text) ?? selectedDate;

  /// Redesenha o tempo automático para o horário que a rota passou a ter.
  ///
  /// A busca já aconteceu — ela roda ao abrir a tela —, então isto não vai à
  /// rede: `CurrentWeather.at` só compara o horário novo com o nascer e o pôr
  /// do sol que vieram junto. Escolha manual manda, e edição não mexe: ali o
  /// tempo é o que está gravado.
  void _syncWeatherWithTime() {
    final fetched = _fetched;
    if (fetched == null || _weatherChosenByUser) return;

    final adjusted = fetched.at(_routeStart);
    if (adjusted == currentWeather) return;

    setState(() => currentWeather = adjusted);
  }

  /// Deixa o usuário corrigir o tempo.
  ///
  /// A rota agendada para amanhã guarda o céu de hoje, e a busca automática não
  /// tem como saber o de amanhã: no dia, quem ajusta é ele.
  Future<void> _pickWeather() async {
    final choice = await showWeatherPicker(context, selected: currentWeather);
    if (choice == null || !mounted) return; // Fechou sem escolher.

    setState(() {
      currentWeather = choice.value;
      _weatherChosenByUser = true;
    });
  }

  /// Campo de hora: abre a roleta do Cupertino e nunca o teclado, então só
  /// entra valor no formato `HH:mm`.
  ///
  /// Início é obrigatório — a rota é agendada já sabendo a que horas começa.
  /// Fim é opcional, porque só se sabe ao terminar.
  Widget _timeField({required bool isStart}) {
    final controller = isStart ? hrInicioController : hrFimController;

    return TextFormField(
      key: Key(isStart ? 'route-start' : 'route-end'),
      controller: controller,
      readOnly: true,
      showCursor: false,
      onTap: () => _pickTime(isStart: isStart),
      style: FormDetailRow.valueStyle,
      // O fim é opcional porque só se sabe ao terminar: o campo vazio diz
      // isso, em vez de um traço que parece esquecimento.
      decoration: _slotDecoration(
        isStart ? 'Início *' : 'Fim',
        hint: isStart ? '—' : 'ao terminar',
      ),
      validator: (value) => isStart && (value == null || value.isEmpty)
          ? 'Informe a hora de início'
          : null,
    );
  }

  /// A caixinha cinza de um campo de meia largura — rótulo pequeno em cima,
  /// valor embaixo. Horário, KM, pacotes e paradas, todos iguais.
  ///
  /// `UnderlineInputBorder`, e não `OutlineInputBorder`: com o contorno, o
  /// rótulo flutua **em cima** da borda, metade para fora da caixa. Sem linha
  /// em repouso; azul no campo em que se digita, vermelha no que tem erro.
  static InputDecoration _slotDecoration(String label, {String hint = '—'}) {
    UnderlineInputBorder line(BorderSide side) => UnderlineInputBorder(
      borderSide: side,
      borderRadius: BorderRadius.circular(10),
    );
    final error = BorderSide(color: Colors.red.shade400, width: 1.5);

    return InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      labelStyle: TextStyle(fontSize: 13, color: Colors.grey.shade600),
      hintText: hint,
      hintStyle: FormDetailRow.valueStyle.copyWith(color: Colors.grey.shade500),
      // A caixa é meia largura: em uma linha só, "Informe a hora de início"
      // saía "Informe a hora …", e a 2× o "ao terminar" saía "ao te…".
      hintMaxLines: 2,
      errorMaxLines: 3,
      filled: true,
      fillColor: Colors.grey.shade100,
      isDense: true,
      contentPadding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      border: line(BorderSide.none),
      enabledBorder: line(BorderSide.none),
      focusedBorder: line(BorderSide(color: Colors.blue.shade700, width: 2)),
      errorBorder: line(error),
      focusedErrorBorder: line(error),
    );
  }

  void _pickTime({required bool isStart}) {
    final controller = isStart ? hrInicioController : hrFimController;
    final current = RouteTime.combine(selectedDate, controller.text);
    final initial = current ?? DateTime.now();

    // Grava já o valor inicial: fechar a roleta sem girar deixaria o campo
    // vazio mesmo com uma hora aparecendo na tela.
    setState(() => controller.text = RouteTime.formatTime(initial));
    if (isStart) _syncWeatherWithTime();

    showCupertinoTimePicker(context, initial, (time) {
      setState(() => controller.text = RouteTime.formatTime(time));
      // Só a hora de início: é ela que o `startAt` guarda e a que decide se a
      // rota rodou de dia ou de noite.
      if (isStart) _syncWeatherWithTime();
    });
  }

  /// O rótulo do botão: o verbo vem do status.
  ///
  /// `switch` sobre o enum e sem `default`: com `default`, o status novo
  /// entregava um botão escrito "Desconhecido Rota". A **cor** deixou de vir do
  /// status — o botão é o azul da paleta, como nos outros formulários, e a cor
  /// do status fica no ícone da faixa.
  String get _buttonLabel {
    if (widget.isEditing) return 'SALVAR ALTERAÇÕES';

    switch (status) {
      case StatusRoute.agendado:
        return 'AGENDAR ROTA';
      case StatusRoute.andamento:
        return 'INICIAR ROTA';
      case StatusRoute.concluido:
        return 'FINALIZAR ROTA';
      case StatusRoute.pago:
        return 'RECEBER ROTA';
      // A ida já aconteceu e já foi paga quando ela é cadastrada: não há o que
      // agendar, iniciar nem receber. Só registrar que houve.
      case StatusRoute.semRota:
        return 'REGISTRAR IDA SEM ROTA';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Editar rota' : 'Nova rota'),
      ),
      // Sem este Form, `_formKey.currentState` é null e a validação nem roda.
      body: Form(
        key: _formKey,
        // `SingleChildScrollView` + `Column`, e não `ListView` como nos outros
        // formulários: o `ListView` só constrói o que está perto da tela, e o
        // `Form` só valida o que está construído. Aqui há validação lá embaixo
        // (o KM final, as paradas) e lá em cima (o valor, a hora de início) —
        // com `ListView`, rolar até o fim e salvar deixaria passar a hora em
        // branco.
        child: SingleChildScrollView(
          // O respiro embaixo é o que o teclado ocupa: sem ele, abrir o teclado
          // no último campo esconderia o botão.
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            32 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _head(),
              const FormSectionLabel('Quando'),
              FormDetailCard(
                key: const Key('route-when'),
                rows: [_dateRow(), _timeRow(), _weatherRow()],
              ),
              FormSectionLabel(
                _isNoRoute ? 'A ida' : 'Para os gráficos',
                trailing: 'Opcional',
              ),
              _metricsCard(),
              const SizedBox(height: 24),
              FormPrimaryButton(
                key: const Key('route-save'),
                label: _buttonLabel,
                onPressed: _saveRoute,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A cabeça azul: o que decide o dinheiro — de quem, em que pé e quanto.
  Widget _head() {
    return FormHeadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormHeadLabel('Empresa'),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final company in Company.values) ...[
                if (company.index > 0) const SizedBox(width: 8),
                Expanded(child: _companyTile(company)),
              ],
            ],
          ),
          const SizedBox(height: 16),
          const FormHeadLabel('Status'),
          const SizedBox(height: 6),
          _statusStrip(),
          const SizedBox(height: 16),
          // Na Sem Rota o campo continua sendo o valor **cheio** — o que a rota
          // pagaria se tivesse rodado. O que entra no bolso é a linha logo
          // abaixo.
          FormHeadLabel(_isNoRoute ? 'Valor cheio da rota' : 'Valor da rota'),
          const SizedBox(height: 2),
          FormHeadMoneyField(
            fieldKey: const Key('route-value'),
            controller: valueController,
            // Sem isto a linha do valor líquido nasce certa e fica
            // permanentemente um caractere atrás: o campo só redesenha a si
            // mesmo, e nada reconstrói a linha enquanto se digita.
            //
            // `onChanged` e não `addListener`: esta `State` não tem `dispose`,
            // e os oito controllers já vazam — não vale acrescentar o nono.
            onChanged: (_) {
              if (_isNoRoute) setState(() {});
            },
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Por favor, insira um valor';
              }
              return null;
            },
          ),
          // Emitida **sempre**, devolvendo um espaço vazio fora da Sem Rota: um
          // `if` que acrescenta ou remove um filho muda a contagem da Column,
          // e um campo recriado perde o foco e a mensagem de validação em
          // exibição.
          _noRouteLine(),
        ],
      ),
    );
  }

  /// Um logo num ladrilho branco.
  ///
  /// O branco atrás é obrigatório: o X azul da Amazon some sobre o azul da
  /// cabeça — o mesmo motivo da pílula branca do filtro de empresas. O
  /// escolhido fica cheio, com sombra e um ✓; os outros, esmaecidos. O logo
  /// não diz nada ao leitor de tela, então o ladrilho diz o nome e se está
  /// escolhido.
  Widget _companyTile(Company company) {
    final selected = company == _company;
    final radius = BorderRadius.circular(14);

    return Semantics(
      button: true,
      selected: selected,
      label: companyLabel(company),
      child: Opacity(
        opacity: selected ? 1 : 0.55,
        child: Material(
          color: Colors.white,
          borderRadius: radius,
          elevation: selected ? 3 : 0,
          child: InkWell(
            key: Key('route-company-${company.name}'),
            borderRadius: radius,
            onTap: () => _selectCompany(company.index),
            child: SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Center(
                      child: Image.asset(
                        companyLogo(company),
                        fit: BoxFit.contain,
                      ),
                    ),
                    if (selected)
                      Positioned(
                        right: -6,
                        top: -6,
                        child: Icon(
                          Icons.check_circle,
                          key: const Key('route-company-check'),
                          size: 16,
                          color: Colors.blue.shade700,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// O status numa faixa que abre a folha dos cinco, como o item da
  /// manutenção.
  ///
  /// Cinco nomes não cabem numa linha de pílulas (com a fonte a 2×, nem
  /// três), e a folha diz o que cada um significa. A cor do status fica aqui,
  /// no ícone sobre o círculo branco — `statusColor` foi escolhida para fundo
  /// branco.
  Widget _statusStrip() {
    final radius = BorderRadius.circular(14);

    return Material(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: radius,
      child: InkWell(
        key: const Key('route-status'),
        borderRadius: radius,
        onTap: _pickStatus,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  statusIcon(status),
                  color: statusColor(status),
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusLabel(status),
                      key: const Key('route-status-label'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      statusMeaning(status),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.expand_more, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }

  /// A folha com os cinco status, o atual marcado.
  ///
  /// Até 85% da tela e rolável, como a do item da manutenção: com a fonte do
  /// sistema aumentada os cinco não cabem.
  Future<void> _pickStatus() async {
    final blue = Colors.blue.shade700;

    final chosen = await showModalBottomSheet<StatusRoute>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
        ),
        child: SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 8),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Em que pé está a rota?',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              for (final value in StatusRoute.values)
                ListTile(
                  key: Key('route-status-${value.name}'),
                  leading: CircleAvatar(
                    backgroundColor: statusColor(value).withValues(alpha: 0.14),
                    child: Icon(
                      statusIcon(value),
                      color: statusColor(value),
                      size: 20,
                    ),
                  ),
                  title: Text(
                    statusLabel(value),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(statusMeaning(value)),
                  trailing: value == status
                      ? Icon(Icons.check, color: blue)
                      : null,
                  selected: value == status,
                  // O azul do formulário, e não o roxo do tema.
                  selectedColor: blue,
                  onTap: () => Navigator.pop(sheetContext, value),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;

    setState(() => status = chosen);
    // A regra só é buscada quando ela passa a valer. Escolher Sem Rota de novo
    // **também** busca, como o menu de antes fazia: é o "tente de novo" da
    // linha que diz que a leitura falhou, sem precisar trocar de empresa.
    if (chosen == StatusRoute.semRota) _loadNoRouteRule();
  }

  /// A data com o nome do dia: hoje, ontem e amanhã, ou o dia da semana.
  Widget _dateRow() {
    return FormDetailRow(
      key: const Key('route-date'),
      icon: Icons.calendar_today_outlined,
      label: 'Data',
      value: routeDayLabel(selectedDate, now: DateTime.now()),
      onTap: () => showCupertinoDatePicker(context, selectedDate, (newDate) {
        setState(() => selectedDate = newDate);
        // A data mudou: o dia da rota pode ter deixado de ser o da consulta, e
        // com ele o nascer e o pôr do sol que decidem se aquele horário é
        // noite.
        _syncWeatherWithTime();
      }),
    );
  }

  /// Início e fim numa linha, e embaixo o que eles dão.
  Widget _timeRow() {
    return FormDetailRow(
      icon: Icons.schedule,
      label: 'Horário',
      hint: _durationHint,
      hintKey: const Key('route-duration'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _timeField(isStart: true)),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 16, 6, 0),
            child: Icon(
              Icons.arrow_forward,
              size: 16,
              color: Colors.grey.shade400,
            ),
          ),
          Expanded(child: _timeField(isStart: false)),
        ],
      ),
    );
  }

  /// "6h30 de rota", e "termina no dia seguinte" quando o fim vira o dia.
  ///
  /// É `RouteTime.resolveEnd` tornada visível — a **mesma** conta que o save
  /// faz, e não uma segunda: um 22:00 → 02:00 é uma rota de 4h, e um fim às
  /// 02:00 que era 14:00 aparece aqui antes de ser gravado. Sem início ou sem
  /// fim, não há duração a dizer.
  String? get _durationHint {
    final start = RouteTime.combine(selectedDate, hrInicioController.text);
    if (start == null) return null;

    final end = RouteTime.resolveEnd(start, hrFimController.text);
    final length = RouteTime.formatDuration(start, end);
    if (end == null || length == null) return null;

    return DateUtils.isSameDay(start, end)
        ? '$length de rota'
        : '$length de rota · termina no dia seguinte';
  }

  /// O tempo como uma linha que diz o que é, tocando para trocar.
  Widget _weatherRow() {
    final line = _weatherLine;

    return FormDetailRow(
      key: const Key('route-weather'),
      icon: Icons.filter_drama_outlined,
      label: 'Tempo',
      hint: line.hint,
      onTap: _pickWeather,
      child: Row(
        children: [
          SizedBox(width: 24, height: 24, child: weatherImage(currentWeather)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              line.text,
              key: const Key('route-weather-label'),
              style: line.muted
                  ? FormDetailRow.valueStyle.copyWith(
                      color: Colors.grey.shade500,
                    )
                  : FormDetailRow.valueStyle,
            ),
          ),
        ],
      ),
    );
  }

  /// O que a linha Tempo diz.
  ///
  /// Cinco casos que não se fundem — a regra do `getWeather`: "não deu para
  /// saber" nunca vira sol, e também não vira "consultando", nem "sem
  /// informar", que foi uma escolha. A dica só aparece no tempo que a busca
  /// trouxe, porque ele é o céu de **agora**: numa rota de semana passada, é
  /// isso que avisa para trocar.
  ({String text, bool muted, String? hint}) get _weatherLine {
    final weather = currentWeather;
    if (weather != null) {
      final fetched = !widget.isEditing && !_weatherChosenByUser;
      return (
        text: weatherLabel(weather),
        muted: false,
        hint: fetched ? 'Consultado agora, no horário da rota' : null,
      );
    }
    if (_weatherChosenByUser) {
      return (text: 'Sem informar', muted: true, hint: null);
    }
    // A edição não busca: o tempo é o gravado, e esta rota não tem.
    if (widget.isEditing) {
      return (text: 'Não registrado', muted: true, hint: null);
    }
    if (!_weatherAnswered) {
      return (text: 'Consultando…', muted: true, hint: null);
    }
    return (
      text: 'Não deu para saber',
      muted: true,
      hint: 'Toque para escolher',
    );
  }

  /// O que alimenta os gráficos — ou, na Sem Rota, só o KM da ida.
  ///
  /// Na Sem Rota, pacotes, paradas, bairros e insucessos **somem**: o save não
  /// grava nenhum deles numa ida sem rota, e mostrar um campo que não vai ser
  /// gravado é a tela prometendo o que o save não cumpre. Somem sem apagar —
  /// controllers e listas continuam na `State`, e voltar a Concluído traz tudo
  /// de volta. Fora da árvore, os validadores deles também não rodam: paradas
  /// em branco não impedem registrar uma ida que não grava paradas.
  Widget _metricsCard() {
    return FormDetailCard(
      key: const Key('route-metrics'),
      rows: [
        _kmRow(),
        if (_isNoRoute)
          FormDetailRow(
            key: const Key('route-no-route-note'),
            icon: Icons.info_outline,
            child: Text(
              'Numa ida sem rota só o KM conta: pacotes, paradas, bairros e '
              'insucessos não são gravados.',
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
            ),
          )
        else ...[
          _packagesRow(),
          _bairrosRow(),
          _failuresRow(),
          // Com 0 ou 1 bairro não há distribuição a fazer: sem bairro não há
          // onde atribuir, e com um só o save já atribui tudo a ele.
          if (isInsucessoSelected && selectedBairros.length > 1)
            _distributionRow(),
        ],
      ],
    );
  }

  Widget _kmRow() {
    return FormDetailRow(
      icon: Icons.speed,
      label: 'KM do painel',
      hint: _kmHint,
      hintKey: const Key('route-km-driven'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextFormField(
              key: const Key('route-km-start'),
              controller: kmInicialController,
              keyboardType: TextInputType.number,
              style: FormDetailRow.valueStyle,
              decoration: _slotDecoration('Inicial'),
              // A dica dos km rodados acompanha o que se digita.
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextFormField(
              key: const Key('route-km-end'),
              controller: kmFinalController,
              keyboardType: TextInputType.number,
              style: FormDetailRow.valueStyle,
              decoration: _slotDecoration('Final'),
              onChanged: (_) => setState(() {}),
              validator: (value) {
                if ((value == null || value.isEmpty) &&
                    kmInicialController.text.isNotEmpty) {
                  return 'Informe o KM final';
                }
                return null;
              },
            ),
          ),
        ],
      ),
    );
  }

  /// "63 km rodados" — ou, quando o final não passa do inicial, o aviso em vez
  /// de um número negativo. Pega na hora um 12.880 digitado no lugar de
  /// 128.800. O save não muda: grava o que foi digitado, como sempre gravou.
  String? get _kmHint {
    final start = _parseKm(kmInicialController.text);
    final end = _parseKm(kmFinalController.text);
    if (start == null || end == null) return null;

    final driven = end - start;
    if (driven <= 0) return 'O KM final não passa do inicial';

    // Só aqui se arredonda: a diferença de dois decimais traz ruído de ponto
    // flutuante (48273,3 − 48210 = 63,30000000000291), e isto só se mostra.
    final tenths = (driven * 10).round() / 10;
    return '${_kmText(tenths)} km rodados';
  }

  /// O KM digitado, com vírgula ou ponto — a mesma leitura do save.
  static double? _parseKm(String text) =>
      double.tryParse(text.replaceAll(',', '.'));

  /// O KM como se digita: 48210, e não "48210.0"; 48273,5 com vírgula.
  ///
  /// **Exato**, nunca arredondado: o campo reabre com o que está gravado, e
  /// salvar sem tocar em nada não pode trocar o número. Zero reabre vazio —
  /// o save grava `0.0` quando o campo fica em branco, e reabrir "0" diria
  /// que alguém digitou um hodômetro zerado.
  static String _kmText(double? km) {
    if (km == null || km == 0) return '';
    if (km == km.roundToDouble()) return km.toInt().toString();
    return km.toString().replaceAll('.', ',');
  }

  Widget _packagesRow() {
    return FormDetailRow(
      icon: Icons.inventory_2_outlined,
      label: 'Pacotes e paradas',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextFormField(
              key: const Key('route-packages'),
              controller: pctInicialController,
              keyboardType: TextInputType.number,
              style: FormDetailRow.valueStyle,
              decoration: _slotDecoration('Pacotes'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextFormField(
              key: const Key('route-stops'),
              controller: pctFinalController,
              keyboardType: TextInputType.number,
              style: FormDetailRow.valueStyle,
              decoration: _slotDecoration('Paradas'),
              validator: (value) {
                if ((value == null || value.isEmpty) &&
                    pctInicialController.text.isNotEmpty) {
                  return 'Informe as paradas';
                }
                return null;
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _bairrosRow() {
    return FormDetailRow(
      key: const Key('route-bairros'),
      icon: Icons.map_outlined,
      label: 'Bairros',
      value: selectedBairros.isEmpty
          ? 'Escolher os bairros'
          : bairrosLine(selectedBairros),
      muted: selectedBairros.isEmpty,
      onTap: () => showBairrosMultiSelect(
        context,
        bairros,
        selectedBairros,
        searchBairroController,
        // Bairro retirado da rota não pode continuar com insucesso atribuído
        // a ele.
        (fn) => setState(() {
          fn();
          _syncInsucessoPorBairro();
        }),
      ),
    );
  }

  /// A quantidade e o contador, numa linha só.
  Widget _failuresRow() {
    final count = insucessoQnt;

    return FormDetailRow(
      icon: Icons.assignment_return_outlined,
      label: 'Insucessos',
      child: Row(
        children: [
          Expanded(
            child: Text(
              switch (count) {
                0 => 'Nenhum',
                1 => '1 pacote',
                _ => '$count pacotes',
              },
              key: const Key('route-failures-label'),
              style: count == 0
                  ? FormDetailRow.valueStyle.copyWith(
                      color: Colors.grey.shade500,
                    )
                  : FormDetailRow.valueStyle,
            ),
          ),
          _stepButton(
            key: const Key('route-failures-minus'),
            icon: Icons.remove,
            tooltip: 'Um insucesso a menos',
            // Baixar o total corta o excesso já distribuído, a partir do fim;
            // chegar a zero apaga a distribuição.
            onPressed: count > 0
                ? () => setState(() {
                    insucessoQnt--;
                    _syncInsucessoPorBairro();
                  })
                : null,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 36),
            child: Text(
              '$count',
              key: const Key('route-failures-count'),
              textAlign: TextAlign.center,
              style: FormDetailRow.valueStyle,
            ),
          ),
          _stepButton(
            key: const Key('route-failures-plus'),
            icon: Icons.add,
            tooltip: 'Um insucesso a mais',
            onPressed: count < 999
                ? () => setState(() => insucessoQnt++)
                : null,
          ),
        ],
      ),
    );
  }

  static Widget _stepButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      key: key,
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 18),
      style: IconButton.styleFrom(
        backgroundColor: Colors.blue.shade50,
        foregroundColor: Colors.blue.shade700,
        disabledBackgroundColor: Colors.grey.shade100,
        disabledForegroundColor: Colors.grey.shade400,
      ),
    );
  }

  /// Fechada, a linha já diz o andamento — distribuir tudo é opcional, e o que
  /// sobrar continua sendo rateado pelo gráfico.
  Widget _distributionRow() {
    final left = remainingFailures(insucessoQnt, insucessoPorBairro);
    final distributed = insucessoQnt - left;

    return FormDetailRow(
      key: const Key('route-failures-where'),
      icon: Icons.wrong_location_outlined,
      label: 'Onde foram os insucessos',
      value: distributed == 0
          ? 'Distribuir pelos bairros'
          : '$distributed de $insucessoQnt distribuídos',
      muted: distributed == 0,
      onTap: () => showInsucessoBairroSelect(
        context,
        selectedBairros,
        insucessoPorBairro,
        insucessoQnt,
        setState,
      ),
    );
  }

  /// A linha que diz quanto vai ser gravado numa Sem Rota — e por quê.
  ///
  /// Fora da Sem Rota devolve um espaço vazio em vez de sumir: ver o comentário
  /// na chamada. As quatro frases são quatro pedidos diferentes, e colapsá-las
  /// mandaria o entregador sem sinal cadastrar no console uma regra que já está
  /// lá.
  Widget _noRouteLine() {
    if (status != StatusRoute.semRota) return const SizedBox(height: 0);

    final payment = _noRoutePreview;

    final (String message, bool isProblem) = switch (payment) {
      // O percentual pode ser o da regra de hoje ou o congelado na rota que
      // está sendo editada — `_noRoutePreview` decide, e é a mesma função que o
      // save usa, então o número aqui é literalmente o que vai para o banco.
      final NoRoutePayment p => (
        'Sem rota: a ${companyLabel(_company)} paga ${p.percent}% → '
            '${CurrencyFormatterHelper.formatMoney(p.paid)}',
        false,
      ),
      _ when _grossValue <= 0 => (
        'Informe o valor cheio da rota para calcular o pagamento.',
        false,
      ),
      _ when _ruleState == _RuleState.carregando => (
        'Buscando a regra de pagamento…',
        false,
      ),
      _ when _ruleState == _RuleState.falhou => (
        'Não foi possível ler a regra de pagamento. Tente de novo.',
        true,
      ),
      _ => (
        'Sem regra de pagamento cadastrada para a ${companyLabel(_company)}.',
        true,
      ),
    };

    // O problema impede salvar, então se lê como o erro do valor: o vermelho
    // do Material, sobre o azul, tem contraste perto de 1:1.
    if (isProblem) {
      return FormHeadError(message, textKey: const Key('no-route-line'));
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.do_not_disturb_on_outlined,
            size: 16,
            color: Colors.white.withValues(alpha: 0.8),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              key: const Key('no-route-line'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Anexa a provisão à rota que está sendo salva.
  ///
  /// Só busca o veículo quando a rota está concluída ou paga: rota agendada não
  /// provisiona nada, e uma leitura no Firestore a cada rascunho salvo seria
  /// consulta jogada fora.
  ///
  /// Quem decide o que fazer é `resolveProvision` — inclusive **manter** o que
  /// já estava gravado quando o KM e o veículo não mudaram, que é o que impede
  /// uma correção de hoje reescrever o lucro de junho.
  Future<NewRouteModal> _withProvision(NewRouteModal draft) async {
    // `hasRun` e não a condição repetida: esta linha roda **antes** de
    // `resolveProvision` e curto-circuita, então enquanto ela não conhecesse a
    // Sem Rota, corrigir só o `vehicleCost.dart` não provisionava uma sequer.
    if (!draft.hasRun) return draft.withProvision(null);

    Vehicle? vehicle;
    try {
      vehicle = await VehicleController.fetchActive(widget.uid);
    } catch (e) {
      // Falha ao ler o veículo não pode impedir de salvar a rota: o dado da
      // rota é do usuário, a provisão é conveniência.
      debugPrint('Não foi possível ler o veículo em uso: $e');
    }

    if (vehicle == null && draft.provision == null && mounted) {
      showNotification(
        context: context,
        type: 'info',
        msg: 'Cadastre um veículo para o app calcular a provisão desta rota.',
      );
    }

    return draft.withProvision(
      resolveProvision(
        route: draft,
        existing: widget.route?.provision,
        vehicle: vehicle,
      ),
    );
  }

  /// Reconta o que os amigos conseguem ver depois de gravar a rota.
  ///
  /// Recalculado da lista inteira, nunca incrementado: `FieldValue.increment`
  /// derivaria na primeira rota editada, e um número público que discorda da
  /// origem, sem ninguém poder auditar, é pior do que número nenhum.
  ///
  /// Editar a data manda **dois** meses: o novo e aquele de onde a rota saiu.
  /// Sem o segundo, o mês antigo continuaria contando uma rota que não está
  /// mais lá.
  Future<void> _republishStats(NewRouteModal saved) async {
    try {
      final routes = await RouteController.fetchAll(widget.uid);
      await ProfileController.refreshAfterRoute(
        uid: widget.uid,
        routes: routes,
        months: {saved.startAt, ?widget.route?.startAt},
      );
    } catch (e) {
      debugPrint('profiles: números públicos não republicados: $e');
    }
  }

  /// Se a Sem Rota pode ser gravada — e, quando não pode, diz o que falta.
  ///
  /// O guarda é **"não há pagamento resolvido"**, e não "não tem percentual em
  /// mãos": corrigir uma ida de junho chega ao formulário sem a regra carregada
  /// (o `initState` só a busca, e offline nunca chega), e o bloco congelado já
  /// responde qual percentual vale. Recusar pela falta do percentual tornaria
  /// impossível editar uma rota antiga.
  bool _noRouteIsSavable(NoRoutePayment? payment, double gross) {
    String? problem;

    if (gross <= 0) {
      problem =
          'Informe o valor cheio da rota — o que ela pagaria se tivesse '
          'rodado.';
    } else if (payment == null) {
      problem = switch (_ruleState) {
        _RuleState.carregando =>
          'Ainda buscando a regra de pagamento. Aguarde '
              'um instante.',
        _RuleState.falhou =>
          'Não foi possível ler a regra de pagamento. Tente de novo.',
        // Sem regra cadastrada é o caso da Shopee. Um default de 100%
        // superestimaria o ganho e um de 0% apagaria a provisão junto — o app
        // diz o que falta em vez de inventar o número.
        _ =>
          'Sem regra de pagamento cadastrada para a '
              '${companyLabel(_company)}. Cadastre o percentual antes de '
              'registrar esta rota.',
      };
    } else if (payment.paid <= 0) {
      // Só alcançável com valor de centavos e percentual baixo. Deixar passar
      // gravaria uma rota de R$ 0,00, que perde a provisão junto — a gasolina
      // da ida sumiria do custo.
      problem =
          'Com ${payment.percent}% o valor pago sairia R\$ 0,00. '
          'Confira o valor da rota.';
    }

    if (problem == null) return true;

    showNotification(context: context, type: 'error', msg: problem);
    return false;
  }

  Future<void> _saveRoute() async {
    // `currentState` continua podendo ser null se o Form sair da árvore.
    if (!(_formKey.currentState?.validate() ?? false)) {
      showNotification(
        context: context,
        type: 'error',
        msg: 'Por favor, preencha todos os campos obrigatórios.',
      );
      return;
    }

    // O campo é formatado como moeda ("R$ 1.234,56"), então precisa do parse
    // que remove o símbolo e o separador de milhar.
    final gross = _grossValue;

    // O pagamento da Sem Rota, congelado. `null` em qualquer outro status.
    final payment = _noRoutePreview;

    if (status == StatusRoute.semRota && !_noRouteIsSavable(payment, gross)) {
      return;
    }

    // O que vai para `value`: o líquido na Sem Rota, o valor cheio no resto. É
    // isto que faz `summarize`, `companySummary` e o lucro funcionarem sem
    // nenhum deles conhecer a regra de pagamento.
    final value = payment?.paid ?? gross;

    final String now = DateTime.now().toIso8601String();

    final draft = NewRouteModal(
      // Mesmo id = o `set` substitui o documento em vez de criar outro.
      id: widget.route?.id ?? Uuid().v4(),
      company: _company,
      dateRoute:
          '${selectedDate.day.toString().padLeft(2, '0')}/${selectedDate.month.toString().padLeft(2, '0')}/${selectedDate.year}',
      weekday: selectedDate.weekday,
      status: status,
      value: value,
      noRoutePayment: payment,
      kmInitial:
          double.tryParse(kmInicialController.text.replaceAll(',', '.')) ?? 0.0,
      kmFinal:
          double.tryParse(kmFinalController.text.replaceAll(',', '.')) ?? 0.0,
      // Uma ida que não virou rota não carregou pacote, não fez parada e não
      // passou por bairro nenhum — então esses campos **não são gravados**
      // nela, mesmo que estejam preenchidos na tela.
      //
      // O caso que isto conserta: reabrir uma rota Concluída com 120 pacotes e
      // trocar o status para Sem Rota. `_fillFromRoute` deixou os controllers
      // cheios, e sem esta guarda o card passaria a exibir "Pacotes: 120" e
      // "Bairros: Aldeota" embaixo do chip "Sem Rota". Os agregados já estavam
      // protegidos (`realized` e a guarda por inclusão de `summarize`); o que
      // sobrava era o card afirmando o que não aconteceu.
      packages: _isNoRoute ? null : int.tryParse(pctInicialController.text),
      stops: _isNoRoute ? null : int.tryParse(pctFinalController.text),
      adress: _isNoRoute ? const <String>[] : selectedBairros,
      // O validator já garante a hora de início; o `??` só existe porque o
      // tipo é nullable.
      startAt:
          RouteTime.combine(selectedDate, hrInicioController.text) ??
          selectedDate,
      // Fim antes do início significa rota que virou o dia.
      endAt: RouteTime.resolveEnd(
        RouteTime.combine(selectedDate, hrInicioController.text) ??
            selectedDate,
        hrFimController.text,
      ),
      // Sem isto o campo nunca era gravado: o modelo tem `weather` e o card da
      // lista sabe desenhá-lo, mas nenhuma rota chegava a guardar um.
      weather: currentWeather?.name,
      isInsucesso: _isNoRoute ? false : isInsucessoSelected,
      insucessoQnt: _isNoRoute || !isInsucessoSelected ? null : insucessoQnt,
      insucessoPorBairro: _isNoRoute ? const {} : _distributionToSave(),
      pacotesPorBairro: _isNoRoute ? const {} : _packagesToSave(),
      provision: widget.route?.provision,
      createdAt: widget.route?.createdAt ?? now,
    );

    final newRoute = await _withProvision(draft);

    EasyLoading.show(status: 'Salvando rota...').ignore();

    try {
      await (widget.saver ?? RouteController.save)(widget.uid, newRoute);

      // Os números públicos do dono mudaram. Sem `await`: quem está salvando
      // espera a tela fechar, não uma escrita que é conveniência para os
      // amigos — e `refreshAfterRoute` já engole o próprio erro.
      unawaited(_republishStats(newRoute));

      if (!mounted) return;
      showNotification(
        context: context,
        type: 'success',
        msg: widget.isEditing
            ? 'Rota atualizada com sucesso!'
            : 'Rota salva com sucesso!',
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      debugPrint('Erro ao salvar rota: $e');
      if (!mounted) return;
      showNotification(
        context: context,
        type: 'error',
        msg: kDebugMode
            ? 'Falha ao salvar: $e'
            : 'Não foi possível salvar a rota. Tente novamente.',
      );
    } finally {
      await EasyLoading.dismiss();
    }
  }
}
