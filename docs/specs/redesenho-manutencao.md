# Spec: Redesenho do formulário de manutenção

Status: **concluída em 2026-12-14**, conferida no iPhone pelo dono ("tudo
funcionando") · Aprovada no mesmo dia, com os quadros e as quatro
recomendações · Depois de
`docs/specs/redesenho-cadastro-veiculo.md` · Usa as peças de
`docs/specs/redesenho-abastecimento.md` · A lista "Meus veículos" vem na
spec seguinte, pelo mesmo processo

## Objetivo

Trazer o formulário de manutenção (`AddMaintenance`) para o desenho do
abastecimento e do cadastro de veículo: cabeça azul, cartão branco, botão em
gradiente. É o último formulário ainda no Material padrão: caixas com
contorno, dois `Dropdown`, o `SegmentedButton` roxo.

Como no cadastro de veículo, **não é só visual**. Ler a tela mostrou duas
coisas que entram aqui porque moram nela:

- **Não há data.** A manutenção grava a hora em que se aperta o botão. Quem
  registra em casa a troca de pneu da semana passada manda o gasto para o
  período errado, e se a troca foi no dia 30, para o mês errado do cartão de
  gastos.
- **O KM do painel promete o que não existe.** A dica diz "Serve para o
  lembrete da próxima troca", e nada no app lê esse número: não há lembrete,
  nem tela que o mostre. Ele só fica gravado.

E um defeito de uma peça que já está no ar: o `FormPrimaryButton` tem altura
fixa de 54 px. Com a fonte do sistema a 2×, "REGISTRAR ABASTECIMENTO" quebra
em duas linhas e a segunda é cortada. O mesmo acontece com "REGISTRAR
MANUTENÇÃO".

## Layout

```
┌──────────────────────────────────────────────┐
│ Manutenção                                   │  AppBar; "Editar manutenção"
│ ╭──────────────────────────────────────────╮ │
│ │ [🚗]  Fit                     (Trocar ▾) │ │  ← a linha do abastecimento
│ │       Honda Fit EXL 1.5 · Flex           │ │
│ │ O QUE PASSOU PELA MANUTENÇÃO             │ │
│ │ ╭──────────────────────────────────────╮ │ │
│ │ │ ⚙ Pneu                             ▾ │ │ │  ← abre a folha dos 13 itens
│ │ ╰──────────────────────────────────────╯ │ │
│ │ ╭──────────────────────────────────────╮ │ │
│ │ │    Reparo      ▐█ Substituição █▌    │ │ │  ← SegmentedSelector onBlue
│ │ ╰──────────────────────────────────────╯ │ │
│ │ Substituição pode atualizar o preço da   │ │  ← só quando o veículo tem a
│ │ peça "Pneu" no cadastro do Fit.          │ │    peça; some com Funilaria
│ │ VALOR                                    │ │
│ │ R$ 1.200,00                              │ │  ← o campo do abastecimento
│ ╰──────────────────────────────────────────╯ │
│ ╭──────────────────────────────────────────╮ │
│ │ (📅) Data                              › │ │  ← novo
│ │      14/12/2026 · hoje                   │ │
│ │ (🏪) Oficina          Opcional           │ │
│ │ (≡)  Descrição        Opcional           │ │
│ │ (⏱) KM do painel     Opcional           │ │  ← sem a promessa do lembrete
│ ╰──────────────────────────────────────────╯ │
│ [        REGISTRAR MANUTENÇÃO        ]       │
└──────────────────────────────────────────────┘
```

Quadros: `manutencao-comparacao.png` (hoje, proposta, edição com Reparo e o
erro) e `manutencao-itens-2x.png` (a folha dos itens e a tela a 2×).

### A cabeça azul

- **Veículo:** a mesma linha do abastecimento: miniatura, apelido, "marca
  modelo · combustível", "Trocar" só com dois ou mais veículos, "Escolher"
  quando a manutenção editada é de um veículo que foi excluído, e nenhuma
  linha sem veículo cadastrado. A folha é a mesma, com o título "Com qual
  veículo?".
- **Item:** uma faixa branca translúcida com o ícone e o nome do item. O
  toque abre uma folha com os 13 itens, cada um com o seu ícone. Os itens
  que **têm peça no veículo escolhido** (`matchingPart`) trazem embaixo
  `Peça "Óleo" do cadastro`. A conta é com o veículo, não só com o item: um
  elétrico sem Óleo não mostra essa linha no "Óleo do motor".
- **Reparo | Substituição:** o trilho branco translúcido do Ranking, na
  largura toda. Começa em Substituição, como hoje.
- **A linha do que acontece ao salvar:** quando o veículo tem a peça do item,
  aparece embaixo do trilho "Substituição pode atualizar o preço da peça
  "Pneu" no cadastro do Fit." ou, em Reparo, "Conserto não muda o preço da
  peça no cadastro.". Diz "pode", e não "vai", porque com o preço igual ao
  do cadastro a pergunta não aparece (`shouldOfferPartUpdate`). A peça vai
  entre aspas e com o nome do cadastro, como no diálogo: "o preço do
  Bateria" não é português. O diálogo que pergunta não muda.
- **Valor:** o campo do abastecimento, 38 px peso 800, que encolhe antes de
  cortar. O erro "Informe o valor" aparece em branco sobre branco a 18%.

### O cartão e o botão

- **Data:** a roleta do abastecimento, sem futuro, `14/12/2026 · hoje`.
- **Oficina, Descrição, KM do painel:** campos dentro das linhas do cartão,
  com "Opcional" de dica. A descrição cresce até três linhas.
- **Botão:** `FormPrimaryButton`, "REGISTRAR MANUTENÇÃO" ou "SALVAR
  ALTERAÇÕES".

## Regras

1. **A data é o dia escolhido**, pela regra do abastecimento:
   `expenseDateFor` (hoje grava agora, outro dia grava meio-dia), nunca no
   futuro. Na edição, o dia sem mudança mantém a data gravada, a hora
   inclusive, e a roleta abre no dia da manutenção. Não há campo novo: o
   `Maintenance.date` já existe e já decide o período no cartão de gastos.
2. **O KM do painel fica, sem a promessa.** O campo e o que está gravado
   continuam; só a dica do lembrete sai. O lembrete é outra spec, e quando
   vier, os números já estarão lá.
3. **A oferta de preço não muda.** Continua uma pergunta depois de salvar,
   só na Substituição, com a divisão por extenso. A linha nova só avisa que
   a pergunta pode vir.
4. **O botão cresce em vez de cortar.** `FormPrimaryButton` passa a ter
   altura **mínima** de 54 px. A fonte que o motorista aumentou continua do
   tamanho que ele pediu, e o rótulo ocupa duas linhas se precisar. Isso
   corrige também o abastecimento e o cadastro de veículo, que usam a mesma
   peça.
5. **As peças se mudam, não se copiam.** O campo do valor, o erro da cabeça
   e a linha do veículo com a sua folha moram hoje dentro de `addSupply.dart`.
   Eles vão para `formParts.dart` (`FormHeadMoneyField`, `FormHeadError`,
   `FormVehicleRow` e `pickFormVehicle`), e o abastecimento passa a usá-los
   de lá. O que cada tela faz quando o veículo muda continua na tela: no
   abastecimento, trocar o combustível; aqui, só redesenhar a linha da oferta.

## Decisões

Aprovadas pelo dono em 2026-12-14, todas pela recomendação:

- **A Data entra** (regra 1). Sem ela, a manutenção registrada depois cai no
  período errado. A alternativa é ficar sem data, como hoje.
- **O KM fica, sem a promessa** (regra 2). As alternativas: manter a frase,
  que promete algo que não existe; ou tirar o campo, que pelo critério "o
  que não entra na conta não entra" seria o caminho, mas apaga a semente do
  lembrete e o que já foi digitado deixaria de aparecer na edição.
- **A linha do que acontece ao salvar entra.** A alternativa é deixar o
  trilho sem explicação. O trilho existe para essa distinção, e hoje ela só
  aparece depois de salvar.
- **O botão cresce** (regra 4). A alternativa é encolher o texto para caber
  numa linha, mas aí a fonte grande deixa de valer justamente no botão.

## Tech Stack

Flutter 3.41 / Dart 3.11, `setState`. Nada novo no `pubspec.yaml`.

## Comandos

```bash
flutter test test/widget/addMaintenance_test.dart
flutter test test/widget/addSupply_test.dart test/widget/formParts_test.dart
flutter test                      # suíte inteira; só o widget_test.dart falha
flutter analyze lib/screens/addMaintenance.dart lib/widget/formParts.dart lib/screens/addSupply.dart
```

## Estrutura

```
lib/widget/formParts.dart          FormHeadMoneyField, FormHeadError,
                                   FormVehicleRow, pickFormVehicle; o botão
                                   com altura mínima
lib/screens/addSupply.dart         passa a usar as peças de lá
lib/screens/addMaintenance.dart    a tela nova; ícones e folha dos itens
test/widget/formParts_test.dart    as peças mudadas e o botão
test/widget/addMaintenance_test.dart
```

## Estratégia de teste

- **O abastecimento é a prova da mudança de casa.** Os testes dele não mudam
  na tarefa 1 e devem continuar verdes. Se um quebrar, a peça mudou de
  comportamento no caminho.
- **Testar a causa, não o "cabe"** (ver `CLAUDE.md`): o trilho Reparo |
  Substituição recebe a largura toda; o botão tem altura mínima e não
  máxima; o campo do valor não está num `FittedBox`.
- **Os testes que descrevem o layout de hoje são reescritos.** "O valor
  subiu para a linha da peça" e "abre com os treze itens" (que lê o
  `Dropdown`) contam decisões do desenho antigo. Os de comportamento ficam:
  valor obrigatório, opcionais, Substituição de partida, edição com o mesmo
  id.
