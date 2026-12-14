# Spec: Mapa de postos

Status: **implementada e conferida no simulador em 2026-10-22; falta o
iPhone de verdade e o Android** · Evolui
`docs/specs/postos-da-regiao.md`, que deixou o mapa em "Fora de escopo"
("exige `flutter_map` + tiles. Dependência nova, perguntar antes").

## Objetivo

Um ícone na AppBar, ao lado do carro, abre um mapa com **a posição atual e os
postos num raio de 10 km**. É a pergunta "onde tem posto por aqui?" feita na rua,
não no cadastro.

Isso é diferente de "Postos da região". Lá a lista existe para **escolher o
posto de um abastecimento já feito**, muitas vezes de casa. Por isso ela tem
"Outra localização" e não pré-seleciona nada. O mapa é o contrário: é sobre
**onde o motorista está agora**, então o GPS é exatamente o centro certo.

Sucesso = parado numa rua de Fortaleza, um toque no ícone mostra o mapa
centrado nele com o círculo de 10 km e os postos **na hora**, exceto na primeira
vez da semana. Tocar num posto mostra o mesmo card de "Postos da região" (logo,
nome, bairro, distância, preços relatados) e um botão que leva até ele.

## As APIs: medidas em 2026-10-22

### Overpass: o raio não é o que demora

Consulta de hoje (`nwr["amenity"="fuel"](around:…)`, `out center tags`) a partir
do Centro (-3.7319, -38.5267), em `overpass-api.de`, com o User-Agent do app:

| raio | postos | tamanho | tempo |
|---|---|---|---|
| 3 km | 60 | 23 KB | 30 s · outra tentativa: `502` em 0,8 s |
| 10 km | 227 | 81 KB | 31 s · outra tentativa: `502` em 1 s |

Os dois raios levaram o mesmo tempo. Quase todo ele é fila do servidor, não
execução da consulta nem transferência: 81 KB não pesam nada. Em 2026-10-06,
`postos-da-regiao.md` mediu "poucos segundos". O serviço é comunitário e oscila.

Consequências:

- **Diminuir o raio não deixa a tela mais rápida**, só tira postos do mapa.
  Fica 10 km.
- **O timeout atual de `stationsNear` (20 s) teria falhado nas duas respostas
  boas de hoje.** O mapa usa 40 s.
- **O mapa não pode esperar a Overpass para aparecer.** Os tiles vêm de outro
  servidor: o mapa e o círculo desenham assim que o GPS responde.
- **Os postos ficam guardados no aparelho** (decisão 4): postos não mudam de uma
  semana para outra, e esperar 30 s a cada abertura por uma lista que já
  estava no aparelho é desperdício.

### Preços: o mesmo `pricesFor`

`StationController.pricesFor(ids)` lê `gastop` em blocos de 30 com `whereIn`.
227 postos são **8 consultas**, cobradas pelos documentos que existem, que hoje
são poucos. Não há conta nova: é a mesma faixa de preços da lista, com os mesmos
três estados (`—`, carregando, falha). Os preços **não** são guardados no
aparelho: mudam todo dia, e o Firestore responde rápido.

### Tiles do OpenStreetMap: a política permite app, com três condições

`https://tile.openstreetmap.org/{z}/{x}/{y}.png`, lida em 2026-10-22
(operations.osmfoundation.org/policies/tiles). Exige:

1. **User-Agent que identifique o app.** O padrão da biblioteca é bloqueado.
   `TileLayer(userAgentPackageName: 'com.mna.iter')`.
2. **Atribuição visível no mapa**, "© OpenStreetMap contributors",
   normalmente no canto inferior direito, nunca escondida atrás de outro
   elemento.
3. **Cache local** respeitando os cabeçalhos HTTP, ou no mínimo 7 dias.
   O `flutter_map` faz isso sozinho desde a 8.2.0 ("built-in caching" no
   `NetworkTileProvider`). O teto padrão desse cache é **1 GB**, na pasta de
   cache do app. O iter usa 100 MB (`tileCacheMaxBytes`): celular de entregador
   costuma ter pouco espaço, e 100 MB são milhares de tiles.

