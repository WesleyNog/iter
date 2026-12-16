# Spec: Relatório do MEI

Status: **em implementação** · Escrita e aprovada em 2026-12-15 · Entrega 1
concluída no mesmo dia, conferida no iPhone pelo dono e na `main`, falta
publicar; entrega 2 conferida no iPhone, falta o Android · Usa dados de
`docs/specs/abastecimento.md`, `docs/specs/manutencao.md` e
`docs/specs/sem-rota.md`

## Objetivo

Uma vez por ano o motorista MEI presta contas em dois lugares, e o app já tem
quase todos os números:

1. **DASN-SIMEI**, a declaração do CNPJ: pede o **faturamento bruto** do ano.
2. **Imposto de Renda**, a declaração do CPF: ali os **gastos reais** reduzem o
   lucro.

A tela **"Relatório do MEI"** mostra os números de um ano, separados por
declaração, e gera um **PDF** para guardar ou mandar ao contador.

Sucesso = entre janeiro e maio, o motorista abre o relatório do ano que
fechou, confere com as notas que emitiu, digita um número na DASN e manda o PDF
para quem faz o Imposto de Renda dele.

**O app informa, não calcula imposto.** Nenhum texto diz "você vai pagar X" ou
"você está isento".

## O que a lei pede

Conferido em 2026-12-15.

| fato | fonte |
|---|---|
| A DASN pede a receita de comércio e indústria, a de serviços e se houve empregado. **Não há campo de despesa.** | Manual da DASN-SIMEI, 4.4 |
| Transporte **intermunicipal** vai em "comércio e indústria"; o resto do serviço vai em "prestação de serviços" | Manual da DASN-SIMEI, 4.4 |
| O DAS mensal é fixo e não depende da receita | Perguntas e Respostas MEI, 3.5 |
| O MEI emite nota para quem tem CNPJ, e as três empresas têm | Perguntas e Respostas MEI, 3.6 |
| Teto: R$ 81 mil em 2026, R$ 110 mil em 2027, R$ 140 mil a partir de 2028 | LC 238/2026, arts. 1, 2 e 10 |
| No ano de abertura o teto é por mês: R$ 6.750,00, R$ 9.166,67 e R$ 11.666,67 | Perguntas e Respostas MEI, 6.3; LC 238/2026 |
| Até 20% acima: paga sobre o excesso e sai do MEI em 1º de janeiro seguinte | Perguntas e Respostas MEI, 6.4; Manual, 4.5 |
| Mais de 20% acima: sai do MEI **retroativo a 1º de janeiro do próprio ano**, e a DASN não transmite | idem |
| O lucro do titular é isento até um percentual da receita, menos o DAS pago | LC 123/2006, art. 14, § 1º |
| Prazo da DASN: 31 de maio do ano seguinte | fonte secundária |

Os tetos de 2027 a 2029 dependem de a renúncia de receita constar na lei
orçamentária (LC 238/2026, art. 3). **Conferir antes de lançar.**

### O que falta confirmar com um contador

Nada aqui trava a primeira versão, porque ela não calcula imposto:

1. Se o ganho conta pela data da rota ou do pagamento.
2. Se a parte isenta é 8% (transporte de carga) ou 32% (serviços em geral).
3. Se a rota que sai do CD numa cidade e entrega em outra é intermunicipal.
4. Se a nota do gasto precisa estar no CNPJ, ou se o cupom no CPF serve.
5. Como dividir o gasto do carro que também é de uso pessoal.

## Dados

### O que já existe

```
iter/{uid}/routes        value, company, status, startAt     o faturamento
iter/{uid}/supply        value, fuel, date                   gasto real
iter/{uid}/maintenance   value, item, date                   gasto real
```

### O campo novo

```
iter/{uid}/supply/{id}.hasInvoice        bool · ausente = false
iter/{uid}/maintenance/{id}.hasInvoice   bool · ausente = false
```

- **Ausente lê como `false`.** Para a conta dá no mesmo: um gasto só entra como
  comprovado quando alguém disse que tem a nota. A tela escreve "sem nota
  marcada", que é verdade nos dois casos.
- **Nasce desligado.** Ligado por padrão, o app afirmaria um comprovante que
  ninguém viu, e o erro seria para o lado que agrada.
- **Nenhuma regra muda**: o dono já escreve nas duas coleções, e elas não
  limitam as chaves. A exclusão de conta já apaga as duas.
