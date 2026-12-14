# Spec: Recarga do carro elétrico

Status: **concluída em 2026-12-14** · Aprovada e criada em 2026-12-14 · Evolui
`docs/specs/abastecimento.md`, `docs/specs/consumo-real.md` e
`docs/specs/cadastro-veiculo.md` · Etapa 1 de 2: a etapa 2 (carregadores na
busca e no mapa) depende de uma fonte de dados e tem spec própria

## Objetivo

O cadastro do veículo já aceita **Elétrico**, com "Preço do kWh" e "Consumo
(km/kWh)", e a provisão das rotas já cobra a energia por quilômetro: a conta é
a mesma "preço ÷ quanto rende" de qualquer combustível (`vehicleCost.dart`).
O que falta é **registrar a recarga**. Hoje, com um veículo elétrico ativo, o
formulário de abastecimento pede "Litros" e "Preço do litro", o consumo medido
sai em "km/l", e o card de gastos soma kWh com litros num "R$/L".

Usuário: o entregador com carro elétrico. Sucesso = ele registra a recarga da
noite, em casa, e a do carregador rápido no meio da rota; vê o gasto no
Resumo; vê o km/kWh medido no card do veículo; e o app oferece, para o
cadastro, um preço do kWh que representa **onde ele carrega de verdade**, e
não a última recarga.

### O que a etapa 1 não faz

Não mostra carregadores na busca nem no mapa. Em 2026-12-14 o OpenStreetMap,
de onde vêm os postos, conhecia **11** carregadores (`amenity=charging_station`)
em toda a região consultada (`regionQueried`): 7 sem nome, 5 de moto (Voltz), e
nenhum com preço. Uma busca de carregadores feita com ele seria um mapa vazio.
O Open Charge Map pede uma chave, e a cobertura dele em Fortaleza ainda não foi
medida. Essa decisão é a etapa 2.

## Dados

**Nenhum campo novo e nenhuma regra nova.** A recarga é um `Supply` com
`fuel: "eletrico"`, na mesma coleção:

```
iter/{uid}/supply/{id}
  fuel     "eletrico"
  value    38.40            R$ pagos; 0 na recarga grátis
  liters   32.0             na recarga, kWh (ver a decisão 1)
  odometer 48210            opcional, como no combustível
  station  {id: "", name: "Em casa"}           em casa
           {id: "way-…", name: "Posto …", …}   da lista
           {id: "", name: "Carregador do shopping"}   digitado
  date, createdAt, vehicleId, lat, lng   como hoje
```

`pricePerLiter` (`value / liters`) vira, na recarga, o **preço do kWh**, sem
mudar uma linha: a divisão não sabe a unidade.

### Por que nenhum documento antigo quebra

Um motorista com veículo elétrico já podia registrar abastecimento: o
`SupplyFuel.fromVehicle` devolve `eletrico`, e o formulário gravava o que ele
digitou no campo "Litros". Quem carrega um elétrico não tem litro nenhum para
digitar ali, então o número gravado só pode ser kWh. Reaproveitar `liters`
lê esses documentos do jeito que eles foram escritos. Um campo `kwh` novo os
deixaria sem quantidade.

## Layout

### O formulário em modo recarga

O modo vem do combustível, e o combustível vem do veículo: com o veículo
**elétrico** ativo, o formulário inteiro é uma recarga. Não há seletor
"Combustível/Energia": flex continua perguntando só gasolina ou etanol, e sem
veículo cadastrado continua gasolina (decisão 5).

```
┌ Recarga ────────────────────────────────┐   título; "Editar recarga" na edição
│ [Dolphin Mini ▾]                        │   veículo, como hoje
│ Data         14/12/2026                 │
│ Valor        R$ 38,40                   │
│ ( ) Recarga grátis                      │   novo; liga = valor R$ 0
│ kWh (opcional)   32                     │   "Litros (opcional)" vira isto
│ ┌ Preço do kWh   R$ 1,2000 ┐            │   "Preço do litro" vira isto
│ KM do painel (opcional)                 │
│ LOCAL                                   │   "POSTO" vira isto
│ [ Em casa | Fora de casa ]              │   novo
│ (Fora de casa) [ escolher o local ›  ]  │   o StationField de hoje
│ [ REGISTRAR RECARGA ]                   │
└─────────────────────────────────────────┘
```

