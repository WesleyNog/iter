import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Abre a folha de envio do sistema com o PDF [bytes].
///
/// O arquivo é gravado aqui, e não pelo `XFile.fromData`: o `share_plus` cria
/// uma pasta nova a cada envio e não apaga nenhuma, e cada uma teria o
/// faturamento de alguém. Uma pasta só, esvaziada **antes** de gravar: fica no
/// máximo o último. Não depois do envio, porque o app que recebe ainda pode
/// estar lendo.
///
/// [origin] é a âncora da folha no iPad, que derruba o app sem ela.
Future<void> sharePdf(
  Uint8List bytes,
  String fileName, {
  required Rect? origin,
}) async {
  final folder = Directory('${(await getTemporaryDirectory()).path}/iter_pdf');
  if (await folder.exists()) await folder.delete(recursive: true);
  await folder.create(recursive: true);

  final file = File('${folder.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);

  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/pdf')],
      sharePositionOrigin: origin,
    ),
  );
}
