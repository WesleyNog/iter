# Spec: Postos favoritos

Status: **implementada, regra publicada e conferida no simulador em
2026-10-22; falta o Android** · Evolui
`docs/specs/mapa-de-postos.md` e `docs/specs/postos-da-regiao.md`

## Objetivo

Quem roda todo dia abastece quase sempre nos mesmos postos. Hoje, para
escolher um deles, é preciso achá-lo de novo a cada vez: no mapa, entre 227
pontos; no abastecimento, na lista em volta do GPS, que em casa é a lista em
volta de casa.

Favoritar resolve as duas coisas:

1. **No mapa** (`StationsMapScreen`), uma estrela ao lado do "Como chegar"
   marca e desmarca o posto tocado.
2. **No abastecimento** ("Postos da região"), além de "Minha localização" e
   "Outra localização", um terceiro jeito de buscar: **Favoritos**. Cada card
   da lista, em qualquer um dos três modos, tem a estrela.
3. **No menu da Home** (o "⋮" da AppBar), "Postos favoritos" abre a lista.

Sucesso = em casa, no dia seguinte, o motorista abre o abastecimento, toca em
"Favoritos" e escolhe o posto de sempre, **sem GPS e sem rede para a Overpass**.
É o caso que `postos-da-regiao.md` resolveu com "Outra localização", agora
resolvido sem digitar nada.

## Dados

```
iter/{uid}/favoriteStations/{stationId}
  id, name, brand, suburb, address, lat, lng    ← FuelStation.toMap()
  favoritedAt                                    ← serverTimestamp
```

- **O id do documento é o id do OSM** (`way-123`). Favoritar duas vezes é o
  mesmo documento, pela forma do dado e não por código, como em `nicknames`.
  Desfavoritar é `delete`.
- **Guarda uma cópia do posto**, e não só o id. Sem a cópia, a lista de
  favoritos precisaria da Overpass para saber nome, bandeira e coordenadas, e
  o caso que motivou a feature (em casa, sem GPS útil) voltaria a depender
  dela. A cópia é congelada (ver suposição 2).
- **Regra nova.** `firestore.rules` libera as subcoleções de `iter/{uid}` uma a
  uma, sem curinga. Entra a mesma regra das irmãs (`vehicles`, `supply`):
  leitura e escrita só do dono. **A regra tem de estar no ar antes do app**:
  sem ela, a estrela dá `permission-denied`.
- **Excluir a conta já cobre**: `excluirConta` apaga `iter/{uid}` com
  `recursiveDelete`, subcoleções incluídas.
- **Offline funciona**: a escrita fica na fila do SDK e o listener mostra a
  estrela acesa na hora.

## Layout

### No mapa

```
│ ┌───────────────────────────────────────┐ │
│ │ (🐚)  José Bonifácio                  │ │
│ │       Posto Petrocar     📍 1,2 km  ✕ │ │
│ │ Gasolina      Etanol       Diesel     │ │
│ └───────────────────────────────────────┘ │
│ [      ◆ Como chegar        ]  [ ☆ ]      │  ← ☆ vazia / ★ cheia
```

A estrela é um botão quadrado da mesma altura do "Como chegar" (46 px),
contornado, com a estrela em âmbar quando acesa.

### No abastecimento ("Postos da região")

```
│ [ Buscar por nome, bairro ou bandeira 🔍 ]│
│ [ 📍 Minha localização ] [ Outra local. › ]│
│ [ ★ Favoritos                           ]│  ← decisão 3
│ ┌───────────────────────────────────────┐ │
│ │ (BR)  Maraponga                    ★  │ │  ← estrela em todo card
│ │       Posto Maraponga       📍 2,8 km │ │
│ ├───────────────────────────────────────┤ │
│ │ Gasolina      Etanol       Diesel     │ │
```

- Tocar no card **escolhe** o posto, como hoje. Tocar na estrela **só**
  favorita, sem escolher.
