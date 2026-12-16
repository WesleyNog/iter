/// O Relatório do MEI em PDF. Ver `docs/specs/relatorio-mei.md`.
///
/// Só desenha: as contas e os avisos vêm prontos de `meiReport.dart`, os mesmos
/// da tela.
///
/// **A fonte padrão do `pdf` só desenha até U+00FF.** No lugar do que falta o
/// pacote desenha uma caixa vazia, sem lançar. O que vem de fora — o nome do
/// motorista, o posto, a oficina — passa por [pdfText]. Os textos fixos daqui
/// **não** passam: ficam dentro do limite (sem travessão, sem "…" e sem "•"), e
/// um que escape quebra o teste em vez de sumir calado do documento.
library;

import 'dart:typed_data';

import 'package:iter/Utils/dated.dart';
import 'package:iter/Utils/meiReport.dart';
import 'package:iter/Utils/routeStyle.dart' show companyLabel, monthLabel;
import 'package:iter/model/newRouteModal.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Gera o documento. [compress] só é `false` no teste, que lê os bytes.
Future<Uint8List> meiReportPdf(
  MeiReport report, {
  required String driverName,
  required DateTime generatedAt,
  bool compress = true,
}) {
  final document = pw.Document(
    compress: compress,
    title: 'Relatório do MEI ${report.year}',
    creator: 'iter',
  );
  final name = pdfText(driverName);

  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      // O padrão são 20, e passar dele lança: um ano de muitos abastecimentos
      // não pode ser o motivo de não haver relatório.
      maxPages: 500,
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Página ${context.pageNumber} de ${context.pagesCount}',
          style: _small,
        ),
      ),
      build: (_) => [
        pw.Text(
          'Relatório do MEI ${report.year}',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        if (name.isNotEmpty) pw.Text(name, style: _body),
        pw.Text('Gerado em ${dayText(generatedAt)}', style: _small),
        if (report.until case final until?) _partial(until),

        _title('Para a DASN'),
        pw.Text(
          'Faturamento bruto: ${centsLabel(report.revenue)}',
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(meiLimitLabel(report), style: _body),
        if (meiLimitCaveat(report.year) case final caveat?)
          pw.Text(caveat, style: _body),
        if (report.unpaid > 0)
          pw.Text(
            'Desse valor, ${centsLabel(report.unpaid)} são de rotas ainda não '
            'pagas. O ganho conta pela data da rota.',
            style: _body,
          ),
        pw.SizedBox(height: 8),
        _revenueTable(report),
        pw.SizedBox(height: 4),
        pw.Text(
          'Confira com as notas que você emitiu. Entrega na mesma cidade vai em '
          'serviços; entre cidades, em comércio e indústria.',
          style: _small,
        ),

        _title('Para o Imposto de Renda'),
        pw.Text(
          'Faturamento menos gastos com nota: '
          '${centsLabel(report.revenueMinusInvoiced)}',
          style: _body,
        ),
        pw.SizedBox(height: 8),
        _expenseTable(report),

        // O título e as primeiras linhas, ou a página seguinte: sozinho no pé da
        // página ele parece uma seção vazia.
        pw.NewPage(freeSpace: 100),
        _title('Gastos com nota'),
        if (report.invoiced.isEmpty)
          pw.Text('Nenhum gasto marcado com nota.', style: _body)
        else
          _invoiceTable(report),

        pw.NewPage(freeSpace: 120),
        _title('Avisos'),
        for (final text in [
          ...meiWarnings(report),
          ...meiRemarks,
          'Gerado a partir dos registros do motorista no iter. Não substitui as '
              'notas fiscais nem a orientação de um contador.',
        ])
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Text('- $text', style: _body),
          ),
      ],
    ),
  );

  return document.save();
}

/// `Relatorio-MEI-2026.pdf`, sem acento: é nome de arquivo.
String meiPdfFileName(MeiReport report) =>
    'Relatorio-MEI-${report.year}${report.isPartial ? '-parcial' : ''}.pdf';

