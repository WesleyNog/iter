import 'package:flutter/material.dart';
import 'package:iter/Utils/packageLabel.dart';
import 'package:iter/Utils/packageSession.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:iter/widget/packageList.dart';

// O destaque de cada tipo mora com as cores do leitor; quem já o importava
// daqui continua importando.
export 'package:iter/Utils/packageStyle.dart' show ChipEmphasis, emphasisOf;

/// A contagem por cima da câmera: total, paradas, cada tipo, os bairros e o
/// Finalizar.
///
/// Tocar no total abre a lista inteira; tocar num tipo abre a lista só
/// daquele tipo — é assim que se acha a agência fechada numa carga de cem.
class PackageCounterBar extends StatelessWidget {
  const PackageCounterBar({
    super.key,
    required this.session,
    required this.onOpenList,
    required this.onFinish,
  });

  final PackageSession session;
  final void Function(PackageListFilter filter) onOpenList;
  final VoidCallback onFinish;

  static const _filterOf = {
    PackageType.residencial: PackageListFilter.residencial,
    PackageType.comercial: PackageListFilter.comercial,
    PackageType.agencia: PackageListFilter.agencia,
  };

  @override
  Widget build(BuildContext context) {
    final total = session.total;
    final stops = session.stops;
    final untyped = session.untyped;

    return Material(
      color: Colors.black.withValues(alpha: 0.8),
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: const ValueKey('total'),
              onTap: () => onOpenList(PackageListFilter.todos),
              borderRadius: BorderRadius.circular(8),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: total == 1 ? '1 pacote' : '$total pacotes',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextSpan(
                      text: stops == 1
                          ? '  ·  1 parada'
                          : '  ·  $stops paradas',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
            const SizedBox(height: 12),
            // Uma linha só, cada contador com a mesma fatia da largura.
            Row(
              children: [
                // R, C, A: a ordem da etiqueta, com o mais importante no fim,
                // onde o polegar já está a caminho do Finalizar.
                for (final type in PackageType.values)
                  _slot(
                    PackageTypeChip(
                      key: ValueKey('chip-${packageTypeLetter(type)}'),
                      letter: packageTypeLetter(type),
                      count: session.count(type),
                      emphasis: emphasisOf(type),
                      onTap: () => onOpenList(_filterOf[type]!),
                    ),
                  ),
                // Só aparece quando existe: um "? 0" fixo ensinaria a ignorar
                // o chip no dia em que ele importasse.
                if (untyped > 0)
                  _slot(
                    PackageTypeChip(
                      key: const ValueKey('chip-?'),
                      letter: '?',
                      count: untyped,
                      emphasis: ChipEmphasis.normal,
                      onTap: () => onOpenList(PackageListFilter.semLetra),
                    ),
                  ),
                // Os bairros achados, sem contar os "Sem bairro": é quantos
                // vão para a rota.
                _slot(
                  PackageTypeChip(
                    key: const ValueKey('chip-bairros'),
                    icon: Icons.location_on_outlined,
                    letter: 'Bairros',
                    count: session.bairros.length,
                    emphasis: ChipEmphasis.normal,
                    onTap: () => onOpenList(PackageListFilter.todos),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Verde é "deu certo", a mesma cor do ✓ de cada leitura. Não o
            // azul: no app, azul é Agendado — o status que a leitura deixa
            // para trás.
            SizedBox(
              height: 48,
              child: FilledButton(
                key: const ValueKey('finalizar'),
                onPressed: session.isEmpty ? null : onFinish,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green.shade600,
                  foregroundColor: Colors.white,
                ),
                child: const Text(
                  'Finalizar',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slot(Widget chip) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: chip,
    ),
  );
}

/// Um contador da barra: um tipo — ou os bairros, com [icon] — e quantos.
class PackageTypeChip extends StatelessWidget {
  const PackageTypeChip({
    super.key,
    required this.letter,
    required this.count,
    required this.emphasis,
    required this.onTap,
    this.icon,
  });

  /// Com ícone, [letter] vira só o nome para o leitor de tela.
  final IconData? icon;
  final String letter;
  final int count;
  final ChipEmphasis emphasis;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // O painel ainda é o preto; o vidro troca o chip junto com ele.
    final colors = chipColors(emphasis, surface: ReaderSurface.dark);
    final style = TextStyle(
      color: colors.text,
      fontSize: 18,
      fontWeight: emphasis == ChipEmphasis.normal
          ? FontWeight.w500
          : FontWeight.bold,
    );
    final icon = this.icon;

    return Material(
      // O forte é cheio; o alerta, só contorno e um véu da cor; o normal não
      // tem cor nenhuma — ver [chipColors].
      color: colors.fill,
      shape: StadiumBorder(side: BorderSide(color: colors.border, width: 1.5)),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        // Altura fixa e conteúdo centrado: o tamanho não depende de ter letra
        // ou ícone, nem do destaque.
        child: SizedBox(
          height: 44,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: icon == null
                  ? Text('$letter $count', style: style)
                  : Semantics(
                      label: '$letter: $count',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, color: colors.text, size: 20),
                          const SizedBox(width: 4),
                          Text('$count', style: style),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A letra do tipo num quadrado, como a tarja da etiqueta. Sem tipo, "?".
class PackageTypeBadge extends StatelessWidget {
  const PackageTypeBadge({super.key, required this.type});

  final PackageType? type;

  @override
  Widget build(BuildContext context) {
    final type = this.type;
    final emphasis = type == null ? ChipEmphasis.normal : emphasisOf(type);
    // As cores do painel preto até o cartão novo trocar o badge por
    // `badgeColors`.
    final color = type == null
        ? Colors.grey.shade500
        : switch (emphasis) {
            ChipEmphasis.normal => Colors.grey.shade800,
            ChipEmphasis.alerta => ReaderTone.darkAlerta,
            ChipEmphasis.forte => ReaderTone.darkForte,
          };

    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        type == null ? '?' : packageTypeLetter(type),
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
      ),
    );
  }
}
