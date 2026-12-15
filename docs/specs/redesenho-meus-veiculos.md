# Spec: Redesenho de "Meus veículos"

Status: **concluída em 2026-12-14**, conferida no iPhone · Aprovada no
mesmo dia, com os quadros e as quatro recomendações · Depois de
`docs/specs/redesenho-manutencao.md` · Usa as peças de
`docs/specs/redesenho-abastecimento.md` e a cabeça de
`docs/specs/redesenho-cadastro-veiculo.md`

## Objetivo

Trazer a lista de veículos (`VehiclesScreen`, aberta pelo carro da AppBar da
Home) para o desenho dos formulários. Hoje cada veículo é um card do Material
com contorno cinza, e o que está em uso se distingue por uma borda azul de 2
px e um selo "EM USO".

A tela responde a duas perguntas: **com qual veículo estou** e **quanto ele
custa por km**, porque esse número entra na provisão de toda rota daqui para
a frente. A proposta dá ao veículo em uso a cabeça azul, com o custo grande,
e põe os outros num cartão branco.

Ao ler a tela apareceu uma coisa que não é só visual: **o card esconde a peça
sem preço.** Um Fit com o Pneu sem preço mostra R$ 0,7793/km em vez de
R$ 0,8193, sem dizer nada. São R$ 2,00 a menos de custo numa rota de 50 km, e
o lucro de cada rota sai maior do que é. O cadastro de veículo avisa
("Fora da conta, faltam dados: Pneu"); a lista, que é onde se escolhe o
veículo, não.

## Layout

```
┌──────────────────────────────────────────────┐
│ Meus veículos                                │
│ ╭──────────────────────────────────────────╮ │
│ │ EM USO                        (✎ Editar) │ │  ← cabeça azul
│ │ [ 🚗 ]  Fit                              │ │    miniatura de 64, fundo branco
│ │         Honda Fit EXL 1.5 … · 2012 · Flex│ │    ← o combustível entra aqui
│ │ ──────────────────────────────────────── │ │
│ │ CUSTO POR KM      │ ROTA DE 50 KM        │ │  ← o par do cadastro de veículo
│ │ R$ 0,8193/km      │ R$ 40,97             │ │
│ │ ⏱ 10,00 km/l no cadastro · 10,96 medido  │ │
│ │ ⚠ Fora da conta, faltam dados: Pneu      │ │  ← só com peça sem dado
│ ╰──────────────────────────────────────────╯ │
│ OUTROS VEÍCULOS              Toque para usar │  ← FormSectionLabel
│ ╭──────────────────────────────────────────╮ │
│ │ [🏍] CG                   R$ 0,2624/km   │ │  ← nome e taxa num Wrap: a 2×
│ │      Honda CG 160 Fan · 2020 · Gasolina  │ │    a taxa desce para baixo
│ │      38,00 km/l no cadastro              │ │    do nome
│ │ ──────────────────────────────────────── │ │
│ │ [🚗] Dolphin              R$ 0,2565/km   │ │
│ │      BYD Dolphin Mini GL · 2025 · Elétr. │ │
│ │      7,00 km/kWh no cadastro             │ │
│ ╰──────────────────────────────────────────╯ │
│                                        (+)   │  ← o "+" de vidro de hoje
└──────────────────────────────────────────────┘
```

Quadros: `veiculos-comparacao.png` (hoje; a proposta com três veículos; um
veículo só, com o Pneu sem preço) e `veiculos-2x.png`.

### A cabeça azul

- **"EM USO"** no lugar do selo, como rótulo da cabeça (`FormHeadLabel`).
- **"Editar"** numa pílula translúcida à direita: abre o cadastro do veículo
  em uso, que é o caminho mais comum desta tela (o preço do combustível
  mudou).
- **O veículo:** miniatura de 64 em fundo branco, apelido em 20 px peso 800,
  e embaixo "marca modelo · ano · combustível", sem limite de linhas (a regra
  da linha do veículo nos formulários).
- **O custo:** o par "Custo por km | Rota de 50 km" e o aviso da peça sem
  dado, **os mesmos** da cabeça do cadastro de veículo. Eles saem de
  `addVehicle.dart` para uma peça só (regra 3).
- **O consumo:** a `consumptionLine` de hoje, em branco a 80%, com o ícone
  do KM.
- Com **um veículo só**, a cabeça fica sozinha: sem a seção "Outros
  veículos".

### O cartão "Outros veículos"

- `FormSectionLabel('Outros veículos', trailing: 'Toque para usar')`: diz o
  que o toque faz, coisa que o card de hoje não dizia.
- Uma linha por veículo: miniatura de 44, apelido, a taxa em azul à direita,
  "marca modelo · ano · combustível" e a linha de consumo. O aviso de peça
  sem dado aparece também aqui, numa linha curta ("Fora da conta: Pneu"),
  porque trocar para esse veículo é justamente quando ele importa.
- **Nome e taxa num `Wrap`**, como na lista de peças: com a fonte do sistema
  a 2×, a taxa ao lado espremia o texto e "Dolphin" quebrava no meio da
  palavra.

## Regras

