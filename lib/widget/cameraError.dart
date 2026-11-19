import 'package:flutter/material.dart';
import 'package:iter/Utils/packageStyle.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Por que a câmera do leitor não abriu, do jeito que a tela precisa saber:
/// cada caso pede um botão diferente. Ver
/// `docs/specs/leitor-de-pacotes-2.md`, tarefa 15.
enum CameraProblem {
  /// A permissão foi negada. Só os ajustes do sistema a devolvem — tentar de
  /// novo daria no mesmo erro.
  denied,

  /// O aparelho não tem câmera que o leitor use. Nada no app resolve.
  unsupported,

  /// Qualquer outro erro. A permissão está dada, e tentar de novo pode bastar.
  failed,
}

/// O problema de um código de erro do `mobile_scanner`.
///
/// Todo o resto é [CameraProblem.failed]: um código que o plugin acrescente
/// cai em "Tentar de novo", nunca numa tela que mande abrir os ajustes à toa.
CameraProblem cameraProblemOf(MobileScannerErrorCode code) => switch (code) {
  MobileScannerErrorCode.permissionDenied => CameraProblem.denied,
  MobileScannerErrorCode.unsupported => CameraProblem.unsupported,
  _ => CameraProblem.failed,
};

/// A tela de quando a câmera do leitor não abre, em pt-BR, no lugar do erro
/// do plugin.
///
/// Recebe só o [problem], nunca a exceção: assim não há como mostrar o
/// `errorDetails.message` do plugin, que é inglês e técnico.
///
/// Fica sobre o preto da câmera, no espaço acima do painel, e por isso a
/// tinta é a [ReaderTone.cameraInk], e não a do vidro. O conteúdo rola: com a
/// fonte do sistema no máximo e o painel de uma leitura em curso, sobra pouco
/// espaço, e o "Voltar" continua tendo de ser alcançável.
class CameraErrorView extends StatelessWidget {
  const CameraErrorView({
    super.key,
    required this.problem,
    required this.onOpenSettings,
    required this.onRetry,
    required this.onBack,
  });

  final CameraProblem problem;

  /// "Abrir ajustes", na câmera negada.
  final VoidCallback onOpenSettings;

  /// "Tentar de novo", na falha.
  final VoidCallback onRetry;

  /// "Voltar", em todos. É de quem monta a tela: o leitor passa
  /// `Navigator.maybePop`, que passa pelo `PopScope` e pergunta antes de
  /// descartar a leitura. Um `pop` direto daqui passaria por cima dele.
  final VoidCallback onBack;

  static const _maxWidth = 360.0;

  /// A altura mínima de um toque.
  static const _buttonMinHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final message = switch (problem) {
      CameraProblem.denied => cameraDeniedMessage(Theme.of(context).platform),
      CameraProblem.unsupported => cameraUnsupportedMessage,
      CameraProblem.failed => cameraFailedMessage,
    };
    final icon = switch (problem) {
      CameraProblem.denied => Icons.no_photography_outlined,
      CameraProblem.unsupported => Icons.videocam_off_outlined,
      CameraProblem.failed => Icons.error_outline,
    };
    // O que resolve, quando há. Sem câmera, nada no app resolve, e o único
    // botão é o "Voltar".
    final action = switch (problem) {
      CameraProblem.denied => _action(
        const ValueKey('abrir-ajustes'),
        cameraOpenSettingsLabel,
        onOpenSettings,
      ),
      CameraProblem.unsupported => null,
      CameraProblem.failed => _action(
        const ValueKey('tentar-de-novo'),
        cameraRetryLabel,
        onRetry,
      ),
    };
    final hint = message.hint;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(icon, size: 48, color: ReaderTone.cameraInkSoft),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(
                  message.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: ReaderTone.cameraInk,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (hint != null) ...[
                const SizedBox(height: 8),
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: ReaderTone.cameraInkSoft,
                    fontSize: 15,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              if (action != null) ...[action, const SizedBox(height: 8)],
              TextButton(
                key: const ValueKey('voltar'),
                onPressed: onBack,
                style: TextButton.styleFrom(
                  foregroundColor: ReaderTone.cameraInk,
                  minimumSize: const Size.fromHeight(_buttonMinHeight),
                ),
                child: const Text(cameraBackLabel, textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// O botão cheio: o claro sobre o preto da câmera, com a tinta do vidro
  /// por cima.
  static Widget _action(Key key, String label, VoidCallback onPressed) =>
      FilledButton(
        key: key,
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: ReaderTone.cameraInk,
          foregroundColor: ReaderTone.ink,
          minimumSize: const Size.fromHeight(_buttonMinHeight),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      );
}