- Versão antiga do app que **edite** o gasto regrava o documento sem o campo, e
  a marca se perde. O gasto volta a "sem nota marcada", à vista, e nunca o
  contrário.

## Regras

Puras, em `lib/Utils/meiReport.dart`, sem Flutter e sem Firestore.

1. **O ano** vai de 1º de janeiro a 31 de dezembro, as duas pontas incluídas,
   por `inPeriod` e `inPeriodByDate`, os filtros do Resumo.
2. **Faturamento** = `realized` + `noRouteTrips`, a mesma régua do valor do
   Resumo: rota concluída, rota paga e ida sem rota, pelo que foi pago. Agendada
   e em rota ficam de fora. O total do ano bate com o Resumo do mesmo período.
3. **A data é a da rota** (`startAt`, decisão 1). Uma rota das 22h de 31 de
   dezembro é do ano em que começou.
4. **"Ainda não paga"** é a parte do faturamento com status Concluído. Aparece
   escrita, porque é o que muda se o contador disser que vale o pagamento.
5. **Gasto** é abastecimento, recarga e manutenção. **A provisão nunca entra**:
   é estimativa por km, e não tem nota.
6. **Com nota e sem nota marcada** são dois totais. Recarga grátis (R$ 0) não
   conta em nenhum: não há o que comprovar.
7. **"Faturamento menos gastos com nota"** é a única subtração, e nunca se
   chama "lucro". O `CLAUDE.md` proíbe tirar gasto real do lucro da rota, porque
   ele já desconta a provisão. Aqui a conta parte do **faturamento**, sem
   provisão dentro, então nada conta duas vezes. Como o número difere do Lucro
   do Resumo, a tela diz por quê.
8. **Somas em centavos inteiros.** A comparação com o teto é exata, e
   R$ 81.000,00 não pode passar do teto por ruído de `double`.
9. **Teto** por `meiLimitCents(ano)`: até 2026, 81 mil; 2027, 110 mil; de 2028 em
   diante, 140 mil. Três situações: dentro, até 20% acima, mais de 20% acima.
   Exatamente o teto é dentro; exatamente 20% é "até 20%".
10. **Ano inicial**: de janeiro a maio, o ano anterior, que é o que se está
    declarando. De junho em diante, o ano corrente. Nunca antes do primeiro
    registro: quem começou em fevereiro não abre num ano vazio.
11. **Navegação** entre o ano do registro mais antigo e o corrente.

### O que pode faltar é dito

Um relatório fiscal incompleto engana mais do que um gráfico incompleto: ele faz
declarar a menos. Estes avisos aparecem na tela **e no PDF**:

- **Ano em andamento:** "Parcial, até 15/12/2026."
- **Mês sem rota:** "Sem rota registrada: janeiro a junho."
- **Mês com rota e sem gasto:** "Sem gasto registrado: julho."
- **Registro ilegível:** "2 registros não puderam ser lidos e ficaram de fora."
  Hoje `_parseAll` descarta a rota malformada só com um `debugPrint`. Conta junto
  o que não tem data: `NewRouteModal.fromMap` devolve 1970 nesse caso, e o valor
  sumiria de todos os anos. Como não se sabe de que ano são, o aviso aparece em
  todos.
- **Uso pessoal:** "Os gastos do carro estão inteiros, sem separar o uso
  pessoal."

Num ano em andamento, só contam os meses que já começaram.

## Layout

### A marca da nota

Nos formulários de abastecimento, recarga e manutenção, a última linha do cartão
de contexto:

```
│ [🧾]  Tenho a nota                          (  ○) │
│       Nota ou cupom guardado, para o              │
│       Imposto de Renda                            │
```

- Some na recarga grátis, e grava `false`.
- Na lista **Gastos**, cada linha mostra "Com nota" ou "Sem nota", e **tocar
  troca**. É assim que os gastos de agosto a dezembro se marcam sem abrir o
  formulário um por um.

### A tela

