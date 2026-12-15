# Spec: Redesenho da Nova Rota

Status: **concluída em 2026-12-14** (aprovada no mesmo dia, com os quadros
e as cinco recomendações) · Fecha a leva de
redesenhos depois de `docs/specs/redesenho-meus-veiculos.md` · Usa as peças de
`docs/specs/redesenho-abastecimento.md`

## Objetivo

Trazer o formulário de rota (`AddIter`, "Nova Rota" e "Editar Rota") para o
desenho dos formulários. É a tela mais usada do app e a última ainda no
desenho do começo do projeto: logos em caixas com borda, um título "Dados da
Rota" sobre um divisor, campos com contorno de pílula, um "Opcionais" com um
tooltip, e o botão mudando de cor a cada status.

A tela responde a três perguntas, nesta ordem: **de quem e quanto** (empresa,
status, valor, que decidem o dinheiro), **quando** (data, horário, tempo) e
**como foi** (KM, pacotes, paradas, bairros, insucessos, que alimentam os
gráficos). A proposta dá a cada pergunta um bloco: a primeira na cabeça azul,
as outras duas em cartões brancos.

Ao ler a tela apareceram três coisas que não são só visuais:

- **Na Sem Rota, a tela mostra campos que o save descarta.** Pacotes,
  paradas, bairros e insucesso continuam editáveis, e `_saveRoute` não grava
  nenhum deles numa ida sem rota. O comentário do save já diz por quê: seria o
  card "afirmando o que não aconteceu". A tela faz o mesmo antes de salvar.
- **O KM reabre como "48210.0"**, o `toString()` de um `double`.
- **O tempo é um ícone solto no canto**, ao lado do contador de insucesso, sem
  dizer o que é nem que dá para tocar.

## Layout

```
┌──────────────────────────────────────────────┐
│ Nova rota                                    │
│ ╭──────────────────────────────────────────╮ │
│ │ EMPRESA                                  │ │  ← cabeça azul
│ │ [ ML ✓ ]  [ Amazon ]  [ Shopee ]         │ │    ladrilhos brancos; os não
│ │ STATUS                                   │ │    escolhidos esmaecidos
│ │ ( ✓ Concluído                         ▾ )│ │  ← faixa que abre a folha
│ │     Terminou: entra nos gráficos e no…   │ │
│ │ VALOR DA ROTA                            │ │  ← "VALOR CHEIO" na Sem Rota
│ │ R$ 250,00                                │ │  ← FormHeadMoneyField
│ │ ⊖ Sem rota: a Mercado Livre paga 40% → … │ │  ← só na Sem Rota
│ ╰──────────────────────────────────────────╯ │
│ QUANDO                                       │
│ ╭──────────────────────────────────────────╮ │
│ │ 📅 Data         12/12/2026 · sábado    > │ │
│ │ 🕐 Horário  [Início * 08:00] → [Fim 14:30]│ │
│ │             6h30 de rota                 │ │
│ │ ☀ Tempo        ☀ Sol                   > │ │
│ ╰──────────────────────────────────────────╯ │
│ PARA OS GRÁFICOS                    Opcional │  ← "A IDA" na Sem Rota
│ ╭──────────────────────────────────────────╮ │
│ │ ⏱ KM do painel [Inicial 48210][Final …]  │ │
│ │                63 km rodados             │ │
│ │ 📦 Pacotes e paradas [120] [45]          │ │  ┐
│ │ 🗺 Bairros   Aldeota, Meireles e Varjota >│ │  │ somem na Sem Rota,
│ │ ⚠ Insucessos  3 pacotes        (−) 3 (+) │ │  │ com uma linha dizendo
│ │ 📍 Onde foram  2 de 3 distribuídos     > │ │  ┘ que não são gravados
│ ╰──────────────────────────────────────────╯ │
│ [          FINALIZAR ROTA              ]     │  ← FormPrimaryButton
└──────────────────────────────────────────────┘
```

Quadros: `rota-hoje.png` (hoje: rota nova, Concluída editada, Sem Rota
editada), `rota-proposta.png` (as mesmas três na proposta) e
`rota-proposta-2x.png` (a folha do status e a Concluída com a fonte a 2×).

### A cabeça azul

- **Empresa:** três ladrilhos brancos com os logos. O escolhido em branco
  cheio, com sombra e um ✓; os outros esmaecidos. O branco atrás do logo é
  obrigatório: o X azul da Amazon some sobre o azul da cabeça (o mesmo motivo
  da pílula branca do filtro de empresas).
