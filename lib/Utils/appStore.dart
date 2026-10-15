/// Onde o iter mora na loja.
///
/// Puro, sem `url_launcher`: quem abre o link é `services/appStore.dart`. Aqui
/// fica só a decisão de **qual** link, que é o que tem teste.
library;

/// O id do app — o mesmo em todas as plataformas (ver `CLAUDE.md`).
const String appPackageId = 'com.mna.iter';

/// A página do iter na Play Store, na ordem em que vale tentar.
///
/// `market://` primeiro: abre direto o app da Play Store, já na página do iter
/// e com o botão Atualizar. O `https` é a rede de segurança para o aparelho sem
/// Play Store — um Android sem os serviços do Google abre no navegador, em vez
/// de o toque não fazer nada.
List<Uri> playStoreLinks() => [
  Uri.parse('market://details?id=$appPackageId'),
  Uri.parse('https://play.google.com/store/apps/details?id=$appPackageId'),
];