- **Recarga grátis:** com o interruptor ligado, o campo Valor fica R$ 0,00,
  desabilitado, e o kWh passa a ser **obrigatório** ("Informe os kWh da
  recarga grátis"). Uma recarga de R$ 0 sem kWh não registra nada que alguma
  conta use.
- **Em casa:** não abre lista nenhuma, e grava o posto digitado "Em casa".
- **Fora de casa:** mostra o `StationField` de hoje, que abre "Postos da
  região": muito carregador fica dentro de posto, e "Outro / não listado"
  digita o nome do carregador do shopping.

### Fora do formulário

| onde | hoje | na recarga |
|---|---|---|
| extrato (`ExpensesScreen`), subtítulo | `Gasolina · 39,8 L · R$ 6,2893/L` | `Elétrico · 32,0 kWh · R$ 1,2000/kWh` |
| extrato, título sem posto | `Posto não informado` | `Local não informado` |
| extrato, valor | `R$ 0,00` | `Grátis` |
| card de gastos, linha de baixo | `2 abastecimentos · 72,5 L · R$ 5,94/L` | `2 abastecimentos · 3 recargas · 72,5 L · R$ 5,94/L · 96,0 kWh · R$ 1,10/kWh` |
| card de gastos, consumo | `10,96 km/l` | `6,80 km/kWh` |
| card do veículo, consumo | `10,00 km/l no cadastro · 10,96 medido` | `6,50 km/kWh no cadastro · 6,80 medido` |
| card do veículo, sem medição | "Informe o KM ao abastecer para medir o consumo" | "Informe o KM ao recarregar para medir o consumo" |
| aviso de consumo sem dado | "Um abastecimento está sem os litros…" | "Uma recarga está sem os kWh…" |

A linha "Abastecimento" do card de gastos, a do dinheiro, continua uma só e
soma as recargas. Dinheiro é dinheiro; o que não pode ser somado é litro com
kWh.

## Regras

1. **Recarga nunca relata preço.** `StationController.canReport` recusa
   `eletrico`. Hoje uma recarga com kWh num posto da lista grava
   `prices.eletrico` no `gastop` daquele **posto de gasolina**, e um relato em
   `precos`, que é imutável. Ninguém vê esse preço, porque a faixa do card só
   mostra os três `pumpFuels`, mas é dado sujo na coleção de todos.
2. **A unidade vem do combustível:** `SupplyFuel.unit` é `L` ou `kWh`, e todo
   texto que hoje escreve `L`, `/L`, `litros` ou `km/l` pergunta a ela.
3. **O card de gastos soma litros com litros e kWh com kWh.** O preço médio de
   cada um divide só o dinheiro dos registros que informaram a própria
   quantidade, como `expenseSummary` já faz com os litros.
4. **O preço do kWh oferecido ao veículo é a média ponderada dos últimos 30
   dias**, e não o da última recarga: total pago ÷ kWh total das recargas
   daquele veículo com kWh, a de agora incluída, e as grátis também, porque os
   kWh delas rodaram quilômetros de verdade. Só oferece com **3 ou mais**
   recargas com kWh na janela. A janela é `DateTime(y, m, d - 30)`, nunca
   `Duration`. Em casa o kWh custa perto de R$ 1 e no carregador rápido passa
   de R$ 2: oferecer o preço da última recarga rápida dobraria a provisão de
   toda rota seguinte de quem carrega quase sempre em casa. Para o combustível
   líquido nada muda: a bomba cobra quase o mesmo em qualquer posto, e a última
   é uma boa estimativa.
5. **O km/kWh medido segue a regra do km/l** (`fuelEconomy.dart`): distância
   entre o primeiro e o último hodômetro, sobre os kWh de todas as recargas
   menos a primeira; uma recarga **sem kWh dentro da janela** invalida a
   medição; mostrado a partir de 2 recargas, oferecido ao cadastro a partir de
   3.
6. **Em casa é o posto digitado "Em casa"** (`homeStationName`), com id vazio:
   o mesmo caminho do "Outro / não listado", que já nunca relata. Ao reabrir
   para editar, um posto sem id com esse nome volta como "Em casa".
7. **Nada disso é descontado do lucro.** A recarga é extrato, como o
   abastecimento: a rota já cobra a energia como provisão (`km × R$/km`), e
   subtrair o gasto real contaria a energia duas vezes (ver "Expenses are a
   statement" no `CLAUDE.md`).

## Estados

Nenhum novo. Salvar, falhar ao salvar, editar e a oferta ao veículo são os do
abastecimento. A única validação nova é a do kWh obrigatório com a recarga
grátis ligada.

## Decisões

1. **`liters` guarda kWh, sem campo novo.** O nome do campo mente na recarga,
   e o custo disso é um comentário no modelo. Um campo `kwh` deixaria sem
   quantidade as recargas que já foram gravadas no campo "Litros", e obrigaria
   `pricePerLiter`, o consumo medido e o extrato a escolher entre dois campos.
   A divisão `value / liters` já é a certa nas duas unidades.
2. **A média de 30 dias para o preço do kWh**, e não a última recarga (regra 4).
3. **Em casa é um nome digitado, não um campo.** O que "em casa" muda é a
   tela: não abrir a lista, que em casa é a lista em volta de casa. Nenhuma
   conta usa o local, e um campo que não alimenta conta nenhuma não entra.
4. **Recarga grátis grava R$ 0**, e não fica sem registro. Os kWh dela rodaram
   quilômetros: sem ela, o km/kWh medido acharia que o carro andou mais com
   menos energia.
5. **Recarga só com veículo elétrico.** O veículo é quem diz que o carro é
   elétrico, e é ele que precisa do preço do kWh e do consumo para a provisão
   das rotas. Sem veículo cadastrado, o formulário continua sendo de
   gasolina, como hoje.
6. **O kWh anotado é o que o carregador ou o app cobrou**, e não o do painel do
   carro. Entre a tomada e a bateria se perdem 10 a 15%, e essa perda é custo
   por quilômetro. O campo diz isso na dica: "o que o carregador cobrou".

## Tech Stack

Nada novo. Flutter, Firestore, `SegmentedButton` (já usado no formulário de
manutenção), `StationField` e `StationsScreen`.

## Comandos

```bash
flutter analyze
flutter test test/unit/supply_test.dart
flutter test test/unit/expenseRules_test.dart
flutter test test/unit/expenseSummary_test.dart
flutter test test/unit/fuelEconomy_test.dart
flutter test test/unit/supplyController_test.dart
flutter test test/widget/addSupply_test.dart
flutter test test/widget/expenseCard_test.dart
flutter test test/widget/expensesScreen_test.dart
flutter test test/widget/vehicleCard_test.dart
flutter test
```

Nenhum `npm test` nem deploy: nenhuma regra muda.

## Estrutura

```
lib/model/supply.dart              + SupplyFuel.unit, isEnergy; homeStationName;
                                   comentário de que liters é kWh na recarga
lib/controller/stationController.dart   canReport recusa eletrico
lib/Utils/expenseRules.dart        + averageEnergyPrice (30 dias, ≥ 3); a oferta
                                   de preço da recarga usa a média
lib/Utils/expenseSummary.dart      litros e kWh separados; subtítulo e título
                                   do extrato pela unidade
lib/Utils/fuelEconomy.dart         formatEconomy e a frase do gap pela unidade
lib/screens/addSupply.dart         o modo recarga: rótulos, grátis, Em casa/Fora
lib/widget/expenseCard.dart        a linha de baixo com recargas e kWh
lib/widget/vehicleCard.dart        km/kWh
lib/screens/expensesScreen.dart    "Grátis" no lugar de R$ 0,00
```

## Estratégia de teste

- **Unitário:**
  - `canReport` recusa `eletrico` com posto, kWh e data válidos, e continua
    aceitando gasolina;
  - `expenseSummary` com gasolina e recarga: os litros não levam os kWh, os
    dois preços médios saem separados, e o dinheiro soma tudo;
  - `averageEnergyPrice`: ponderada, grátis incluída, janela de 30 dias com a
    borda incluída, outro veículo de fora, sem kWh de fora, e `null` com menos
    de 3;
  - km/kWh medido pelo mesmo `measuredEconomy`, e a frase do gap em kWh;
  - a unidade e os textos do extrato.
- **Widget (`addSupply`):**
  - com veículo elétrico: título, rótulos, "Preço do kWh", botão;
  - com veículo a gasolina: nada muda (os testes de hoje continuam verdes);
  - recarga grátis sem kWh não salva e diz por quê; com kWh salva R$ 0;
  - Em casa grava "Em casa" sem id e não abre a lista; Fora de casa abre;
  - editar uma recarga "Em casa" reabre em Em casa;
  - a oferta de preço mostra a média, e não o preço desta recarga.
- **Widget (gastos e veículo):** a linha de baixo do card, "Grátis" no extrato,
  e km/kWh no card do veículo.
- **Aparelho:** cadastrar um veículo elétrico de teste, registrar uma recarga
  em casa, uma grátis e uma fora, e conferir o Resumo e o card do veículo.

## Fronteiras

- **Sempre:** a unidade decidida por `SupplyFuel.unit`, nunca por um `if`
  espalhado; testes antes de cada commit.
- **Perguntar antes:** campo novo no `Supply`; mudar o que o combustível
  líquido oferece ao veículo; instalar no S21, que está com o iter da Play.
- **Nunca:** relatar preço de recarga em `gastop`; descontar a recarga do
  lucro; recalcular provisão de rota antiga com o preço novo do kWh.

## Critérios de sucesso

- Com um veículo elétrico ativo, o formulário diz "Recarga", "kWh" e "Preço do
  kWh", e com um veículo a gasolina nada mudou.
- Uma recarga em casa, uma grátis e uma num posto da lista são gravadas, e
  nenhuma cria documento em `gastop`.
- O card de gastos de um período com gasolina e recarga mostra litros e kWh
  separados, com o dinheiro somado na linha do Abastecimento.
- Com 3 recargas no mês, a oferta de preço ao veículo é a média ponderada.
- O card do veículo mostra o consumo em km/kWh.

## Suposições

- Quem tem carro elétrico carrega quase sempre em casa, e às vezes em
  carregador público pago ou grátis.
- O carregador público e o app dele mostram os kWh cobrados; em casa, o
  wallbox ou o app do carro mostram os kWh da recarga.
- Nenhum motorista hoje tem recarga gravada com algo diferente de kWh no campo
  "Litros".

## Fora de escopo e dívidas

- **Carregadores na busca e no mapa:** etapa 2, com spec própria depois de
  medir uma fonte de dados.
- **Histórico de preços de carregador:** depende da etapa 2.
- **Híbrido plug-in:** o veículo não tem esse tipo, e ele precisaria de dois
  preços e dois consumos no mesmo carro.
- **Preço por minuto e taxa de ociosidade** de carregador público: a recarga
  grava o total pago, e o preço do kWh sai da divisão, seja qual for a regra
  do carregador.
- **Relatos de elétrico já gravados em `precos`**, se existirem: imutáveis, e
  nenhuma tela os lê. Ficam.

## Perguntas em aberto

Nenhuma. As duas foram decididas pelo dono em 2026-12-14, seguindo a
recomendação:

1. **Uma recarga nova vem marcada "Em casa".** É onde acontece a maioria das
   recargas, e é justamente onde a lista de postos não ajuda.
2. **O km/kWh medido é oferecido ao cadastro**, com a mesma regra do km/l (3
   recargas), e a oferta diz em quantas recargas o número se baseia ("medido
   em 5 recargas desde 01/12"). Uma recarga esquecida em casa faz o carro
   parecer mais econômico sem o app perceber, e a frase é o que lembra o
   motorista de conferir.

## Plano

1. As regras puras primeiro, porque tudo depende delas: unidade, `canReport`,
   resumo dos gastos, média do kWh, textos do consumo.
2. O formulário em modo recarga.
3. A oferta ao veículo com a média.
4. O que mostra os gastos e o veículo.
5. Documentação e aparelho.

## Pontos de verificação

- Depois da 1: os testes unitários verdes.
- Depois da 3: `flutter test` inteiro verde (fora `widget_test.dart`).
- Depois da 4: no iPhone, com um veículo elétrico de teste.

## Riscos

| risco | mitigação |
|---|---|
| Recarga em casa esquecida deixa o km/kWh bonito demais | a oferta diz em quantas recargas se baseia (pergunta 2) |
| A média de 30 dias puxada por uma recarga rápida isolada | mínimo de 3 recargas com kWh na janela |
| `liters` com kWh lido como litro por um código futuro | `SupplyFuel.unit` como única fonte da unidade, e o comentário no modelo |
| Os testes do formulário a gasolina quebrarem com o modo novo | eles rodam sem mudança, e são o primeiro sinal |

## Tarefas

- [x] **1. As regras da recarga** *(2026-12-14: 26 testes novos; suíte
  inteira 2252 verdes, fora `widget_test.dart`. `ExpenseSummary.supplies`
  passou a contar só abastecimentos de bomba, e `recharges` as recargas. A
  recarga grátis não mostra preço no extrato: "R$ 0,0000/kWh" seria ruído
  ao lado de "Grátis". `formatEconomy` e `economyGapMessage` recebem o
  combustível com gasolina como padrão, então nenhuma tela muda antes da
  tarefa 4)*
  - Aceite: `SupplyFuel.unit`/`isEnergy`; `canReport` recusa `eletrico`;
    `expenseSummary` separa litros e kWh; `averageEnergyPrice`; os textos do
    consumo e do extrato pela unidade.
  - Verificar: testes unitários.
  - Arquivos: `supply.dart`, `stationController.dart`, `expenseSummary.dart`,
    `expenseRules.dart`, `fuelEconomy.dart`.
- [x] **2. O formulário em modo recarga** *(2026-12-14: 10 testes da
  recarga, mais 1 da dica dos litros e 1 das peças; montado no desenho de
  `redesenho-abastecimento.md`, igual ao quadro aprovado. A dica da decisão 6
  virou uma linha na cabeça azul ("Anote os kWh que o carregador cobrou…"),
  porque a dica do campo é "opcional". O aviso dos kWh obrigatórios é um
  `FormField` à parte, embaixo da linha, que some assim que deixa de valer.
  Recarga gravada sem local reabre "Fora de casa": reabrir "Em casa"
  gravaria um lugar que ninguém escolheu. Trocar de um veículo elétrico para
  outro tipo, ou o contrário, conta como trocar o local. A linha "Em casa |
  Fora de casa" não tem rótulo, como no quadro, e `FormDetailRow.label`
  ficou opcional. Até a tarefa 3, a oferta ao veículo ainda é a desta
  recarga)*
  - Aceite: rótulos e título pela unidade; recarga grátis; Em casa/Fora de
    casa; editar reabre como estava.
  - Verificar: `addSupply_test.dart`, os testes de hoje inclusos.
  - Arquivos: `addSupply.dart`, `supply.dart`.
- [x] **3. A oferta ao veículo** *(2026-12-14: 5 testes de regra e 3 do
  diálogo, os primeiros testes de widget da oferta. `shouldOfferPriceUpdate`
  passou a recusar recarga, para o preço de uma recarga só nunca chegar ao
  cadastro por engano, e `shouldOfferEnergyPrice` decide sobre a média, só
  para veículo elétrico e nunca com média zero. A lista lida depois de
  salvar passa a ter sempre a versão recém-salva, que é o "a de agora
  incluída" da regra 4. A oferta do km/kWh diz "Medido em N recargas.",
  sem o "desde 01/12" do exemplo: a data da primeira recarga não está no
  `FuelEconomy`, e acrescentá-la mexeria em todo lugar que monta esse
  registro. O combustível líquido oferece o mesmo de antes)*
  - Aceite: na recarga, o preço oferecido é a média de 30 dias; o km/kWh
    oferecido diz em quantas recargas se baseia.
  - Verificar: `addSupply_test.dart`, `expenseRules_test.dart`.
  - Arquivos: `addSupply.dart`, `expenseRules.dart`.
- [x] **4. Gastos e veículo** *(2026-12-14: 8 testes. A linha de baixo
  ganhou "N recargas", os kWh e o R$/kWh ao lado dos litros, sem somar um
  com o outro; o preço do kWh some quando só houve recarga grátis, porque
  "R$ 0,0000/kWh" repetiria o "Grátis" do extrato. `expenseValueLabel` é a
  regra do "Grátis" para a linha e para o diálogo de excluir. O kWh no
  subtítulo do extrato já vinha da tarefa 1. No card do veículo, a unidade
  vem do combustível do cadastro, e o flex continua em km/l)*
  - Aceite: a linha de baixo do card de gastos, "Grátis" e kWh no extrato,
    km/kWh no card do veículo.
  - Verificar: testes de widget do card, do extrato e do veículo.
  - Arquivos: `expenseCard.dart`, `expensesScreen.dart`, `vehicleCard.dart`.
- [x] **5. Documentação e aparelho** *(2026-12-14: seção "Recarga: kWh in
  the litres field" no `CLAUDE.md`. No iPhone, build release, o dono aprovou
  o formulário em modo recarga. A oferta ao veículo e o km/kWh do card têm
  testes de widget. A conferência achou três coisas fora do que esta spec
  previa:*
  - *Trocar do elétrico para um flex mantinha o combustível elétrico: o
    formulário ficava em recarga com o seletor Gasolina/Etanol junto, e
    gravaria recarga num carro a combustão. Corrigido em
    `SupplyFuel.forVehicle`, e a troca de unidade apaga a quantidade.*
  - *O Resumo de um mês sem rota escondia o card de gastos. O bug era
    anterior a esta spec, e a recarga só o mostrou, porque o carro de teste
    não tinha rota. Corrigido no `summaryScreen.dart`.*
  - *O cadastro de veículo deixa o Tipo em "Flex" mesmo para um modelo que a
    FIPE diz ser elétrico (o código do ano termina em `-4`). Ao mudar o
    Tipo para Elétrico, o preço do litro e os km/l ficam como preço do kWh
    e km/kWh. Os dois casos ficam para o redesenho do cadastro de veículo,
    que vem depois desta spec.)*
