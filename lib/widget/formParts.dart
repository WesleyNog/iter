/// As peças dos formulários redesenhados: a cabeça azul, o cartão de
/// detalhes e o botão. Ver `docs/specs/redesenho-abastecimento.md`.
///
/// **Um arquivo só para as três**, porque o formulário de abastecimento é o
/// primeiro de uma família — a recarga e a manutenção vêm com o mesmo desenho
/// —, e três cópias do mesmo gradiente são a deriva que o vidro já teve de
/// fechar (`docs/specs/polimento-glass.md`).
///
/// O azul é **daqui**, e não da semente do tema: o tema continua roxo, porque
/// trocá-lo recoloriria toda tela que ainda não foi redesenhada.
library;

import 'package:flutter/material.dart';
import 'package:iter/Utils/currencyFormat.dart';
import 'package:iter/model/vehicle.dart';
import 'package:iter/widget/chartCard.dart';
import 'package:iter/widget/vehicleThumb.dart';

const _ink = Color(0xFF1B1B1F);

/// O gradiente da cabeça e do botão: o mesmo dos gráficos, e não um terceiro
/// azul. A paleta de um card é o conjunto inteiro (ver `ChartPalette`).
List<Color> get _azul => ChartPalette.azul.gradient;

/// A cabeça azul: um card só com o que se digita e se confere — no
/// abastecimento, o veículo, o combustível, o valor, os litros e o preço.
///
/// O mesmo padrão da cabeça do Ranking (`RankingBoard`): os controles moram no
/// card daquilo que eles controlam.
class FormHeadCard extends StatelessWidget {
  const FormHeadCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 18),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const Key('form-head'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _azul,
        ),
        boxShadow: [
          BoxShadow(
            color: _azul.first.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// O rótulo pequeno da cabeça azul: `VALOR`, `LITROS`, `PREÇO DO LITRO`.
///
/// Branco a **80%** e peso 700, e não os 70% do quadro aprovado: o preço mora
/// no canto claro do gradiente (`#42A5F5`), onde 70% ficava fraco.
class FormHeadLabel extends StatelessWidget {
  const FormHeadLabel(this.text, {super.key});

  final String text;

  /// O estilo, para um campo da cabeça usar no próprio rótulo.
  static TextStyle get style => TextStyle(
    color: Colors.white.withValues(alpha: 0.8),
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.1,
  );

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(), style: style);
}

/// O texto da cabeça azul: o número grande, a unidade pequena e o campo sem
/// caixa. Um lugar só, porque o valor e os litros do abastecimento e o valor
/// da manutenção têm de sair iguais.
abstract final class FormHeadText {
  /// O número: branco, peso 800, um pouco mais justo quando é grande.
  static TextStyle number(double size) => TextStyle(
    color: Colors.white,
    fontSize: size,
    fontWeight: FontWeight.w800,
    letterSpacing: size > 30 ? -0.5 : 0,
  );

  /// A unidade depois do número: `L`, `/kWh`.
  static const unit = TextStyle(
    color: Colors.white70,
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );

  /// Campo da cabeça: sem borda, sem preenchimento, colado no rótulo.
  static InputDecoration decoration({
    required String? hint,
    required TextStyle hintStyle,
    String? suffix,
  }) => InputDecoration(
    border: InputBorder.none,
    isDense: true,
    contentPadding: EdgeInsets.zero,
    hintText: hint,
    hintStyle: hintStyle.copyWith(color: Colors.white.withValues(alpha: 0.45)),
    suffixText: suffix,
    suffixStyle: unit,
  );
}

/// O valor em reais da cabeça azul: grande, branco, sem caixa em volta.
///
/// **Encolhe antes de cortar.** Um `FittedBox` não envolve campo de texto (o
/// campo precisa de largura limitada, e o `FittedBox` a tira), então o tamanho
/// da fonte sai da medida do próprio texto, com a escala da fonte do sistema:
/// com ela aumentada, `R$ 1.250,00` a 38 px passa da largura da cabeça. A
/// medida acompanha o controller sozinha: a manutenção não tem por que
/// redesenhar a tela a cada dígito.
///
/// [fieldKey] vai no `TextFormField`, e não aqui: as telas e os testes leem o
/// controller do campo pela chave (`supply-value`, `maintenance-value`).
class FormHeadMoneyField extends StatelessWidget {
  const FormHeadMoneyField({
    super.key,
    required this.controller,
    this.fieldKey,
    this.validator,
    this.onChanged,
  });

  static const fontSize = 38.0;
  static const hint = 'R\$ 0,00';

  final TextEditingController controller;
  final Key? fieldKey;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) =>
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final style = FormHeadText.number(
                fittingSize(
                  context,
                  value.text.isEmpty ? hint : value.text,
                  maxWidth: constraints.maxWidth,
                ),
              );

              return TextFormField(
                key: fieldKey,
                controller: controller,
                keyboardType: TextInputType.number,
                inputFormatters: CurrencyFormatterHelper.getCurrencyFormatter(),
                cursorColor: Colors.white,
                style: style,
                decoration: FormHeadText.decoration(
                  hint: hint,
                  hintStyle: style,
                ),
                // O vermelho do Material sobre o azul tem contraste perto de
                // 1:1.
                errorBuilder: (context, message) => FormHeadError(message),
                onChanged: onChanged,
                validator: validator,
              );
            },
          ),
    );
  }

  /// O maior tamanho, até [fontSize], em que [text] cabe em [maxWidth].
  static double fittingSize(
    BuildContext context,
    String text, {
    required double maxWidth,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: FormHeadText.number(fontSize)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    // A folga do cursor: sem ela, o último dígito cabe medido e corta digitado.
    final available = maxWidth - 8;
    final width = painter.width;
    painter.dispose();

    if (width <= available) return fontSize;
    return (fontSize * available / width).floorToDouble().clamp(16.0, fontSize);
  }
}