```
┌──────────────────────────────────────┐
│ ←  Relatório do MEI                  │
│            ‹  2026  ›                │
├──────────────────────────────────────┤
│ ┌ PARA A DASN ─────────── azul ────┐ │
│ │ Faturamento bruto                │ │
│ │ R$ 68.420,00                     │ │
│ │ ███████████████░░░  84% do teto  │ │
│ │ Faltam R$ 12.580,00 para R$ 81   │ │
│ │ mil                              │ │
│ └──────────────────────────────────┘ │
│ ┌──────────────────────────────────┐ │
│ │ Mercado Livre       R$ 41.900,00 │ │
│ │ Amazon              R$ 18.320,00 │ │
│ │ Shopee               R$ 8.200,00 │ │
│ │ Ainda não pagas      R$ 3.150,00 │ │
│ │ Por mês                        ⌄ │ │
│ └──────────────────────────────────┘ │
│ PARA O IMPOSTO DE RENDA              │
│ ┌──────────────────────────────────┐ │
│ │ Abastecimento        R$ 9.840,00 │ │
│ │ Manutenção           R$ 3.160,00 │ │
│ │ Com nota             R$ 8.200,00 │ │
│ │ Sem nota marcada     R$ 4.800,00›│ │
│ │ Faturamento menos                │ │
│ │ gastos com nota     R$ 60.220,00 │ │
│ └──────────────────────────────────┘ │
│ ⚠ Parcial, até 15/12/2026            │
│ ⚠ Sem rota registrada: janeiro a …   │
│ [        GERAR PDF        ]          │
└──────────────────────────────────────┘
```

- Peças que já existem: `FormHeadCard`, `FormDetailCard`, `FormSectionLabel` e
  `FormPrimaryButton`. Nenhum azul novo.
- **A DASN vem primeiro e sozinha no azul.** O gasto fica noutra seção, para
  ninguém digitar na DASN um número já descontado.
- Embaixo do faturamento: "Confira com as notas que você emitiu. Entrega na
  mesma cidade vai em serviços; entre cidades, em comércio e indústria." O app
  não divide, porque não sabe de que cidade a rota saiu.
- Embaixo do teto: "Abriu o MEI em 2026? O teto é de R$ 6.750,00 por mês de
  atividade." O app não sabe a data de abertura.
- De 2027 em diante: "O teto de R$ 110.000,00 só vale se o orçamento da União de
  2027 incluir a mudança. Confirme antes de contar com ele." Também no PDF. Em
  2026-12-15 nenhuma fonte confirmava a renúncia no orçamento; confirmado, o
  aviso daquele ano sai de `meiLimitCaveat`.
- Acima do teto, o texto diz a consequência e manda procurar um contador.
- "Sem nota marcada" abre a lista Gastos só com esses, do ano inteiro. Na volta,
  o relatório lê de novo.
- **Entrada:** menu da conta, "Relatório do MEI", entre "Postos favoritos" e
  "Sair". É uma tela de uma vez por ano, e não merece lugar na barra.

### O PDF

Uma ou duas páginas A4, texto preto em fundo branco:

1. Título, ano, nome do motorista, data em que foi gerado e, se for o caso,
   **PARCIAL**.
2. **Para a DASN:** tabela mês × empresa com total, o total do ano e a parte
   ainda não paga.
3. **Para o Imposto de Renda:** tabela mês × combustível e manutenção, com nota
   e sem nota.
4. A lista dos gastos com nota: data, descrição e valor, para achar o papel.
5. Os avisos, e "Gerado a partir dos registros do motorista no iter. Não
   substitui as notas fiscais nem a orientação de um contador."

**Sem CNPJ e sem CPF**: o app não tem o primeiro e não mostra o segundo, e pedir
documento só para imprimir é dado pessoal guardado à toa.

## Estados

1. **Carregando:** o espaço dos cartões, sem número. Um "R$ 0,00" antes da
   leitura seria lido como o faturamento.
2. **Falha** em qualquer das três leituras: "Não foi possível carregar seus
   registros.", com "Tentar de novo". Nunca a metade que carregou.
3. **Sem conexão** (veio só do cache): mostra os números com "Sem conexão: pode
   faltar registro" e **desliga o GERAR PDF**. A tela explica o que falta; o PDF
   sai do app e vira documento. Cache vazio é falha (`sourceOf`).
4. **Ano vazio:** "Nenhum registro em 2025."
5. **Pronto.**

## Decisões

**1. A data do ganho é a da rota** (dono). O app não guarda quando a rota foi
paga.

**2. "Tenho a nota" em cada gasto, antes de janeiro** (dono), para 2027 sair
completo.

**3. Seguro, IPVA, celular e outros gastos ficam para depois** (dono). O PDF diz
que só traz combustível e manutenção.

