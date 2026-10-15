import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/appStore.dart';

void main() {
  test('o app da Play Store primeiro, o navegador de reserva', () {
    final links = playStoreLinks();

    expect(links.first.toString(), 'market://details?id=com.mna.iter');
    expect(
      links.last.toString(),
      'https://play.google.com/store/apps/details?id=com.mna.iter',
    );
  });

  test('o id é o do app em todas as plataformas', () {
    // `com.mna.iter` é o applicationId do Android e o bundle do iOS — mudar
    // um sem o outro faria o aviso abrir a página de outro app.
    expect(appPackageId, 'com.mna.iter');
  });
}