E proíbe baixar tiles em lote ou oferecer mapa offline. O serviço é
"best-effort", sem SLA, e pode bloquear uso pesado. Para o teste fechado entre
conhecidos é o mesmo uso doméstico que a Overpass já tem. Para a produção com
muita gente, ver "Fora de escopo e dívidas".

## Os postos guardados no aparelho

Uma consulta pela **região inteira**, gravada num arquivo na pasta de cache do
app e reaproveitada por 7 dias. Os 10 km em volta do motorista saem desse
arquivo por distância, em qualquer ponto da região.

```
núcleo     (-3.95, -38.75) → (-3.68, -38.40)   a bbox da RMF de postos-da-regiao.md
consultada (-4.05, -38.85) → (-3.58, -38.30)   o núcleo + 0,1° (~11 km) de cada lado
```

A consulta pega o núcleo **mais uma margem de 10 km** porque o círculo de quem
está na borda do núcleo (Maracanaú, Caucaia) passa da borda. Com a margem, todo
círculo centrado no núcleo cabe no arquivo. A regra fica uma só: **GPS dentro do
núcleo → arquivo; fora → consulta `around` de 10 km**, sem arquivo.

| situação | o que a tela faz |
|---|---|
| arquivo com menos de 7 dias e a mesma bbox | usa o arquivo, sem rede |
| sem arquivo, vencido ou com outra bbox | consulta a região, grava, usa |
| consulta falhou e há arquivo vencido | usa o vencido, com a faixa "Lista de 12/10 · não foi possível atualizar" |
| consulta falhou e não há arquivo | estado 4 ("Não foi possível buscar os postos") |
| GPS fora do núcleo | `stationsNear(raio 10 km, timeout 40 s)`, sem gravar |

- **O arquivo guarda a resposta da Overpass como veio** (`body`), mais
  `fetchedAt` e `bbox`. Ler é chamar o `parseStations` que já existe, com o GPS
  de agora como centro, e cortar em 10 km. Não há formato novo para
  serializar, e o parser já tem testes. Só se grava um `body` que o
  `parseStations` aceitou: gravar um HTML de `502` envenenaria a semana.
- **A `bbox` gravada invalida o arquivo** se uma versão futura mudar a região.
- **Pasta de cache** (`getApplicationCacheDirectory`), não a de documentos. O
  sistema pode limpá-la sem avisar, e tudo bem: é o caso "sem arquivo".
- **Vencido é usado só quando a consulta falha**, e a tela diz a data. Esconder
  a idade seria apresentar a lista de duas semanas atrás como a de hoje (a
  regra do `getWeather`).
- O custo aceito: posto novo ou fechado leva até 7 dias para aparecer ou sumir.

Medido em 2026-10-22 (tarefa 2), uma consulta exatamente como o app manda:

| consulta | postos | tamanho | tempo |
|---|---|---|---|
| região consultada (com margem) | 415, sendo 380 no núcleo | 125 KB | 27 s, HTTP 200 |

O mesmo tempo da consulta de 10 km, e o tamanho continua desprezível. Na
prática, a espera de ~30 s passa a acontecer uma vez por semana em vez de a cada
abertura.

**Resposta cortada não vai para o arquivo.** Quando a consulta estoura o
`[timeout:25]` do servidor, a Overpass não muda o HTTP: manda 200, os elementos
que deu tempo de juntar e um `remark` que começa com "runtime error". (É o
comportamento documentado da Overpass. Nenhuma das medições daqui chegou a
estourar o tempo, então não foi visto acontecer.) O
`parseStations` aceita isso como lista válida. Na lista de agora isso só deixa
alguns postos de fora. No arquivo da região, deixaria o mapa sem eles por uma
semana. Por isso o `regionBody` passa por `overpassComplete` antes de devolver
qualquer coisa.