**4. PDF, e não planilha.** É o que se guarda e o que se manda pelo
WhatsApp.

**5. O app não calcula imposto nem parte isenta.** O percentual não
está confirmado, e errar aqui custa dinheiro a outra pessoa.

**6. Uma marca, e não a foto da nota.** Foto em base64 pesaria no
documento que o Resumo baixa inteiro.

**7. Tocar na lista Gastos troca a marca.** Abrir cada gasto de cinco
meses seria o motivo de ninguém marcar.

## Tech Stack

Um pacote novo: **`pdf` 3.12.0**. É Dart puro, sem SDK nativo. A 3.13.1 pede
Dart 3.12 e o projeto está no 3.11.

Simulado em 2026-12-15 (`flutter pub add pdf --dry-run`): entram `pdf`,
`barcode`, `bidi` e `path_parsing`; sobem `image` (4.9.1 → 4.11.0) e `dbus`; e
`xml` desce de 7.0.1 para 6.6.1. Nenhum desses três é usado direto pelo app:
`xml` serve ao `image` e ao `dbus`, e o `dbus` só existe no Linux.

**`image` fica preso abaixo da 4.11.** A 4.11.0 aceita o `archive` 4.0.9 no
papel e não compila com ele, e o `pdf` 3.12 não aceita `archive` a partir da 4.1.
O `pubspec.yaml` o declara com faixa e motivo; no app só o `pdf` o usa.

**A fonte padrão do `pdf` só desenha até U+00FF.** "ç", "ã" e "·" passam;
travessão, "•" e emoji não, e no lugar deles o pacote desenha uma caixa vazia,
sem lançar. Os textos fixos ficam dentro desse limite, e o nome
do motorista, que vem do Google e pode ter emoji, passa por um filtro.

O envio usa `share_plus`, que já existe, com `sharePositionOrigin` como em
`home.dart`: sem ele o iPad derruba o app.

## Comandos

```bash
flutter pub add pdf:^3.12.0
flutter analyze
flutter test test/unit/meiReport_test.dart
flutter test test/unit/meiReportPdf_test.dart
flutter test test/widget/meiReportScreen_test.dart
flutter test
```

Nenhum `npm test` nem deploy: nenhuma regra muda.

## Estrutura

```
lib/model/supply.dart                    + hasInvoice
lib/model/maintenance.dart               + hasInvoice
lib/Utils/expenseSummary.dart            + hasInvoice em ExpenseRow
lib/Utils/meiReport.dart                 regras puras: somas, teto, ano inicial, avisos
lib/Utils/collectionRead.dart            uma leitura com o que ela não trouxe
lib/services/firebase.dart               + readCollection, usada pelos três readAll
lib/services/meiReportPdf.dart           o relatório pronto → bytes do PDF
lib/controller/routeController.dart      + readAll: itens, ilegíveis e fromCache
lib/controller/supplyController.dart     + readAll, + setInvoice
lib/controller/maintenanceController.dart + readAll, + setInvoice
lib/screens/addSupply.dart               a linha "Tenho a nota"
lib/screens/addMaintenance.dart          a linha "Tenho a nota"
lib/screens/expensesScreen.dart          a marca na linha, que troca ao toque
lib/screens/meiReportScreen.dart         a tela; leitor e envio injetáveis
lib/services/sharePdf.dart               grava num lugar só e abre a folha de envio
lib/widget/accountMenu.dart              + "Relatório do MEI"
lib/screens/home.dart                    abre a tela
```

- `setInvoice` é um `update` de **um** campo, como `RouteController.updateStatus`:
  não reescreve o gasto e **não relata preço de novo**.
- A cópia do gasto com a marca trocada sai de `fromMap({...toMap(), …})`, e não
  de um construtor repetido, que um dia esqueceria um campo.

## Estratégia de teste

- **Unitário (`meiReport`):**
  - só entram concluído, pago e sem rota; a ida sem rota entra pelo valor
    descontado;
  - as bordas de 1º de janeiro e 31 de dezembro às 23h;
  - o total bate com `companySummary` no mesmo período;
  - **a mesma lista com e sem provisão dá o mesmo relatório**;
  - teto: 81.000,00 dentro, 81.000,01 acima, 97.200,00 até 20%, 97.200,01 mais
    de 20%; os três anos;
  - ano inicial em 31 de maio e em 1º de junho;
  - os avisos, sem cobrar mês que ainda não começou;
  - recarga grátis fora dos dois totais.