- **Status:** uma faixa como a do item da manutenção. Ela mostra o ícone na
  cor do status, o nome (`statusLabel`) e uma linha do que ele significa. O
  toque abre uma folha, "Em que pé está a rota?", com os cinco status, cada um
  com a sua linha.
- **Valor:** `FormHeadMoneyField`, com o erro em `FormHeadError`. O rótulo é
  "Valor da rota", ou "Valor cheio da rota" na Sem Rota. A linha do líquido
  fica embaixo, em branco, com as mesmas quatro frases de hoje.

### O cartão "Quando"

- **Data:** "12/12/2026 · sábado". Hoje, ontem e amanhã aparecem pelo nome; o
  dia da semana substitui o ícone de calendário que existe hoje.
- **Horário:** início e fim numa linha só, cada um abrindo a roleta de hoje. A
  dica embaixo diz a duração ("6h30 de rota") e, quando o fim vira o dia,
  "termina no dia seguinte". É a regra de `RouteTime.resolveEnd` tornada
  visível.
- **Tempo:** o desenho e o nome do tempo ("Sol"), tocando para trocar. Numa
  rota nova, a dica diz "Consultado agora, no horário da rota". Sem resposta,
  aparece "Não deu para saber" esmaecido, nunca o sol.

### O cartão "Para os gráficos"

- **KM do painel:** inicial e final lado a lado, e a dica "63 km rodados".
  Quando o final não passa do inicial, a dica avisa em vez de mostrar um
  número negativo; o save não muda.
- **Pacotes e paradas:** lado a lado.
- **Bairros:** os nomes, até três, depois "e mais N", abrindo a folha de hoje.
- **Insucessos:** a quantidade e o contador (−/+). Zero é "Nenhum", sem um
  interruptor à parte.
- **Onde foram os insucessos:** a linha de hoje, só com mais de um bairro.
- **Na Sem Rota** o cartão vira "A ida": fica só o KM, e uma linha diz que
  pacotes, paradas, bairros e insucessos não são gravados.

## Regras

1. **Nenhuma conta muda.** `resolveNoRoutePayment`, `resolveProvision`,
   `RouteTime`, `reconcileDistribution` e o formato do `set` (mesmo id,
   `createdAt` carregado) ficam como estão. Os 27 testes de hoje, sobre o
   valor cheio e o líquido, o percentual congelado, a provisão e o
   `pacotesPorBairro`, continuam passando com no máximo os achadores
   trocados.
2. **O tempo continua gravado só ao criar.** Editar mostra o que está gravado,
   e escolher na mão vence a busca.
3. **Esconder não apaga.** Trocar para Sem Rota esconde os campos, mas os
   controllers guardam o que foi digitado, e voltar a Concluído traz tudo de
   volta. O save já não grava esses campos numa ida sem rota; isto só faz a
   tela concordar com ele.
4. **Insucesso zero é desligado.** O contador vai de 0 a 999, e
   `isInsucesso` é `quantidade > 0`. Hoje são dois controles, um interruptor e
   o contador, para uma informação só. O que se grava não muda: o insucesso
   desligado continua `isInsucesso: false`, sem `insucessoQnt`. Uma rota
   gravada com `isInsucesso: true` e sem quantidade reabre com 1, como hoje.
5. **O KM reabre como foi digitado:** inteiro sem ".0", decimal com vírgula.
   A leitura continua aceitando vírgula e ponto.
6. **O verbo do botão continua vindo do status** (Agendar, Iniciar,
   Finalizar, Receber; "Registrar ida sem rota" na Sem Rota), e a cor passa a
   ser sempre o azul da paleta. A cor do status fica no ícone da faixa.

## Decisões

Aprovadas pelo dono em 2026-12-14, todas pela recomendação:

- **Empresa, status e valor na cabeça azul; "Quando" e "Para os gráficos" em
  cartões brancos.** A alternativa é uma lista só de cartões brancos, sem
  cabeça. Recomendo a cabeça: é o mesmo arranjo dos outros formulários (o que
  vira dinheiro em azul, o contexto no branco), e é a parte que decide o valor
  gravado.
- **O status numa faixa que abre uma folha.** A alternativa são cinco pílulas
  na cabeça. Recomendo a faixa: cinco nomes não cabem numa linha (a 2×, nem
  três), e a folha explica cada status. Isso importa sobretudo na Sem Rota,
  que hoje é só uma palavra num menu. O número de toques é o mesmo do menu
  de hoje.
