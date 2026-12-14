# Spec: Histórico de preços do posto

Status: **concluída em 2026-12-14** · Evolui
`docs/specs/postos-da-regiao.md`, `docs/specs/mapa-de-postos.md` e
`docs/specs/postos-favoritos.md`

## Objetivo

O card do posto mostra o preço de **hoje**: o último relato de cada
combustível. Ele não diz se esse preço subiu ontem, se o posto costuma ser mais
caro que os vizinhos, nem quanto o próprio motorista pagou ali nos últimos
meses.

Um botão **"Ver histórico de preços"** no card abre uma tela com dois gráficos
do mesmo posto e do mesmo combustível:

1. **Todos os motoristas:** a variação do preço segundo os relatos de todo
   mundo que abasteceu ali.
2. **Seus abastecimentos:** a variação segundo os registros do motorista
   logado.

O botão aparece onde o card mostra preços: no mapa ("Postos perto de você"), em
"Postos favoritos" e na lista do abastecimento ("Postos da região", nos modos
de busca e Favoritos).

Sucesso = na bomba, ou em casa, o motorista toca no posto, vê como o preço da
gasolina andou nos últimos 12 meses e como os preços que ele pagou se comparam
a isso, na mesma escala.

## Dados

Nada novo é gravado. A tela só **lê** o que já existe.

```
gastop/{stationId}/precos/{reportId}      já existe · imutável · qualquer logado lê
  price  5.89                             R$ por litro
  fuel   "gasolina"                       SupplyFuel.name
  at     "2026-12-14T08:12:03.000"        ISO, a data do abastecimento
  uid    "…"                              some na exclusão da conta; a tela nunca usa

iter/{uid}/supply/{id}                    já existe · só o dono lê
  station  {id, name, lat, lng, …}        o id é o do OSM, o mesmo de gastop
  fuel, value, liters, date (ISO)
  → preço por litro = value / liters      derivado, nunca gravado (Supply.pricePerLiter)
```

### As leituras

1. **Relatos de todos:** `gastop/{id}/precos` com `where('at', >=, <12 meses
   atrás em ISO>)`. É um intervalo num campo só, então serve o índice
   automático. O combustível é filtrado **no app**: `fuel ==` junto do
   intervalo em `at` pediria um índice composto e um deploy antes do app. A
   sobreposição que `firestore.indexes.json` tem em `precos` é no campo `uid`,
   e não tira os índices automáticos de `at`.
2. **Seus abastecimentos:** `iter/{uid}/supply` com `where('station.id', ==,
   id)`. É uma igualdade num campo aninhado, que também tem índice automático.
   A janela de 12 meses e o combustível são filtrados no app.
3. **O veículo ativo**, só quando quem abre a tela não informou o combustível:
   `user/{uid}.activeVehicleId` e `iter/{uid}/vehicles`, resolvidos por
   `VehicleController.activeFrom`, a mesma resolução da AppBar e da provisão.

Nenhuma regra muda e não há deploy: `precos` já tem `allow read` para qualquer
usuário logado, e `supply` e `vehicles` já são lidos pelo dono.

### Dois fatos do passado

- **`at` sempre foi texto ISO** (desde `7be0149`, a primeira versão do
  abastecimento), então o intervalo por texto alcança todos os relatos.
- **Antes da spec `postos-da-regiao.md`, `at` era a hora do registro**, e não a
  do abastecimento. Um abastecimento registrado dias depois aparece no dia do
  registro. Não há como corrigir, porque o relato é imutável de propósito.
  O efeito é pequeno e diminui com o tempo.

## Layout

### O botão no card

```
┌────────────────────────────────────┐
│ [logo] Aldeota                  ☆  │
│        Posto Ipiranga Des. Moreira │
│ Gasolina    Etanol     Diesel      │
│ R$ 6,29     R$ 4,59    —           │
│ há 2 dias   há 5 dias              │
│ ────────────────────────────────── │
│ 📈 Ver histórico de preços       › │
└────────────────────────────────────┘
```

- **Uma linha de largura inteira abaixo da faixa de preços**, e não um ícone
  ao lado da estrela. O cabeçalho já leva logo, nome, distância e a estrela (ou
  o "×" do mapa). Um quarto item ali cortaria o nome primeiro, e com fonte
  grande estouraria a linha.
- Só aparece onde a faixa aparece: `StationCard` ganha `onHistory`, e ele só é
  desenhado quando há `pricesState`. No campo do formulário de abastecimento
  (`StationField`) não há faixa, e o botão não aparece. Lá o posto já foi
  escolhido, e o lugar de consultar é a lista.
