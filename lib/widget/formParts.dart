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
import 'package:iter/widget/chartCard.dart';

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

/// O cartão branco com o contexto do formulário: data, posto, KM.
///
/// Divisória **entre** as linhas, recuada até o texto, e nenhuma depois da
/// última — a borda do cartão já fecha.
class FormDetailCard extends StatelessWidget {
  const FormDetailCard({super.key, required this.rows});

  final List<Widget> rows;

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
                Divider(height: 1, indent: 64, color: Colors.grey.shade200),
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

/// O botão do formulário: o gradiente azul da cabeça, 54 px, canto 16.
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
              child: SizedBox(
                height: 54,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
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
