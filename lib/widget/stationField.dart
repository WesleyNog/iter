import 'package:flutter/material.dart';
import 'package:iter/Utils/stationFlag.dart';
import 'package:iter/screens/stationsScreen.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/stationCard.dart';

/// A linha "Posto" do cartão de detalhes do abastecimento: um campo, não uma
/// lista.
///
/// A lista mora em "Postos da região". Dentro do formulário, 60 cards com
/// preços dariam milhares de pixels de rolagem até o botão de salvar.
///
/// Nada vem escolhido sozinho: em casa, o posto mais próximo é justamente o
/// errado, e seria salvo calado.
///
/// Três estados, e só um texto por estado (ver
/// `docs/specs/redesenho-abastecimento.md`):
///
/// - **nada:** "Escolher posto", em cinza;
/// - **digitado:** o nome, com "Outro / não listado" embaixo;
/// - **escolhido:** o logo da bandeira e [stationTitle], com o bairro
///   embaixo, como o card da lista mostrava. Sem distância — depois de
///   escolhido, "2,8 km" de onde? — e sem preços.
///
/// Na recarga fora de casa, a mesma linha é o "Carregador": muito carregador
/// fica dentro de posto, e "Outro / não listado" digita o do shopping.
class StationField extends StatelessWidget {
  const StationField({
    super.key,
    required this.choice,
    required this.onTap,
    this.label = 'Posto',
    this.icon = Icons.local_gas_station,
    this.placeholder = 'Escolher posto',
  });

  final StationChoice? choice;
  final VoidCallback onTap;
  final String label;
  final IconData icon;

  /// O convite, em cinza, enquanto nada foi escolhido.
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final station = choice?.station;
    final typed = choice?.typedName;

    if (station != null) {
      return FormDetailRow(
        key: const Key('station-field'),
        icon: icon,
        label: label,
        hint: station.suburb,
        onTap: onTap,
        child: Row(
          children: [
            StationLogo(flag: flagOf(station), size: 26),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                stationTitle(station),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: FormDetailRow.valueStyle,
              ),
            ),
          ],
        ),
      );
    }

    return FormDetailRow(
      key: const Key('station-field'),
      icon: icon,
      label: label,
      value: typed ?? placeholder,
      muted: typed == null,
      hint: typed == null ? null : 'Outro / não listado',
      onTap: onTap,
    );
  }
}