1. **Uma resolução do veículo em uso**, como hoje: `VehicleController.
   activeFrom`, a mesma da AppBar e da provisão. A cabeça mostra o que ela
   devolve, inclusive quando o id gravado ficou órfão.
2. **Trocar é um toque, sem confirmação**, como hoje, com o aviso "Usando
   CG.". É reversível com outro toque, e as rotas já concluídas guardam a
   provisão em reais.
3. **As peças se mudam, não se copiam.** O par do custo e o aviso de peça
   sem dado saem de `addVehicle.dart` para `VehicleCostSummary` e passam a
   ser usados pelo cadastro e pela lista. Os testes do cadastro continuam
   intocados e devem passar.
4. **Todo veículo desliza**, a cabeça inclusive, com Editar e Excluir, o
   mesmo gesto das rotas e do extrato. É por aí que se exclui o veículo em
   uso; o controller promove outro, como hoje. A pílula "Editar" é só o
   atalho visível do mais comum.
5. **O "+" continua o botão de vidro** do canto, o mesmo da Home, escolhido
   de propósito para não herdar o lilás do tema.

## Decisões

Aprovadas pelo dono em 2026-12-14, todas pela recomendação:

- **O veículo em uso vira a cabeça azul, e os outros um cartão branco.**
  A alternativa é manter uma lista só, com o em uso destacado, só que no
  desenho novo. A cabeça responde de cara à pergunta da tela, e é o mesmo
  arranjo dos formulários: o que importa em azul, o resto no branco.
- **O aviso de peça sem preço aparece na lista**, na cabeça e nas linhas.
  A alternativa é deixar como hoje, só no cadastro. Hoje a lista mostra um
  custo menor sem dizer por quê, e é ali que se escolhe o veículo.
- **"Editar" visível na cabeça, e o deslizar em todos.** A alternativa é só
  o deslizar, como hoje. Atualizar o preço do combustível do carro em uso é
  o motivo mais comum de abrir esta tela, e o deslizar não se vê.
- **Trocar continua sem confirmação** (regra 2). A alternativa é perguntar
  "Usar a CG?", mas trocar e destrocar custa um toque e não mexe no passado.

## Tech Stack

Flutter 3.41 / Dart 3.11, `setState`, `flutter_slidable` (já usado). Nada novo
no `pubspec.yaml`.

## Comandos

```bash
flutter test test/widget/vehiclesScreen_test.dart test/widget/vehicleCard_test.dart
flutter test test/widget/addVehicle_test.dart
flutter test                      # suíte inteira; só o widget_test.dart falha
flutter analyze lib/screens/vehiclesScreen.dart lib/widget/vehicleCard.dart lib/screens/addVehicle.dart
```

## Estrutura

```
lib/screens/vehiclesScreen.dart      a tela; ganha pontos de injeção para teste
lib/widget/vehicleCard.dart          VehicleHeadCard, VehicleRow,
                                     VehicleCostSummary, consumptionLine
lib/screens/addVehicle.dart          passa a usar o VehicleCostSummary
lib/widget/formParts.dart            ganha a FormHeadPill, que era a _HeadPill
                                     do cadastro: o "Editar" é a mesma peça
test/widget/vehiclesScreen_test.dart novo: a tela não tem teste hoje
test/widget/vehicleCard_test.dart    os testes do card viram os da cabeça e
                                     da linha; os da miniatura e do consumo
                                     ficam
```

## Estratégia de teste

- **A tela ganha testes antes de mudar.** Hoje ela lê o Firestore direto e
  não tem nenhum. A tarefa 1 injeta os streams, os abastecimentos, o "usar" e
  o "excluir", e prende o comportamento de hoje: tocar troca, o aviso
  "Usando…", excluir pergunta antes, lista vazia, erro de leitura, o id
  órfão. A tarefa 3 muda o desenho com essa rede embaixo.
- **O cadastro de veículo é a prova da mudança de casa** (regra 3): os testes
  dele não mudam.
- **Testar a causa, não o "cabe"** (ver `CLAUDE.md`): nome e taxa estão num
  `Wrap`; a linha do veículo não tem limite de linhas.
- **A peça sem preço:** com o Pneu sem preço, o aviso aparece na cabeça e na
  linha; com tudo preenchido, não aparece.
- **Mutações:** a cabeça resolvendo o em uso sem `activeFrom`; o aviso só na
  cabeça. Cada uma deve quebrar o seu teste.
- **Quadros** a 1×, 1,3× e 2×, com um veículo e com três, e o iPhone em
  build de release.

## Fronteiras

- **Sempre:** `activeFrom` como a resolução única; manter as chaves de hoje
  (`vehicles-add`, `veiculo-editar-<id>`, `veiculo-excluir-<id>`,
  `vehicle-card-name`, `vehicle-card-subtitle`, `vehicle-card-rate`,
  `vehicle-card-consumption`, `vehicle-card-active`) e as do cadastro
  (`vehicle-total-rate`, `vehicle-route-50`, `vehicle-missing-parts`).
- **Perguntar antes:** mexer no botão do carro da AppBar da Home; campo novo
  no `Vehicle`; mudar como a exclusão promove outro veículo.
