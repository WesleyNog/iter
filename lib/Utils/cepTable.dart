/// O CEP do destinatário, sem rede.
///
/// Tudo aqui é **puro**: nada de `package:flutter` nem de `dart:ui`, porque a
/// ferramenta que gera a tabela de CEPs (`tool/cepTable.dart`) importa este
/// arquivo e roda com `dart run`, fora do Flutter. Pelo mesmo motivo
/// `bairros.dart` e `text.dart` também ficam puros.
library;

import 'package:iter/Utils/bairros.dart';

final _cepDigits = RegExp(r'^\d{8}$');

/// O CEP como número, ou `null` quando [cep] não tem exatamente 8 dígitos.
///
/// Sete dígitos não é um CEP com o zero da frente perdido — todas as faixas
/// da região começam em 6 —, é uma leitura incompleta, e uma leitura
/// incompleta não tem cidade.
int? _cepNumber(String? cep) =>
    cep != null && _cepDigits.hasMatch(cep) ? int.parse(cep) : null;

/// A cidade pela faixa do CEP, sem consulta nenhuma.
///
/// Fortaleza 60000000–61599999, Caucaia 61600000–61699999 e Maracanaú
/// 61900000–61939999. É a cidade que diz de qual "Centro" a etiqueta fala:
/// sem ela, um Centro de Caucaia virava o de Fortaleza. Fora das três faixas,
/// ou sem um CEP de 8 dígitos, `null`.
RegionCity? cityOfCep(String? cep) {
  final number = _cepNumber(cep);
  if (number == null) return null;

  if (number >= 60000000 && number <= 61599999) return RegionCity.fortaleza;
  if (number >= 61600000 && number <= 61699999) return RegionCity.caucaia;
  if (number >= 61900000 && number <= 61939999) return RegionCity.maracanau;
  return null;
}

/// O CEP que cobre um distrito de Caucaia inteiro: 61677000–61699999,
/// terminado em 000.
///
/// Ali o logradouro vem vazio e ruas diferentes dividem o mesmo CEP. Juntar
/// por CEP + número contaria **menos** paradas — o lado contrário ao que a
/// contagem escolhe —, então o pacote vira parada própria.
bool isDistrictCep(String cep) {
  final number = _cepNumber(cep);
  if (number == null) return false;

  return number >= 61677000 && number <= 61699999 && number % 1000 == 0;
}
