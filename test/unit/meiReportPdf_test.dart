import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/meiReport.dart';
import 'package:iter/model/maintenance.dart';
import 'package:iter/model/newRouteModal.dart';
import 'package:iter/model/supply.dart';
import 'package:iter/services/meiReportPdf.dart';

NewRouteModal _route({
  String id = 'r1',
  Company company = Company.mercadolivre,
  StatusRoute status = StatusRoute.pago,
  double value = 68420,
  DateTime? startAt,
}) => NewRouteModal(
  id: id,
  company: company,
  dateRoute: '10/08/2026',
  weekday: 1,
  status: status,
  value: value,
  startAt: startAt ?? DateTime(2026, 8, 10, 8),
  createdAt: '2026-08-10T09:00:00.000',
);

Supply _supply({
  String id = 's1',
  double value = 211.37,
  bool hasInvoice = true,
  String? stationName,
  String date = '2026-08-11T10:00:00.000',
}) => Supply(
  id: id,
  value: value,
  liters: 30,
  fuel: SupplyFuel.gasolina,
  station: stationName == null
      ? null
      : FuelStation(id: '', name: stationName, lat: 0, lng: 0),
  hasInvoice: hasInvoice,
  date: date,
  createdAt: date,
);

MeiReport _report({
  int year = 2026,
  List<NewRouteModal> routes = const [],
  List<Supply> supplies = const [],
  List<Maintenance> maintenances = const [],
  DateTime? today,
  int ignored = 0,
}) => meiReport(
  year: year,
  routes: routes,
  supplies: supplies,
  maintenances: maintenances,
  today: today ?? DateTime(2027, 2, 10),
  ignored: ignored,
);

/// O texto do documento, uma palavra por pedaço: o `pdf` escreve cada palavra
/// entre parênteses, e sem compressão elas se leem nos bytes.
///
/// Falha se algum caractere não existir na fonte. O pacote não lança: desenha
/// uma caixa vazia e avisa por `print`, e é esse aviso que se lê aqui.
Future<String> _textOf(MeiReport report, {String driverName = 'Ana'}) async {
  final printed = <String>[];
  final bytes = await runZoned(
    () => meiReportPdf(
      report,
      driverName: driverName,
      generatedAt: DateTime(2027, 2, 10),
      compress: false,
    ),
    zoneSpecification: ZoneSpecification(
      print: (_, _, _, line) => printed.add(line),
    ),
  );
  expect(printed.where((line) => line.contains('Unable to find')), isEmpty);

  return RegExp(
    r'\(((?:[^()\\]|\\.)*)\)',
  ).allMatches(latin1.decode(bytes)).map((m) => m[1]).join(' ');
}

void main() {
  test('leva os números do relatório, e não os da provisão', () async {
    final text = await _textOf(
      _report(
        routes: [
          _route(),
          _route(
            id: 'b',
            value: 150.25,
            company: Company.amazon,
            status: StatusRoute.concluido,
          ),
        ],
        supplies: [
          _supply(stationName: 'Posto Sertão'),
          _supply(id: 's2', value: 99.01, hasInvoice: false),
        ],
      ),
      driverName: 'João Çedilha',
    );

    // Faturamento, a parte não paga, com nota, sem nota e a diferença.
    for (final value in [
      '68.570,25',
      '150,25',
      '211,37',
      '99,01',
      '68.358,88',
    ]) {
      expect(text, contains(value));
    }
    expect(text, contains('João'));
    expect(text, contains('Sertão'));
    expect(text, contains('11/08/2026'));
    expect(text, isNot(contains('PARCIAL')));
  });

  test(
    'o ano em andamento sai marcado, no texto e no nome do arquivo',
    () async {
      final report = _report(routes: [_route()], today: DateTime(2026, 9, 15));

      final text = await _textOf(report);
      expect(text, contains('PARCIAL:'));
      expect(text, contains('15/09/2026.'));
      // Outubro ainda não começou.
      expect(text, isNot(contains('Outubro')));
      expect(meiPdfFileName(report), 'Relatorio-MEI-2026-parcial.pdf');
      expect(
        meiPdfFileName(_report(routes: [_route()])),
        'Relatorio-MEI-2026.pdf',
      );
    },
  );

  // Quem confere a fonte é o `_textOf`; aqui se passa por cada ramo.
  test('todos os textos fixos cabem na fonte', () async {
    final reports = [
      _report(),
      _report(routes: [_route(value: 81000)]),
      _report(routes: [_route(value: 90000)]),
      _report(routes: [_route(value: 120000)]),
      _report(routes: [_route()], ignored: 1),
      _report(year: 2027, routes: [_route(startAt: DateTime(2027, 1, 5, 8))]),
      _report(
        routes: [
          _route(status: StatusRoute.concluido),
          _route(id: 'b', startAt: DateTime(2026, 3, 1, 8)),
        ],
        supplies: [_supply(hasInvoice: false)],
        ignored: 3,
        today: DateTime(2026, 12, 15),
      ),
    ];

    for (final report in reports) {
      await expectLater(_textOf(report), completion(contains('DASN')));
    }
  });

  test('emoji e travessão no que vem de fora não quebram', () async {
    final text = await _textOf(
      _report(
        routes: [_route()],
        supplies: [_supply(stationName: 'Posto do Zé ⛽ – Centro 中')],
      ),
      driverName: '🚚 Zé 🚀',
    );

    expect(text, contains('Zé'));
    expect(text, contains('Centro'));
  });

  test('pdfText troca o que tem equivalente e tira o resto', () {
    expect(pdfText('🚚 João  “Zé” – d’Água…'), 'João "Zé" - d\'Água...');
    expect(pdfText('linha\nnova'), 'linha nova');
    expect(pdfText('🚀'), '');
  });

  test('nome só de emoji não deixa linha vazia nem quebra', () async {
    await expectLater(
      _textOf(_report(routes: [_route()]), driverName: '🚀'),
      completion(contains('68.420,00')),
    );
  });

  test('um ano de 1.500 gastos sai inteiro', () async {
    final text = await _textOf(
      _report(
        routes: [_route()],
        supplies: [
          for (var i = 0; i < 1500; i++)
            _supply(id: '$i', value: 100 + i / 100, stationName: 'Posto $i'),
        ],
      ),
    );

    expect(text, contains('100,00'));
    expect(text, contains('114,99'));
  });
}