- Na lista do abastecimento, **tocar no botão não escolhe o posto**. O card
  inteiro é o toque de "escolher", e o botão consome o próprio toque.

### A tela

```
┌──────────────────────────────────────┐
│ ←  Histórico de preços               │
├──────────────────────────────────────┤
│ [logo] Aldeota                       │
│        Posto Ipiranga Des. Moreira   │
│                                      │
│   ( Gasolina │ Etanol │ Diesel )     │  só os que têm dado
│                                      │
│ ┌ Todos os motoristas ─────────────┐ │
│ │ Mediana por dia · 23 relatos     │ │
│ │ 6,40 ┤          •──•             │ │
│ │ 6,20 ┤ •──•──•─•    •──•         │ │
│ │      └ 03/01 ………………… 14/12       │ │
│ │ Último 6,29 · Menor 6,09 · Maior │ │
│ └──────────────────────────────────┘ │
│ ┌ Seus abastecimentos ─────────────┐ │
│ │ 6 abastecimentos                 │ │
│ │ (mesma escala, mesmas datas)     │ │
│ │ 2 abastecimentos sem litros      │ │
│ │ ficaram de fora                  │ │
│ └──────────────────────────────────┘ │
│ Últimos 12 meses                     │
└──────────────────────────────────────┘
```

- O cabeçalho é o do próprio `StationCard`, sem faixa, sem toque e sem botão:
  o motorista vê de que posto está falando, com o mesmo logo e o mesmo título.
- O seletor é o `SegmentedSelector` de escolha única, com um indicador que
  desliza (ver "One sliding indicator, three rails" no `CLAUDE.md`). Ele só
  aparece com **dois ou mais** combustíveis com dado. Com um só, o nome do
  combustível aparece no lugar dele. No título dos cards, que o `ChartCard`
  põe em maiúsculas numa linha só, "SEUS ABASTECIMENTOS · GASOLINA" cortaria
  num celular estreito.
- Os dois gráficos são `ChartCard` na paleta `ChartPalette.azul`, a mesma do
  resto do app. Os números trocam sem transição, e a linha anima na troca de
  combustível (`ChartMotion`, "o gráfico anima a grandeza, nunca o número").
- Os resumos são `ChartStat`: **Último**, **Menor** e **Maior** da janela.

## Regras

Todas puras, em `lib/Utils/priceHistory.dart`, sem Flutter e sem Firestore.

1. **Janela:** de `DateTime(hoje.year - 1, hoje.month, hoje.day)` até hoje,
   pelo construtor e nunca com `Duration` (a regra das semanas no `CLAUDE.md`).
2. **Um ponto por dia em "todos":** a **mediana** dos relatos daquele dia e
   daquele combustível. Com quantidade par, a média dos dois do meio. O dia é a
   data **local** de `at`.
3. **Um ponto por dia em "você":** a mediana dos seus abastecimentos daquele
   dia, quase sempre um só. A regra é a mesma para os dois gráficos poderem ser
   lidos lado a lado.
4. **A mesma escala:**
   - **X:** do primeiro ponto entre as duas séries até hoje. Com 12 meses fixos,
     um posto com três semanas de relato espremeria tudo no canto direito.
   - **Y:** do menor ao maior preço das duas séries, com margem, arredondado
     para R$ 0,10.
   - Os dois gráficos recebem os mesmos quatro limites.
5. **Combustível inicial:** o primeiro desta ordem que tiver dado em algum dos
   dois gráficos.
   1. O combustível que quem abriu informou. "Postos da região" aberto do
      formulário de abastecimento passa o que está no formulário.
   2. O do veículo ativo, quando ele obriga um (`SupplyFuel.fromVehicle`). O
      flex não obriga nenhum, e o elétrico não está entre os da bomba.
   3. O do seu último abastecimento naquele posto.
   4. O primeiro de `pumpFuels` (gasolina, etanol, diesel) com dado.
6. **O seletor** lista os `pumpFuels` com pelo menos um ponto em algum dos dois
   gráficos, na ordem de `pumpFuels`.
7. **O que fica de fora aparece escrito.** Abastecimento seu, naquele posto e
   naquele combustível, sem litros não tem preço por litro e não vira ponto. O
   card diz quantos ficaram de fora. O mesmo vale para o preço fora da curva
   (regra 9). Relato de outra pessoa malformado (sem
   preço, preço ≤ 0, `at` ilegível) é descartado sem frase: não é dado do
   motorista, e ele não tem como corrigir.