/// "Informe o valor" na cabeça azul: branco, peso 700, com ícone, sobre um
/// fundo branco a 18%. O vermelho do erro do Material, ali, some no azul.
///
/// [textKey] vai no `Text`, para quem lê a mensagem pela chave: a linha da
/// Sem Rota é lida como `no-route-line` tanto quando informa quanto quando
/// vira erro.
class FormHeadError extends StatelessWidget {
  const FormHeadError(this.message, {super.key, this.textKey});

  final String message;
  final Key? textKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              key: textKey,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// O veículo na cabeça azul: miniatura, apelido e "marca modelo ·
/// combustível", com "Trocar" quando há outro para escolher.
///
/// Sem veículo escolhido (a edição de um gasto cujo veículo foi excluído, ou
/// de antes de os veículos existirem), a linha diz isso e oferece "Escolher"
/// mesmo com um só, porque o dropdown de antes deixava escolher. Sem veículo
/// cadastrado nenhum, quem chama não monta a linha.
///
/// O que muda quando o veículo muda é de cada tela, em [onPicked]: no
/// abastecimento, o combustível; na manutenção, o aviso da oferta de preço.
class FormVehicleRow extends StatelessWidget {
  const FormVehicleRow({
    super.key,
    required this.vehicles,
    required this.selected,
    required this.emptyLine,
    required this.keyPrefix,
    required this.onPicked,
  });

  final List<Vehicle> vehicles;
  final Vehicle? selected;

  /// A segunda linha sem veículo: "Escolha com qual veículo abasteceu".
  final String emptyLine;

  /// A chave do botão; cada opção da folha leva `<keyPrefix>-<id>`.
  final String keyPrefix;
  final ValueChanged<Vehicle> onPicked;

  /// `Honda Fit EXL 1.5 · Flex`: o modelo e o combustível **do cadastro**.
  static String lineOf(Vehicle vehicle) {
    final brand = Vehicle.brandLabel(vehicle.brandName);
    final model = brand.isEmpty
        ? vehicle.modelName
        : '$brand ${vehicle.modelName}';
    return '$model · ${vehicle.fuel.label}';
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = selected;
    final canPick = vehicle == null || vehicles.length > 1;

    return Row(
      children: [
        VehicleThumb(
          vehicle: vehicle,
          size: 44,
          radius: 12,
          background: Colors.white,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                vehicle?.displayName ?? 'Nenhum veículo',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              // Sem limite de linhas: num veículo que não é flex o
              // combustível só aparece aqui, e ele vem no **fim** da linha —
              // a parte que as reticências cortam. Com duas linhas e a fonte
              // a 2×, "Honda Fit EXL 1.5 Flex 16V 5p Mec · Flex" virava
              // "Honda Fit EXL 1.5 Fle…".
              Text(
                vehicle == null ? emptyLine : lineOf(vehicle),
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
            ],
          ),
        ),
        if (canPick) ...[
          const SizedBox(width: 8),
          _switchButton(context, vehicle == null ? 'Escolher' : 'Trocar'),
        ],
      ],
    );
  }