- Em "Favoritos", a lista vem do Firestore, não da Overpass, com os preços de
  `gastop` como nos outros modos. A busca por texto filtra os favoritos
  também.

### No menu da Home

```
  ★  Postos favoritos     ← decisão 4
  ⎋  Sair
  ─────────────────
  🗑  Excluir conta
```

### "Postos favoritos"

```
┌── ←  Postos favoritos ────────────────────┐
│ ┌───────────────────────────────────────┐ │
│ │ (BR)  Maraponga                    ★  │ │
│ │       Posto Maraponga       📍 2,8 km │ │
│ ├───────────────────────────────────────┤ │
│ │ Gasolina      Etanol       Diesel     │ │
│ │ R$ 6,14       R$ 4,24      —          │ │
│ └───────────────────────────────────────┘ │
│   …                                       │
└───────────────────────────────────────────┘
```

Vazia: "Nenhum posto favorito ainda. Toque na estrela de um posto no mapa ou
na lista do abastecimento."

## Estados

1. **Favoritos carregando:** o primeiro evento do listener ainda não chegou.
   Indicador, **sem** a frase de lista vazia: dizer "nenhum favorito" antes de
   saber seria a mentira do sol do `getWeather`.
2. **Nenhum favorito:** a frase acima. No abastecimento, os outros dois modos
   continuam à mão.
3. **Falha ao ler** (erro no stream): "Não foi possível carregar os
   favoritos", uma frase diferente de "nenhum".
4. **Preços:** os três estados do `StationCard`.
5. **Estrela durante a escrita:** muda na hora (o listener local responde antes
   do servidor). Se a escrita for recusada, a estrela volta e aparece um aviso.

## Decisões

Fechadas em 2026-10-22, as cinco na recomendação.

**1. Onde guardar.** *Recomendado: Firestore,* em
`iter/{uid}/favoriteStations`, com a cópia do posto. A alternativa é o
aparelho (`shared_preferences`), que dispensa regra e deploy, mas perde os
favoritos ao trocar de celular ou reinstalar, e o app guarda tudo do usuário no
Firestore. O custo da recomendação: uma regra nova, os testes dela no emulador
e o deploy das regras antes do app.

**2. Coordenadas do abastecimento escolhido em "Favoritos".** *Recomendado:
`Supply.lat/lng` nulos*, como em "Outra localização". Em casa, o GPS é a casa,
não a bomba, e o posto já carrega as próprias coordenadas. O custo: na bomba,
escolher pelo favorito não grava o ponto do GPS. Hoje nenhuma conta lê esse
campo; ele só é gravado.

**3. Onde fica o botão "Favoritos" no abastecimento.** *Recomendado: numa
segunda linha, de largura inteira,* abaixo dos dois de hoje. Três botões numa
linha só dariam ~117 pt para cada um num iPhone de 402 pt, e "Minha
localização" precisa de ~120 pt só de texto (estimativa, não medida no
aparelho), então cortaria com reticências. A alternativa é três botões com
nomes curtos ("Perto de mim", "Outro lugar", "Favoritos"), que renomeia o
que já está em uso no teste fechado.

**4. Posição no menu.** Você pediu abaixo do "Sair". *Recomendado: acima do
"Sair"*, porque o menu fica com a navegação primeiro e as ações de sessão
depois. Se preferir abaixo, ele entra entre "Sair" e a divisória, nunca depois
de "Excluir conta": a divisória existe para separar o que se desfaz do que não
se desfaz.

**5. O que a tela "Postos favoritos" faz.** *Recomendado: a lista com os
preços de hoje e a estrela para tirar.* O valor dela é ver quanto está o
combustível nos postos de sempre. Tirar a estrela **não some com o card na
hora**: ele fica com a estrela apagada até você sair da tela, e outro toque
desfaz o engano, sem diálogo de confirmação. Sem "Como chegar" nesta tela: a
ação fica no mapa, onde o posto está desenhado.

## Tech Stack