- **Nunca:** mudar uma conta de `vehicleCost.dart`; recalcular a provisão de
  rotas passadas; baixar ou guardar render do imagin.

## Critérios de sucesso

- O veículo em uso aparece na cabeça azul com o custo por km e a rota de 50
  km; os outros, no cartão branco, trocam com um toque.
- Nenhum custo aparece sem dizer que falta peça.
- A 2×, nada quebra no meio da palavra.
- A suíte inteira verde, menos o `widget_test.dart` de sempre.

## Fora de escopo

- O carro da AppBar da Home e a sua miniatura.
- Ordenar os veículos de outro jeito (continua a ordem de cadastro).
- Animação de troca entre a cabeça e o cartão.

## Tarefas

- [x] **1. A tela ganha testes como ela é hoje**
  - Aceite: `VehiclesScreen` com os streams, os abastecimentos, o "usar" e o
    "excluir" injetáveis; testes do comportamento de hoje.
  - Verificar: `vehiclesScreen_test` verde sem mudar o desenho.
  - Arquivos: `vehiclesScreen.dart`, `vehiclesScreen_test.dart`.
  - Feito: seis pontos de injeção (`vehicles`, `activeVehicleId`,
    `suppliesLoader`, `activator`, `deleter`, `formOpener`), todos caindo no
    Firestore quando ausentes; o perfil entra como `Stream<String?>` do id.
    17 testes. Quatro mutações quebraram o seu: tocar no em uso gravando,
    em uso sem `activeFrom`, excluir sem perguntar, sem o medido. O aviso é
    um `RichText`: o teste o acha com `findRichText: true`.
- [x] **2. As peças: a cabeça, a linha e o custo**
  - Aceite: `VehicleCostSummary` saído do cadastro, que passa a usá-lo;
    `VehicleHeadCard` e `VehicleRow` com o aviso de peça sem dado.
  - Verificar: `addVehicle_test` intacto e verde; testes novos das peças;
    quadros.
  - Arquivos: `vehicleCard.dart`, `addVehicle.dart`, `vehicleCard_test.dart`
    e `formParts.dart` (a pílula).
  - Feito: o par do custo e o aviso saíram do cadastro sem mudar um pixel —
    18 quadros dele, renderizados antes e depois, idênticos, um deles com o
    Pneu sem preço. A `_HeadPill` virou `FormHeadPill` em `formParts`, e o
    "Editar" é ela. `vehicleListLine` é a ficha da lista (com o ano, ao
    contrário de `FormVehicleRow.lineOf`); `VehicleRow.textInset` (70) é
    onde a divisória do cartão vai recuar. O aviso da linha usa
    `ChartPalette.alerta` (#BF360C, 5,6:1 no branco). Chaves novas:
    `vehicle-head-edit`, `vehicle-row-title`, `vehicle-row-missing`. 19
    testes; quatro mutações quebraram o seu (tirar o aviso do resumo quebra
    também dois do cadastro). O `VehicleCard` fica até a tarefa 3, que
    troca a tela.
- [x] **3. A tela no desenho novo**
  - Aceite: a cabeça, o cartão "Outros veículos", o deslizar em todos e a
    pílula "Editar".
  - Verificar: `vehiclesScreen_test` atualizado; mutações; quadros.
  - Arquivos: `vehiclesScreen.dart`, `vehiclesScreen_test.dart`; e, com a
    saída do `VehicleCard`, `vehicleCard.dart`, `vehicleCard_test.dart`,
    `formParts.dart` (o recuo) e uma linha do `CLAUDE.md`.
  - Feito: os 17 testes da tarefa 1 passaram no desenho novo sem mudar uma
    linha; o de ordem foi trocado por um que põe o em uso no meio ("CG,
    Fit, Dolphin"), porque passava só por o em uso ser o primeiro. O
    cartão é o `FormDetailCard`, que ganhou `indent` (64 por padrão) para a
    divisória recuar até o texto da linha (`VehicleRow.textInset`, 70). O
    `VehicleCard` saiu; dos testes dele, os que as peças novas não cobriam
    foram para elas (a sigla da FIPE, o ano ausente, o apelido ausente, a
    linha de consumo vazia), e os três da miniatura passaram a montá-la
    dentro da `VehicleRow`. 6 testes novos na tela; quatro mutações
    quebraram o seu: a cabeça sem deslizar, o "Editar" abrindo o cadastro
    vazio, o em uso repetido no cartão, a divisória no recuo padrão.
- [x] **4. Quadros, aparelho e documentação**
  - Aceite: quadros a 1×, 1,3× e 2×; o iPhone; o `CLAUDE.md`; status desta
    spec.
  - Verificar: leitura; no iPhone.
  - Arquivos: `CLAUDE.md`, esta spec.
  - Feito: os quadros da tela real (três veículos, um só, a cabeça e uma
    linha deslizadas, 1,3× e 2×) saíram na tarefa 3. Build de release no
    iPhone 13; o dono conferiu: "Ficou perfeito". O `CLAUDE.md` ganhou o
    parágrafo de `VehiclesScreen` na seção dos formulários.