- **A data:** hoje grava agora; outro dia grava meio-dia; a roleta não passa
  de hoje; editar sem mudar o dia mantém a data gravada; editar mudando o dia
  grava o dia novo.
- **A linha da oferta:** aparece com Pneu num carro, some com Funilaria,
  some com "Óleo do motor" num elétrico sem Óleo, e muda de texto em Reparo.
- **Mutação** onde a regra é de dinheiro ou de data: tirar o `_sameDay` da
  edição, mostrar a linha sem conferir `matchingPart`. Cada uma deve
  quebrar o seu teste.
- **Quadros** a 1×, 1,3× e 2×, e o iPhone em build de release.

## Fronteiras

- **Sempre:** manter as chaves de hoje (`maintenance-vehicle`,
  `maintenance-item`, `maintenance-value`, `maintenance-action`,
  `maintenance-workshop`, `maintenance-description`, `maintenance-odometer`,
  `maintenance-save`) e as do abastecimento (`supply-vehicle`,
  `supply-vehicle-<id>`, `supply-value`); Substituição de partida; na edição,
  o veículo da manutenção e nunca o ativo.
- **Perguntar antes:** campo novo no `Maintenance`; mudar a lista de itens
  ou o mapa `vehiclePartName`; fazer o lembrete; mexer em "Meus veículos"
  (é a próxima spec).