- **Na Sem Rota, esconder pacotes, paradas, bairros e insucessos.** A
  alternativa é mostrar como hoje. Recomendo esconder, com a linha explicando
  (regra 3): mostrar um campo que não vai ser gravado é a tela prometendo o
  que o save não cumpre.
- **Um contador só para insucesso**, em vez de interruptor e contador
  (regra 4). A alternativa é manter os dois. Recomendo um só: zero já diz
  "nenhum", e o interruptor obrigava a ligar antes de contar.
- **As dicas derivadas**: duração, "termina no dia seguinte", KM rodados e o
  dia da semana. A alternativa é não mostrar nada além do que foi digitado.
  Recomendo mostrar: nenhuma vira dado novo, e todas pegam erro de digitação
  na hora (um 4.8210 no lugar de 48210, um fim às 02:00 que era 14:00).

## Tech Stack

Flutter 3.41 / Dart 3.11, `setState`. Nada novo no `pubspec.yaml`.

## Comandos

```bash
flutter test test/widget/addIter_test.dart
flutter test                      # suíte inteira; só o widget_test.dart falha
flutter analyze lib/screens/addIter.dart lib/widget/formParts.dart lib/Utils/dated.dart
```

## Estrutura

```
lib/screens/addIter.dart        a tela; ganha chaves e o tempo injetável
lib/Utils/dated.dart            routeDayLabel (hoje/ontem/amanhã ou o dia da
                                semana); a duração já existia, em
                                RouteTime.formatDuration
lib/Utils/calendar.dart         apagado: getWeekdayIcon só servia a esta tela
                                (as imagens SEG…DOM ficam em assets/images)
lib/Utils/routeStyle.dart       statusMeaning: a linha de cada status, na
                                faixa e na folha; bairrosLine: os bairros
                                da rota numa linha, nomes inteiros
lib/widget/formParts.dart       FormHeadError.textKey, para a linha da Sem
                                Rota continuar sendo `no-route-line` quando
                                vira erro
test/widget/addIter_test.dart   achadores por chave; testes do que não tem
```

## Estratégia de teste

- **Os testes saem da posição antes de a tela mudar.** Hoje eles acham o
  valor como "o primeiro `TextFormField`", a Amazon como "a segunda
  `Image`" e o status pelo tipo do dropdown. Qualquer layout novo quebra
  isso sem quebrar regra nenhuma. A tarefa 1 põe chaves na tela de hoje,
  troca os achadores e acrescenta testes do que não tem teste: a empresa
  gravada, a data e as horas virando `startAt`/`endAt` (com a virada do
  dia), a hora de início obrigatória, o KM final exigido com o inicial, as
  paradas exigidas com os pacotes, o tempo só ao criar (a edição mantém, a
  escolha manual vence a busca), o insucesso e o bairro único. Para isso a
  busca do tempo fica injetável, como já são a regra e o save.
- **As tarefas 2 a 4 mudam o desenho com essa rede embaixo**: cada uma
  troca só o achador do que mudou de forma (o menu de status vira faixa e
  folha; o interruptor some).
- **Testar a causa, não o "cabe"** (ver `CLAUDE.md`).
- **Mutações** em cada tarefa: a regra 3 sem esconder, o insucesso zero
  gravado como ligado, o KM reabrindo com ".0", a duração sem
  `resolveEnd`, o tempo regravado na edição.
- **Quadros** a 1×, 1,3× e 2× (rota nova, Concluída, Sem Rota, a folha), e
  o iPhone em build de release.

## Fronteiras

- **Sempre:** as contas da regra 1; `statusLabel`, `statusColor`,
  `statusIcon`, `companyLabel` e `companyLogo` como as únicas fontes de nome,
  cor, ícone e logo; a chave `no-route-line`.
- **Perguntar antes:** campo novo em `NewRouteModal`; mudar `statusLabel`
  (ele é da lista também); mexer no `RouteCard` ou na lista; ler o veículo
  ao abrir a tela.
- **Nunca:** renomear um valor de `Company` ou `StatusRoute`; buscar o tempo
  numa edição; trocar o percentual da Sem Rota por um padrão; recalcular a
  provisão de uma rota passada.

## Critérios de sucesso

- Empresa, status e valor na cabeça azul; o resto em dois cartões brancos.
- Na Sem Rota, a tela só mostra o que vai ser gravado.
- O KM reabre sem ".0", e o tempo é uma linha que diz o que é.
- A 2×, nada estoura e nada corta no meio da palavra.
- A suíte inteira verde, menos o `widget_test.dart` de sempre.