Nada novo. Firestore, `StationCard`, `StationController.pricesFor`, os
widgets de vidro e o `appMenuItem` que já existem.

## Comandos

```bash
flutter analyze
flutter test test/unit/favoriteStations_test.dart
flutter test test/widget/favoriteStationsScreen_test.dart
flutter test test/widget/stationsScreen_test.dart
flutter test test/widget/stationsMapScreen_test.dart
flutter test
cd firestore-tests && npm test         # emulador, Java 21 via run.sh
firebase deploy --only firestore:rules # o Wesley, ANTES do app
```

## Estrutura

```
lib/controller/favoriteStationController.dart  watch / add / remove
lib/Utils/favoriteStations.dart                regras puras: ordem e o "está nos favoritos"
lib/widget/favoriteStar.dart                   a estrela, igual nos três lugares
lib/screens/favoriteStationsScreen.dart        "Postos favoritos"
lib/screens/stationsMapScreen.dart             + estrela ao lado do "Como chegar"
lib/screens/stationsScreen.dart                + modo Favoritos e estrela nos cards
lib/screens/addSupply.dart                     passa o uid para "Postos da região"
lib/widget/accountMenu.dart                    + item "Postos favoritos"
lib/screens/home.dart                          abre a tela; passa o uid ao mapa
firestore.rules                                + iter/{uid}/favoriteStations
firestore-tests/…                              os casos da regra nova
```

## Estratégia de teste

- **Unitário:** ordem dos favoritos (por distância com GPS, por nome sem);
  ida e volta `toMap`/`fromMap` com o `favoritedAt`.
- **Widget, com o stream e as escritas injetados:**
  - mapa: a estrela reflete o favorito e o toque chama `add`/`remove`;
  - abastecimento: "Favoritos" lista do stream, sem chamar a Overpass;
    escolher devolve `nearMe: false`; tocar na estrela não escolhe o posto;
    carregando, vazio e falha com frases diferentes;
  - "Postos favoritos": vazio, lista com preços, e tirar a estrela mantém o
    card até sair da tela;
  - menu: o item existe e dispara a ação.
- **Regras (`firestore-tests`):** o dono cria, lê e apaga os seus; outro
  usuário não lê nem escreve; sem login, nada.
- **No aparelho:** o botão "Favoritos" cabendo, a estrela no card e no mapa.

## Fronteiras

- **Sempre:** a mesma estrela (`favoriteStar.dart`) nos três lugares; textos
  em pt-BR; testes de regra antes do deploy.
- **Perguntar antes:** qualquer campo além da cópia do posto e do
  `favoritedAt`; mudar os rótulos de "Minha localização" e "Outra
  localização".
- **Nunca:** regra com `allow read` aberta para outros usuários (favoritos
  dizem onde a pessoa costuma estar); favorito sem cópia do posto; apagar
  favorito sem o toque do dono.

## Critérios de sucesso

1. A estrela do mapa marca e desmarca, e a mudança aparece na hora na lista
   do abastecimento e em "Postos favoritos".
2. Em "Favoritos", no abastecimento, os postos aparecem sem GPS e sem
   Overpass, com preços.
3. Escolher um favorito no abastecimento grava o posto com o id do OSM, e o
   preço relatado chega em `gastop` como nos outros modos.
4. Carregando, vazio e falha têm frases diferentes.
5. As regras novas passam no emulador, e outro usuário não lê os favoritos de
   ninguém.
6. `flutter analyze` limpo e os testes verdes.

## Suposições

1. **Ordem:** por distância do GPS quando ele responde; sem GPS, pelo título do
   card (`stationTitle`).
2. **A cópia do posto é congelada.** Se o OSM renomear o posto, o favorito
   mostra o nome antigo até ser desmarcado e marcado de novo. Atualizar a cópia
   a cada leitura seria uma escrita por abertura, para um caso raro.
3. **Sem limite** de favoritos.
4. **A estrela aparece nos três modos** do abastecimento, não só em
   "Favoritos".