- **Nunca:** subtrair manutenção do lucro; oferecer preço num Reparo;
  renomear um valor dos enums gravados.

## Critérios de sucesso

- A manutenção usa a cabeça azul, o cartão e o botão do abastecimento, sem
  `Dropdown` nem `SegmentedButton`.
- Uma manutenção de outro dia cai no período desse dia.
- Nenhum texto promete o lembrete.
- A 2×, os botões das três telas mostram o rótulo inteiro.
- A suíte inteira verde, menos o `widget_test.dart` de sempre.

## Fora de escopo

- O lembrete da próxima troca.
- O diálogo da oferta de preço, que fica como está nos dois formulários.
- A lista "Meus veículos", que é a próxima spec.

## Tarefas

- [x] **1. As peças mudam de casa, e o botão cresce** *(2026-12-14: 13
  testes novos em `formParts_test`, suíte 2383 verdes; `addSupply_test`
  intocado, 64 verdes. Os estilos da cabeça foram junto, em `FormHeadText`
  (número, unidade, campo sem caixa), porque os litros e o preço do
  abastecimento usam os mesmos. O valor agora acompanha o controller
  sozinho, sem depender do `setState` de quem chama. Mutações: botão de
  altura fixa, valor que não remede o texto, "Escolher" sem veículo — cada
  uma quebrou o seu teste. Quadro do abastecimento a 2×: o botão em duas
  linhas, inteiro)*
  - Aceite: `FormHeadMoneyField`, `FormHeadError`, `FormVehicleRow` e
    `pickFormVehicle` em `formParts.dart`; o abastecimento usa os de lá, sem
    mudar nenhum teste dele; `FormPrimaryButton` com altura mínima.
  - Verificar: `addSupply_test` intacto e verde; testes novos em
    `formParts_test`; quadro do abastecimento a 2×.
  - Arquivos: `formParts.dart`, `addSupply.dart`, `formParts_test.dart`.
