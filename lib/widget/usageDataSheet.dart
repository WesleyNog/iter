import 'dart:async';

import 'package:flutter/material.dart';
import 'package:iter/services/telemetry.dart';
import 'package:iter/widget/chartCard.dart' show ChartPalette;

/// "Dados de uso", no menu da conta: o interruptor da telemetria. Ver
/// `docs/specs/telemetria.md`.
Future<void> showUsageDataSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    isScrollControlled: true,
    builder: (_) => const UsageDataSheet(),
  );
}

class UsageDataSheet extends StatefulWidget {
  const UsageDataSheet({super.key});

  @override
  State<UsageDataSheet> createState() => _UsageDataSheetState();
}

class _UsageDataSheetState extends State<UsageDataSheet> {
  /// `null` enquanto não se sabe: ligado ou desligado seria um palpite.
  bool? _enabled;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    try {
      final enabled = await Telemetry.instance.isEnabled();
      if (mounted) setState(() => _enabled = enabled);
    } catch (e) {
      debugPrint('Dados de uso: escolha ilegível: ${e.runtimeType}');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _change(bool enabled) async {
    setState(() {
      _enabled = enabled;
      _failed = false;
    });

    final saved = await Telemetry.instance.setEnabled(enabled);
    if (saved || !mounted) return;
    setState(() {
      _enabled = !enabled;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled;

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        // Rolável por causa da fonte grande do sistema.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // O `Material` é onde o toque do interruptor se desenha.
              Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  key: const Key('usage-data-switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Enviar dados de uso',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  activeTrackColor: ChartPalette.azul.gradient[1],
                  value: enabled ?? false,
                  onChanged: enabled == null
                      ? null
                      : (value) => unawaited(_change(value)),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Ajuda a melhorar o iter. Conta as telas e as ações, nunca seus '
                'valores, rotas ou endereços.',
                style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
              ),
              if (_failed) ...[
                const SizedBox(height: 12),
                Text(
                  enabled == null
                      ? 'Não foi possível ler a sua escolha. Enquanto isso, '
                            'nada é enviado.'
                      : 'Não foi possível guardar a sua escolha. Tente '
                            'novamente.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