- **Unitário (modelos):** `hasInvoice` ausente, `true` e de tipo errado; ida e
  volta pelo mapa sem perder campo.
- **Unitário (PDF):** gera sem lançar com nome com emoji, ano vazio e 400
  gastos; todos os textos fixos até U+00FF.
- **Widget:**
  - a marca nasce desligada, reabre ligada e some na recarga grátis;
  - editar um abastecimento mantém a marca;
  - na lista, tocar troca, e a recusa do servidor desfaz;
  - os estados da tela; o PDF desligado sem conexão;
  - o menu abre a tela.
- **No aparelho:** abrir o PDF, mandar pelo WhatsApp e a fonte grande.

## Fronteiras

- **Sempre:** faturamento e gasto em seções separadas; dizer o que falta; somas
  em centavos; textos em pt-BR.
- **Perguntar antes:** calcular imposto; pedir CNPJ ou CPF; guardar foto de nota;
  gravar a data do pagamento; mudar o que o Resumo soma.
- **Nunca:**
  - usar a provisão como gasto;
  - descontar gasto do número da DASN;
  - chamar o resultado de lucro;
  - imprimir valor ou nome em log;
  - mandar o relatório a um servidor.

## Critérios de sucesso

1. O faturamento do ano é igual ao do Resumo no mesmo período.
2. O número da DASN não muda quando um gasto é criado, marcado ou apagado.
3. Nenhum número do relatório muda quando a provisão de uma rota muda.
4. Um gasto só entra em "com nota" depois que o motorista marca.
5. Tudo o que pode faltar está escrito na tela e no PDF.
6. Sem conexão não sai PDF.
7. O PDF abre no iPhone e no Android, com os acentos certos.
8. `flutter analyze` sem aviso novo e a suíte verde (fora `widget_test.dart`).

## Suposições

1. **MEI comum**, com um CNPJ só. O MEI caminhoneiro tem teto de R$ 251.600, e
   o aviso de teto estaria errado para ele.
2. **Todo o faturamento do MEI está no app.** Quem recebe por fora soma à mão.

## Fora de escopo e dívidas

- **Relatório Mensal de Receitas Brutas.** É obrigatório, e o gov.br manda
  preencher até o dia 20 do mês seguinte. A tabela mês a mês daqui já traz os
  valores; gerar o formulário oficial é o próximo passo natural.
- **A data do pagamento.** Se o contador disser que o ganho conta por ela, falta
  um `paidAt`. Ele só existe a partir do dia em que for gravado, e não dá para
  reconstruir o passado. **Vale perguntar antes de janeiro.**
- **Outros gastos** (decisão 3). A planilha tinha a aba `Despesa`.
- **Parte isenta e lucro tributável**, depois do contador.
- **Planilha ou CSV**, se um contador pedir.

---

# Plano de implementação

Ramo `feat/relatorio-mei`, saindo da `main`. Duas entregas, porque só a
primeira tem data:

```
ENTREGA 1, antes de janeiro         ENTREGA 2, antes de maio
campo ──→ formulários ──→ lista     regras ──→ leituras ──→ tela ──→ PDF ──→ docs
 (1)          (2)          (3)        (4)        (5)        (6)      (7)     (8)
```

A entrega 1 vale sozinha: cada gasto de 2027 registrado sem ela é um gasto para
marcar depois, de memória.

## Riscos

| risco | mitigação |
|---|---|
| Alguém digitar na DASN o faturamento já descontado | seções separadas, e só o bruto no azul |
| Declarar a menos por falta de registro | avisos na tela e no PDF; documento ilegível contado |
| O teto de 2027 não valer, pela condição do orçamento | a tela e o PDF avisam (`meiLimitCaveat`); `meiLimitCents` é um lugar só |
| As dependências que o `pdf` move (`image`, `xml`) quebrarem algo | só indiretas; suíte e build nas duas plataformas na tarefa 7 |
| Emoji no nome quebrar o PDF | filtro até U+00FF e teste |
| A marca trocada por engano na lista | outro toque desfaz |

---

# Tarefas

## Entrega 1: a marca