## Fora de escopo e dívidas

- **Favoritos no mapa com outra cor.** Seria natural destacar os favoritos
  entre os 227 pontos, mas não foi pedido.
- **Ordenar por mais usado.** Pediria contar abastecimentos por posto.
- **"Como chegar" na tela de favoritos** (decisão 5).

## Perguntas em aberto

Nenhuma. As cinco viraram as decisões.

---

# Plano de implementação

Ramo `feat/postos-favoritos`, saindo de `feat/mapa-de-postos` (a estrela do
mapa precisa da tela do mapa).

```
regra ──→ dados ──→ estrela no mapa ──→ abastecimento ──→ tela + menu ──→ docs
 (1)       (2)          (3)                 (4)              (5)          (6)
```

1. **A regra primeiro**, porque é a única parte que precisa de você fora do
   código: o app conversa com o Firestore de produção, inclusive no simulador.
   Sem a regra no ar, toda estrela dá `permission-denied`, e o teste manual das
   tarefas 3 a 5 não funcionaria.
2. **Os dados** (controller e regras puras) antes de qualquer tela, testados
   sem Firestore.
3. **A UI da menor para a maior.** O mapa ganha um botão; o abastecimento
   ganha um modo inteiro e a estrela em todo card, e o teste dele (o maior
   helper de teste da área) muda junto; a tela nova vem por último, porque
   reaproveita tudo das anteriores.

## Pontos de verificação

- Depois da 1: `npm test` verde no emulador. **Você faz o deploy das regras**
  (`firebase deploy --only firestore:rules`) antes de eu passar para a 3.
- Depois da 2: os testes unitários verdes.
- Depois da 4: `flutter test` inteiro verde (fora `widget_test.dart`).
- Depois da 6: no simulador, favoritar no mapa e ver o posto em "Favoritos"
  no abastecimento e em "Postos favoritos".

## Riscos

| risco | mitigação |
|---|---|
| Regra fora do ar no teste manual | ponto de verificação depois da 1; e a estrela recusada volta ao estado anterior, com aviso |
| Mudar o construtor de `StationsScreen` quebra os testes dela | um helper `_open` só, ajustado uma vez, como hoje |
| `stationsScreen.dart` (574 linhas) ficar difícil de ler com o terceiro modo | um `enum` para o modo no lugar do `Place?` que hoje faz as vezes de dois |
| Três telas com listener no mesmo lugar | cada tela abre o seu em `initState`; poucos documentos, leitura barata |

---

# Tarefas

- [x] **1. Regra e testes da regra** *(2026-10-22: 4 casos novos, 124 no
  total, todos verdes no emulador. Um deles fecha os favoritos também para o
  admin: moderar post não é saber onde a pessoa abastece)*
  - Aceite: `iter/{uid}/favoriteStations/{stationId}` com leitura e escrita só
    do dono, como `vehicles`; bloco novo em `rules.test.mjs`: o dono cria, lê,
    lista e apaga; outro usuário não lê, não lista e não escreve; sem login,
    nada.
  - Verificar: `cd firestore-tests && npm test`.
  - Arquivos: `firestore.rules`, `firestore-tests/rules.test.mjs`.

- [x] **2. Dados: controller e regras puras** *(2026-10-22: 10 testes. O
  favorito tem tipo próprio, `FavoriteEntry`, com distância opcional: o
  `NearbyStation` da Overpass sempre tem distância, e o favorito existe sem
  GPS)*
  - Aceite: `FavoriteStationController` com `watch`, `add` e `remove`, no
    padrão do `VehicleController`; `Utils/favoriteStations.dart` com a ordem
    (distância com GPS, título sem).
  - Verificar: `flutter test test/unit/favoriteStations_test.dart`.
  - Arquivos: `lib/controller/favoriteStationController.dart`,
    `lib/Utils/favoriteStations.dart`, `test/unit/favoriteStations_test.dart`.