- [x] **2. A cabeça azul da manutenção** *(2026-12-14: 35 testes no
  `addMaintenance_test`, 16 deles novos ou reescritos; suíte 2394 verdes.
  Saíram os testes que descreviam o desenho antigo ("o valor subiu para a
  linha da peça", o `SegmentedButton`); "começa em Substituição" e "dá para
  trocar para Reparo" passaram a conferir o que se grava. O aviso diz a peça
  entre aspas, porque "o preço do Bateria" não é português. Mutações: a
  folha e o aviso pela lista do item sem olhar o veículo, a troca de veículo
  sem redesenhar — cada uma quebrou o seu teste. Quadros a 1×, 1,3× e 2× e
  a folha: a 2×, a linha do veículo corta "Flex" com reticências, como já
  cortava no abastecimento; não mexi)*
  - Aceite: veículo, item com a folha, trilho, a linha da oferta e o valor.
  - Verificar: testes da cabeça e da linha da oferta; quadros.
  - Arquivos: `addMaintenance.dart`, `addMaintenance_test.dart`.
- [x] **3. O cartão, a data e o botão** *(2026-12-14: 46 testes no
  `addMaintenance_test`, 11 novos; suíte 2412 verdes. Três peças repetidas
  mudaram de casa pela regra 5: `expenseDayLabel` e `storedOnDay` em
  `Utils/dated.dart` (com testes lá), usadas pelo abastecimento e pela
  manutenção, e `FormDetailRow.inputDecoration`, que substituiu o `_rowInput`
  do cadastro de veículo e a decoração do KM do abastecimento; os testes dos
  dois formulários ficaram intocados e verdes. Mutações: a edição refazendo
  a data no mesmo dia, a regra antiga da data do registro, a edição que não
  reabre no dia da manutenção — cada uma quebrou os seus testes. Quadros:
  cartão, edição, roleta e 2× com o botão inteiro)*
  - Aceite: Data com as regras do abastecimento, os três opcionais no
    cartão, o KM sem a promessa.
  - Verificar: testes da data e da edição; mutações; quadros.
  - Arquivos: `addMaintenance.dart`, `addMaintenance_test.dart`.
- [x] **4. Quadros, aparelho e documentação** *(2026-12-14: quadros a 1×,
  1,3× e 2×, a folha dos itens, a roleta e uma edição. Pedido do dono na
  tarefa 2: a 2×, a linha do veículo cortava "Flex" com reticências, no
  abastecimento e aqui. A linha e o subtítulo da folha ficaram sem limite
  de linhas, com um teste que mede `didExceedMaxLines` a 2× e falha nos
  dois lugares se o limite voltar. No iPhone, build de release: o dono
  conferiu a manutenção nova, a data de outro dia no cartão de gastos e a
  edição. `CLAUDE.md`: a seção dos formulários ganhou as peças que mudaram
  de casa, o botão de altura mínima e as regras da manutenção)*
  - Aceite: quadros a 1×, 1,3× e 2×; o iPhone; o `CLAUDE.md` (a data da
    manutenção, as peças em `formParts.dart`, o botão que cresce); status
    desta spec.
  - Verificar: leitura; no iPhone.
  - Arquivos: `CLAUDE.md`, esta spec.