## A biblioteca do mapa

| | `flutter_map` 8.3.2 + tiles OSM | `google_maps_flutter` 2.19.0 |
|---|---|---|
| Código nativo | nenhum, é Dart puro | SDK do Google Maps (pod no iOS, Play Services no Android) |
| Chave | nenhuma | chave de API com faturamento, restrita por SHA-1 e bundle id |
| Custo | grátis, sem SLA | mapa dinâmico no SDK móvel sem cobrança, mas exige conta de faturamento |
| Compatível com Flutter 3.41.4 | sim (pede ≥ 3.27) | a última pede **≥ 3.47**; teria de fixar uma versão antiga |
| Os postos do mapa base | os do OSM, a **mesma fonte** dos marcadores | os do Google, que não batem com os do OSM e não têm preço |
| Visual | mais simples | o que o motorista já conhece |

Escolhido o `flutter_map` (decisão 1), pelos motivos em ordem de peso:

1. **Mesma fonte de dados.** Com o Google por baixo, o mapa base desenha os
   postos do Google: um mesmo posto aparece duas vezes, em lugares um pouco
   diferentes, e o ícone do Google não abre card nem tem preço.
2. **Nada nativo.** O leitor de pacotes já pagou caro por um SDK nativo
   (`google_mlkit_text_recognition` quebrou o simulador iOS e saiu). O build
   iOS aqui leva cerca de 11 min e o disco vive no limite.
3. **Sem chave e sem SHA-1.** O login já tropeçou na Play re-assinando o app
   com outra chave. Uma chave do Maps restrita por SHA-1 cairia na mesma
   armadilha, e o sintoma seria um mapa cinza só na versão da loja.

## Layout

```
┌── ←  Postos perto de você ────────────────┐
│                                           │
│      ·    ·        ·                      │
│   ·     ╭───────────────╮    ·            │  ← círculo de 10 km,
│      ·  │   ·  (BR)  ·  │       ·         │    o mapa abre enquadrado nele
│         │  ·   ◉   ·    │                 │  ← você
│   ·     │   (🐚)   ·    │   ·             │
│         ╰───────────────╯                 │
│                                           │
│   [ Buscando postos…        ]      [ ◎ ]  │  ← faixa de estado · recentrar
│                 © OpenStreetMap contributors │
└───────────────────────────────────────────┘
```

Tocar num posto abre uma folha por baixo com o **mesmo `StationCard`** da lista:

```
┌───────────────────────────────────────────┐
│ (BR)  Maraponga                           │
│       Posto Maraponga          📍 2,8 km  │  ← distância do GPS
│ ───────────────────────────────────────── │
│ Gasolina      Etanol       Diesel         │
│ R$ 6,14       R$ 4,24      —              │
│ há 2d         há 2d                       │
│                                           │
│ [        Como chegar        ]             │
└───────────────────────────────────────────┘
```

- **Botão na AppBar:** um `GlassTileButton`, o mesmo vidro do botão do carro,
  com o desenho do posto sem bandeira (`StationFlag.semBandeira`) e tooltip
  "Postos perto de você", em `actions` **antes** do `VehicleAvatar`, com 8 px
  entre os dois. *Revisto no simulador em 2026-10-22:* começou como
  `Icons.local_gas_station_outlined` num `IconButton`, e o Wesley pediu o
  desenho do posto sem bandeira, que é o que o mapa mostra. O título perde
  ~52 px de largura, e o `@apelido` já corta com reticências.
- **Câmera inicial:** enquadra o círculo de 10 km inteiro (zoom ~11), porque o
  raio é o que foi pedido.