8. **"Você" vem do `supply`, e não dos seus relatos em `precos`.** O
   abastecimento é o seu registro. Ele carrega as correções feitas depois (editar
   não relata de novo, ver `editar-gastos.md`) e os relatos que se perderam sem
   sinal (`postos-da-regiao.md`: a transação offline falha, e o abastecimento
   fica).
9. **Fora da curva:** antes da mediana por dia, cada preço (relato de todos ou
   abastecimento seu) que se afasta **mais de 30%** da mediana da janela
   inteira daquele combustível, somadas as duas fontes, fica de fora. Cada
   card diz quantos dos seus ficaram de fora ("1 preço fora da curva ficou de
   fora"). A referência é uma só para os dois gráficos, para o mesmo preço não
   entrar num e sair do outro.

## Estados

Cada gráfico tem os seus. Os dois **aparecem** juntos, porque o combustível
que ambos mostram depende das duas leituras (quais combustíveis têm dado, qual
foi o seu último abastecimento ali), mas a falha ou o vazio de um nunca muda o
outro.

1. **Carregando:** um espaço do tamanho do gráfico, **sem** frase. Dizer
   "ninguém relatou" antes de saber é a mentira do sol do `getWeather`.
2. **Falha:** "Não foi possível carregar os preços deste posto." /
   "Não foi possível carregar seus abastecimentos."
3. **Só o cache, sem servidor:** offline, o `get()` do Firestore responde do
   cache **sem erro**, e o cache pode estar vazio.
   - **Vazio vindo do cache conta como falha:** é "não sei", e não "ninguém
     relatou".
   - **Não vazio vindo do cache desenha**, com a linha "Sem conexão: pode faltar
     relato recente."
   - O carregador devolve `isFromCache` junto da lista, e a tela decide por ele.
   - Uma série vazia vinda só do cache também é falha, mesmo com o cache tendo
     outros combustíveis: sobre **este**, o cache não sabe nada.
4. **Vazio:** "Ninguém relatou o preço da gasolina aqui nos últimos 12 meses." /
   "Você não abasteceu gasolina aqui nos últimos 12 meses."
5. **Pronto:** a linha, os pontos, os três resumos e, quando houver, a frase do
   que ficou de fora.

**Posto sem dado nenhum**, em nenhum combustível e em nenhum dos dois: uma frase
só, "Nenhum preço registrado neste posto nos últimos 12 meses.", sem seletor e
sem gráficos. Isso só vale quando **as duas** leituras responderam. Com uma
falha não dá para afirmar isso, e os dois gráficos aparecem, cada um com o seu
estado.

## Decisões

Fechadas em 2026-12-14, as oito na recomendação.

**1. Combustível:** seletor no topo, começando pelo combustível do veículo
ativo, e os dois gráficos seguem a escolha. Misturar gasolina e etanol numa
linha não faz sentido. (A ordem completa, com o flex, está na regra 5.)

**2. Vários preços no mesmo dia:** um ponto por dia, a **mediana**. Um relato
digitado errado não vira pico quando há outros no dia. É a defesa que o
comentário das regras de `precos` já anunciava.

**3. Mesma escala nos dois gráficos**, de preço e de datas. Com escalas
diferentes, 10 centavos parecem um salto num e uma reta no outro.

**4. Período:** 12 meses, sem seletor na primeira versão.

**5. O que fica de fora aparece escrito** (regra 7).

**6. "Sem dados" e "não carregou" são frases diferentes** (Estados).

**7. O botão vai no card**, então aparece nos lugares que mostram preços. Na
lista do abastecimento, ele não escolhe o posto.

**8. Preço fora da curva:** descartado e dito (regra 9). Um preço com os litros
digitados errados (4 em vez de 40), sozinho num dia, viraria um pico, e a mediana
do dia não o dilui. Como a escala é comum, ele achataria as duas linhas. Trinta
por cento fica bem acima do que o preço real anda num ano e bem abaixo de um erro
de digitação. A alternativa recusada era mostrar tudo.

## Tech Stack

Nada novo. `fl_chart` 1.2 (que já desenha a linha dos gráficos), `ChartCard`,
`ChartPalette`, `ChartStat`, `ChartMotion`, `SegmentedSelector`, `StationCard`,
`VehicleController.activeFrom` e Firestore.

O `LineChartCard` que existe não serve como está: ele recebe uma série de
inteiros seguidos (dia da semana, hora). Preço tem dias faltando, e o eixo X
precisa ser a data. O gráfico novo é um widget próprio, construído sobre o
mesmo `ChartCard`.

## Comandos

```bash
flutter analyze
flutter test test/unit/priceHistory_test.dart
flutter test test/unit/priceReport_test.dart
flutter test test/widget/priceHistoryChart_test.dart
flutter test test/widget/priceHistoryScreen_test.dart
flutter test test/widget/stationCard_test.dart
flutter test test/widget/stationsMapScreen_test.dart
flutter test test/widget/stationsScreen_test.dart
flutter test test/widget/favoriteStationsScreen_test.dart
flutter test
```

Nenhum `npm test` nem deploy: nenhuma regra muda.

## Estrutura

```
lib/model/priceReport.dart              o relato lido de `precos`; fromMap tolerante
lib/Utils/priceHistory.dart             regras puras: janela, mediana por dia, escala,
                                        combustível inicial, o que ficou de fora
lib/controller/stationController.dart   + reportsSince(stationId, since)
lib/controller/supplyController.dart    + forStation(uid, stationId)
lib/widget/priceHistoryChart.dart       um gráfico: ChartCard + LineChart com X em dias
lib/screens/priceHistoryScreen.dart     a tela; carregadores injetáveis
lib/widget/stationCard.dart             + onHistory e a linha "Ver histórico de preços"
lib/screens/stationsMapScreen.dart      passa onHistory no card do posto tocado
lib/screens/favoriteStationsScreen.dart passa onHistory
lib/screens/stationsScreen.dart         passa onHistory nos dois modos; + fuel
lib/screens/addSupply.dart              passa o combustível do formulário
test/unit/priceHistory_test.dart
test/unit/priceReport_test.dart
test/widget/priceHistoryChart_test.dart
test/widget/priceHistoryScreen_test.dart
test/widget/stationCard_test.dart       ampliado
```

## Estratégia de teste

- **Unitário (`priceHistory`, `PriceReport`):**
  - mediana com quantidade ímpar e par;
  - o dia pela data local;
  - filtro por combustível e pela janela, com a borda de 12 meses incluída;
  - escala comum com margem e arredondamento, e com uma série vazia;
  - a ordem do combustível inicial: informado, veículo, último abastecimento,
    primeiro com dado; flex pula o veículo;
  - a contagem dos abastecimentos sem litros;
  - relato malformado ignorado sem lançar exceção.
- **Widget, com carregadores injetados** (o padrão `saver`/loader do projeto):
  - **gráfico:** os dois cards recebem os mesmos `minX`/`maxX`/`minY`/`maxY`. Isso
    se testa no `LineChartData` dos dois `LineChart`, que é a causa e não a
    aparência;
  - **tela:**
    - carregando, falha, vazio e "só cache" com frases diferentes, e cada
      gráfico com o seu estado;
    - o seletor só com combustíveis com dado, escondido com um só;
    - trocar o combustível troca os dois;
    - posto sem nada mostra uma frase só;
  - **card:** a linha aparece só com `onHistory` e só com faixa; tocar nela
    chama `onHistory` e **não** `onTap`;
  - **as três telas:** o botão abre o histórico; em "Postos da região",
    abrir o histórico não devolve o posto ao formulário.
- **No aparelho:**
  - a linha do card com fonte grande;
  - o gráfico com poucos pontos e com muitos;
  - o modo avião (o estado "só cache").

## Fronteiras

- **Sempre:** as duas séries com os mesmos limites; mediana por dia nas duas;
  frases diferentes para "não sei" e "não há"; textos em pt-BR; carregadores
  injetáveis.
- **Perguntar antes:**
  - qualquer escrita;
  - um documento agregado ou uma Cloud Function para o histórico;
  - um seletor de período;
  - anúncio nesta tela;
  - mudar o que a faixa de preços do card mostra.
- **Nunca:**
  - mostrar, guardar ou imprimir em log o `uid` de quem relatou;
  - escrever em `precos`, que é imutável;
  - recalcular o passado com um preço de hoje;
  - usar `Duration` para a janela.

## Critérios de sucesso

1. O botão aparece no card do mapa, de "Postos favoritos" e de "Postos da
   região" (nos dois modos), e não aparece no campo do formulário.
2. Na lista do abastecimento, abrir o histórico e voltar não escolhe o posto.
3. Os dois gráficos usam a mesma escala de preço e de datas, provado por teste.
4. Um dia com vários relatos vira um ponto, a mediana deles.
5. O combustível inicial segue a regra 5, e trocar de combustível troca os
   dois gráficos.
6. Abastecimento sem litros é contado na frase do que ficou de fora.
7. Falha, "só cache" vazio e vazio de verdade têm frases diferentes.
8. `flutter analyze` sem aviso novo e a suíte verde (fora `widget_test.dart`).

## Suposições

1. **"Todos" inclui o próprio motorista.** É o histórico do posto, e não "os
   outros contra você". Por isso, enquanto quase todos os relatos de um posto
   forem dele, os dois gráficos saem parecidos.
2. **Relato de conta excluída conta.** Ele perdeu o `uid`, mas o preço e a data
   continuam verdadeiros.
3. **O preço aparece com duas casas**, por `CurrencyFormatterHelper.formatMoney`,
   como na faixa do card. A bomba mostra três casas (6,299), e o gráfico mostra
   R$ 6,30, como o resto do app.
4. **Sem cache próprio:** cada abertura lê de novo. Um posto com poucos relatos
   por semana custa algumas dezenas de leituras por abertura.

## Fora de escopo e dívidas

- **Seletor de período** (decisão 4).
- **Um documento agregado por posto e mês**, mantido por uma Function, para
  quando um posto tiver milhares de relatos por ano. Hoje a leitura direta é
  mais barata do que a Function seria.
- **Comparar num número só** ("você pagou em média R$ 0,08 acima dos outros").
  Os gráficos permitem ver isso; calcular é outra conta, com outras armadilhas.
- **Dívida já existente, a confirmar no aparelho:** `StationController.pricesFor`
  usa o mesmo `get()`. Se offline o cache vier vazio, a faixa do card mostra
  `—` ("ninguém relatou") em vez de "Não foi possível carregar os preços". É a
  armadilha do estado 3, fora desta tela. Fica registrada aqui, e não é
  corrigida nesta spec.

## Perguntas em aberto

Nenhuma. A do preço fora da curva virou a decisão 8.

---

# Plano de implementação

Ramo `feat/historico-de-precos`, saindo de `feat/leitor-2`. Esse ramo ainda não
entrou na `main` e já mexe no `stationsMapScreen.dart` (a descida da câmera);
sair da `main` daria conflito no mesmo arquivo.

```
regras puras ──→ leituras ──→ gráfico ──→ tela ──→ botão nos 3 lugares ──→ docs
     (1)            (2)         (3)        (4)             (5)              (6)
```

1. **As regras primeiro**, sem Flutter e sem Firestore. São a maior parte do
   que pode dar errado (mediana, escala, combustível inicial) e as mais
   baratas de testar.
2. **As leituras** ficam fora da tela, com o `isFromCache` no resultado.
3. **O gráfico** sozinho, provando a escala comum antes de existir a tela.
4. **A tela** com carregadores injetados, testada sem Firestore.
5. **O botão** por último: é a única tarefa que mexe em telas que já
   funcionam, e quando chegar a vez dele, o destino já existe e está testado.

## Pontos de verificação

- Depois da 1: os testes unitários verdes.
- Depois da 4: `flutter test` inteiro verde (fora `widget_test.dart`).
- Depois da 5: no aparelho, abrir o histórico pelos três lugares, com o modo
  avião uma vez. No S21, isso pede trocar o iter da Play pelo de debug: pergunto
  antes.

## Riscos

| risco | mitigação |
|---|---|
| Offline, o cache vazio parecer "ninguém relatou" | estado 3: vazio do cache é falha; teste de widget com `isFromCache` |
| Um preço digitado errado achatar a escala dos dois | decisão 8: corte de 30% sobre a mediana da janela, dito no card |
| O botão roubar o toque de "escolher" na lista | teste: tocar no botão não chama `onTap` nem devolve o posto |
| Os testes das três telas quebrarem com o parâmetro novo no card | `onHistory` opcional; cada tela passa o seu, e os helpers `_open` mudam uma vez |
| Fonte grande quebrar a linha do botão | a linha tem largura inteira e quebra em vez de estourar; conferir no aparelho |
| Um posto popular custar muitas leituras por abertura | aceito agora (suposição 4); o agregado fica em "fora de escopo" |

---

# Tarefas

- [x] **1. Regras puras e o modelo do relato** *(2026-12-14: 30 testes. O
  corte só vale com 3 preços ou mais, somadas as duas fontes: com dois, a
  mediana fica no meio deles e cortaria os dois. Combustível desconhecido no
  relato é descartado, e não lido como gasolina pelo `readEnum`)*
  - Aceite: `PriceReport.fromMap` devolve `null` para relato malformado, sem
    lançar exceção; `priceHistory.dart` com janela, mediana por dia, escala
    comum, combustível inicial, combustíveis com dado e a contagem do que
    ficou de fora, e o corte de 30% (regra 9).
  - Verificar: `flutter test test/unit/priceHistory_test.dart
    test/unit/priceReport_test.dart`.
  - Arquivos: `lib/model/priceReport.dart`, `lib/Utils/priceHistory.dart` e os
    dois testes.

- [x] **2. As leituras** *(2026-12-14: as duas devolvem `HistoryRead`, a
  lista e o `fromCache`; o que isso significa é `sourceOf`, puro e testado.
  A conversão dos relatos é `parsePriceReports`)*
  - Aceite: `StationController.reportsSince` e `SupplyController.forStation`
    devolvem a lista e o `isFromCache`, ou `null` na falha; a conversão do
    snapshot é uma função pura, testada sem Firestore.
  - Verificar: os testes unitários da conversão; `flutter analyze`.
  - Arquivos: `lib/controller/stationController.dart`,
    `lib/controller/supplyController.dart` e os testes.

- [x] **3. O gráfico** *(2026-12-14: 8 testes. A linha é **reta** entre os
  pontos: entre dois relatos ninguém pagou nada, e a curva desenharia preços
  que não existiram. Os rótulos do eixo de preço andam em degraus de R$ 0,10,
  e um dia só abre um dia de folga para cada lado, para o eixo não ter largura
  zero)*
  - Aceite: `PriceHistoryChart` desenha uma série de pontos com X em dias e
    recebe os limites de fora; tooltip com a data e o preço ("· 3 relatos" em
    "todos"); `ChartStat` com Último, Menor e Maior.
  - Verificar: `flutter test test/widget/priceHistoryChart_test.dart`.
  - Arquivos: `lib/widget/priceHistoryChart.dart` e o teste.

- [x] **4. A tela** *(2026-12-14: 16 testes; suíte inteira 2216 verdes, fora
  `widget_test.dart`. O teste da escala comum passava **também com escalas
  separadas** nos dados de antes: o abastecimento caía dentro da faixa dos
  relatos. Ele agora usa um abastecimento mais antigo e mais barato, e a
  mutação falha)*
  - Aceite: os estados de cada gráfico, o seletor, o combustível inicial, a
    escala comum entre os dois e a frase do posto sem nada.
  - Verificar: `flutter test test/widget/priceHistoryScreen_test.dart`;
    `flutter test` inteiro.
  - Arquivos: `lib/screens/priceHistoryScreen.dart` e o teste.

- [x] **5. O botão nos três lugares** *(2026-12-14: 5 testes no card e 5 nas
  três telas; suíte inteira 2226 verdes, fora `widget_test.dart`. Um
  `openPriceHistory` só, em `priceHistoryScreen.dart`, para os três lugares.
  O botão aparece também com a faixa em falha: a leitura dos preços de hoje
  falhar não diz nada sobre o histórico)*
  - Aceite: `StationCard.onHistory`; o mapa, "Postos favoritos" e "Postos da
    região" abrem o histórico; o formulário passa o combustível; abrir o
    histórico da lista não escolhe o posto.
  - Verificar: os testes de widget do card e das três telas.
  - Arquivos: `lib/widget/stationCard.dart`, `stationsMapScreen.dart`,
    `favoriteStationsScreen.dart`, `stationsScreen.dart`, `addSupply.dart`
    (mais os testes).

- [x] **6. Documentação e aparelho** *(2026-12-14: seção no `CLAUDE.md`; no
  iPhone, build de release, o dono abriu o histórico e confirmou que
  funciona. O S21 ficou de fora: está com o iter da Play para o teste de
  anúncio. O build de depuração não chegou a abrir: o Xcode 27 não conectou
  o depurador em três tentativas, com o Mac em 18 GB de swap)*
  - Aceite: seção no `CLAUDE.md` com o que não é óbvio (a fonte do "você", a
    escala comum, o estado "só cache"); status desta spec; o ponto de
    verificação no aparelho feito.
  - Verificar: leitura; no aparelho.
  - Arquivos: `CLAUDE.md`, esta spec.