- [x] **1. O campo nos modelos** *(2026-12-15: `withInvoice` troca a marca pelo
  mapa. A recarga grátis virou `isFreeRecharge`, a mesma regra do "Grátis" do
  extrato)*
  - Aceite: `hasInvoice` em `Supply`, `Maintenance` e `ExpenseRow`; ausente ou
    de tipo errado lê `false`; ida e volta sem perder campo.
  - Verificar: `flutter test test/unit/supply_test.dart
    test/unit/maintenance_test.dart test/unit/expenseRows_test.dart`.

- [x] **2. A linha nos dois formulários** *(2026-12-15: `FormInvoiceRow`, em
  `formParts.dart`, para os dois. Ligar o Grátis esconde a linha sem apagar a
  marca; desligar a traz de volta)*
  - Aceite: nasce desligada; a edição reabre como estava; some na recarga grátis
    e grava `false`.
  - Verificar: `flutter test test/widget/addSupply_test.dart
    test/widget/addMaintenance_test.dart`.

- [x] **3. A marca na lista Gastos** *(2026-12-15: suíte inteira verde, fora
  `widget_test.dart`; no iPhone, build de release, o dono marcou um gasto
  antigo, reabriu a lista e o formulário, e tudo se manteve. A marca muda na hora, sem esperar o servidor, e só a última gravação recusada
  desfaz. Uma frase no topo da lista diz que a linha recebe toque)*
  - Aceite: cada linha diz com ou sem nota; tocar troca com `update` de um
    campo; a recusa desfaz e avisa; nenhum preço é relatado de novo.
  - Verificar: `flutter test test/widget/expensesScreen_test.dart`; suíte
    inteira; no aparelho, marcar um gasto antigo.

## Entrega 2: o relatório

- [x] **4. As regras puras** *(2026-12-15: 32 testes, e doze mutações pegas. O
  teste do teto usa 625 rotas de R$ 129,60, que somadas em `double` passam de
  R$ 81.000,00)*
  - Aceite: regras 1 a 11 e os avisos, com os testes desta spec.
  - Verificar: `flutter test test/unit/meiReport_test.dart`.

- [x] **5. As leituras** *(2026-12-15: um `readCollection` só, e o que a tela
  pode afirmar é `meiSourceOf`: uma leitura que falha derruba o relatório, uma
  do cache basta para o aviso)*
  - Aceite: `readAll` nas três devolve itens, quantos ilegíveis e `fromCache`,
    ou `null` na falha; `watchAll` e `fetchAll` não mudam.
  - Verificar: testes da conversão; `flutter analyze`.

- [x] **6. A tela e o menu** *(2026-12-15: desenhada com Roboto em 360 pt, fonte
  1x e 2x. A linha do combustível diz "Abastecimento", o nome que o card de
  gastos já usa, porque ela soma a recarga. Com a fonte grande o valor desce
  para baixo do nome. Na volta da lista o relatório fica na tela enquanto lê de
  novo)*
  - Aceite: os cinco estados, a troca de ano, "sem nota marcada" abrindo a lista
    e a entrada no menu.
  - Verificar: `flutter test test/widget/meiReportScreen_test.dart
    test/widget/accountMenu_test.dart`.

- [ ] **7. O PDF e o envio** *(2026-12-15: no iPhone, build de release, o
  dono conferiu o total contra o Resumo, os meses, os sem nota, o PDF enviado e o
  modo avião; **falta o Android**. O teste dos textos fixos lê o aviso que o pacote
  imprime, porque a primeira versão dele esperava um erro que não existe e
  passava com um travessão. O arquivo fica numa pasta só, esvaziada antes de cada
  envio: o `share_plus` criaria uma nova por vez. Três páginas com 30 notas, 33
  com 1.100, em meio segundo no Mac)*
  - Aceite: as cinco partes; nome com emoji não quebra; o arquivo temporário não
    se acumula; desligado sem conexão.
  - Verificar: `flutter test test/unit/meiReportPdf_test.dart`; suíte inteira;
    no iPhone e no Android, abrir e mandar.

- [x] **8. Documentação** *(2026-12-15: seção no `CLAUDE.md`. Tetos conferidos
  de novo: a lei está em vigor e nenhuma fonte confirma o orçamento de 2027, daí
  o aviso)*
  - Aceite: seção no `CLAUDE.md` com a exceção da regra 7 e o motivo de a
    provisão ficar de fora; tetos conferidos de novo; status desta spec.
  - Verificar: leitura.