## Fora de escopo

- Mostrar no formulário o custo estimado da rota com o veículo em uso: seria
  uma leitura nova ao abrir a tela, e a provisão continua calculada no save.
- As coordenadas do tempo, que continuam as de Fortaleza.
- O card e a lista de rotas, e o leitor de pacotes.

## Tarefas

- [x] **1. A tela ganha chaves e testes antes de mudar**
  - Aceite: chaves em cada campo de hoje; a busca do tempo injetável; os
    achadores do `addIter_test` por chave; testes do que não tem teste.
  - Verificar: `addIter_test` verde sem mudar o desenho; mutações.
  - Arquivos: `addIter.dart`, `addIter_test.dart`.
- [x] **2. A cabeça azul e o botão**
  - Aceite: os ladrilhos das empresas, a faixa e a folha do status, o valor
    com o erro na cabeça, a linha da Sem Rota e o `FormPrimaryButton`.
  - Verificar: testes; mutações; quadros.
  - Arquivos: `addIter.dart`, `addIter_test.dart`, `routeStyle.dart`,
    `formParts.dart`, `formParts_test.dart`.
- [x] **3. O cartão "Quando"**
  - Aceite: a data com o dia, o horário com a duração e a virada do dia, o
    tempo como linha.
  - Verificar: testes; mutações; quadros.
  - Arquivos: `addIter.dart`, `addIter_test.dart`, `dated.dart`,
    `dated_test.dart`, `calendar.dart` (apagado).
- [x] **4. O cartão "Para os gráficos"**
  - Aceite: o KM sem ".0" e os KM rodados, pacotes e paradas, bairros, o
    contador único de insucesso, a distribuição, e a Sem Rota escondendo o
    que não grava.
  - Verificar: testes; mutações; quadros.
  - Arquivos: `addIter.dart`, `addIter_test.dart`, `routeStyle.dart`,
    `routeStyle_test.dart`.
  - Feito também: o `_pump` dos testes desmonta a tela antes de montar de
    novo. Montar duas vezes num teste reaproveitava a `State`, e o teste
    "salvar duas vezes seguidas não compõe o desconto" passava com o
    defeito que ele existe para pegar.
- [x] **5. Quadros, aparelho e documentação**
  - Aceite: quadros a 1×, 1,3× e 2×; o iPhone; o `CLAUDE.md`; o status desta
    spec.
  - Verificar: leitura; no iPhone.
  - Arquivos: `CLAUDE.md`, esta spec, `addIter.dart` e `addIter_test.dart`
    (o erro do valor passou a dizer "Informe o valor da rota", como as
    outras mensagens da tela).
  - Fica como está: a 2× de fonte, a dica "ao terminar" do campo Fim quebra
    no meio da palavra ("ao ter / minar"). É melhor que o "ao te…" de
    antes, e a 1× e a 1,3× cabe numa linha.
- [x] **6. As duas folhas do cartão "Para os gráficos"** (2026-12-15, pedido
  depois da conclusão: tinham ficado no desenho antigo)
  - Aceite: a folha dos bairros e a dos insucessos no padrão das folhas
    redesenhadas — branca, alça, título como pergunta ("Por onde passa a
    rota?", "Onde foram os insucessos?"), o azul do formulário e o
    `FormPrimaryButton`. "PRONTO" no lugar de "Confirmar", porque as duas
    valem a cada toque e o botão só fecha. A de bairros diz quantos estão
    escolhidos (um marcado fora da busca some da tela sem deixar de valer),
    diz quando a busca não acha nada e sobe com o teclado. A dos insucessos
    usa o −/+ da linha Insucessos (`FormStepButton`, que foi para
    `formParts.dart`), o andamento é cinza e não amarelo, e uma linha diz que
    o que ficar sem bairro é dividido entre os bairros da rota — só enquanto
    sobra algum.
  - Nenhuma regra muda: `reconcileDistribution`, `remainingFailures` e a
    busca sem acento (`bairroMatchesSearch`) são as mesmas.
  - Verificar: testes (`selectAdress_test.dart`,
    `selectInsucessoBairro_test.dart`); mutação do teclado (sem o recuo, o
    botão fica debaixo dele e o teste falha); quadros a 1× e 2×.
  - A revisão do leitor abre a mesma folha de bairros e muda junto; os
    testes dela acham a busca e o botão pela chave.