/// O texto de fora dentro do que a fonte desenha.
///
/// Troca a pontuação que tem equivalente e tira o resto — o emoji no nome do
/// Google, por exemplo.
String pdfText(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final replacement = _replacements[rune];
    if (replacement != null) {
      buffer.write(replacement);
    } else if (rune < 0x20) {
      buffer.write(' ');
    } else if (rune < 0x7F || (rune >= 0xA0 && rune <= 0xFF)) {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString().replaceAll(RegExp(' +'), ' ').trim();
}

const _replacements = {
  0x2013: '-', // meia-risca
  0x2014: '-', // travessão
  0x2018: "'",
  0x2019: "'",
  0x201C: '"',
  0x201D: '"',
  0x2022: '·',
  0x2026: '...',
};

const _line = PdfColor.fromInt(0xFFBDBDBD);
const _body = pw.TextStyle(fontSize: 10);
const _small = pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700);

pw.Widget _title(String text) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 18, bottom: 6),
  child: pw.Text(
    text,
    style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
  ),
);

/// Em cima e com borda: quem recebe o PDF pelo WhatsApp não leu a tela.
pw.Widget _partial(DateTime until) => pw.Container(
  margin: const pw.EdgeInsets.only(top: 8),
  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
  decoration: pw.BoxDecoration(border: pw.Border.all()),
  child: pw.Text(
    'PARCIAL: o ano não acabou. Vale até ${dayText(until)}.',
    style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
  ),
);

pw.Widget _revenueTable(MeiReport report) => _table(
  headers: [
    'Mês',
    for (final company in Company.values) companyLabel(company),
    'Total (R\$)',
  ],
  rows: [
    for (final month in _startedMonths(report))
      [
        monthLabel(month.month),
        for (final company in Company.values)
          _amount(month.revenueByCompany[company]!),
        _amount(month.revenue),
      ],
  ],
  total: [
    'Ano',
    for (final company in Company.values) _amount(report.revenueOf(company)),
    _amount(report.revenue),
  ],
);

pw.Widget _expenseTable(MeiReport report) => _table(
  headers: [
    'Mês',
    'Abastecimento',
    'Manutenção',
    'Com nota',
    'Sem nota marcada',
  ],
  rows: [
    for (final month in _startedMonths(report))
      [
        monthLabel(month.month),
        _amount(month.fuel),
        _amount(month.maintenance),
        _amount(month.withInvoice),
        _amount(month.withoutInvoice),
      ],
  ],
  total: [
    'Ano',
    _amount(report.fuel),
    _amount(report.maintenance),
    _amount(report.withInvoice),
    _amount(report.withoutInvoice),
  ],
);

/// Do mais antigo para o mais novo, para achar o papel na pasta.
pw.Widget _invoiceTable(MeiReport report) => _table(
  headers: ['Data', 'Gasto', 'Detalhe', 'Valor (R\$)'],
  rows: [
    for (final row in report.invoiced)
      [
        dayText(DateTime.parse(row.date)),
        pdfText(row.title),
        pdfText(row.subtitle),
        _amount((row.value * 100).round()),
      ],
  ],
  total: ['Total', '', '', _amount(report.withInvoice)],
  widths: const {
    0: pw.FixedColumnWidth(64),
    1: pw.FlexColumnWidth(2),
    2: pw.FlexColumnWidth(3),
    3: pw.FixedColumnWidth(74),
  },
  textColumns: 3,
);

Iterable<MeiMonth> _startedMonths(MeiReport report) =>
    report.months.where((month) => month.month <= report.lastMonth);

/// O valor sem o "R$", que já está no cabeçalho da tabela.
String _amount(int cents) => centsLabel(cents).replaceFirst('R\$ ', '');

/// As [textColumns] primeiras à esquerda, as outras à direita. O cabeçalho se
/// repete quando a tabela passa de página.
pw.Widget _table({
  required List<String> headers,
  required List<List<String>> rows,
  required List<String> total,
  Map<int, pw.TableColumnWidth>? widths,
  int textColumns = 1,
}) {
  return pw.TableHelper.fromTextArray(
    headers: headers,
    data: [...rows, total],
    border: const pw.TableBorder(
      top: pw.BorderSide(color: _line, width: 0.5),
      bottom: pw.BorderSide(color: _line, width: 0.5),
      horizontalInside: pw.BorderSide(color: _line, width: 0.5),
    ),
    headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
    cellStyle: const pw.TextStyle(fontSize: 9),
    // A última linha é a soma.
    textStyleBuilder: (_, _, row) => row == rows.length + 1
        ? pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)
        : null,
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
    columnWidths: widths,
    cellAlignments: {
      for (var i = 0; i < headers.length; i++)
        i: i < textColumns ? pw.Alignment.centerLeft : pw.Alignment.centerRight,
    },
  );
}
