# Spec: Redesenho do formulário de abastecimento

Status: **concluída em 2026-12-14**, conferida no iPhone ("ficou
perfeito") · Antes das tarefas 2 a 4 de `docs/specs/recarga-eletrica.md`,
que montam a recarga já neste desenho

## Objetivo

Trazer o formulário de abastecimento (`AddSupply`) para a linguagem das telas
redesenhadas, a Lista e o Ranking (`docs/specs/redesenho-amigos.md`,
`docs/specs/seletores-de-vidro.md`). Hoje ele é o Material padrão: quatro
caixas com contorno, o `SegmentedButton` do Material no combustível, o roxo
da semente do tema no botão, e só o card do preço em azul.

**É um trabalho visual.** Nenhum campo, validação, regra de salvar ou
destino muda. Os testes de comportamento que existem hoje continuam valendo,
e é deles o papel de provar isso.

De quebra, as peças do desenho ficam num arquivo próprio, porque o
formulário de manutenção, irmão deste, é o próximo a recebê-las, e a recarga
é montada com elas.

## O que se decidiu nos quadros

Em 2026-12-14 a tela de hoje e a proposta foram renderizadas com a Roboto de
verdade a 390 dp, como nos redesenhos anteriores: abastecimento flex, recarga
em casa, e recarga grátis fora de casa. O dono aprovou o desenho. Três pontos
que os quadros não mostram, e que esta spec decide:

1. **Sem vidro.** O vidro das telas principais fica sobre o fundo da Home,
   com a `GlassNavBar` por cima. Este formulário é empurrado sem nada atrás
   para o vidro mostrar. O padrão que cabe é a **cabeça azul** do Ranking: um
   card só, com os controles daquilo que ele contém.
2. **O preço volta às quatro casas.** O quadro arredondou para R$ 6,29, mas o
   preço existe para ser **conferido** com o painel da bomba, que mostra três
   casas. Continua `formatRate`: `R$ 6,2893`.
3. **Os campos são de verdade.** Valor e litros são campos dentro do azul, de
   texto branco, e a mensagem de erro precisa ser legível ali (ver Layout).

## Layout

```
┌──────────────────────────────────────────────┐
│ Abastecimento                                │  AppBar de hoje; "Editar abastecimento"
│                                              │
│ ╭──────────────────────────────────────────╮ │  ← cabeça azul (ChartPalette.azul),
│ │ [🚗]  Fit                     (Trocar ▾) │ │    canto 24, sombra azul curta
│ │       Honda Fit EXL 1.5 · Flex           │ │  ← "Trocar" só com 2+ veículos
│ │ ╭──────────────────────────────────────╮ │ │
│ │ │ ▐█ Gasolina █▌        Etanol         │ │ │  ← SegmentedSelector onBlue, só flex
│ │ ╰──────────────────────────────────────╯ │ │
│ │ VALOR                                    │ │
│ │ R$ 250,00                                │ │  ← campo, 38 px peso 800, branco
│ │ ──────────────────────────────────────── │ │
│ │ LITROS          │ PREÇO DO LITRO         │ │
│ │ 39,75 L         │ R$ 6,2893/L            │ │  ← litros é campo; o preço, texto
│ ╰──────────────────────────────────────────╯ │
│                                              │
│ ╭──────────────────────────────────────────╮ │  ← cartão branco, canto 20
│ │ (📅) Data                              › │ │
│ │      14/12/2026 · hoje                   │ │
│ │ ──────────────────────────────────────── │ │
│ │ (⛽) Posto                             › │ │  ← escolhido: logo + nome do posto
│ │      Escolher posto                      │ │
│ │ ──────────────────────────────────────── │ │
│ │ (⏱) KM do painel                         │ │  ← campo
│ │      Opcional                            │ │
│ │      Com dois abastecimentos seguidos,   │ │
│ │      sai o consumo real                  │ │
│ ╰──────────────────────────────────────────╯ │
│                                              │
│ [      REGISTRAR ABASTECIMENTO       ]       │  ← gradiente azul, 54 px, canto 16
└──────────────────────────────────────────────┘
```

### A cabeça azul

- **Veículo:**
  - a linha tem `VehicleThumb` de 44 em fundo branco (foto ou render, com o
    `decodePhoto` de sempre), o nome de exibição em 17 px peso 800, e embaixo
    "marca modelo · combustível do cadastro" em branco 70%;
  - **"Trocar ▾"** só aparece com **dois ou mais** veículos e abre uma folha
    com a lista deles (miniatura e nome). Escolher faz o que o `Dropdown` de
    hoje faz, inclusive trocar o combustível pelo do veículo;
  - sem veículo cadastrado, a linha não existe, como hoje não existe o
    dropdown.
- **Combustível:** `SegmentedSelector` no tom `onBlue`, o trilho branco
  translúcido do Ranking com a pílula que desliza, nas mesmas condições de
  hoje (`_askFuel`: só veículo flex).
- **Valor:** campo sem borda, 38 px peso 800, branco, o mesmo formatador de
  moeda de hoje. Com a fonte do sistema aumentada, encolhe antes de cortar
  (`FittedBox(scaleDown)` em volta do texto, não do campo).
- **Litros e preço:** lado a lado, separados por um traço vertical. Litros é
  campo (número grande, "L" pequeno, dica "opcional"). O preço é **texto**,
  nunca campo: número em 22 px peso 800 e a unidade "/L" em 12 px, os dois
  saídos do mesmo `formatRate`; `—` sem litros.
- **Erro no azul:** "Informe o valor" aparece em branco, peso 700, com um
  ícone de alerta, sobre um fundo branco a 18%. O vermelho do Material sobre
  o azul tem contraste perto de 1:1.
- **Rótulos pequenos** ("VALOR", "LITROS", "PREÇO DO LITRO") em 11 px peso
  700, branco a 80%. Os 70% do quadro ficam fracos no canto claro do
  gradiente (`#42A5F5`), justamente onde mora o preço.

### O cartão de detalhes

Linhas com um ícone num quadrado azul-claro (`blue.shade50`, ícone
`blue.shade700`), rótulo em cinza 12 px, valor em 15,5 px peso 600, e divisória
recuada até o texto:

- **Data:** toque abre a mesma roleta de hoje (`showCupertinoDatePicker`, sem
  futuro). O texto é `14/12/2026 · hoje`.
- **Posto:** o `StationField` vira uma linha deste cartão. Escolhido, mostra o
  logo da bandeira e o título do posto (`stationTitle`); digitado, o nome;
  nada, "Escolher posto" em cinza. Toque abre "Postos da região", como hoje.
- **KM do painel:** campo dentro da linha, com a dica de hoje embaixo.

### O botão

Gradiente azul (as duas primeiras cores do `ChartPalette.azul`), 54 px, canto
16, sombra curta. Desabilitado enquanto salva, como hoje. **O tema do app
continua com a semente roxa**: trocar a semente recoloriria todas as telas
que ainda não foram redesenhadas.

### Movimento

Só o que já existe: a pílula do combustível desliza. O preço troca de número
sem transição (a regra dos gráficos: anima-se a grandeza, nunca o número), e
nada entra animado.

## Decisões

1. **Cabeça azul, e não vidro** (ver "O que se decidiu nos quadros").
2. **O que se digita e se confere com a bomba fica num bloco só.** Valor,
   litros e preço do litro são a conta que o motorista faz olhando o painel;
   data, posto e KM são contexto, e vão para o cartão branco.
3. **"Trocar" abre uma folha, e não um `Dropdown`.** O dropdown do Material
   sobre o azul não segue nenhuma das duas linguagens, e a linha do veículo,
   com a miniatura, já é a identidade do que está sendo abastecido.
4. **As peças ficam em `lib/widget/formParts.dart`**: `FormHeadCard`,
   `FormDetailCard`, `FormDetailRow`, `FormPrimaryButton`. A manutenção e a
   recarga são as próximas a usá-las, e três cópias do mesmo gradiente são a
   deriva que `docs/specs/polimento-glass.md` teve de fechar no vidro.
5. **O tema global não muda.** O azul é das peças, não da semente.

## Tech Stack

Nada novo. `ChartPalette`, `SegmentedSelector`, `VehicleThumb`, `StationLogo`,
`stationTitle`, `showCupertinoDatePicker`, `CurrencyFormatterHelper`.

## Comandos

```bash
flutter analyze
flutter test test/widget/formParts_test.dart
flutter test test/widget/addSupply_test.dart
flutter test test/widget/stationField_test.dart
flutter test
```

Os quadros renderizados usam um teste fora do projeto, no scratchpad da
sessão, que carrega a Roboto e os ícones de
`~/development/flutter/bin/cache/artifacts/material_fonts`. Não é commitado:
é ferramenta de revisão, não teste.

## Estrutura

```
lib/widget/formParts.dart       novo: FormHeadCard, FormDetailCard,
                                FormDetailRow, FormPrimaryButton
lib/screens/addSupply.dart      o layout novo; nenhuma regra muda
lib/widget/stationField.dart    vira uma linha do cartão de detalhes
test/widget/stationField_test.dart  novo: os três estados da linha (nada,
                                digitado, escolhido); hoje o campo só é
                                testado de dentro do formulário
test/widget/formParts_test.dart novo
test/widget/addSupply_test.dart a troca de veículo pela folha; o leitor do
                                preço lê o texto do Text.rich
```

## Estratégia de teste

O `CLAUDE.md` já registrou o que teste de widget não sabe: se o texto cabe.
A fonte de teste é quadrada e mede o dobro da de verdade. Então os testes
provam a **causa** (onde cada coisa está e o que ela é), e os quadros
renderizados e o aparelho julgam o resto.

- **Os 28 testes de hoje continuam verdes.** Só duas coisas neles podem
  mudar: o leitor do preço (`_price`), que passa a ler o texto do
  `Text.rich`, e o que dependia do `Dropdown`.
- **Novos:**
  - valor, litros e preço estão **dentro** da cabeça azul; data, posto e KM,
    dentro do cartão;
  - "Trocar" só com dois ou mais veículos; escolher na folha troca o veículo
    e o combustível, como o dropdown fazia;
  - o preço continua com quatro casas e continua sem campo editável;
  - sem valor, salvar mostra "Informe o valor" dentro da cabeça, e não salva;
  - o posto escolhido mostra o título dele na linha, e tocar abre a lista;
  - `FormPrimaryButton` desabilitado não chama o toque.
- **Quadros renderizados**, antes do aparelho: flex, combustível único, sem
  veículo, edição, erro de valor, posto escolhido, e fonte do sistema a 1,3×.
- **Aparelho:** iPhone, build de release.

## Fronteiras

- **Sempre:** manter as chaves de hoje (`supply-value`, `supply-liters`,
  `supply-price`, `supply-fuel`, `supply-date`, `supply-odometer`,
  `supply-save`, `supply-vehicle` no "Trocar", `station-field`).
- **Perguntar antes:** mexer no formulário de manutenção (é a próxima spec);
  mudar a semente do tema.
- **Nunca:** mudar validação, regra de salvar, o relato de preço ou a oferta
  ao veículo dentro deste trabalho.

## Critérios de sucesso

- A tela no iPhone se parece com os quadros aprovados, com o preço em quatro
  casas.
- Os 28 testes de comportamento de hoje continuam verdes.
- O erro de valor vazio é legível sobre o azul.
- Com a fonte do sistema aumentada, nada corta na cabeça azul.

## Fora de escopo

- **O formulário de manutenção:** próxima spec, com as mesmas peças.
- **"Postos da região":** já tem o desenho dos cards de posto.
- **Modo escuro:** o app não tem.
- **A recarga:** `recarga-eletrica.md`, cujas tarefas 2 a 4 vêm depois desta
  e já usam este desenho.

## Plano e ordem com a recarga

1. Tarefa 1 de `recarga-eletrica.md`: só regras, não toca na tela.
2. Esta spec inteira.
3. Tarefas 2 a 4 de `recarga-eletrica.md`, no desenho novo.

## Pontos de verificação

- Depois da tarefa 2: quadros renderizados da cabeça azul.
- Depois da tarefa 3: `flutter test` inteiro verde (fora `widget_test.dart`).
- Depois da tarefa 4: no iPhone.

## Riscos

| risco | mitigação |
|---|---|
| Texto branco fraco no canto claro do gradiente | rótulos a 80% e peso 700; o preço em 22 px peso 800 |
| O valor grande cortar com a fonte do sistema aumentada | `FittedBox(scaleDown)` no texto; quadro a 1,3× |
| Erro do formulário ilegível no azul | mensagem branca com ícone sobre fundo branco a 18% |
| Algum teste de comportamento depender do `Dropdown` | os testes rodam a cada tarefa; trocar só o que era do dropdown |
| A fonte do iPhone, mais larga, apertar "PREÇO DO LITRO" | conferir no aparelho; o rótulo pode virar "PREÇO/L" |

## Tarefas

- [x] **1. As peças** *(2026-12-14: 9 testes. Ganhou `FormHeadLabel`, o
  rótulo pequeno da cabeça, para os 80% e o peso 700 morarem num lugar só.
  O botão não tem estado "carregando": o `EasyLoading` de sempre já cobre a
  tela enquanto salva, e o botão só fica desabilitado)*
  - Aceite: `FormHeadCard`, `FormDetailCard`, `FormDetailRow` (ícone, rótulo,
    valor ou filho, dica, seta e toque), `FormPrimaryButton` (desabilitado e
    carregando).
  - Verificar: `formParts_test.dart`.
  - Arquivos: `lib/widget/formParts.dart`, o teste.
- [x] **2. A cabeça azul** *(2026-12-14: 10 testes novos, 45 no arquivo.
  O que os quadros corrigiram: o "L" dos litros vinha colado na borda da
  coluna, porque o sufixo de um campo é desenhado no fim do campo, então o
  campo ganhou a largura do texto (`IntrinsicWidth`) e a coluna inteira
  recebe o toque; a linha do modelo cortava "Diesel", e passou a ter duas
  linhas; e a 2× o preço quebrava em três linhas, e foi para um `FittedBox`.
  O valor não cabe num `FittedBox`, que tira do campo a largura limitada, e
  o tamanho da fonte sai da medida do texto. Na edição de um abastecimento
  cujo veículo foi excluído, a linha diz "Nenhum veículo" e oferece
  "Escolher" mesmo com um só, porque o dropdown deixava escolher. O rótulo
  do combustível do cadastro foi para `FuelType.label`, que o `addVehicle`
  também usa)*
  - Aceite: veículo com "Trocar" e a folha, combustível no trilho `onBlue`,
    valor, litros e preço com quatro casas; o erro legível.
  - Verificar: `addSupply_test.dart`; quadros renderizados.
  - Arquivos: `addSupply.dart`, o teste.
- [x] **3. O cartão de detalhes e o botão** *(2026-12-14: 3 testes novos
  no formulário, 48 no arquivo, e 5 no `stationField_test.dart`; suíte
  inteira 2279 verdes, fora `widget_test.dart`. O posto escolhido mostra o
  bairro embaixo do título, como o card da lista mostrava; o digitado,
  "Outro / não listado". O cartão tem a chave `supply-details`)*
  - Aceite: data, posto (o `StationField` como linha) e KM no cartão; o botão
    em gradiente.
  - Verificar: `addSupply_test.dart`, `stationField_test.dart`; `flutter test`.
  - Arquivos: `addSupply.dart`, `stationField.dart`, `addSupply_test.dart`,
    `stationField_test.dart` (novo).
- [x] **4. Quadros, aparelho e documentação** *(2026-12-14: quadros de
  flex, diesel com dois veículos, sem veículo, erro, folha, posto escolhido
  e digitado, e fonte a 1,3× e 2×; build de release incremental em 97 s,
  conferido no iPhone pelo dono, que aprovou a tela sem pedir "PREÇO/L";
  seção "Forms" no `CLAUDE.md`)*
  - Aceite: os quadros da estratégia de teste; o iPhone; uma linha no
    `CLAUDE.md` sobre `formParts` (as peças dos formulários, e o tema que
    continua roxo); status desta spec.
  - Verificar: leitura; no iPhone.
  - Arquivos: `CLAUDE.md`, esta spec.
