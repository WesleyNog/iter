import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/stationFlag.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/screens/stationsScreen.dart';
import 'package:iter/widget/formParts.dart';
import 'package:iter/widget/stationCard.dart';
import 'package:iter/widget/stationField.dart';

Future<void> _pump(
  WidgetTester tester,
  StationChoice? choice, {
  VoidCallback? onTap,
}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: FormDetailCard(
        rows: [StationField(choice: choice, onTap: onTap ?? () {})],
      ),
    ),
  ),
);

Color? _colorOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style?.color;

// A linha "Posto" do cartão de detalhes, nos três estados. Antes ela só era
// testada de dentro do formulário. Ver docs/specs/redesenho-abastecimento.md.
void main() {
  testWidgets('nada escolhido: "Escolher posto" em cinza, sem logo', (
    tester,
  ) async {
    await _pump(tester, null);

    expect(find.text('Escolher posto'), findsOneWidget);
    expect(_colorOf(tester, 'Escolher posto'), Colors.grey.shade500);
    expect(find.byType(StationLogo), findsNothing);
  });

  testWidgets('digitado: o nome, e embaixo que não veio da lista', (
    tester,
  ) async {
    await _pump(tester, const StationChoice.typed('Posto do Zé', nearMe: true));

    expect(find.text('Posto do Zé'), findsOneWidget);
    expect(find.text('Outro / não listado'), findsOneWidget);
    // O nome é o que ele escolheu: não fica em cinza como o convite.
    expect(_colorOf(tester, 'Posto do Zé'), isNot(Colors.grey.shade500));
  });

  testWidgets('escolhido: o logo da bandeira, o título e o bairro', (
    tester,
  ) async {
    const maraponga = FuelStation(
      id: 'way-9',
      name: 'Posto Maraponga',
      brand: 'Shell',
      suburb: 'Maraponga',
      lat: -3.79,
      lng: -38.56,
    );
    await _pump(tester, const StationChoice.picked(maraponga, nearMe: false));

    expect(
      tester.widget<StationLogo>(find.byType(StationLogo)).flag,
      StationFlag.shell,
    );
    expect(find.text('Posto Maraponga'), findsOneWidget);
    expect(find.text('Maraponga'), findsOneWidget);
    // Depois de escolhido, "2,8 km" de onde?
    expect(find.byKey(const Key('station-distance')), findsNothing);
  });

  // O título é o de `stationTitle`, nunca a bandeira em texto ao lado do
  // desenho dela.
  testWidgets('nome que só repete a bandeira dá lugar ao endereço', (
    tester,
  ) async {
    const shell = FuelStation(
      id: 'way-3',
      name: 'Shell',
      brand: 'Shell',
      address: 'Avenida Antônio Sales, 1340',
      lat: -3.74,
      lng: -38.50,
    );
    await _pump(tester, const StationChoice.picked(shell, nearMe: true));

    expect(find.text('Avenida Antônio Sales, 1340'), findsOneWidget);
    expect(find.text('Shell'), findsNothing);
  });

  testWidgets('tocar chama onTap, em qualquer estado', (tester) async {
    var taps = 0;
    for (final choice in [
      null,
      const StationChoice.typed('Posto do Zé', nearMe: true),
      const StationChoice.picked(
        FuelStation(id: 'way-1', name: 'Posto Apiguana', lat: 0, lng: 0),
        nearMe: true,
      ),
    ]) {
      await _pump(tester, choice, onTap: () => taps++);
      await tester.tap(find.byKey(const Key('station-field')));
    }

    expect(taps, 3);
  });
}