- [x] **3. A estrela e o mapa** *(2026-10-22: 6 testes novos, 24 no mapa.
  Um detalhe que a spec não previa: antes do listener responder, a estrela
  fica **desativada**, e não apagada — um toque ali gravaria por cima de um
  favorito que só não tinha chegado. O estado ligado/desligado vai pelo
  `isSelected` do `IconButton`, que é o que o leitor de tela anuncia)*
  - Aceite: `FavoriteStar` (vazia/cheia, âmbar, tooltip); no mapa, ao lado do
    "Como chegar", refletindo o favorito e alternando; o mapa recebe o `uid`
    da Home.
  - Verificar: `flutter test test/widget/stationsMapScreen_test.dart`.
  - Arquivos: `lib/widget/favoriteStar.dart`,
    `lib/screens/stationsMapScreen.dart`,
    `test/widget/stationsMapScreen_test.dart`, `lib/screens/home.dart`.

- [x] **4. Abastecimento: o modo Favoritos e a estrela nos cards**
  *(2026-10-22: 10 testes novos, 38 na lista; suíte inteira com 1.621
  passando. Três coisas que a spec não previa: (a) desmarcar dentro de
  "Favoritos" também mantém o card até sair do modo, a mesma regra da
  decisão 5; (b) o filtro de texto virou `filterByStation`, uma regra só para
  as duas listas; (c) o `watch` devolve a falha imediata do Firestore como
  erro do stream, e é isso que mantém de pé o teste do abastecimento que abre
  a lista de verdade sem Firebase)*
  - Aceite: botão "Favoritos" em segunda linha; a lista do stream, sem
    Overpass, com preços e filtro de texto; escolher devolve `nearMe: false`;
    a estrela em todo card, sem escolher o posto; carregando, vazio e falha
    com frases diferentes.
  - Verificar: `flutter test test/widget/stationsScreen_test.dart
    test/widget/addSupply_test.dart`; `flutter test` inteiro.
  - Arquivos: `lib/screens/stationsScreen.dart`, `lib/screens/addSupply.dart`,
    `test/widget/stationsScreen_test.dart`.

- [x] **5. "Postos favoritos" e o menu** *(2026-10-22: 8 testes da tela e 1
  novo do menu; suíte inteira com 1.630 passando. Desvio da suposição 1:
  nesta tela a ordem é **sempre pelo título**, e a distância aparece no card
  quando o GPS responde. O GPS chega depois da lista, e reordenar nessa hora
  faria os cards pularem sob o dedo; aqui a lista é de consulta de preços, e
  "qual está perto" é pergunta do mapa. O aviso de escrita recusada virou
  `saveFavorite`, uma função só para as três telas)*
  - Aceite: a tela com os preços e a estrela, o card desmarcado ficando até
    sair; vazio, carregando e falha; "Postos favoritos" acima de "Sair" no
    menu, abrindo a tela.
  - Verificar: `flutter test test/widget/favoriteStationsScreen_test.dart` e o
    teste do menu.
  - Arquivos: `lib/screens/favoriteStationsScreen.dart`,
    `test/widget/favoriteStationsScreen_test.dart`,
    `lib/widget/accountMenu.dart`, `lib/screens/home.dart`.

- [x] **6. Documentação e conferência** *(2026-10-22: regra publicada com
  `--project iter-mn` — o repositório não tem `.firebaserc`. Conferido pelo
  Wesley no simulador: a estrela do mapa acende, o posto aparece em "Postos
  favoritos" e no modo Favoritos do abastecimento)*
  - Aceite: seção curta no `CLAUDE.md` (cópia do posto, regra antes do app,
    `nearMe: false`); status desta spec.
  - Verificar: `df` antes do build; simulador ligado; o caminho completo:
    favoritar no mapa → ver nos dois lugares → desfavoritar.
  - Arquivos: `CLAUDE.md`, `docs/specs/postos-favoritos.md`.