  Widget _switchButton(BuildContext context, String label) {
    final radius = BorderRadius.circular(20);

    return Material(
      color: Colors.white.withValues(alpha: 0.18),
      borderRadius: radius,
      child: InkWell(
        key: Key(keyPrefix),
        borderRadius: radius,
        onTap: () async {
          final picked = await pickFormVehicle(
            context,
            vehicles: vehicles,
            selected: selected,
            keyPrefix: keyPrefix,
          );
          if (picked == null || !context.mounted) return;
          onPicked(picked);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Icon(Icons.expand_more, color: Colors.white, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

/// O tom de uma [FormHeadPill]: branca com texto azul (a resposta principal),
/// branca translúcida (a outra, e o "Editar"), ou azul sobre o painel branco
/// da imagem.
enum FormHeadPillTone { white, translucent, blue }

/// Uma pílula da cabeça azul: "Sim, é ele" e "Usar minha foto" no cadastro do
/// veículo, "Editar" na lista de veículos.
class FormHeadPill extends StatelessWidget {
  const FormHeadPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.tone = FormHeadPillTone.translucent,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final FormHeadPillTone tone;

  @override
  Widget build(BuildContext context) {
    final azul = ChartPalette.azul.gradient.first;
    final (background, foreground) = switch (tone) {
      FormHeadPillTone.white => (Colors.white, azul),
      FormHeadPillTone.translucent => (
        Colors.white.withValues(alpha: 0.18),
        Colors.white,
      ),
      FormHeadPillTone.blue => (azul, Colors.white),
    };
    final radius = BorderRadius.circular(20);

    return Material(
      color: background,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: foreground),
                const SizedBox(width: 6),
              ],
              Flexible(
                // Com a fonte grande, quebra em duas linhas em vez de cortar
                // "Usar minha foto" em "Usar min…".
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A folha com os veículos, o atual marcado. `null` quando ela fecha sem
/// escolha.
Future<Vehicle?> pickFormVehicle(
  BuildContext context, {
  required List<Vehicle> vehicles,
  required Vehicle? selected,
  required String keyPrefix,
  String title = 'Com qual veículo?',
}) {
  return showModalBottomSheet<Vehicle>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
          for (final vehicle in vehicles)
            ListTile(
              key: ValueKey('$keyPrefix-${vehicle.id}'),
              leading: VehicleThumb(vehicle: vehicle, size: 44, radius: 12),
              title: Text(
                vehicle.displayName,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              // Inteira, pelo mesmo motivo da linha da cabeça: o combustível
              // vem no fim.
              subtitle: Text(FormVehicleRow.lineOf(vehicle)),
              trailing: vehicle.id == selected?.id
                  ? Icon(Icons.check_circle, color: Colors.blue.shade700)
                  : null,
              onTap: () => Navigator.of(sheetContext).pop(vehicle),
            ),
        ],
      ),
    ),
  );
}

/// O cartão branco com o contexto do formulário: data, posto, KM.
///
/// Divisória **entre** as linhas, recuada até o texto, e nenhuma depois da
/// última — a borda do cartão já fecha.
class FormDetailCard extends StatelessWidget {
  const FormDetailCard({super.key, required this.rows, this.indent = 64});

  final List<Widget> rows;

  /// Até onde a divisória recua: o começo do texto das linhas. 64 é o da
  /// [FormDetailRow]; a lista de veículos, com a miniatura maior, passa o
  /// seu.
  final double indent;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      // O `Material` é o que dá ao `InkWell` de cada linha onde desenhar o
      // toque, cortado no canto do cartão.
      child: Material(
        color: Colors.white,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0)
                Divider(height: 1, indent: indent, color: Colors.grey.shade200),
              rows[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Uma linha do [FormDetailCard]: ícone num quadrado azul-claro, rótulo
/// pequeno e, embaixo, o [value] em texto ou um [child] (um campo, o logo do
/// posto).
///
/// Sem [label], o [child] fica sozinho ao lado do ícone, como o "Em casa |
/// Fora de casa" da recarga, que já diz o que é.
///
/// A **seta só aparece com [onTap]**: ela promete que a linha abre alguma
/// coisa, e numa linha com campo seria mentira.
class FormDetailRow extends StatelessWidget {
  const FormDetailRow({
    super.key,
    required this.icon,
    this.label,
    this.value,
    this.child,
    this.hint,
    this.hintKey,
    this.muted = false,
    this.onTap,
  }) : assert(value == null || child == null, 'value ou child, não os dois');

  final IconData icon;
  final String? label;
  final String? value;
  final Widget? child;

  /// Uma linha cinza embaixo, como a dica do KM do painel.
  final String? hint;

  /// A chave do texto de [hint], para quem precisa ler o que ele diz — o
  /// "Combustível: R$ 0,7000/km" do cadastro de veículo.
  final Key? hintKey;

  /// O valor em cinza, como "Escolher posto" antes de haver posto.
  final bool muted;
  final VoidCallback? onTap;

  /// O estilo do valor, para um [child] de texto ficar igual a ele.
  static const valueStyle = TextStyle(
    fontSize: 15.5,
    fontWeight: FontWeight.w600,
    color: _ink,
  );

  /// Um campo como [child]: sem caixa, colado no rótulo, e a [hint] em cinza
  /// no estilo do valor — o "Opcional" fica onde o texto vai ficar.
  static InputDecoration inputDecoration(String hint) => InputDecoration(
    border: InputBorder.none,
    isDense: true,
    contentPadding: EdgeInsets.zero,
    hintText: hint,
    hintStyle: valueStyle.copyWith(color: Colors.grey.shade500),
  );

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: Colors.blue.shade700, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (label != null) ...[
                  Text(
                    label!,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 2),
                ],
                ?child,
                if (value != null)
                  Text(
                    value!,
                    style: muted
                        ? valueStyle.copyWith(color: Colors.grey.shade500)
                        : valueStyle,
                  ),
                if (hint != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    hint!,
                    key: hintKey,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onTap != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Icon(Icons.chevron_right, color: Colors.grey.shade400),
            ),
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

/// A linha "Tenho a nota" dos formulários de gasto.
///
/// Nasce desligada em todo gasto novo: ligada por padrão, o app afirmaria um
/// comprovante que ninguém viu. Quem decide isso é a tela, e aqui só se
/// desenha. Ver `docs/specs/relatorio-mei.md`.
///
/// A linha inteira recebe o toque, e não só o interruptor. Por fora do
/// [FormDetailRow], porque o `onTap` dele desenha a seta que promete abrir
/// outra tela.
class FormInvoiceRow extends StatelessWidget {
  const FormInvoiceRow({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        child: FormDetailRow(
          icon: Icons.receipt_long_outlined,
          hint: 'Nota ou cupom guardado, para o Imposto de Renda',
          child: Row(
            children: [
              const Expanded(
                child: Text('Tenho a nota', style: FormDetailRow.valueStyle),
              ),
              Switch(
                value: value,
                onChanged: onChanged,
                activeTrackColor: Colors.blue.shade700,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// O rótulo de uma seção, em cima do seu [FormDetailCard]: `VEÍCULO`,
/// `COMBUSTÍVEL`. Ver `docs/specs/redesenho-cadastro-veiculo.md`.
///
/// Com [trailing], um valor à direita na mesma linha: a soma das peças, que
/// diz quanto a seção pesa quando a cabeça azul já saiu da tela.
class FormSectionLabel extends StatelessWidget {
  const FormSectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 20, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(
                color: Colors.blue.shade700,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

/// O botão do formulário: o gradiente azul da cabeça, canto 16, e **pelo
/// menos** 54 px de altura.
///
/// Mínima, e não fixa: com a fonte do sistema a 2×, "REGISTRAR ABASTECIMENTO"
/// quebra em duas linhas, e nos 54 px fixos a segunda era cortada. O botão
/// cresce, e a fonte que o motorista aumentou continua do tamanho que ele
/// pediu.
///
/// [onPressed] `null` desabilita, como num `FilledButton`: o formulário passa
/// `null` enquanto salva, para o segundo toque não gravar de novo. O
/// "carregando" é o `EasyLoading` de sempre, por cima da tela.
class FormPrimaryButton extends StatelessWidget {
  const FormPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(16);

    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(colors: [_azul[0], _azul[1]]),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: _azul.first.withValues(alpha: 0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : const [],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onPressed,
              borderRadius: radius,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 54),
                // `heightFactor: 1`: a altura é a do rótulo, até o mínimo, e
                // não a que o pai oferecer.
                child: Center(
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// O − e o + de um contador: fundo azul-claro, ícone no azul do formulário, e
/// cinza quando não há para onde ir.
///
/// O mesmo nos dois lugares que contam insucessos — a linha do formulário da
/// rota e a folha que os distribui pelos bairros —, para que o botão que soma
/// na folha seja, à vista, o mesmo que somou na linha.
class FormStepButton extends StatelessWidget {
  const FormStepButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;

  /// `null` desabilita: no zero, o −; sem nada a distribuir, o +.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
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
}
