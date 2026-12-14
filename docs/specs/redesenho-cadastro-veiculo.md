# Spec: Redesenho do cadastro de veículo

Status: **concluída em 2026-12-14**, conferida no iPhone pelo dono ("tudo
funcionando") · Aprovada no mesmo dia, com os quadros · Depois de `docs/specs/recarga-eletrica.md`, concluída no mesmo
dia · Usa as peças de `docs/specs/redesenho-abastecimento.md`

## Objetivo

Trazer o cadastro de veículo (`AddVehicle`) para o desenho do abastecimento:
cabeça azul, cartões brancos, botão em gradiente. Hoje ele é o Material
padrão: caixas com contorno, o `SegmentedButton` roxo, o `Dropdown` do
combustível, cinco cards de peça com três campos cada, e o total num card de
um azul fora da paleta (`#0D47A1 → #1976D2`).

Ao contrário do redesenho do abastecimento, **este não é só visual**. A
conferência da recarga no iPhone mostrou dois defeitos do cadastro, e eles
entram aqui porque mexem na mesma tela:

- **O Tipo não sabe o que a FIPE sabe.** O dono cadastrou um "BYD Dolphin
  Plus (Elétrico)", o Tipo ficou no "Flex" que a tela já abre marcado, e o
  abastecimento não entrou em modo recarga. O código do ano da FIPE diz o
  combustível (`2025-4` é elétrico).
- **Trocar o Tipo herda números de outra unidade.** Do Flex para Elétrico, os
  R$ 7,00 do litro e os 10 km/l ficaram como R$ 7,00 o kWh e 10 km/kWh, sem
  aviso.

E um terceiro, de regra de negócio: um elétrico novo começa com "Óleo R$ 200
a cada 10.000 km", que provisiona R$ 0,02 por km para um gasto que não
existe.

## O que se decidiu nos quadros

Em 2026-12-14 a tela de hoje e a proposta foram renderizadas com a Roboto de
verdade a 390 dp: edição do Fit flex, um elétrico novo com a pergunta da
imagem pendente, e a folha de uma peça. O dono aprovou o desenho e as três
recomendações:

1. **As peças viram uma lista, e cada uma se edita numa folha.** Hoje as
   cinco ocupam metade da tela. Na lista, cada linha diz o preço, quanto dura,
   quantas por troca e a taxa; o toque abre a folha com os campos.
2. **O Tipo vem da FIPE ao escolher o ano**, com a dica "Pela tabela FIPE:
   2025 Elétrico".
3. **Mudar entre líquido e elétrico apaga preço e consumo**, e um elétrico
   novo começa sem o Óleo.

No quadro, o lugar da imagem tem uma silhueta: o render do imagin não foi
baixado, porque a licença proíbe salvar a imagem.

## Layout

```
┌──────────────────────────────────────────────┐
│ Editar veículo                               │  AppBar de hoje; "Novo veículo"
│                                              │
│ ╭──────────────────────────────────────────╮ │  ← cabeça azul (FormHeadCard)
│ │ ╭──────────────────────────────────────╮ │ │
│ │ │                                      │ │ │  ← imagem, fundo branco, canto 18
│ │ │            [render ou foto]          │ │ │
│ │ │                  (📷 Usar minha foto) │ │ │  ← pílula sobre a imagem
│ │ ╰──────────────────────────────────────╯ │ │
│ │ Fit                                      │ │  ← nome de exibição, 20 px peso 800
│ │ Honda Fit EXL 1.5 Flex 16V 5p Mec · 2012 │ │
│ │ ╭──────────────────────────────────────╮ │ │
│ │ │ ▐█ Carro █▌          Moto            │ │ │  ← SegmentedSelector onBlue
│ │ ╰──────────────────────────────────────╯ │ │
│ │ ──────────────────────────────────────── │ │
│ │ CUSTO POR KM     │ ROTA DE 50 KM         │ │
│ │ R$ 0,8193/km     │ R$ 40,97              │ │
│ ╰──────────────────────────────────────────╯ │
│                                              │
│ VEÍCULO                                      │  ← rótulo de seção
│ ╭──────────────────────────────────────────╮ │
│ │ (🏷) Marca   Honda                     › │ │
│ │ (🚗) Modelo  Fit EXL 1.5 Flex 16V 5p…  › │ │
│ │ (📅) Ano     2012 Flex                 › │ │
│ │ (✏) Apelido Fit                          │ │  ← campo
│ ╰──────────────────────────────────────────╯ │
│ COMBUSTÍVEL                                  │
│ ╭──────────────────────────────────────────╮ │
│ │ (⛽) Tipo    Flex                       › │ │  ← abre a folha dos cinco tipos
│ │ (💵) Preço do litro  R$ 7,00             │ │  ← campo
│ │ (⏱) Consumo  10,0 km/l                   │ │  ← campo
│ │      Combustível: R$ 0,7000/km           │ │
│ ╰──────────────────────────────────────────╯ │
│ PROVISÃO DE PEÇAS            R$ 0,1193/km    │  ← soma das peças
│ Preço da peça dividido pelos quilômetros…    │
│ ╭──────────────────────────────────────────╮ │
│ │ (💧) Óleo              R$ 0,0200/km    › │ │
│ │      R$ 200,00 · dura 10.000 km          │ │
│ │ (🛞) Pneu              R$ 0,0400/km    › │ │
│ │      R$ 500,00 · dura 50.000 km · 4 por… │ │
│ │ …                                        │ │
│ │ (＋) Adicionar peça                     › │ │
│ ╰──────────────────────────────────────────╯ │
│                                              │
│ [         SALVAR ALTERAÇÕES          ]       │  ← FormPrimaryButton
└──────────────────────────────────────────────┘
```

### A cabeça azul

O carro e quanto ele custa por km, que é a pergunta da tela inteira.

- **Imagem:** painel branco de 150 px, canto 18, com o que `_imageContent`
  desenha hoje (foto com `decodePhoto`, render, carregando ou silhueta de
  carro ou moto). "Usar minha foto" (ou "Trocar a foto") é uma pílula azul no
  canto de baixo do painel.
- **Pergunta pendente:** com um render ainda sem resposta, "É esse o seu
  carro?" fica numa linha própria embaixo do painel, com duas pílulas lado a
  lado: "Sim, é ele" (branca, texto azul) e "Usar minha foto" (branca a 18%).
  A pílula sobre o painel some enquanto a pergunta está pendente.
- **Nome:** `displayName` do rascunho em 20 px peso 800 e, embaixo, "marca
  modelo · ano" em branco a 80%, até duas linhas. Sem modelo escolhido, só
  "Escolha a marca e o modelo", em branco a 80%.
- **Carro / Moto:** `SegmentedSelector` no tom `onBlue`. Trocar continua
  apagando marca, modelo e ano e refazendo as peças, como hoje.
- **Custo:** "CUSTO POR KM" e "ROTA DE 50 KM" lado a lado, separados por um
  traço vertical, número em 22 px peso 800 com `FittedBox(scaleDown)`. `—`
  quando o total é `null`, pela mesma razão de hoje: só as peças diriam
  R$ 0,119 de um carro que gasta R$ 0,819.
- **Peça fora da conta:** "Fora da conta, faltam dados: Pneu" fica embaixo do
  custo, em branco sobre branco a 18% com ícone de alerta, o estilo do erro
  da cabeça do abastecimento. O âmbar de hoje funciona no azul escuro do card
  atual, mas fica fraco no canto claro do gradiente novo (`#42A5F5`).

### Os cartões

Rótulo de seção em cinza, 11,5 px peso 700, maiúsculas, com um valor à
direita opcional (a soma das peças). Vira `FormSectionLabel` em
`formParts.dart`, porque a manutenção vai precisar dele.

- **Veículo:**
  - Marca, Modelo e Ano abrem o `showFipePicker` de hoje;
  - sem marca, o Modelo diz "Escolha a marca primeiro" em cinza e não tem
    seta nem toque, e o mesmo vale para o Ano sem modelo;
  - o Apelido é campo na própria linha.
- **Combustível:**
  - **Tipo** abre uma folha "Combustível" com os cinco tipos, e o atual
    marcado. São cinco opções, que não cabem num trilho a 390 dp;
  - quando o Tipo veio do ano, a dica embaixo diz "Pela tabela FIPE: 2025
    Elétrico". Trocar à mão tira a dica;
  - **Preço** e **Consumo** são campos nas linhas, com os rótulos de hoje
    ("Preço do litro" / "Preço do kWh"), o consumo com o sufixo da unidade e
    a dica "Combustível: R$ 0,7000/km";
  - depois de uma troca de unidade, a dica do consumo diz "Os números do
    litro não valem para o kWh" (ou o contrário) até os dois serem
    preenchidos de novo.
- **Provisão de peças:**
  - cada peça é uma linha com ícone pelo nome (Óleo, Pneu, Bateria, Freio e,
    para o resto, uma ferramenta), o nome, a taxa em azul à direita e,
    embaixo, "R$ 500,00 · dura 50.000 km · 4 por troca". A "Geral" diz "Taxa
    direta, sem preço nem duração";
  - a última linha é "Adicionar peça", em azul.

### A folha da peça

Nome, e embaixo Preço, Dura (km) e Qtd, ou só "Taxa direta (R$/km)" na peça
de taxa direta. Embaixo, a conta escrita: "R$ 500,00 × 4 ÷ 50.000 km =
R$ 0,0400/km", ou `—` quando não dá para calcular. No rodapé, "Remover peça"
em vermelho e o botão "PRONTO".

- **A edição vale na hora**, como hoje: a lista, a soma e a cabeça mudam
  enquanto se digita. "Pronto" só fecha, e arrastar para baixo também fecha
  sem desfazer nada. Hoje também não há "cancelar".
- **Uma peça nova que fecha vazia** (sem nome, preço, duração nem taxa) é
  descartada. Ela nunca existiu, e uma linha vazia na lista é uma peça fora
  da conta que ninguém pediu.
- A folha sobe com o teclado (`isScrollControlled` e o `viewInsets`).

### Movimento

Só o que já existe: a pílula de Carro/Moto desliza. Números trocam sem
transição.

## Regras

1. **O combustível do código do ano.** `fuelFromFipeYear(yearCode)` lê o
   número depois do hífen:

   | final | FIPE | `FuelType` |
   |---|---|---|
   | `-1` | Gasolina | `gasolina` |
   | `-2` | Álcool | `etanol` |
   | `-3` | Diesel | `diesel` |
   | `-4` | Elétrico | `eletrico` |
   | `-5` | Flex | `flex` |
   | `-6` | Híbrido | `gasolina` (abastece na bomba, e não há tipo Híbrido) |
   | outro, sem hífen, `null` | — | `null`: o Tipo fica como está |

   Conferidos na API em 2026-12-14: `-1` (Civic), `-3` (Hilux), `-4` (Dolphin
   Plus e Dolphin Mini GL, que **não** tem "Elétrico" no nome), `-5` (Fit) e
   `-6` (Song Plus). O `-2` segue a convenção da FIPE, sem exemplo conferido.
   O código é mais confiável que o nome do modelo.
2. **Só ao escolher o ano.** Abrir um veículo salvo nunca muda o Tipo, nem
   quando o código discorda dele. Escolher o ano de novo aplica de novo.
3. **Mudar entre líquido e elétrico apaga preço e consumo**, à mão ou pela
   FIPE. A validação de hoje ("Informe o preço", "Informe o consumo") obriga
   a preencher de novo. Entre dois líquidos (Flex → Diesel) nada se apaga:
   litro continua litro. É a regra da troca de veículo no abastecimento
   (`SupplyFuel.forVehicle`).
4. **Um elétrico novo começa sem o Óleo.** `Vehicle.defaultParts(type, fuel:)`
   deixa o Óleo de fora quando o combustível é elétrico. No cadastro novo, uma
   troca de Tipo de um lado para o outro do elétrico refaz as peças **só se
   elas ainda forem exatamente as padrão**. Se o motorista já mexeu nelas,
   nada muda. Num veículo salvo, as peças nunca mudam sozinhas.
5. **Nada novo é gravado.** A dica "Pela tabela FIPE" é derivada na tela; o
   `Vehicle` não ganha campo.

## Decisões

1. **A cabeça azul é o carro e o custo dele**, e o card do total some: o
   número que a tela existe para dar fica no topo. Enquanto se editam as
   peças, a cabeça sai da tela, e por isso cada peça mostra a própria taxa e
   o rótulo da seção mostra a soma.
2. **As peças numa lista com folha**, como o "Trocar" do abastecimento: a
   lista é o bloco `V8:Z15` da planilha lido de uma vez, e a folha concentra
   o teclado.
3. **O Tipo numa folha, e não num trilho:** cinco opções.
4. **A FIPE marca, o motorista decide.** A marcação é uma sugestão visível
   (a dica) e se desfaz com um toque.
5. **O tema continua roxo e não há vidro**, como no abastecimento.

## Tech Stack

Nada novo. `formParts.dart` (`FormHeadCard`, `FormHeadLabel`,
`FormDetailCard`, `FormDetailRow`, `FormPrimaryButton`), `SegmentedSelector`,
`showFipePicker`, `vehicleCost.dart`, `CurrencyFormatterHelper`.

## Comandos

```bash
flutter analyze
flutter test test/unit/fipe_test.dart
flutter test test/unit/vehicle_test.dart
flutter test test/widget/formParts_test.dart
flutter test test/widget/partsEditor_test.dart
flutter test test/widget/addVehicle_test.dart
flutter test
```

Os quadros usam o mesmo teste de render do scratchpad da sessão, fora do
projeto e não commitado.

## Estrutura

```
lib/services/fipe.dart          fuelFromFipeYear, ao lado dos outros leitores
                                do formato da FIPE
lib/model/vehicle.dart          defaultParts(type, fuel:); FuelType.isElectric
lib/widget/formParts.dart       FormSectionLabel
lib/widget/partsEditor.dart     a lista e a folha; nenhuma conta muda
lib/screens/addVehicle.dart     o layout novo, a folha do Tipo, as regras 1 a 4
test/unit/fipe_test.dart        a tabela dos finais
test/unit/vehicle_test.dart     o elétrico sem Óleo
test/widget/formParts_test.dart FormSectionLabel
test/widget/partsEditor_test.dart   abrir a peça antes de editar
test/widget/addVehicle_test.dart    a cabeça, os cartões, a FIPE, a troca de
                                unidade
```

## Estratégia de teste

O que vale da spec do abastecimento vale aqui: teste de widget não sabe se o
texto cabe, então os testes provam **onde cada coisa está e o que ela faz**, e
os quadros e o aparelho julgam o resto.

- **Os 31 testes de hoje continuam valendo** (15 do cadastro e 16 do editor de
  peças). Os que editam uma peça passam a tocar na linha antes, para abrir a
  folha; os que leem a taxa do combustível passam a ler "Combustível:
  R$ 0,7000/km". Nenhuma conta muda, e é deles o papel de provar isso.
- **Novos:**
  - a tabela dos finais da FIPE, o `-2` incluído, e o `null` para código
    desconhecido, sem hífen ou ausente;
  - escolher o ano `2025-4` marca Elétrico, mostra a dica, apaga preço e
    consumo, e tira o Óleo de um cadastro novo com as peças padrão;
  - o mesmo ano num cadastro com as peças mexidas mantém as peças;
  - reabrir um veículo salvo como Flex com ano `2025-4` não muda o Tipo;
  - Flex → Diesel não apaga nada; Flex → Elétrico à mão apaga, e a dica
    some quando o Tipo é trocado à mão;
  - custo, rota de 50 km e peça fora da conta estão **dentro** da cabeça;
    marca, modelo, ano e apelido, no cartão Veículo;
  - a pergunta pendente mostra as duas pílulas, e "Sim, é ele" grava sem
    perguntar de novo;
  - peça nova fechada vazia é descartada; com qualquer dado, fica;
  - `FormSectionLabel` com e sem o valor à direita.
- **Quadros**, antes do aparelho: edição flex, elétrico novo com a pergunta
  pendente, peça fora da conta, a folha da peça, a folha do Tipo, e fonte do
  sistema a 1,3× e 2×.
- **Aparelho:** iPhone, build de release, cadastrando o Dolphin de novo pela
  FIPE.

## Fronteiras

- **Sempre:** manter as chaves de hoje (`vehicle-brand`, `vehicle-model`,
  `vehicle-year`, `vehicle-nickname`, `vehicle-fuel-price`,
  `vehicle-consumption`, `vehicle-fuel-rate`, `vehicle-total-rate`,
  `vehicle-missing-parts`, `vehicle-save`, `vehicle-photo`,
  `vehicle-image-confirm`, `vehicle-image-photo`,
  `vehicle-image-save-confirm`, `vehicle-image-save-skip`, `parts-add` e as
  `part-*-i`, que passam a morar na folha); nunca gravar `imageUrl` antes do
  "Sim".
- **Perguntar antes:** campo novo no `Vehicle`; mudar os padrões de um
  cadastro novo (R$ 7,00 e 10 km/l); mexer no formulário de manutenção ou na
  lista "Meus veículos".
- **Nunca:** mudar uma conta de `vehicleCost.dart`; mudar as peças de um
  veículo salvo sem o motorista; recalcular a provisão de rotas passadas;
  baixar ou guardar render do imagin.

## Critérios de sucesso

- A tela no iPhone se parece com os quadros aprovados.
- Cadastrar o Dolphin Plus pela FIPE marca Elétrico, pede preço e consumo do
  kWh, e não traz o Óleo.
- Os 31 testes de comportamento de hoje continuam verdes, com só as
  mudanças de caminho descritas acima.
- Com a fonte do sistema aumentada, nada corta na cabeça azul.

## Fora de escopo

- **Avisar quando um veículo salvo discorda da FIPE** (um elétrico salvo como
  Flex): a regra 2 não muda nada ao reabrir, e uma dica de discordância
  apareceria também para quem escolheu Gasolina num flex de propósito.
- **O formulário de manutenção e a lista "Meus veículos":** próximas specs,
  se o dono quiser.
- **Um tipo Híbrido** com provisão própria.
- **Modo escuro:** o app não tem.

## Plano

1. As regras puras, sem tocar na tela.
2. A cabeça azul.
3. Os cartões Veículo e Combustível, com a folha do Tipo e as regras 1 a 3.
4. As peças em lista e folha, e a regra 4.
5. Quadros, aparelho e documentação.

## Pontos de verificação

- Depois da 1: os testes unitários verdes.
- Depois da 2: quadro da cabeça.
- Depois da 4: `flutter test` inteiro verde (fora `widget_test.dart`).
- Depois da 5: no iPhone.

## Riscos

| risco | mitigação |
|---|---|
| O `-2` não ser Álcool | é a convenção da FIPE; um final desconhecido deixa o Tipo como está, e o motorista troca com um toque |
| A FIPE ganhar um final novo (outro combustível) | `null` para o que a tabela não conhece: nada muda |
| O teclado cobrir os campos da folha da peça | `isScrollControlled` e o `viewInsets` |
| A cabeça fora da tela enquanto se editam as peças | a taxa em cada linha e a soma no rótulo da seção |
| Os testes do editor de peças dependerem dos campos na tela | abrir a folha antes; nenhuma asserção de conta muda |
| A pergunta da imagem apertar com a fonte grande | linha própria para a pergunta, pílulas com `Expanded`; quadro a 2× |

## Tarefas

- [x] **1. As regras** *(2026-12-14: 16 testes, suíte inteira 2332 verdes
  fora `widget_test.dart`. Ganhou `Vehicle.hasDefaultParts`, que a regra 4
  usa na tarefa 4, e por ele o `MaintenancePart` passou a ter igualdade por
  valor)*
  - Aceite: `fuelFromFipeYear` com a tabela da regra 1;
    `Vehicle.defaultParts(type, fuel:)` sem Óleo no elétrico;
    `FuelType.isElectric`.
  - Verificar: `fipe_test.dart`, `vehicle_test.dart`.
  - Arquivos: `fipe.dart`, `vehicle.dart`, os dois testes.
- [x] **2. A cabeça azul** *(2026-12-14: 7 testes novos, suíte 2339 verdes
  fora `widget_test.dart`. O total virou `Text.rich` com o "/km" menor, e o
  leitor de texto dos testes passou a ler os dois; o número não mudou, só
  o espaço antes de "/km". No quadro a 2×, "Usar minha foto" cortava em
  "Usar min…": as pílulas quebram em duas linhas e ficam da mesma altura)*
  - Aceite: imagem com a pílula, a pergunta pendente, nome, Carro/Moto,
    custo, rota de 50 km e peça fora da conta dentro da cabeça; o card do
    total some.
  - Verificar: `addVehicle_test.dart`; quadro.
  - Arquivos: `addVehicle.dart`, o teste.
- [x] **3. Os cartões Veículo e Combustível** *(2026-12-14: 17 testes
  novos, suíte 2356 verdes fora `widget_test.dart`; cada regra passou por
  mutação. Mudanças de caminho nos testes de antes: "modelo e ano só abrem
  depois da marca" lê o `onTap` da `FormDetailRow`, e a taxa virou
  "Combustível: R$ 0,7000/km". O botão já virou `FormPrimaryButton` aqui.
  Entraram `AddVehicle.yearsLoader`, para os testes escolherem o ano, e
  `FormDetailRow.hintKey`, para a chave `vehicle-fuel-rate` continuar
  existindo. A unidade do consumo não usa `IntrinsicWidth` como os litros:
  o "Informe o consumo" ficaria espremido na largura do número. O campo
  ocupa a linha, e a unidade vai depois do texto medido com o estilo que
  o campo desenha. Medido só com o estilo do valor, o quadro mostrou
  "10,0      km/l")*
  - Aceite: as linhas da FIPE e o apelido; o Tipo com a folha; preço e
    consumo nas linhas; regras 1 a 3 com a dica.
  - Verificar: `addVehicle_test.dart`, `formParts_test.dart`.
  - Arquivos: `addVehicle.dart`, `formParts.dart`, os dois testes.
- [x] **4. As peças** *(2026-12-14: 14 testes novos, suíte 2370 verdes
  fora `widget_test.dart`; regra 4 e editor passaram por mutação. Achado
  no caminho, anterior à spec: o editor montava as linhas só no
  `initState`, então Carro → Moto trocava o custo mas a lista seguia com
  os quatro pneus, e a primeira edição devolvia essas peças à tela. Agora
  `didUpdateWidget` refaz as linhas quando a lista não é a mesma, por
  identidade: por valor, uma peça salva que não volta idêntica dos campos
  refaria as linhas a cada rebuild. A conta da folha diz o que falta
  ("Falta a duração") em vez de `—`, que a linha da lista já mostra. A
  taxa perdeu o espaço antes de "/km", como na cabeça. No quadro a 2×,
  "Bateria" partia em "Bater / ia" e o "PRONTO" cortava: nome e taxa
  dividem a linha num `Wrap`, e o botão cresce com a fonte)*
  - Aceite: a lista com taxa e detalhe, "Adicionar peça", a folha com a
    conta escrita, peça nova vazia descartada; regra 4 no cadastro novo.
  - Verificar: `partsEditor_test.dart`, `addVehicle_test.dart`; `flutter
    test`.
  - Arquivos: `partsEditor.dart`, `addVehicle.dart`, os dois testes.
- [x] **5. Quadros, aparelho e documentação** *(2026-12-14: quadros da
  cabeça, dos cartões, da folha do Tipo e da folha da peça a 1×, 1,3× e 2×,
  e a folha com o teclado aberto; os defeitos que eles acharam estão nas
  notas das tarefas 2 a 4. No iPhone, build de release: o dono conferiu a
  tela inteira, as peças, o elétrico pela FIPE e a orientação travada em
  retrato, que entrou na mesma branch (`8f6adb5`). `CLAUDE.md`: a seção
  "The form: the Tipo comes from the year, and units never carry over")*
  - Aceite: os quadros da estratégia de teste; o iPhone; o `CLAUDE.md` (a
    FIPE marca o Tipo, a troca de unidade apaga, o elétrico sem Óleo); status
    desta spec.
  - Verificar: leitura; no iPhone.
  - Arquivos: `CLAUDE.md`, esta spec.
