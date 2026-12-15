import 'package:flutter/material.dart';
import 'package:iter/Utils/insucessoBairro.dart';
import 'package:iter/widget/formParts.dart';

/// Folha para dizer em qual bairro cada insucesso aconteceu.
///
/// Irmã de `showBairrosMultiSelect`, e no mesmo padrão das folhas dos
/// formulários redesenhados: branca, com a alça, o título como pergunta e o
/// azul do formulário. A lista traz **só os bairros da rota** (não os mais de
/// duzentos da região) e, no lugar do checkbox, o mesmo contador −/+ da linha
/// Insucessos do formulário, porque aqui a pergunta não é "passou por aqui?" e
/// sim "quantos foram aqui?".
///
/// [distribution] é alterado no lugar, como o `selectedBairros` da outra
/// folha, e [setState] é o da tela que chamou — para o resumo da linha
/// ("3 de 5 distribuídos") acompanhar.
///
/// Distribuir tudo é opcional: o que sobrar continua sendo rateado pelo
/// gráfico. Por isso não há validação nem botão bloqueado ao sair, o
/// andamento não é pintado de alerta, e o botão é "Pronto", que só fecha.
void showInsucessoBairroSelect(
  BuildContext context,
  List<String> bairros,
  Map<String, int> distribution,
  int total,
  StateSetter setState,
) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setSheetState) {
        final left = remainingFailures(total, distribution);

        void change(String bairro, int qnt) {
          setSheetState(() {
            if (qnt <= 0) {
              distribution.remove(bairro);
            } else {
              distribution[bairro] = qnt;
            }
          });
          // A linha atrás mostra "3 de 5 distribuídos".
          setState(() {});
        }

        // Até 85% da tela e rolável, como a folha do status: com a fonte do
        // sistema aumentada, uma rota de muitos bairros não cabe.
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    'Onde foram os insucessos?',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _Progress(left: left, total: total),
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final bairro in bairros)
                        _BairroCounter(
                          bairro: bairro,
                          qnt: distribution[bairro] ?? 0,
                          // Sem insucesso sobrando não dá para somar em
                          // ninguém.
                          canAdd: left > 0,
                          onChanged: (qnt) => change(bairro, qnt),
                        ),
                    ],
                  ),
                ),
                // O que acontece com o resto, só enquanto há resto: é o que
                // faz "Restam 2" ser uma informação, e não uma pendência.
                if (left > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Text(
                      left == 1
                          ? 'O que ficar sem bairro é dividido entre os '
                                'bairros da rota nos gráficos.'
                          : 'Os que ficarem sem bairro são divididos entre os '
                                'bairros da rota nos gráficos.',
                      key: const ValueKey('insucessos-resto'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: FormPrimaryButton(
                    key: const ValueKey('insucessos-pronto'),
                    label: 'PRONTO',
                    onPressed: () => Navigator.pop(sheetContext),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// "Restam 3 de 5", ou "Todos os 5 distribuídos" no azul do formulário.
///
/// Cinza enquanto falta, e não amarelo: amarelo é aviso, e deixar insucesso
/// sem bairro é permitido.
class _Progress extends StatelessWidget {
  const _Progress({required this.left, required this.total});

  final int left;
  final int total;

  @override
  Widget build(BuildContext context) {
    final done = left == 0;
    final ink = done ? Colors.blue.shade700 : Colors.grey.shade700;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: done ? Colors.blue.shade50 : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              done ? Icons.check_circle : Icons.pending_outlined,
              size: 16,
              color: ink,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                done
                    ? 'Todos os $total distribuídos'
                    : 'Restam $left de $total',
                key: const ValueKey('insucessos-andamento'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Um bairro e quantos insucessos foram nele.
class _BairroCounter extends StatelessWidget {
  const _BairroCounter({
    required this.bairro,
    required this.qnt,
    required this.canAdd,
    required this.onChanged,
  });

  final String bairro;
  final int qnt;
  final bool canAdd;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              bairro,
              style: FormDetailRow.valueStyle.copyWith(
                // Bairro já com insucesso marcado salta na lista.
                fontWeight: qnt > 0 ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          FormStepButton(
            key: ValueKey('insucessos-menos-$bairro'),
            icon: Icons.remove,
            tooltip: 'Um insucesso a menos',
            onPressed: qnt > 0 ? () => onChanged(qnt - 1) : null,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 36),
            child: Text(
              '$qnt',
              key: ValueKey('insucessos-qnt-$bairro'),
              textAlign: TextAlign.center,
              style: FormDetailRow.valueStyle.copyWith(
                color: qnt > 0 ? null : Colors.grey.shade400,
              ),
            ),
          ),
          FormStepButton(
            key: ValueKey('insucessos-mais-$bairro'),
            icon: Icons.add,
            tooltip: 'Um insucesso a mais',
            onPressed: canAdd ? () => onChanged(qnt + 1) : null,
          ),
        ],
      ),
    );
  }
}