- **Quando os postos chegam** (pedido do dono em 14/12/2026, "igual em mapas de
  navegação"): a câmera desce em 800 ms até o motorista, que fica no centro,
  enquadrando os **3 postos mais perto** (`nearbyFrame`) e parando no **zoom
  16**, o de rua (`nearbyMaxZoom`). Os três evitam o mapa aberto numa rua sem
  posto nenhum à vista, e o teto evita o quarteirão quando o posto é vizinho.
  Três exceções, todas com teste: quem já arrastou ou deu zoom fica onde está
  (com a Overpass, a busca leva ~30 s); sem posto, o mapa fica no círculo, que
  é a resposta; e a descida acontece uma vez por abertura. Com "Remover
  animações" ligado no sistema, a câmera vai direto, sem voar.
- **Densidade (227 postos):** enquadrando 20 km de diâmetro, os logos se
  sobrepõem no Centro. Abaixo do zoom 14 cada posto é um **ponto** de 10 px. Do
  14 para cima, o `StationLogo` de 32 px. Fica sem plugin de agrupamento, porque
  o ponto já resolve a sobreposição e o toque continua indo para um posto só.
- **Recentrar (◎):** move a câmera de volta para a posição lida ao abrir. Não
  pergunta ao GPS de novo nem refaz a busca.
- **Como chegar** (decisão 3): no Android, `geo:lat,lng?q=lat,lng(nome)`, que
  abre o seletor com Maps e Waze. No iOS, ou quando o `geo:` não abre nada,
  `https://www.google.com/maps/dir/?api=1&destination=lat,lng`. Sempre com
  `LaunchMode.externalApplication`, como `services/appStore.dart`. O `geo:`
  entra em `<queries>` no `AndroidManifest.xml`, ao lado do `market` e do
  `https`. Sem "Abastecer aqui": na bomba, o fluxo de abastecimento já põe o
  posto mais próximo no topo.
- **Sem selos de "barato".** `postos-da-regiao.md` tirou os selos do print de
  referência. O mapa mostra o preço relatado, não um ranking.

## Estados

Os mesmos que "Postos da região", porque são as mesmas fontes, e cada um com
uma frase diferente (a regra do `getWeather`):

1. **Localizando:** indicador de carregamento, ainda sem mapa (não há centro
   para desenhar).
2. **Sem localização:** `locationFailureMessage(failure)`, mais o atalho para os
   ajustes quando é `deniedForever` (`opensSettings`). Sem mapa: um mapa de
   Fortaleza sem o motorista e sem postos não responde a pergunta da tela.
3. **Buscando postos:** mapa, você e o círculo já na tela, com a faixa
   "Buscando postos…". Só acontece sem arquivo válido ou fora do núcleo.
4. **Overpass falhou e não há arquivo:** faixa "Não foi possível buscar os
   postos" e o botão "Tentar de novo".
5. **Lista vencida:** os postos do arquivo, com a faixa "Lista de 12/10 · não
   foi possível atualizar".
6. **Nenhum posto (`[]`):** faixa "Nenhum posto num raio de 10 km". É outra
   frase: dizer "não foi possível" aqui mandaria tentar de novo algo que deu
   certo.
7. **Preços:** os três estados do `StationCard`.
8. **Sem rede para os tiles:** o `flutter_map` desenha quadrados vazios, e os
   marcadores e o círculo continuam. Sem tratamento próprio nesta versão.

## Dados

**Nada novo vai para o Firestore.** O mapa só lê: GPS, Overpass e `gastop`. A
posição do motorista não sai do aparelho, como já acontece na lista.

| onde | mudança |
|---|---|
| `OverpassService.stationsNear` | `+ timeout: Duration`, com o padrão de hoje (20 s) para a lista não mudar. O mapa passa `overpassMapTimeout` (40 s) |
| `OverpassService.regionBody(box)` | novo: a consulta por bbox (`overpassBoxQuery`), devolve o corpo cru, ou `null` quando falhou ou veio cortado (`overpassComplete`) |
| `{cache do app}/postos_regiao.json` | `{fetchedAt, bbox, body}`, 7 dias |

## Tech Stack

Flutter 3.41.4 / Dart 3.11.1. Dependências novas: **`flutter_map: ^8.3.2`** e
**`latlong2: ^0.10.1`** (o `LatLng` que o `flutter_map` usa).
**`path_provider: ^2.1.6`** passa de transitiva a direta: já está no build por
causa de `flutter_cache_manager` e `share_plus`, então não entra código novo.
`url_launcher` e `geolocator` já estão no projeto.

## Comandos

```bash
flutter pub add flutter_map latlong2 path_provider
flutter analyze
flutter test test/unit/stationsMap_test.dart
flutter test test/unit/overpass_test.dart
flutter test test/unit/stationsCache_test.dart
flutter test test/widget/stationsMapScreen_test.dart
flutter test                          # widget_test.dart falha desde sempre
df -h /System/Volumes/Data            # antes de qualquer build iOS
xcrun simctl boot <UDID>              # o Flutter 3.41 não liga simulador no Xcode 27
flutter run -d <id>
```

## Estrutura

```
lib/Utils/stationsMap.dart           regras puras: núcleo, bbox, validade do
                                     arquivo, corte em 10 km, ponto × logo por
                                     zoom, URIs do "Como chegar", TileLayer do OSM
lib/services/overpass.dart           + timeout em stationsNear, + regionBody
lib/services/stationsCache.dart      ler/gravar o arquivo e decidir de onde vêm
                                     os postos (a tabela de "guardados no aparelho")
lib/services/directions.dart         "Como chegar": tenta os links em ordem
lib/screens/stationsMapScreen.dart   a tela; carregadores opcionais, como StationsScreen
lib/screens/home.dart                + IconButton em actions, antes do VehicleAvatar
android/app/src/main/AndroidManifest.xml   + geo em <queries>
test/unit/stationsMap_test.dart
test/unit/stationsCache_test.dart
test/widget/stationsMapScreen_test.dart
```

Arquivos em camelCase, como o resto do projeto.

## Estratégia de teste

- **Unitário, regras (`stationsMap_test.dart`):** dentro e fora do núcleo, nas
  quatro bordas; todo círculo de 10 km centrado no núcleo cabe na bbox
  consultada (os quatro cantos); arquivo de 6 dias vale, de 8 não, com outra
  bbox não; o corte em 10 km inclui 9.999 m e exclui 10.001 m; ponto abaixo do
  zoom 14 e logo a partir dele; as URIs do "Como chegar" levam as coordenadas
  do posto, não as do motorista; a `TileLayer` leva a URL do OSM e o
  `userAgentPackageName` do app.
- **Unitário, arquivo (`stationsCache_test.dart`)**, com pasta temporária e
  Overpass falsa injetadas: as cinco linhas da tabela de "guardados no
  aparelho"; resposta que o `parseStations` recusa **não** é gravada; arquivo
  corrompido conta como "sem arquivo", não como erro.
- **Unitário, Overpass (`overpass_test.dart`):** a consulta por bbox no formato
  `(sul,oeste,norte,leste)`, com `nwr` e `out center`.
- **Widget (`stationsMapScreen_test.dart`)**, com localização, postos e preços
  injetados e **sem `TileLayer`** (o teste não tem rede, e um tile que falha não
  testa nada desta spec):
  - localização negada para sempre → a frase e o botão de ajustes, sem mapa;
  - o mapa aparece **antes** dos postos chegarem (um `Completer`);
  - falha sem arquivo → "Não foi possível buscar os postos" + "Tentar de novo",
    que busca de novo;
  - lista vencida → os postos e a faixa com a data;
  - `[]` → "Nenhum posto num raio de 10 km";
  - tocar num marcador → folha com o `StationCard` e os preços daquele posto;
  - "© OpenStreetMap contributors" presente em todos os estados com mapa.
- **No aparelho:** densidade dos marcadores, legibilidade da atribuição, o
  ícone cabendo na AppBar e o "Como chegar" abrindo o seletor no Android.
  Teste de widget não sabe se texto cabe (CLAUDE.md).
- `home.dart` não tem teste de widget (precisa de Firebase). O ícone é
  verificado no aparelho.

## Fronteiras

- **Sempre:** User-Agent do app nos tiles; atribuição visível; textos em pt-BR;
  `flutter analyze` e os testes antes de commit.
- **Perguntar antes:** qualquer dependência além de `flutter_map`, `latlong2` e
  `path_provider`; mudar o raio ou o timeout da lista de "Postos da região";
  gravar qualquer coisa no Firestore.
- **Nunca:** consultar a Overpass ao arrastar o mapa (cada arrasto seria uma
  consulta); baixar tiles em lote ou para uso offline; mandar `no-cache` nos
  tiles; gravar a posição do motorista; gravar no arquivo uma resposta que o
  parser recusou; selos de "barato".

## Critérios de sucesso

1. O ícone ao lado do carro abre a tela.
2. Com GPS, o mapa, a posição e o círculo aparecem sem esperar a Overpass.
3. Com o arquivo válido, os postos aparecem **sem nenhuma consulta à
   Overpass**, em qualquer ponto do núcleo.
4. Sem arquivo, os postos aparecem quando a Overpass responde, mesmo que ela
   leve 30 s.
5. Tocar num posto mostra o card com os preços nos três estados, e "Como
   chegar" abre o app de navegação no posto.
6. Sem localização, Overpass fora do ar, lista vencida e nenhum posto mostram
   frases diferentes.
7. A atribuição do OSM fica visível o tempo todo.
8. `flutter analyze` limpo e os testes novos verdes.

## Decisões

Fechadas em 2026-10-22, as quatro na recomendação.

**1. Biblioteca:** `flutter_map` + tiles OSM.

**2. Raio de 10 km:** mantido. Medido: o raio não muda o tempo de resposta, só
quantos postos vêm.

**3. Posto tocado:** card com preços + "Como chegar". Sem "Abastecer aqui".

**4. Guardar os postos:** a região inteira em arquivo, por 7 dias, via
`path_provider`. `provider` foi considerado e não serve: ele distribui estado
em memória pela árvore de widgets e some quando o app fecha. O
`shared_preferences` funcionaria, mas é dependência nova e feito para
configurações pequenas: no iOS vira um arquivo de preferências carregado
inteiro ao abrir o app, e caberiam ~150 KB de postos ali dentro.

## Fora de escopo e dívidas

- ~~**Timeout da lista de "Postos da região".**~~ e ~~**A lista lendo o mesmo
  arquivo.**~~ *Resolvidas em 2026-10-22, no ramo `fix/busca-de-postos`,
  depois do relato dos testadores e de um `TimeoutException after 0:00:20` no
  simulador: "Minha localização" e "Outra localização" leem o arquivo da região
  com o raio da lista (`listRadiusMeters`, 3 km), e a lista vencida mostra a
  mesma linha do mapa (`staleListNote`). Fora da região, a consulta direta
  espera 40 s.*
- **A consulta de fora da região ainda aceita resposta cortada.** Dentro da
  região a lista vem do arquivo, que só guarda resposta inteira. Fora dela,
  `stationsNear` não passa por `overpassComplete`, e um `remark` de timeout
  vira uma lista curta mostrada como completa. É o caso raro, longe da RMF.
- **Tiles para produção.** Com muita gente, o servidor do OSM pode bloquear.
  A política recomenda poder trocar a URL sem atualizar o app. Aqui ela fica numa
  constante, e trocar de provedor (MapTiler, Stadia etc.) é trocar a constante
  e a atribuição.
- **Instância alternativa da Overpass** quando a principal dá `502`. Não foi
  medida.
- **Seguir a posição em tempo real.** Gasta bateria de quem roda o dia inteiro,
  pelo mesmo motivo de `location.dart` usar precisão média.
- **"Buscar nesta área"** ao arrastar o mapa para fora do círculo.
- **Preço no marcador, filtro por bandeira ou combustível.**
- **"Reportar problema no mapa"** (openstreetmap.org/fixthemap), recomendado pela
  política, não obrigatório.

## Suposições

1. O mapa é para a rua: abre centrado no GPS, sem "Outra localização".
2. Uma leitura de posição ao abrir basta. Quem andou recentra reabrindo a tela.
3. O nome da tela é "Postos perto de você".
4. Ponto/logo com corte no zoom 14 é um valor inicial, a ajustar no aparelho.

## Perguntas em aberto

Nenhuma. As quatro viraram as decisões.

---

# Plano de implementação

Das regras para a tela, cada camada testada antes da próxima existir:

```
regras puras ──→ Overpass por bbox ──→ arquivo ──→ tela ──→ AppBar
 (tarefa 1)        (tarefa 2)         (tarefa 3)  (tarefa 4)  (tarefa 5)
```

1. **Regras puras primeiro.** Núcleo, bbox, validade, corte, zoom e URIs não
   dependem de nada, e todo o resto se apoia nelas. É também onde um erro custa
   mais caro: uma margem errada na bbox deixa postos fora do círculo de quem
   está na borda, em silêncio.
2. **A consulta da região** é a única incógnita medida: o tamanho e o tempo da
   bbox. Se vier pesada demais (minutos ou vários MB), a decisão 4 volta à mesa
   **antes** de existir código em cima dela.
3. **O arquivo** é a tabela de "guardados no aparelho" em código, testado com
   pasta temporária, sem tela.
4. **A tela** recebe tudo injetado, como `StationsScreen`, e é testada sem GPS,
   sem rede e sem tiles.
5. **A AppBar** é a última, porque é a única parte sem teste automático: chega
   quando tudo atrás dela já está verde.

## Pontos de verificação

- Depois da 1: `flutter test test/unit/stationsMap_test.dart` verde e
  `flutter analyze` limpo com as dependências novas.
- Depois da 2: o tamanho e o tempo da consulta da região anotados nesta spec.
  **Parar aqui se a região não couber.**
- Depois da 4: `flutter test` inteiro verde (fora `widget_test.dart`).
- Depois da 5: no aparelho ou no simulador, com `df` conferido antes do build.

## Riscos

| risco | mitigação |
|---|---|
| A consulta da região vem lenta ou pesada | medida na tarefa 2, antes do resto; o pior caso cai no estado 4 com "Tentar de novo" |
| A Overpass dá `502` na primeira abertura da semana | o arquivo vencido segura, com a data na faixa |
| Bbox sem margem e postos somem na borda | teste dos quatro cantos: todo círculo do núcleo cabe na bbox |
| O OSM bloqueia os tiles por User-Agent genérico | `userAgentPackageName` testado na `TileLayer` |
| 227 marcadores travam o mapa num aparelho fraco | ponto simples abaixo do zoom 14; conferir no aparelho, Android incluído |
| O `geo:` não abre nada | cai na URL `https` do Google Maps |
| Build iOS enche o disco (8,7 GB livres) | `df` antes; `flutter_map` não traz pod |

---

# Tarefas

- [x] **1. Dependências e regras puras** *(2026-10-22: 16 testes; o `BBox`
  ficou em `services/overpass.dart`, ao lado do `NearbyStation`, para a
  consulta da tarefa 2 usá-lo sem import circular)*
  - Aceite: `flutter_map`, `latlong2` e `path_provider` no `pubspec.yaml`;
    `Utils/stationsMap.dart` com núcleo, bbox consultada, `insideCore`,
    `isFresh`, corte em 10 km, `markerKindFor(zoom)`, as duas URIs do "Como
    chegar" e a `TileLayer` do OSM.
  - Verificar: `flutter test test/unit/stationsMap_test.dart`; `flutter analyze`.
  - Arquivos: `pubspec.yaml`, `pubspec.lock`, `lib/Utils/stationsMap.dart`,
    `test/unit/stationsMap_test.dart`.

- [x] **2. Overpass: timeout e consulta da região** *(2026-10-22: 415
  postos, 125 KB, 27 s; e o achado da resposta cortada com HTTP 200, que virou
  `overpassComplete`)*
  - Aceite: `stationsNear(timeout:)` com padrão de 20 s (a lista não muda);
    `regionQuery` e `OverpassService.regionBody()` devolvendo o corpo cru ou
    `null`. Uma consulta real medida (postos, KB, segundos), anotada em "Os
    postos guardados no aparelho".
  - Verificar: `flutter test test/unit/overpass_test.dart`; a medição na spec.
  - Arquivos: `lib/services/overpass.dart`, `test/unit/overpass_test.dart`,
    `docs/specs/mapa-de-postos.md`.

- [x] **3. Arquivo dos postos** *(2026-10-22: 13 testes. Grava num `.tmp` e
  renomeia, para o app morto no meio da escrita não deixar JSON pela metade;
  falhar ao gravar não perde a lista que chegou)*
  - Aceite: `services/stationsCache.dart` cumpre as cinco linhas da tabela;
    não grava resposta recusada pelo parser; arquivo corrompido conta como
    ausente; pasta e relógio injetáveis.
  - Verificar: `flutter test test/unit/stationsCache_test.dart`.
  - Arquivos: `lib/services/stationsCache.dart`,
    `test/unit/stationsCache_test.dart`.

- [x] **4. Tela do mapa** *(2026-10-22: 17 testes de widget. Três desvios
  do plano: (a) a atribuição é desenhada pela tela, porque o
  `SimpleAttributionWidget` do `flutter_map` é um `Row` que não quebra linha e
  estoura com fonte grande, e o `RichAttributionWidget` esconde o crédito atrás
  de um ícone; (b) o card do posto tocado fica **abaixo** do mapa, e não numa
  folha modal por cima, para nunca cobrir a atribuição; (c) o "Como chegar"
  ganhou `services/directions.dart`, no padrão de `services/appStore.dart`)*
  - Aceite: `StationsMapScreen` com os oito estados, marcadores ponto/logo,
    círculo, recentrar, atribuição, folha com `StationCard` + "Como chegar";
    `geo` em `<queries>`.
  - Verificar: `flutter test test/widget/stationsMapScreen_test.dart`;
    `flutter test` inteiro.
  - Arquivos: `lib/screens/stationsMapScreen.dart`,
    `test/widget/stationsMapScreen_test.dart`,
    `android/app/src/main/AndroidManifest.xml`.

- [x] **5. Ícone na AppBar e documentação** *(2026-10-22: ícone, `CLAUDE.md`
  e status feitos; `ios/Podfile` passou a subir os pods para iOS 15.0, que o
  Xcode 27.1 exige. No simulador o mapa funcionou, e apareceu um defeito: o
  crédito ficava embaixo da barra de início, cortado pelo canto arredondado
  do iPhone. Corrigido com o recuo da área segura, com teste. Conferido pelo
  Wesley no simulador: posto tocado com o card, "Como chegar" abrindo o Google
  Maps, e a segunda abertura com os postos na hora, vindos do arquivo. O
  "Como chegar" saiu roxo, a cor padrão do tema, e passou para o azul da marca)*
  - Aceite: `IconButton` antes do `VehicleAvatar` abrindo a tela; seção curta
    no `CLAUDE.md` (o arquivo, a bbox com margem, a política dos tiles);
    status desta spec atualizado.
  - Verificar: `df -h /System/Volumes/Data`; simulador ligado com `xcrun simctl
    boot`; `flutter run`; abrir o mapa, tocar num posto, "Como chegar".
  - Arquivos: `lib/screens/home.dart`, `CLAUDE.md`,
    `docs/specs/mapa-de-postos.md`.
