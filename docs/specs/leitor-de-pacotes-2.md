# Spec: Leitor de pacotes 2 — o CEP no lugar do endereço, o código de cima no lugar do QR, e a tela nova

Status: **em implementação na branch `feat/leitor-2`** · feitas até a 24, com 17c, 19b, 19c, 21 e 21b (Itaitinga); a tabela está no app e no site; o checkpoint C rodou em parte no iPhone, e o que faltou vai com a 25; próximo: a 25 (carga real, iPhone e S21) e o resto da 26 (documentação)
· Escrita em 2026-11-18 · Continua `docs/specs/leitor-de-pacotes.md`, que segue
valendo em tudo que esta não muda.

## Objetivo

Etiqueta térmica desbota. Quando a linha do endereço some, o leitor de hoje
perde o bairro **e** a parada de uma vez. Quando o QR não decodifica, o pacote
nem entra na contagem, e nada avisa. O pedido foi tornar a leitura mais precisa
nessas etiquetas, tentando a chave da DANFE (o código de barras de baixo), e
aproveitar para modernizar a tela.

Usuário: o mesmo de antes, no CD, com o celular numa mão e o pacote na outra,
muitas vezes sem sinal.

Sucesso:

- Numa carga com etiquetas gastas, menos pacotes saem "sem bairro" do que hoje.
- Nenhum bairro errado entra sem marca.
- Todo pacote cujo QR não decodifica é contado mesmo assim.
- Nada do destinatário sai do aparelho.

## A chave da DANFE resolve? — não, e por quê

Pesquisado em 2026-11-18. Dois revisores independentes tentaram derrubar cada
conclusão abaixo e não conseguiram.

**A chave não carrega nada do destinatário.** As duas chaves das fotos,
decodificadas e com o dígito verificador conferido:

| campo | etiqueta 1 | etiqueta 2 |
|---|---|---|
| UF autorizadora | 35 (São Paulo) | 35 (São Paulo) |
| mês | 11/2026 | 11/2026 |
| emitente | CNPJ do **vendedor** | CNPJ do **vendedor** |
| modelo | 55 (NF-e) | 55 (NF-e) |
| série · número | os da nota | os da nota |

O número é o mesmo "NF:" impresso na etiqueta. A chave não traz nome, CEP,
bairro, letra nem número de volumes. Tudo isso só existe dentro da nota, e
para lê-la é preciso consultá-la.

**Consultar a nota não é aberto para o entregador.**

- O Ajuste SINIEF 07/05, cl. 15ª, §§5–6, restringe a consulta completa a quem
  é parte da nota (emitente, destinatário, transportador), com certificado
  digital ou login identificado.
- O §7 abre a consulta quando o destinatário é pessoa física, mas o §8 diz que
  essa exceção "não se aplica ao Estado de São Paulo", e todas as chaves vistas
  são de SP.
- A consulta resumida tem hCaptcha, "para evitar consultas por programas
  automáticos", e mascara o destinatário.
- Os webservices da SEFAZ também não servem. `NfeConsultaProtocolo4` devolve só
  a situação da nota. `NFeDistribuicaoDFe` só entrega o XML a quem é parte dela.

**O `api-cupom` não se aplica.** Ele lê a NFC-e (modelo 65) do Ceará, cuja
consulta é pública por desenho, para o consumidor conferir a compra. A NF-e 55
de SP é outra regra. A DANFE Simplificado – Etiqueta (NT 2020.004) não tem QR
nem URL de consulta.

**A única via técnica é paga, e quem paga vira dono do problema.**

- O SERPRO vende a "Consulta NF-e" com o endereço do destinatário: R$ 0,03 a
  R$ 0,63 por consulta, ou R$ 1,30 em revendedores.
- Para usá-la, o app passaria a tratar CPF, telefone e endereço de terceiros
  sem base legal: o destinatário nunca consentiu, e "para uma função futura"
  não é finalidade específica (LGPD, arts. 6º I e III, 7º, 10 §1).
- Precisaria de sinal no CD, e o CD não garante sinal.

**R/C/A não existe na NF-e.** Nenhuma das tags do leiaute 4.00 classifica o
endereço como residencial, comercial ou agência; isso é atributo logístico do
Mercado Livre. Num pacote **A**, o endereço da nota é o da casa do comprador,
não o da agência.

**E a chave é o código menos legível da etiqueta.** No enquadramento de hoje
ela fica com ~1,6 px por módulo, abaixo dos 2 px que o ML Kit pede. Foi o
primeiro código a falhar nas variações desbotadas (10 de 20).

Por isso a chave está nos **Nunca** (ver [Boundaries](#boundaries)): o leitor
não consulta a nota, não guarda a chave e a ignora em silêncio quando a câmera
a vê.

## O que resiste ao desbotamento — medido

As duas fotos novas foram passadas pelo Vision da Apple no Mac, cada uma em 20
variações: tinta a 60/40/30/20/15% de contraste, com e sem desfoque de 0,8 px.
Desbotar por igual não é o mesmo que o envelhecimento térmico real, que é
irregular, e as fotos já vinham comprimidas. O resultado vale como ordem de
grandeza, não como taxa de acerto.

| o que | lido em | por quê |
|---|---|---|
| código de barras **de cima** | **20/20** | barras largas (~2,3 px/módulo); 1D nunca devolve valor errado, ou lê inteiro ou não lê |
| **CEP** (texto em negrito) | **19/20** | só dígitos, fonte grossa |
| âncora "Endereço:" | 18/20 | — |
| QR | 16/20 | as 4 falhas na foto do saco amassado |
| letra R/C/A no quadro inteiro | 13/20 | a tarja de ~12 px; a segunda olhada existe por isso |
| chave da DANFE | 10/20 | falhou em todas as variações com desfoque |

Achados que viram regra nesta spec:

1. **O código de cima é o `id` do QR.** Nas duas fotos, o número do código de
   cima (11 dígitos) é o mesmo `id` do JSON do QR. A deduplicação sai de
   graça, no mesmo espaço de nomes.
2. **O CEP dá o bairro impresso.** O CEP de cada foto deu exatamente o bairro
   impresso (Rodolfo Teófilo e Henrique Jorge) em ViaCEP, BrasilAPI, OpenCEP,
   AwesomeAPI e no CNEFE do IBGE. A etiqueta imprime o nome dos Correios para
   aquele CEP.
3. **A faixa do CEP dá a cidade, sem consulta nenhuma:** Fortaleza
   60000–61599, Caucaia 61600–61699, Maracanaú 61900–61939. Hoje um "Centro"
   de Caucaia vira o Centro de Fortaleza.
4. **Hoje o CEP só é lido se a âncora for achada.** `readLabel` faz
   `stopKey: address == null ? null : …`. Perder a linha do endereço perde
   também o CEP, que estava legível.

## O que muda

### 1. O bairro passa a vir também do CEP — sem rede

**Ler o CEP sem depender da âncora.**

- O CEP vem da linha rotulada "CEP", com a mesma tolerância de hoje ("CEF."
  passa).
- O CEP do remetente não tem rótulo e continua de fora.
- Com um só CEP rotulado na etiqueta, é ele.
- Com mais de um, vale o que está abaixo da âncora. Sem âncora, nenhum: o CEP
  nunca é chutado.
- Isso também começa a cobrir o segundo leiaute (as etiquetas C, com o CEP à
  direita do QR), sem precisar da foto dele.

**A cidade vem da faixa do CEP.** O casamento do bairro, venha do OCR ou da
tabela, passa a ser **restrito à lista daquela cidade**. Isso corrige sozinho:

- o Centro, a Boa Vista e o Siqueira de Maracanaú, que hoje caem nos de
  Fortaleza;
- o Parque Santa Maria de Fortaleza, que hoje cai no de Maracanaú.

**CEP → bairro por uma tabela dentro do app.**

- A tabela é um asset com os CEPs das três cidades: ~20 a 27 mil CEPs, com
  cidade, bairro dos Correios e logradouro.
- Tamanho: ~1,5–1,8 MB em texto, ~300 KB comprimido no pacote do app.
- É carregada num isolate quando a tela abre.
- A consulta é local: nada sai do aparelho e funciona sem sinal.
- Fonte e data do download são a decisão **D2**, e ficam registradas no cabeçalho do
  asset.

**Nome que vem da tabela casa exato, nunca aproximado.**

- O casamento é feito depois de `normalizeKey`, tirando o qualificador entre
  parênteses que os Correios penduram ("Toco (Jurema)" → "Toco") e passando
  por uma tabela explícita de apelidos:

| Correios | lista |
|---|---|
| Ellery | Vila Ellery |
| Sapiranga-Coité | Sapiranga |

"Boa Vista-Castelão" vira apelido de Boa Vista (decidido no plano). O
Castelão em que você esbarrou é o mesmo lugar.

- O casamento aproximado existe para absorver erro de OCR. Num texto limpo,
  ele só fabrica falso positivo: transformou "Catuana", distrito de Caucaia, em
  "Capuan".

**O risco novo, e a regra que o contém.** O nome lido falha para `null`. O CEP
falha **para o lado que engana**: CEP não tem dígito verificador, e um dígito
lido errado costuma ser outro CEP válido, de outro bairro, sem aviso nenhum.

- O CEP de Henrique Jorge da foto, com um 5 lido como 6, é um CEP de
  **Pici**.
- O de Rodolfo Teófilo, com um 4 lido como 1, é um CEP de **Tauape**.

Na amostra, 14% dos CEPs têm um vizinho de um dígito confundível em outro
bairro. Por isso o CEP sozinho nunca vence o nome lido:

| bairro lido no texto | bairro pelo CEP | resultado | na revisão |
|---|---|---|---|
| X | X | X | confirmado |
| X | — (CEP ilegível ou fora da tabela) | X | como hoje |
| — | Y, e a rua do CEP aparece no texto lido | Y | confirmado pela rua |
| — | Y, sem rua para conferir | Y **marcado** (D3) | "pelo CEP, sem confirmação" |
| X | Y ≠ X | **nenhum automático** | "conflito: X ou Y?" |

"A rua aparece no texto lido" quer dizer que uma palavra de 4 letras ou mais do
logradouro da tabela, tirando Rua, Avenida, Travessa e afins, está entre as
linhas do OCR. Um CEP lido errado aponta para outra rua, e a palavra não bate.
A conferência é local, contra a mesma tabela.

**Paradas.** A chave de parada continua CEP + número. Nos distritos de Caucaia
(61677–61699), um CEP cobre o distrito inteiro e o logradouro vem vazio. Ali o
pacote vira parada própria, porque juntar ruas diferentes que tenham o mesmo
número contaria **menos** paradas, o lado contrário ao que a spec original
escolheu.

### 2. O código de cima conta o pacote quando o QR não lê

**Formatos.** `formats: [qrCode, code128]`, e nada além disso. Codabar, ITF e
Code 39 não têm verificador obrigatório e abririam a porta a leitura falsa.

**Identidade.** A identidade sai de uma função pura, `identityFrom(barcodes)`,
em `packageLabel.dart`:

- O QR vence sempre.
- Sem QR, um Code 128 de 6 a 20 dígitos é o `id`.
- QR e código 1D com `id`s diferentes na mesma captura são duas etiquetas no
  quadro. Vale só o QR.
- Qualquer outro código 1D, a chave da DANFE inclusive, é ignorado **em
  silêncio**. "Esse código não é uma etiqueta do Mercado Livre" continua só
  para QR. Do contrário, a mensagem piscaria em toda etiqueta, porque a chave
  vem na mesma captura.

**Etiqueta vizinha.** Um `id` que veio só do código 1D só conta se os cantos
dele estiverem dentro da mira. No CD os pacotes ficam empilhados, e o código
de cima lê de longe.

**Letra.** Os cantos de um código 1D **nunca** vão para `letterWindow` nem
para `_lookAtStripe`. No leiaute 1, logo abaixo do código de cima ficam as
caixas pretas ("67 FSP02"), e a janela da letra leria letra onde não há. Um
pacote contado pelo código 1D entra com **?** e os botões R/C/A; o bairro e a
parada saem do texto, como de qualquer outro.

### 3. A tela nova

Cada mudança responde a um problema visto no código de hoje:

| hoje | depois |
|---|---|
| entre ver o QR e mostrar o resultado (até ~2,5 s na primeira leitura) nada muda na tela | o cartão mostra na hora "…12345 · lendo" e completa quando o OCR volta |
| insets fixos medidos num iPhone (100/210 pt); o cartão com R/C/A cobre a mira; fonte grande quebra | a mira é calculada pelo espaço que o cartão e o painel **de fato** ocupam |
| lanterna no canto da AppBar, longe do polegar | lanterna no painel de baixo, ao lado do Finalizar |
| câmera negada mostra o erro do plugin, em inglês | tela própria em pt-BR, com "Abrir ajustes" |
| botões R/C/A dentro do cartão do topo | botões grandes no painel de baixo, na zona do polegar |
| cores Material espalhadas pelo código, AppBar padrão | os componentes de vidro do app (`GlassSurface` no cartão e no painel, `GlassCircleButton` no voltar) e cores em um lugar só |
| chip "Bairros" abre a mesma lista do total | chip **"A conferir N"**: sem bairro + conflitos + pelo CEP sem confirmação + "?", abrindo a lista já filtrada |
| lista: remover só deslizando, sem desfazer; chips sem números; não dá para procurar a caixa | "Desfazer" depois de remover; contagem em cada chip; busca pelos últimos dígitos; tocar na linha corrige letra **e** bairro (num conflito, os dois candidatos viram botões) |
| revisão: R/C/A numa linha de texto | R, C e A como os três números grandes do topo, porque são os que ele digita no app do Mercado Livre |

```
┌──────────────────────────────────┐
│ ┌──────────────────────────────┐ │
│ │ R  Rodolfo Teófilo   …12345  │ │  ← cartão: letra, bairro, final do envio
│ │    pelo CEP · confirmado     │ │     origem do bairro numa linha só
│ └──────────────────────────────┘ │
│         ┌──────────────┐         │
│         │              │         │  ← mira com o tamanho que sobra
│         │              │         │
│         └──────────────┘         │
│ ┌──────────────────────────────┐ │
│ │ 87 pacotes · 74 paradas      │ │
│ │ [R 70] [C 12] [▌A 5▐] [? 2]  │ │  ← ênfase de hoje (cor e preenchimento)
│ │ ⚠ A conferir 6               │ │  ← abre a lista filtrada
│ │ [🔦]           [ Finalizar ] │ │  ← polegar
│ └──────────────────────────────┘ │
└──────────────────────────────────┘
```

Sem letra, o painel troca a linha "A conferir" por `[ R ] [ C ] [ A ]`
grandes, por cima do resto e não por cima da mira.

Ficam como estão: o vidro desfocado fora da mira, o ✓/✗, a vibração (mais
forte no A), "Já lido", "Contar de novo", Desfazer depois de salvar e o
descarte com confirmação.

## O endereço "para o futuro" — D4

O pedido inclui guardar o endereço para uma função que ainda vai existir. Hoje
a spec original diz **Nunca: gravar imagem, nome, endereço, CEP ou
complemento**, e o CLAUDE.md, que "the recipient's data never leaves the
device". Mudar isso é decisão de produto, não detalhe de código, e esta spec
**não grava nada além dos cinco campos de hoje** até D4 ser decidida.

O que pesa:

- **Finalidade antes do dado.** A LGPD pede que a finalidade seja específica,
  e é a função futura que diz **o que** guardar:
  - mapa das paradas: talvez só o ponto do CEP;
  - histórico por endereço: CEP + número;
  - nenhum dos dois precisa de nome ou complemento.
  Guardar tudo agora e decidir depois é exatamente o que o art. 6º proíbe.
- **Adiar custa pouco.** Com esta spec, o leitor já terá na memória o CEP, a
  rua (pela tabela) e o número de cada pacote. Gravar passa a ser uma mudança
  pequena, numa spec própria que diga onde fica, quem lê, por quanto tempo e
  como apaga (`excluirConta`, política em `/privacidade` e o formulário de
  segurança de dados da Play).
- O que se perde adiando é só o histórico das cargas lidas até lá.

## Decidido

Respostas do Wesley em 2026-11-18, por número:

- **D1 — descartar a chave.**
- **D2 — CEP Aberto.** O cadastro é dele e ainda não foi feito. Sem o
  arquivo, as tarefas que não dependem da tabela andam: código de cima, CEP
  sem âncora, cidade pela faixa e tela nova. O bairro pelo CEP espera.
- **D3 — contar com marca.**
- **D4 — não gravar o endereço nesta entrega.** A função futura foi nomeada:
  roteirização e navegação dentro do app, no estilo do Circuit — ordenar as
  paradas e levar de uma à outra. A referência dele é o Spoke (o antigo
  Circuit, `com.underwood.route_optimiser` na Play). Na tela de exemplo
  aparecem:
  - as paradas numeradas no mapa, na ordem da rota;
  - "Desenhar o grupo seguinte", que circula no mapa as paradas a fazer
    primeiro;
  - "Reotimizar rota";
  - "Desfazer".

  A unidade ali é a **parada**, não o pacote, o mesmo agrupamento que o
  leitor já faz com CEP + número. Ela precisa de mais que o CEP: rua e número
  geocodificados em coordenadas. A spec dela decide se o endereço do dia
  precisa sobreviver ao dia, já que roteirizar uma carga não exige guardar
  histórico. Decide também quem geocodifica: mandar endereço de terceiro a um
  serviço externo é a mesma pergunta de privacidade desta spec, um passo
  adiante. O que esta entrega deixa pronto é a entrada: CEP, rua (pela
  tabela) e número de cada pacote, na memória da sessão.
- **D5 — acrescentar só os bairros que faltam.** A regra:
  - entra todo nome que a tabela devolve para a região, que falta na lista e
    que não é variação de grafia (variação vai para a tabela de apelidos);
  - nada é renomeado nem removido;
  - "Jurema" não precisa mudar: com o casamento restrito à cidade, um CEP de
    Caucaia nunca chega à lista de Fortaleza;
  - "Jereissati", sem I/II, não entra — continua caindo no OCR, que lê o
    numeral da etiqueta;
  - a lista final aparece no diff da tarefa, nome por nome.
- **D6 — a tela inteira da seção 3.**

A discussão que levou a cada resposta segue abaixo, como registro.

**D1 — A chave da DANFE.** Recomendação: **descartar**, pelo que está na
seção acima. Não traz R/C/A nem contagem. O endereço só sai por consulta paga
de dado de terceiro, sem base legal e com sinal, e a chave ainda é o código
que pior se lê. O que ela tem de útil, uma identidade de reserva, o código de
cima faz melhor e no mesmo espaço de nomes do QR.

**D2 — De onde vem a tabela de CEPs.** Três caminhos:

- **(a) CEP Aberto.**
  - Licença aberta (ODbL): exige crédito no app, e a tabela derivada fica sob
    a mesma licença.
  - Cobertura nacional de ~70% da do ViaCEP; a do Ceará não foi medida.
  - O download por estado pede um cadastro **seu**.
- **(b) OpenCEP, retrato de 07/2024.**
  - Cobertura melhor, mas os dados são dos Correios, cuja licença é paga e não
    permite redistribuir: área cinzenta para um app com anúncio em produção.
  - Desatualizado: ~15% dos CEPs de Maracanaú mudaram de bairro desde então
    (Jereissati, Pajuçara Park, Santo Sátiro…).
- **(c) Consulta online ao ViaCEP, com cache no aparelho.**
  - É o mais atual, mas não funciona sem sinal no CD.
  - Manda cada CEP para fora, e um CEP terminado em 9xx é um prédio ou uma
    empresa ("Edifício Residencial Vila Portinari").
  - O ViaCEP não publica termos de uso.

Construir a tabela consultando ViaCEP ou BrasilAPI em massa está fora de
cogitação: os dois proíbem. A amostra de 6.130 CEPs coletada nesta pesquisa
serve só como **régua** para medir (a) e (b); não vai para o app nem para o
repositório.

Recomendação: **(a)**. Primeiro você se cadastra, eu meço a cobertura do Ceará
contra a amostra. Se ficar abaixo de ~80% dos CEPs da região, volto com os
números antes de decidir. Um CEP fora da tabela não erra, só cai no OCR de
hoje.

**D3 — Bairro só pelo CEP, sem a rua para confirmar.**

- **Contar com marca:** entra em `pacotesPorBairro`, e a revisão mostra "6
  pelo CEP sem confirmação", com toque para conferir.
- **Deixar sem bairro até confirmar:** mais seguro, mas obriga a um toque por
  pacote justamente na carga mais desbotada.

Estimativa grosseira de erro: um CEP lido errado (raro: 19/20 no teste) que
ainda cai num CEP válido de outro bairro (~2–8% desses) dá bem menos de 1% de
bairro errado. Recomendação: **contar com marca**. Conflito entre o nome lido
e o CEP **nunca** é resolvido sozinho, em nenhuma das duas opções.

**D4 — Gravar o endereço.** Recomendação: **não gravar nesta entrega**. Me
diga qual é a função futura, e ela ganha uma spec que decide o mínimo a
guardar. Ver a seção acima.

**D5 — A lista de bairros.** Ela é o teto do ganho. Com a lista de hoje,
mesmo com o CEP certo, ficam sem bairro ~13% dos CEPs de Fortaleza e 18–22%
dos de Caucaia e Maracanaú:

- Faltam 16 bairros oficiais de Fortaleza que os Correios usam: Álvaro Weyne,
  Lagoa Redonda, Jóquei Clube, Monte Castelo, José Bonifácio, Ancuri…
- Faltam os maiores de Caucaia: Carrapicho, Padre Julio Maria, Urucutuba…
- "Jurema" está na lista de Fortaleza, mas para os Correios é um qualificador
  de Caucaia.
- Os Correios escrevem "Jereissati", sem I/II.

Combinamos que a lista teria spec própria. Recomendação: **trazer para esta
entrega só o mínimo que o CEP expõe**: os bairros oficiais faltantes, a tabela
de apelidos, "Jurema" e "Jereissati". A troca completa pelos 121 oficiais fica
na spec da lista. Nome novo é barra nova nos gráficos, então cada nome entra
de propósito.

**D6 — Escopo da tela.** Recomendação: **tudo da tabela da seção 3**. Ficam de
fora:

- som de leitura (o CD é barulhento e a vibração já existe);
- guardar a sessão contra o sistema matar o app;
- comparar com o total esperado do Mercado Livre.

Os três estão em [Fora de escopo](#fora-de-escopo).

## Antes de começar

- ~~D1–D6 respondidas.~~ Feito em 2026-11-18.
- **D2:** o Wesley cria a conta no CEP Aberto e baixa o arquivo do Ceará. Só
  as tarefas da tabela esperam por isso.
- **Duas fotos ou recortes de etiqueta com bairro de Caucaia e de Maracanaú.**
  Os testes de cidade usam linhas inventadas a partir delas.

## Commands

```bash
flutter pub get
flutter analyze
flutter test test/unit/packageLabel_test.dart
flutter test test/unit/cepTable_test.dart
flutter test test/unit/packageSession_test.dart
flutter test test/widget/                    # cartão, painel, lista, revisão
mkdir -p assets/data && dart run tool/cepTable.dart --cidades <cities.csv> --baixado-em AAAA-MM-DD -o assets/data/ceps_rmf.tsv <partes…>
```

O comando que gerou o asset de hoje, com `R` sendo a pasta da régua, fora do repositório:

```bash
R=~/Documents/iter-regua-cep
dart run tool/cepTable.dart --cidades $R/cidades/cities.csv --baixado-em 2026-11-19 \
  -o assets/data/ceps_rmf.tsv $R/cepaberto-ce-2026-11-19/ce.cepaberto_parte_{1,2,3,4,5}.csv
cp assets/data/ceps_rmf.tsv site/dados/ceps_rmf.tsv
```

Rodado de novo em 2026-12-14, a saída foi idêntica byte a byte a `assets/data/ceps_rmf.tsv` e a `site/dados/ceps_rmf.tsv` (`cmp`). É essa igualdade que substitui o grep de privacidade nos dois arquivos (tarefa 24). Sempre `-o`, nunca `>`: no Dart 3.11, `dart run` escreve "Running build hooks..." no stdout antes do `main`, e o redirecionamento poria essa linha na frente do cabeçalho (o comentário do topo de `tool/cepTable.dart`).

`test/widget_test.dart` continua falhando: é o modelo do contador, conhecido.

## Estrutura

```
lib/Utils/packageLabel.dart     + identityFrom, CEP sem âncora, decideBairro
lib/Utils/cepTable.dart         novo: parse do asset, cityOfCep, bairroFromCorreios
lib/Utils/bairros.dart          apelidos Correios→lista, ajustes de D5
lib/Utils/packageSession.dart   origem do bairro por pacote, contagem "a conferir"
lib/screens/packageReader.dart  code128, estado "lendo", layout medido, erro da câmera
lib/widget/packageCounterBar.dart  "A conferir", lanterna, R/C/A grandes
lib/widget/packageList.dart     busca, desfazer, corrigir bairro
lib/widget/packageReview.dart   R/C/A no topo, grupos a conferir
assets/data/ceps_rmf.tsv        novo: CEP, cidade, bairro dos Correios, logradouro
tool/cepTable.dart              novo: gera o asset a partir da fonte de D2
```

O asset é texto ordenado, uma linha por CEP:

```
# Contém informações do CEP Aberto (cepaberto.com), sob a licença ODbL. Texto da licença: https://opendatacommons.org/licenses/odbl/1-0/
# Banco derivado, também sob a ODbL: os CEPs de Fortaleza, Caucaia, Maracanaú e Itaitinga do download do Ceará no CEP Aberto, baixado em 2026-11-19.
# Faixas: Fortaleza 60000000–61599999, Caucaia 61600000–61699999, Maracanaú 61900000–61939999, Itaitinga 61880000–61889999.
# Colunas, separadas por tab: CEP, cidade, bairro dos Correios (vazio quando o CEP não tem) e logradouro (vazio quando o CEP cobre a localidade inteira).
60999999	Fortaleza	Bairro Exemplo	Rua Exemplo
```

O cabeçalho é o real, escrito pela ferramenta (`tool/cepTable.dart`). A linha de dados é um exemplo.

Texto, e não binário: um diff mostra o que mudou entre dois downloads, e o pacote
do app já comprime os assets.

## Code style

O mesmo de `packageLabel.dart`: função pura, sem tipo de câmera nem de rede na
assinatura, e o porquê no comentário, em pt-BR.

```dart
/// De onde veio o bairro. A revisão conta cada origem separada, porque "lido
/// na etiqueta" e "deduzido do CEP" não erram do mesmo jeito.
enum BairroSource { label, both, cepStreet, cepOnly, conflict }

/// O nome lido falha para `null`; o CEP falha para o lado que engana — um
/// dígito errado é outro CEP válido, de outro bairro, sem aviso. Por isso o
/// CEP sozinho nunca vence o nome lido, e sem a rua para conferir entra
/// marcado.
BairroDecision decideBairro({
  required String? fromLabel,
  required CepEntry? fromCep,
  required List<OcrLine> lines,
}) {
  final byCep = fromCep?.bairro;
  if (fromLabel != null && byCep != null) {
    return fromLabel == byCep
        ? BairroDecision(fromLabel, BairroSource.both)
        : BairroDecision.conflict(fromLabel, byCep);
  }
  if (fromLabel != null) return BairroDecision(fromLabel, BairroSource.label);
  if (byCep == null) return const BairroDecision.none();
  return streetSeen(fromCep!.street, lines)
      ? BairroDecision(byCep, BairroSource.cepStreet)
      : BairroDecision(byCep, BairroSource.cepOnly);
}
```

## Testes

**Fixtures.**

- As linhas OCR das duas fotos novas entram como fixture **anonimizadas**:
  nome, rua e número trocados por fictícios, mantendo posição e tamanho.
- Os fixtures de hoje têm nomes, ruas e números reais de destinatários. Fica
  registrado como dívida; esta spec não os reescreve.

**Unidade** (`packageLabel_test`, `cepTable_test`, `packageSession_test`):

- CEP sem âncora:
  - fixtures foto1/foto2 com as linhas do endereço removidas e a do CEP
    mantida → o CEP é lido;
  - dois CEPs rotulados sem âncora → nenhum.
- `cityOfCep` nas bordas das três faixas e fora delas.
- `bairroFromCorreios`: exato, parêntese removido, apelido, cidade restrita
  ("Centro" em 616xxxxx → "Centro - Caucaia"), um nome quase igual a um da lista → `null`
  (o aproximado nunca).
- `decideBairro`: as cinco linhas da tabela da seção 1, uma por teste,
  incluindo uma linha de tabela de teste em que um dígito trocado aponta
  para outro bairro, contra o nome lido → conflito.
- Paradas: um CEP de distrito de Caucaia vira parada própria.
- `identityFrom`:
  - só QR;
  - QR e código de cima com o mesmo `id` → um pacote;
  - só o código de cima, dentro da mira → conta, com "?";
  - só o código de cima, fora da mira → não conta;
  - chave de 44 dígitos → ignorada, sem `_rejected`;
  - QR e 1D divergentes → vale o QR;
  - os cantos do 1D nunca chegam à janela da letra.
- O asset:
  - o arquivo existe;
  - o parse funciona;
  - todo bairro dos Correios no asset casa com a lista ou está na lista de
    "conhecidos sem bairro". Assim, mexer na lista ou trocar o download aparece no
    teste.

**Widget.** O teste olha a causa, nunca a largura do texto: a fonte de teste
é quadrada.

- O cartão mostra "lendo" quando a leitura está em voo.
- A mira encolhe quando o painel cresce: `textScaler` grande, e a mira não
  passa por baixo do painel.
- A lanterna está no painel de baixo.
- "A conferir" conta as quatro origens.
- A tela de erro da câmera está em pt-BR.
- Lista: a busca filtra pelos últimos dígitos, e "Desfazer" devolve o pacote
  removido.
- Revisão: R, C e A no topo, e os grupos a conferir abrem a lista filtrada.

**Aparelho.** O código 1D e a tabela nunca rodaram num Android; a medição é no
iPhone e no S21.

## Boundaries

- **Sempre:**
  - o bairro gravado está em `bairrosDaRegiao`;
  - bairro que veio só do CEP é marcado;
  - conflito nunca é resolvido sozinho;
  - a consulta de CEP é local;
  - a fonte e a data do download estão no cabeçalho do asset;
  - fixtures novos são anonimizados;
  - o `update` continua com os mesmos cinco campos, montados por
    `packageFields`;
  - `flutter analyze` e `flutter test` antes de cada commit.
- **Perguntar antes:**
  - qualquer campo gravado além dos cinco (D4);
  - trocar a fonte da tabela;
  - qualquer consulta online;
  - qualquer formato de código além de QR e Code 128;
  - qualquer dependência nova (nenhuma é esperada);
  - nome novo na lista além do combinado em D5.
- **Nunca:**
  - consultar NF-e ou DANFE pela chave, nem guardar a chave;
  - mandar quadro, CEP ou endereço para fora do aparelho;
  - gravar nome, rua, número, complemento ou CEP;
  - montar a tabela consultando ViaCEP ou BrasilAPI em massa;
  - embarcar a amostra desta pesquisa;
  - casamento aproximado em nome vindo da tabela;
  - passar cantos de código 1D para a lógica da letra;
  - chutar a letra;
  - logar texto de OCR.

## Critérios de sucesso

1. Com as linhas do endereço apagadas e a do CEP intacta, os fixtures foto1,
   foto2 e as duas fotos novas saem com o bairro certo. Teste de unidade, com
   uma tabela de teste.
2. "Centro" com CEP de Caucaia grava "Centro - Caucaia". Com CEP de Maracanaú,
   grava "Centro - Maracanaú".
3. Nome lido e CEP discordando nunca gravam um bairro sem o toque do
   entregador.
4. Uma captura só com o código de cima, dentro da mira, conta um pacote. A
   chave nunca dispara "não é uma etiqueta".
5. `packageFields` e o teste dele não mudam. Nada novo é gravado.
6. O leitor não importa `http` nem faz chamada de rede (D2 = a ou b).
7. Carga real, iPhone e S21, com pelo menos 30 etiquetas incluindo gastas:
   - "sem bairro" cai em relação à leitura das mesmas etiquetas na versão
     atual;
   - na conferência manual, **nenhum** bairro aceito sem marca está errado;
   - nenhum pacote deixa de ser contado por QR ilegível.

## Desvios decididos durante a implementação

O que o texto acima diz e o código não faz, reunido em 2026-12-14 (tarefa 26).
Cada um já tinha sido decidido na tarefa citada; esta seção só junta, para
quem ler a spec de cima para baixo não sair com a regra velha.

- **`BairroSource.manual`.** Code style lista cinco origens. Existe uma sexta,
  gravada só por `PackageSession.setBairro`, quando o entregador corrige o
  bairro. Tarefa 6.
- **`cidadeNaoBate`, a quinta razão de "A conferir".** A seção 3 e Testes
  falam em quatro. A quinta cobre um nome que só existe em outra cidade e,
  desde a 7d, dois CEPs de cidades diferentes no mesmo pacote. Tarefas 7, 7d
  e 13.
- **`decideBairro` decide sobre a evidência, não sobre `CepEntry` e linhas.**
  Code style a desenhava como `(fromLabel, CepEntry? fromCep, List<OcrLine>
  lines)`, chamando `streetSeen` por dentro. Ela recebe a evidência já
  apurada (nome lido, nome impresso sem âncora, bairro e cidade do CEP, rua
  vista), e a sessão a recalcula a cada quadro sobre o que os dois lados
  somaram. Só a escolha manual e o conflito ficam presos. Tarefas 6, 7, 19b
  e 19c (`printedBairro` veio com a 19b).
- **O código de cima tem 10 a 12 dígitos, não 6 a 20.** A seção 2 dizia 6 a
  20, que é a regra do `id` do QR e continua sendo. O 1D só conta dentro da
  mira, nunca quando há um QR no quadro, e os cantos dele nunca vão para a
  letra. Tarefas 1 e 8.
- **A rua só confirma no bloco do endereço, e com duas palavras.** A seção 1
  pedia uma palavra de 4 letras entre as linhas do OCR, e Code style olhava
  o quadro inteiro. O quadro inteiro confirmava a rua com o sobrenome do
  destinatário, e rua com menos de duas palavras que contam fica `cepOnly`,
  o lado de mais marca. Tarefa 19.
- **O CEP sem âncora só vale dentro da mira.** A seção 1 dizia "um só CEP
  rotulado → ele". Sem âncora, a etiqueta vizinha fora da mira dava o CEP de
  outro pacote. Tarefas 2 e 8b.
- **Com âncora, o CEP é o primeiro rotulado abaixo dela** (`_cepBelow`),
  mesmo quando é o único da etiqueta: um CEP acima da âncora não vale, e a
  mira não filtra esse caminho. Tarefa 2 e "Riscos que o plano carrega".
- **O rascunho no laço da revisão.** A seção 3 e Testes não tinham rascunho.
  Corrigir um pacote em "A conferir" fecha a revisão, e a nova parte da
  sessão e reaplica o que ele já tinha feito em Editar (`ReviewDraft`: os
  bairros tirados e postos, Pacotes e Paradas digitados). Sem isso, um
  bairro tirado em Editar voltava em silêncio para `adress`. Uma sessão
  esvaziada na lista volta para a câmera. Tarefas 14, 17 e 17b.
- **A regra do nome antigo vale também para o nome impresso sem âncora.** O
  plano a escreveu para o nome lido depois de "Endereço:". Com a 19b e a
  19c, ela vale para `printedBairro` também, inclusive no casamento
  aproximado, então "São João do Tauape" impresso sem âncora sempre marca.
  Tarefas 6, 19b e 19c.
- **`correiosOverrides`.** Nenhuma seção original o nomeia. É o nome que a
  tabela dá e que vai para **outro** bairro da lista antes de qualquer
  casamento. Hoje é um só: "São João do Tauape" → Tauape, que sem ele dava 45
  CEPs de Fortaleza com o bairro errado e sem marca. Só vale no caminho da
  tabela; o caminho da etiqueta usa a lista e os apelidos. Decidido no plano
  e na 18.
- **"Baixado em", e não "safra".** Riscos fala em "safra da tabela". O
  cabeçalho do asset e a ferramenta (`--baixado-em`) dizem a data do
  download, que é o que se pode afirmar.
- **"Meirelles" no lugar de "Catuana → `null`".** A seção 1 usava Catuana
  como o exemplo do casamento aproximado que fabrica bairro. Catuana é
  distrito de Caucaia e entra na lista pelo D5 (tarefa 21), então o teste da
  18 usa "Meirelles" → `null`.
- **`correiosNamesWithoutBairro` mora em `bairros.dart`.** Testes só falava
  em "conhecidos sem bairro". Não muda casamento nenhum: só a ferramenta e o
  teste do asset o leem. Tarefa 18.
- **O crédito sem `LicenseRegistry`, e a oferta no Hosting.** D2 só dizia
  "exige crédito no app". O crédito é uma linha na revisão, mostrada quando
  algum pacote usou a tabela, e a tabela está em
  `iter-mn.web.app/dados/ceps_rmf.tsv`, com teste de bytes iguais ao asset.
  Tarefa 23 e "Decidido no plano".

## Riscos

- **CEP lido errado num dígito.** Contido pela tabela de decisão: só passa sem
  marca quando a rua confirma.
- **Safra da tabela.** Rua nova não está na tabela e cai no OCR de hoje. Uma
  redivisão como a de Maracanaú muda nomes. A data do download fica registrada e o teste
  do asset acusa nome novo.
- **A lista de bairros limita o ganho** (D5).
- **O Android nunca rodou nem o código 1D nem a tabela.** As taxas do quadro
  de desbotamento vêm do Vision no Mac.
- **Etiqueta vizinha** lida pelo código de cima. Contido pela regra da mira.

## Fora de escopo

- NF-e e DANFE por chave (D1).
- Gravar endereço (D4, spec própria quando a função existir).
- Troca completa da lista pelos 121 bairros oficiais (spec da lista).
- Parser completo do segundo leiaute (segue precisando da foto).
- Som de leitura.
- Sessão que sobrevive ao sistema matar o app.
- Comparar com o total esperado do Mercado Livre.
- Geocodificar as paradas.

Dívidas anotadas:

- Os fixtures antigos têm dados reais. Sem mudança aqui.
- O CLAUDE.md dizia que a letra é gravada, e não é. Corrigido na tarefa 26
  (2026-12-14): `RouteController.packageFields` grava só `status`,
  `packages`, `stops`, `adress` e `pacotesPorBairro`.
- O CLAUDE.md dizia que o OCR nunca rodou num Android, mas ele rodou no S21 em
  outubro. Corrigido na tarefa 26 (2026-12-14), que também diz o que continua
  sem rodar no Android: o código de cima e a tabela.

## Plano

Cinco blocos. Uma dependência manda na ordem: **a tabela de CEPs espera o download do Wesley no CEP Aberto, e o bloco D inteiro espera por ele**. Tudo que não precisa do arquivo vem antes, e todo commit deixa o leitor funcionando.

Todo commit roda `flutter analyze` e o `flutter test` inteiro (fora o `widget_test.dart`). O "Verificar" de cada tarefa diz o que rodar primeiro e o que conferir.

**A. O núcleo puro (1–7).** Código de cima, CEP sem âncora, cidade pela faixa, casamento restrito à cidade, fixtures, decisão e sessão. Tudo se testa sem câmera, sem Firebase e sem o arquivo. A decisão e a sessão nascem com os dois lados. `decideBairro` é uma função pura sobre o que cada lado disse, não lê tabela nenhuma, e os widgets do bloco C precisam dela para montar "pelo CEP" e conflito nos testes. O que espera o arquivo é o que **produz** a evidência do CEP: a consulta à tabela e a conferência da rua (19). Até lá, o lado do CEP fica nulo no app. É neste bloco que moram as regras que erram em silêncio:
- o 1D de uma etiqueta vizinha contando;
- o CEP da vizinha lido no lugar do próprio;
- um dígito da cidade lido errado levando o nome para outra cidade;
- o CEP com um dígito errado vencendo o nome lido;
- o conflito resolvido sozinho por uma segunda leitura.

A tela continua a de hoje, mas a leitura já muda neste bloco (checkpoint A).

**B. Riscos primeiro (8).** O 1D nunca rodou num Android, e a regra da mira depende de os cantos do 1D estarem no espaço que `capture.size` descreve. A 8 liga o núcleo na tela **de hoje** e vai ao aparelho antes de qualquer linha de tela nova. Se o espaço não bater, a correção é em `coverToFrame`, e a tela nova já nasce sobre ela.

**C. A tela nova (9–17).** Primeiro cores e frases, que todo widget usa depois. Em seguida os widgets soltos, testados com dados na mão. A fiação fica para o fim, quando há uma tela inteira atrás.

**D. A tabela (18–24), depois do download.** São sete tarefas: a tabela, a evidência do CEP, a ferramenta, a lista do D5, o carregador, o crédito e o asset. O crédito vem antes do asset, para nenhum build carregar a tabela sem ele. O asset é o commit de dados, com TSV, cópia no Hosting, linha do `pubspec` e teste juntos.

**E. Campo e documentação (25–26).** A carga real no iPhone e no S21 decide os limiares. A documentação entra depois, com o que o campo ensinou. Se o download atrasar, a 25 roda sem a tabela e repete só a parte do CEP quando a 24 entrar.

**Se o cadastro não vier.** A entrega fecha na 17 mais a 25 sem a parte do CEP, e a 26 registra na spec que o bairro pelo CEP não foi entregue. O que o bloco A desenhou para o lado do CEP fica inerte, porque nada o preenche: os campos de evidência, as origens "pelo CEP" e a razão "sem confirmação". Nenhuma tarefa do bloco D entra. Ficam de fora também os seis nomes que a etiqueta imprime e a tabela não tem: Carrapicho, Santo Sátiro, Pajuçara Park, Parque Tropical, Senador José Afonso Sancho e Santa Edwiges. Eles moram na 21, embora não dependam do arquivo. Trazê-los sem o cadastro é uma tarefa própria e é **Perguntar antes**: `bairros.dart` e `packageLabel_test.dart`, com os fixtures das fotos verdes sem edição e o diff aprovado nome por nome.

**Paralelizável:**
- No bloco A:
  - a 3 não depende da 1 nem da 2, porque mexe em outros arquivos; a 4 espera a 3;
  - 1, 2, 4, 5 e 6 mexem no mesmo par `packageLabel.dart`/`packageLabel_test.dart`, e em sequência sai mais barato que um merge.
- A 9 só precisa da 7 e corre junto com a 8 e o checkpoint B.
- A 10 espera o checkpoint B, que pode corrigir `coverToFrame`, e a 9, de onde vêm as cores do fosco e da borda (`ReaderTone`). Além disso, 8 e 10 mexem no mesmo `scanFrame.dart` e no teste dele.
- Depois da 9:
  - a 11 e a 15 não dividem arquivo com nada que corre junto;
  - a 12 espera também a 8: as duas mexem em `packageReader.dart`, e a 9 pode acabar antes da 8;
  - a 13 espera a 12, que cria `PackageListFilter.aConferir`, e a 11, porque as duas mexem em `packageCounterBar.dart` (o badge e o painel);
  - a 14 espera a 12.
- Em `packageReader.dart` a ordem é uma só: 8 → 12 → 13 → 16 → 17 → 22.
- Com o arquivo em mãos:
  - 18 → 19 e 18 → 20 não dependem do bloco C;
  - a 21 espera a 20 (o bloco do stderr) e a 19, porque as duas mexem em `packageLabel_test.dart`;
  - a 22 espera a 17, porque mexe no mesmo `packageReader.dart`, e a 19, onde nasce `readLabel(ceps:)`;
  - a 23 espera a 14.

**Sequencial de verdade:**
- 1 → 2 → 4 → 5 → 6 → 7 → 8 → checkpoint B → 10 → 16 → 17, com 7 → 9 → 10;
- 8 → 12 → 13 → 16, 11 → 13, 11 → 16, 15 → 16 e 12 → 14 → 17;
- download → 18 → 19 → 21 e 18 → 20 → 21; 17 e 19 → 22; 14 → 23; 21, 22 e 23 → 24 → 25 → 26.

**Dependências.** Nenhuma tarefa pede dependência nova: `Isolate.run` é do SDK, e `Geolocator.openAppSettings` já existe no app. Se alguma passar a pedir (um pacote `csv`, um `permission_handler`), é **Perguntar antes**.

### Agora, antes da tarefa 1

- **A régua e a lista dos valores reais.**
  - A amostra ViaCEP (6.130 CEPs) e o script de cobertura saem do diretório temporário da sessão de pesquisa para uma pasta fora do repositório, por exemplo `~/Documents/iter-regua-cep/`. O macOS apaga o temporário no reboot, e a spec proíbe coletar de novo.
  - Na mesma pasta fica a lista dos valores reais das fotos, para o grep da 5.
- **A spec antes do primeiro commit.** Os dados das fotos já saíram dela: números de envio, CEPs dos destinatários e o par CEP → rua viraram fictícios em 2026-11-18. Antes do commit, `grep -F -f <lista> docs/specs/leitor-de-pacotes-2.md` não imprime nada, com a `<lista>` da pasta da régua, que guarda também os finais de cinco dígitos dos envios.
- **A linha de base.** O build de `d993051` lê as mesmas etiquetas que o build novo, no checkpoint A e na 25.
- **Fotos de Caucaia e Maracanaú.** Continuam bem-vindas. Até chegarem, os testes de cidade usam linhas inventadas sobre o leiaute da foto 1, e a 25 os refaz com elas.

### Decidido no plano

- **Vidro claro sobre a câmera.**
  - Segue a linguagem do app e dá o melhor contraste para texto escuro.
  - A decisão final é no aparelho, no checkpoint C. Se ofuscar, a saída é opacidade ou tinta no `ReaderTone`.
  - Vidro escuro, nunca: seria a segunda variante de material que o `GlassSurface` fechou.
- **`SegmentedTone.glass` não entra no leitor.**
  - Nada ali é seletor sobre fundo colorido: os filtros e a letra ficam na folha branca, no tom `light`.
  - O vidro do leitor é o `GlassSurface` do cartão e do painel.
- **Nome antigo.**
  - Quando o OCR leu um nome de bairro diferente do da tabela, o pacote entra no máximo como "pelo CEP, sem confirmação", mesmo com a rua.
  - O CEP Aberto parou em 2023, antes da redivisão de Maracanaú: traz Acaracuzinho onde a etiqueta diz Santo Sátiro. A rua protege de dígito errado, não de tabela velha.
- **Cobertura.**
  - Segue. No espelho de 2023-09, a região tem 89% dos CEPs presentes e 83% concordando; Caucaia fica em 75/74 e Maracanaú em 87/74.
  - Um CEP fora da tabela não erra, só cai no OCR de hoje. Os números vão para a spec.
- **São João do Tauape → Tauape**, por `correiosOverrides`, só no caminho da tabela.
  - É o nome que o CEP Aberto dá a 45 dos 65 CEPs de Fortaleza "errados em silêncio".
  - Um apelido não resolveria, porque o casamento exato vence antes.
- **Nomes que a etiqueta imprime e a tabela não tem.** Entram pela regra do D5, "acrescentar os que faltam": Carrapicho, Santo Sátiro, Pajuçara Park, Parque Tropical, Senador José Afonso Sancho e Santa Edwiges. Sem eles, o OCR nunca casa essas etiquetas. Boa Vista-Castelão vira apelido de Boa Vista.
- **Distritos e grafias.**
  - Os distritos de Caucaia entram como bairro, porque a tabela os devolve.
  - Granja Lisboa, na faixa de Caucaia, fica como "conhecido sem bairro": o ViaCEP diz Urucutuba, e o nome colidiria com o de Fortaleza.
  - Os apelidos de grafia são aprovados no diff da 21.
- **Oferta da ODbL no Hosting** (`site/dados/ceps_rmf.tsv`). Assim a licença não depende de manter público um repositório que carrega a dívida dos fixtures antigos.
- **Fonte.** A tabela vem do download do próprio Wesley. O espelho de 2023 no GitHub se diz MIT, o que é errado para dado ODbL: serve só de régua, nunca de fonte.

### Pergunta que estava em aberto

**Parque Santa Maria, em Fortaleza. Respondida em 2026-11-19: apelido de Santa Maria (Fortaleza).**

O CEP Aberto chama de "Parque Santa Maria" CEPs de Fortaleza que os Correios imprimem como Santa Maria. Na lista, "Parque Santa Maria" sem sufixo é o de Maracanaú. O Wesley escolheu a recomendação: em Fortaleza, "Parque Santa Maria" é apelido de Santa Maria, e nada é renomeado. As outras saídas eram "conhecido sem bairro" (a etiqueta cairia em "A conferir" e o CEP não ajudaria) e renomear o de Maracanaú (o D5 proíbe, e as rotas gravadas mudariam de barra).

**Corrigido na 26 (2026-12-14), pela revisão da 21:** a premissa acima está errada. Não são só o CEP Aberto: o ViaCEP, que é a base dos Correios, também chama esses CEPs de Fortaleza de "Parque Santa Maria", então a etiqueta provavelmente imprime "Parque Santa Maria" com CEP de Fortaleza. A decisão continua certa, e por um motivo mais forte: o apelido fica em `correiosAliases`, que o caminho da etiqueta também lê. Com o CEP de Fortaleza, o nome impresso vira Santa Maria (`packageLabel_test.dart`, "o apelido da cidade do CEP vem antes do exato de outra cidade"). **Sem CEP lido, "Parque Santa Maria" continua casando com o de Maracanaú**, embora 23 dos 27 CEPs com esse nome na amostra sejam de Fortaleza. Se aparecer na 25, vira tarefa própria (25a…).

### Riscos que o plano carrega

- **CEP lido errado no dígito da cidade.**
  - Um nome lido limpo que existe em outra cidade não casa sozinho: vai para "A conferir".
  - Um nome que também veio com erro de OCR ainda pode casar pelo aproximado na cidade errada, sem marca. São dois erros na mesma etiqueta, um resíduo que a 25 mede.
  - Se o campo mostrar que esse resíduo pesa, a linha "Cidade de destino" é uma segunda prova de cidade.
- **Com âncora, o `_cepBelow` de hoje ainda acha o CEP de uma vizinha abaixo.** Esse comportamento fica. O efeito novo sempre cai em marca: conflito, `cepOnly` ou "cidade não bate".
- **Sem âncora, logo acima do CEP pode estar o nome do destinatário.** A contiguidade e a exigência de duas palavras contêm o risco, e o campo mede.
- **A tabela velha de Maracanaú.**
  - Com os nomes novos do D5, uma etiqueta certa com um CEP de nome antigo vira conflito: um toque por pacote.
  - É seguro, e a 25 conta quantos toques custa.
- **`returnImage` com `code128`.** Um quadro só com a chave da DANFE também vira JPEG. O checkpoint B mede o tempo por leitura.
- **`capture.size` e os cantos do 1D.** Podem não estar no mesmo espaço numa das plataformas (checkpoint B, e de novo no S21 na 25).
- **O notifier da mira escrito no `performLayout`.** Tem plano B na 10.
- **Remontar o `MobileScanner`, e o diálogo de permissão em laço** (16).
- **A paleta é um conjunto.** O teste fixa os níveis de ênfase, não a legibilidade; quem julga é o aparelho (9, checkpoint C).
- **Nome novo na lista alarga o casamento aproximado.** A regra do "único" pode transformar um acerto de hoje em `null` (21).

## Tarefas

- [x] **1. Identidade pelo código de cima**
  Uma função pura decide quais etiquetas a captura mostra. O QR sempre vence.
  - Aceite:
    - Em `packageLabel.dart`, os tipos novos:
      - `enum CodeKind { qr, linear }` e `class ScannedCode { raw, kind, corners }`;
      - `class LabelIdentity { shipmentId, qrCorners, fromQr }`;
      - `identityFrom(List<ScannedCode> codes, {Rect? window})`, que devolve `({List<LabelIdentity> labels, String? rejected, bool? sameIdOnBoth})`, com `window` em coordenadas do quadro.
    - As regras da seção 2, com estas precisões:
      - com algum QR do Mercado Livre na captura, nenhum 1D conta;
      - sem QR, um 1D só conta com `^\d{10,12}$` (o visto tem 11) e com **todos** os cantos dentro de `window`. Venda e Pack ID têm 16 dígitos e a chave tem 44: nenhum deles conta, e nenhum rejeita;
      - com `window` nulo, nenhum 1D conta;
      - num 1D, `qrCorners` vem vazio, então `letterWindow` (L240) devolve `null` e a letra fica "?";
      - `rejected` vem só de QR que não é etiqueta, e só quando `labels` sai vazia;
      - id repetido na mesma captura vira um;
      - `sameIdOnBoth` é `null` quando QR e 1D não decodificaram juntos; senão, diz se o 1D é o id de algum QR. É o "1D=QR" da depuração (8). Só olha o 1D que passa em `^\d{10,12}$`: QR com a chave (44 dígitos), ou com outro Code 128 fora desse formato, dá `null`, nunca `false`.
  - Verificar: `flutter test test/unit/packageLabel_test.dart`. Testes:
    - os sete casos de `identityFrom` da seção Testes;
    - Code 128 de 16 dígitos começando com 2000 → ignorado, sem `rejected`;
    - QR do ML e a chave de 44 dígitos na mesma captura → `sameIdOnBoth == null`; QR e o código de cima com o mesmo id → `true`; QR e um 1D de 11 dígitos diferente → `false`;
    - `readLabel` com os `qrCorners` vazios de um 1D e um "A" logo abaixo do código → tipo `null`.
  - Arquivos: `lib/Utils/packageLabel.dart`, `test/unit/packageLabel_test.dart`

- [x] **2. CEP sem a âncora, só dentro da mira**
  O CEP rotulado deixa de depender da linha "Endereço:", sem nunca ler o da etiqueta vizinha.
  - Aceite:
    - `readLabel` (L127) ganha `Rect? window`, a mira em coordenadas do quadro.
    - `LabelRead` (L68) ganha `cep` e `houseNumber`. Os dois vivem só na memória, como `stopKey`.
    - De onde vem o CEP:
      - com âncora, é o `_cepBelow` (L416) de hoje, **exatamente**: CEP acima da âncora nunca conta, e a mira não filtra esse caminho;
      - sem âncora e com `window`, valem as linhas que `_cepOf` (L408) aceita, com o centro dentro da mira, contadas por valor distinto. Um valor → ele; mais de um → `null`;
      - sem âncora e sem `window` → `null`. O caminho novo fica desligado até a 8 passar a mira, e nenhum build intermediário lê o CEP da vizinha.
    - `houseNumber` é o número que `_stopKeyOf` (L383) já extrai, tirado para uma função própria.
    - `stopKey` continua `'$cep $houseNumber'`, só com os dois. Não muda em caso nenhum, porque sem âncora não há número.
    - `labelDiagnostics` (L153) diz quantos CEPs rotulados viu e quantos dentro da mira, sem o número.
  - Verificar: `flutter test test/unit/packageLabel_test.dart`. Os testes novos só escrevem CEPs fictícios; o das fotos antigas é trocado por `_replacing`.
    - foto1, foto2 e fotoA sem as linhas do bloco do endereço, com a do CEP e a mira no quadro todo → `cep` lido, `bairro` e `stopKey` nulos;
    - o mesmo sem mira → `cep` nulo;
    - dois CEPs rotulados sem âncora → nenhum;
    - com âncora, um CEP rotulado acima dela não conta;
    - foto1 sem o bloco do endereço e sem o próprio CEP, mais o CEP e a rua de uma vizinha fora da mira → `cep == null`;
    - `houseNumber` presente quando há endereço;
    - os testes de hoje das três fotos verdes sem edição.
  - Arquivos: `lib/Utils/packageLabel.dart`, `test/unit/packageLabel_test.dart`

- [x] **3. A cidade pela faixa do CEP**
  A cidade vem da faixa do CEP, e cada cidade ganha a sua lista de chaves.
  - Aceite:
    - Em `bairros.dart`:
      - `enum RegionCity { fortaleza, caucaia, maracanau }`, com `label` e `bairros` (as listas de L21, L147 e L202);
      - `bairroKeysOf(RegionCity)`: o `normalizeKey` do nome sem o sufixo `" - ${city.label}"` → o nome da lista, em cache;
      - `correiosAliases` (`Map<RegionCity, Map<String, String>>`, cuja chave é o nome como os Correios imprimem) com os dois da spec: Ellery → Vila Ellery e Sapiranga-Coité → Sapiranga;
      - `bairrosDaRegiao` (L15–19) e os nomes não mudam.
    - `lib/Utils/cepTable.dart` nasce **puro**, sem `package:flutter` nem `dart:ui`, porque a ferramenta da 20 o importa. Traz duas funções:
      - `RegionCity? cityOfCep(String? cep)`: Fortaleza 60000000–61599999, Caucaia 61600000–61699999, Maracanaú 61900000–61939999;
      - `bool isDistrictCep(String cep)`: 61677000–61699999 e terminado em 000, o CEP que cobre um distrito de Caucaia inteiro.
    - Invariantes em `bairros_test.dart`, todas verdadeiras hoje:
      - `bairrosDaRegiao.length` é igual à soma **calculada** das três listas, nunca a um número escrito. Assim nenhum nome se funde em silêncio no `Set`, e o D5 não quebra o teste;
      - `bairroKeysOf(c).length == c.bairros.length`;
      - chave que aparece em duas cidades leva sufixo fora de Fortaleza (hoje: centro, boavista, siqueira, saogerardo);
      - todo alvo de apelido está na lista da cidade;
      - nenhuma chave de apelido é chave exata **da mesma cidade**, porque esse apelido nunca seria alcançado.
  - Verificar: `flutter test test/unit/bairros_test.dart test/unit/cepTable_test.dart`. Testes:
    - `cityOfCep` em 59999999, 60000000, 61599999, 61600000, 61699999, 61700000, 61899999, 61900000, 61939999 e 61940000, num CEP de sete dígitos e num com letras;
    - `isDistrictCep` em 61676000, 61677000, 61680000, 61680001, 61699000 e 61700000.
  - Arquivos: `lib/Utils/bairros.dart`, `lib/Utils/cepTable.dart`, `test/unit/bairros_test.dart`, `test/unit/cepTable_test.dart`

- [x] **4. Casamento restrito à cidade**
  O bairro lido só casa sozinho com a lista da cidade do CEP.
  - Aceite:
    - `matchBairro(String raw, {RegionCity? city})` (L498):
      - Sem cidade, é **exatamente** o de hoje, sem apelido nenhum. Um apelido descreve como os Correios chamam um lugar de UMA cidade, e sem CEP não há prova de cidade: Guajiru viraria o Guajeru de Fortaleza, contra o Guagiru de Caucaia.
      - Com cidade, nesta ordem:
        1. o exato em `bairroKeysOf(city)`;
        2. o apelido da cidade;
        3. o exato ou o apelido de **outra** cidade → `null`, sem casamento automático;
        4. o aproximado, com a regra do único, só entre os nomes da cidade.
    - O exato em outra cidade vence o aproximado na cidade do CEP. Sem isso, um dígito da cidade lido errado (616 × 615) leva um nome lido limpo a outro, sem marca: Cocó → Toco, Pici → Picuí, Genibaú → Genipabu, Bela Vista → Boa Vista - Maracanaú.
    - `readLabel` passa `cityOfCep(cep)` a `_bairroOf` (L347).
    - Quando o passo 3 parou o casamento, `LabelRead.otherCityBairro` guarda aquele nome, e `rawBairro` guarda o texto lido. Esse caso vira "cidade não bate" na sessão (7) e conflito com o CEP quando a tabela existir (19).
    - Com `isDistrictCep(cep)`, o pacote vira parada própria: `stopKey` nulo, com `cep` e `houseNumber` presentes.
  - Verificar: `flutter test test/unit/packageLabel_test.dart`. Testes:
    - "Centro" com Caucaia, Maracanaú e Fortaleza → "Centro - Caucaia", "Centro - Maracanaú" e "Centro";
    - "Siqueira" e "Boa Vista" com Maracanaú → os de Maracanaú;
    - "Cocó" com Caucaia → `null`, com `otherCityBairro` "Cocó", e nunca Toco;
    - "Pici" com Caucaia → `null`; "Picuí" com Fortaleza → `null`; "Jurema" com Caucaia → `null`;
    - "Ellery" com Fortaleza → "Vila Ellery"; sem cidade → `null`, como hoje;
    - o grupo `matchBairro` de hoje (L336–359) verde sem edição;
    - critério 2: foto1 com "Papicu" trocado por "Centro", uma vez com CEP fictício de Caucaia e outra com um de Maracanaú;
    - um CEP de distrito dá `stopKey` nulo, com `cep` e `houseNumber`.

    O caso do Parque Santa Maria fica para a 21, com a resposta do Wesley.
  - Arquivos: `lib/Utils/packageLabel.dart`, `test/unit/packageLabel_test.dart`

- [x] **5. Fixtures das duas fotos novas, anonimizadas**
  As linhas OCR das fotos do pedido viram fixture, sem nenhum dado real.
  - Aceite:
    - O Vision lê as duas fotos no Mac, fora do repositório, pelo procedimento de 2026-10-06. As fotos nunca entram no repositório.
    - Estes campos viram fictícios do mesmo tamanho, com caixas e posições intactas:
      - do destinatário: nome, apelido do ML, rua, número, complemento e CEP (fictício, mas dentro da faixa da cidade);
      - do remetente: nome, #id e endereço;
      - da venda: Venda, Pack ID e NF;
      - o número do envio, com o mesmo valor falso no JSON do QR e no 1D.
    - A rua fictícia tem duas palavras de 4 letras ou mais, para a 19 testar a confirmação pela rua.
    - Os cantos do QR e os do código de cima são medidos na mesma imagem.
    - Com o parser da 4, cada foto dá:
      - Rodolfo Teófilo e Henrique Jorge;
      - a letra impressa;
      - por `identityFrom`, o id falso tanto pelo QR quanto só pelo 1D dentro da mira.
    - Nenhum fixture antigo é reescrito. A dívida segue registrada na spec.
  - Verificar: `flutter test test/unit/packageLabel_test.dart`. E `git diff HEAD -- test/ | grep -F -f <lista>` antes do commit e `git show HEAD | grep -F -f <lista>` depois dele não imprimem nada, com `<lista>` = todos os valores reais trocados, guardada na pasta da régua. `git diff` sozinho não vê o que já está no índice.
  - Arquivos: `test/unit/packageLabel_test.dart`

- [x] **6. A decisão do bairro, sobre a evidência**
  A tabela de decisão da seção 1 vira uma função pura sobre o que cada lado disse. O lado do CEP nasce aqui e só a 19 o preenche.
  - Aceite:
    - Em `packageLabel.dart`:
      - `enum BairroSource { label, both, cepStreet, cepOnly, conflict, manual }`, onde `manual` só a sessão usa;
      - `class BairroDecision { bairro, source, candidates }`, com `.none()` e `.conflict(a, b)`;
      - `decideBairro({String? labelBairro, String? rawLabel, String? otherCityBairro, String? cepBairro, bool streetConfirmed = false})`, com as cinco linhas da tabela da seção 1 e mais duas regras:
        - o nome antigo (Decidido no plano): `rawLabel` presente, sem casar e diferente do nome do CEP → no máximo `cepOnly`, mesmo com a rua;
        - `otherCityBairro` com um `cepBairro` → conflito entre os dois; sem `cepBairro` → nenhum, que a sessão mostra como "cidade não bate".
    - `LabelRead` ganha três campos que só a 19 preenche: `cepBairro`, `street` e `streetConfirmed`.
    - `LabelRead` ganha também `bairroSource`, derivada na lista de inicialização para o construtor continuar `const`: `bairroSource ?? (bairro == null ? null : BairroSource.label)`. Assim a leitura montada sem origem (packageReader.dart:171 e :203, e os `_read` dos testes) conta como lida na etiqueta.
    - `LabelRead.bairro` continua sendo o que o **texto** diz. A decisão é de `decideBairro`, e quem a guarda é a sessão (7).
    - `withType` (L96) carrega todos os campos novos, inclusive os da 2 e da 4.
  - Verificar: `flutter test test/unit/packageLabel_test.dart`. Testes:
    - uma linha da tabela por teste;
    - a regra do nome antigo;
    - nome de outra cidade, com e sem CEP;
    - `LabelRead` com bairro e sem origem → `label`;
    - `withType` não apaga nenhum campo novo.
  - Arquivos: `lib/Utils/packageLabel.dart`, `test/unit/packageLabel_test.dart`

- [x] **7. A sessão guarda a evidência**
  A sessão guarda o que cada lado disse, recalcula a decisão a cada leitura e conta o que precisa de conferência.
  - Aceite:
    - `PackageEntry` (L18) guarda a **evidência**:
      - o lado da etiqueta: `labelBairro`, `rawBairro` e `otherCityBairro`;
      - o lado do CEP: `cepBairro` e `streetConfirmed`;
      - mais `cep`, `houseNumber` e `street`.

      A decisão (`bairro`, `bairroSource`, `candidates`) sai de `decideBairro` sobre essa evidência.
    - `_filledFrom` (L61):
      - Cada lado vem da primeira leitura que o trouxe. Um segundo valor **diferente** no mesmo lado (dois nomes lidos, ou dois bairros pelo CEP) vira conflito entre os dois.
      - O mesmo valor de novo só acrescenta o que faltava, como a rua que confirma.
      - O texto lido anda com o nome do mesmo lado, como hoje (L59–60).
      - Um `otherCityBairro` de qualquer leitura vence o mesmo nome lido sem cidade: a cidade que não bate não some porque outro quadro perdeu o CEP.
      - A decisão é recalculada sobre a evidência somada. Só `manual` e `conflict` ficam presos, porque uma releitura que perdeu o CEP resolveria o conflito sozinha.
      - A letra segue a regra de hoje.
    - `_with` (L46), `_sameAs` (L74), `fromRead` (L27) e o `restore` novo carregam e comparam todos os campos novos. Sem isso, `setType` apaga a origem e os candidatos, e uma segunda olhada que só confirma volta como `repeated`.
    - O que precisa de conferência:
      - `enum CheckReason { semBairro, conflito, cepSemConfirmacao, cidadeNaoBate, semLetra }`;
      - `PackageEntry` ganha `checkReasons` e `needsCheck`;
      - `PackageEntry` ganha `wantsAnotherLook`: falta a letra, falta o bairro fora de conflito, ou o bairro é só `cepOnly`. "Nenhum bairro" é `bairro == null && source != conflict`.
    - `PackageSession` ganha:
      - `toCheck` (cada pacote conta uma vez) e `countReason`;
      - `setBairro(id, bairro)`, que só aceita nome de `bairrosDaRegiao`, põe a origem em `manual` e limpa os candidatos;
      - `remove` passa a guardar a posição, e `restore(entry)` devolve o pacote a ela. No fim do mapa, ele subiria para o topo da lista e viraria "o último lido" (L95–97);
      - `usedCepTable`: algum pacote tem `cepBairro`.
    - `cepOnly` entra em `pacotesPorBairro` (D3); conflito não entra.
    - `unmatchedBairros` (L188) conta só o "fora da lista" de verdade. Conflito e cidade que não bate têm razão própria, e '"Cocó", que não está na lista' seria falso. `withoutBairro` (L182) não muda.
    - `PackageLoad`, `loadOf` e `packageFields` não mudam. `cep`, `houseNumber` e `street` ficam na memória da sessão: é a entrada que o D4 pediu.
  - Verificar: `flutter test test/unit/packageSession_test.dart`. Testes:
    - `cepOnly` Y e depois um nome lido X sem CEP → conflito;
    - nome X sem letra e depois uma leitura com CEP Y → conflito;
    - dois nomes lidos diferentes, ou dois bairros pelo CEP diferentes → conflito;
    - em todo conflito, `bairro` nulo, fora de `pacotesPorBairro`, e uma terceira leitura não o desfaz;
    - `cepOnly` Y e depois `cepStreet` Y → `cepStreet`, com `ReadOutcome.completed`;
    - `setType` sobre `cepOnly` mantém a origem, e sobre um conflito mantém os candidatos;
    - `manual` sobrevive a uma releitura;
    - `cepOnly` entra em `pacotesPorBairro`;
    - `remove` seguido de `restore` mantém a ordem de `entries`;
    - `setBairro` recusa nome fora da lista;
    - `toCheck` conta uma vez um pacote com duas razões;
    - os testes de hoje verdes sem edição.

    E `git diff --stat d993051 -- lib/controller/routeController.dart test/unit/routeController_test.dart` não imprime nada (critério 5).
  - Arquivos: `lib/Utils/packageSession.dart`, `test/unit/packageSession_test.dart`

- [x] **7b. O mesmo nome, com e sem cidade, não é conflito**
  Decidido depois da revisão da 7. Num quadro o CEP sumiu e "Centro" casou sem cidade, que é o de Fortaleza; em outro, o CEP de Caucaia deu "Centro - Caucaia". O texto impresso é um só, e só um dos quadros sabia a cidade.
  - Aceite:
    - Em `_filledFrom`, dois nomes do lado da etiqueta com a **mesma chave** (`normalizeKey` sem o sufixo de cidade) não são conflito: fica o que casou com cidade.
    - Nomes de chaves diferentes continuam conflito, como hoje.
    - Vale nas duas ordens: sem cidade e depois com cidade, ou com cidade e depois sem.
  - Verificar: `flutter test test/unit/packageSession_test.dart`. Testes:
    - "Centro" sem cidade e depois "Centro - Caucaia" → "Centro - Caucaia", sem conflito;
    - o mesmo na ordem inversa;
    - "Centro" e "Papicu" → conflito, como hoje.
  - Arquivos: `lib/Utils/packageSession.dart`, `test/unit/packageSession_test.dart`

  **Checkpoint A:**
  - `flutter test` inteiro, e `flutter analyze` sem aviso novo.
  - Teste antigo que precisou de edição para passar é regressão até prova em contrário, nunca ajuste.
  - A tela é a de hoje, mas a leitura **já mudou**:
    - o casamento é restrito à cidade do CEP lido abaixo da âncora;
    - apelido só vale com cidade;
    - "cidade não bate" e conflito entre leituras aparecem como "sem bairro". Na revisão de hoje eles caem na linha "N sem endereço legível" (packageReview.dart:232–237) até a 14 trazer os grupos. Conferir isso no aparelho, e não liberar build de produção entre a 7 e a 14 sem ter isso em mente;
    - o distrito de Caucaia vira parada própria.

    O CEP sem âncora segue desligado, porque a mira só chega na 8.
  - No aparelho, o leitor lê etiquetas de Fortaleza, e bairro, letra e paradas saem iguais aos do build de `d993051` nas mesmas etiquetas.

- [x] **7c. A cidade do pacote vale para o nome lido sem cidade, e o conflito diz de onde veio**
  Decidido depois da revisão da 7b e da 9.
  - Aceite:
    - Um nome que casou **sem cidade** (a leitura não tinha CEP) é recasado com `matchBairro(textoLido, city: cityOfCep(entry.cep))` quando o pacote ganhou um CEP de outra leitura, nas duas ordens. O resultado segue a regra da 4: exato na cidade → esse nome; exato em outra cidade → "cidade não bate". Sem isso, um quadro só com o CEP de Caucaia e outro só com "Centro" davam o Centro de Fortaleza, sem marca.
    - `PackageEntry.conflictKind`: `labels` (duas leituras da etiqueta), `labelAndCep` ou `ceps` (dois CEPs). Cada candidato do conflito sabe a sua origem.
    - `bairroSourceLine` diz o tipo: "dois bairros lidos na etiqueta", "etiqueta e CEP discordam" ou "dois CEPs lidos". Até a 19, só o primeiro acontece no app.
  - Verificar: `flutter test test/unit/packageSession_test.dart test/unit/packageStyle_test.dart`. Testes:
    - só o CEP de Caucaia num quadro e só "Centro" no outro → "Centro - Caucaia", nas duas ordens;
    - só um CEP de Caucaia e só "Cocó" → "cidade não bate";
    - uma frase por tipo de conflito, e cada candidato com a sua origem.
  - Arquivos: `lib/Utils/packageSession.dart`, `lib/Utils/packageStyle.dart`, `test/unit/packageSession_test.dart`, `test/unit/packageStyle_test.dart`

- [x] **7d. Dois CEPs de cidades diferentes no mesmo pacote marcam**
  Decidido depois da revisão da 7c. Hoje vale o primeiro CEP: "só o CEP de Caucaia" e depois "Centro" com CEP de Fortaleza grava "Centro" sem marca, e a ordem decide o resultado.
  - Aceite:
    - Quando leituras do mesmo pacote trazem CEPs de **cidades** diferentes (`cityOfCep`), a cidade do pacote fica indefinida e o pacote ganha a razão "cidade não bate", a não ser que o bairro seja escolhido à mão (`manual`).
    - CEPs diferentes da **mesma** cidade não mudam nada aqui; a 19 trata como unidade.
    - O resultado não depende da ordem das leituras.
  - Verificar: `flutter test test/unit/packageSession_test.dart`. Testes: as duas ordens de "só CEP de Caucaia" + "Centro com CEP de Fortaleza" → marcado; "manual" sobrevive; dois CEPs de Fortaleza → como hoje.
  - Arquivos: `lib/Utils/packageSession.dart`, `test/unit/packageSession_test.dart`

- [x] **8. A tela de hoje lê o código de cima, com a mira**
  O núcleo entra na tela atual, para o 1D ir ao aparelho antes da tela nova.
  - Aceite:
    - `formats: [qrCode, code128]` (L55).
    - Em `scanFrame.dart`, as duas direções do `BoxFit.cover` viram funções puras: `coverToView(Offset p, {frame, view})` e `coverToFrame(Rect r, {frame, view})`.
    - `_onDetect` (L142):
      - monta `ScannedCode` a partir de `capture.barcodes`;
      - percorre `identityFrom(…).labels` com o laço de hoje para removido, repetido e em voo;
      - leva a mira para o quadro por `coverToFrame(ScanFrame.windowFor(_viewSize, _frameInsets(context)), frame: capture.size, view: _viewSize)`, com `_viewSize` guardado por um `LayoutBuilder` em volta do `Stack` do corpo, sem `setState`;
      - "não é uma etiqueta" só vem de `rejected`.
    - `_read` recebe `identity.qrCorners` e a mira:
      - no 1D, `qrCorners` vem vazio, e `_lookAtStripe` volta `null` sozinho;
      - a mira vai para `readLabel(window:)`, e é aqui que o CEP sem âncora liga.
    - `_wantsAnotherLook` (L188) passa a usar `entry.wantsAnotherLook`.
    - `_DebugPainter` (L764, com a conta inline de L773–781) usa `coverToView` e desenha os cantos do 1D em outra cor.
    - `_summary` (L708) ganha CEP, cidade, origem do bairro e "1D=QR" (`sameIdOnBoth`), sempre como sim/não. Nunca texto, número de envio ou CEP: `debugPrint` imprime em release.
  - Verificar: `flutter test test/widget/scanFrame_test.dart`. Testes: ida e volta, e um quadro de 1080×1920 numa tela de 390×844 com o resultado conhecido.
  - Arquivos: `lib/screens/packageReader.dart`, `lib/widget/scanFrame.dart`, `test/widget/scanFrame_test.dart`

- [x] **8b. A mira só serve ao CEP da etiqueta que está nela, e o cartão aguenta fonte grande**
  Decidido depois da revisão da 8 e da 11.
  - Aceite:
    - `_read` só passa `window` ao `readLabel` quando a etiqueta está na mira: um 1D (que só conta dentro dela) ou um QR com **todos** os cantos dentro. Um QR fora da mira lê como hoje, sem o CEP sem âncora. Sem isso, o QR legível de uma vizinha fora da mira pegava o CEP da etiqueta gasta que está na mira.
    - No `ReaderCard`, o final do envio à direita tem largura máxima e `FittedBox(scaleDown)`, como o "Contar de novo". Com a fonte de teste em `textScaler` 3, numa largura de 336, nenhum estado estoura.
    - O cartão usa `GlassSurface` com a opacidade que o próprio `GlassSurface` recomenda para superfície com texto (~0,75). A decisão final do vidro continua no checkpoint C.
  - Verificar: `flutter test test/widget/readerCard_test.dart` e o teste da regra da mira (função pura `windowForRead(identity, window)` ou equivalente, com QR dentro, QR com um canto fora e 1D).
  - Arquivos: `lib/screens/packageReader.dart`, `lib/widget/readerCard.dart`, `test/widget/readerCard_test.dart`, e o teste da regra da mira

- [x] **8c. O pacote incompleto mostrado de novo ganha outra leitura**
  Pedido do Wesley no checkpoint B, no iPhone (2026-11-19): leu 11 pacotes, alguns sem bairro e um sem letra, e ajustar a etiqueta para outro ângulo não adiantava — passada a rajada de 3 olhadas em 1,5 s, o pacote virava "Já lido" para sempre.
  - Aceite:
    - `LookBudget` em `packageSession.dart`, puro: a rajada de hoje (3 olhadas em 1,5 s logo depois da leitura) e, depois dela, **uma olhada por segundo** enquanto `wantsAnotherLook` (falta letra, falta bairro fora de conflito, ou o bairro é só do CEP). Sem teto de tempo: o intervalo é o teto do custo — uma etiqueta ilegível na frente da câmera gasta no máximo um OCR por segundo.
    - O que a olhada traz passa pelo `add` de sempre: preenche o que falta, nunca troca o que foi lido; conflito e escolha do entregador fecham a olhada.
    - Pacote que voltou pelo "Desfazer" (sem olhada registrada) e ainda incompleto ganha uma olhada.
    - Uma olhada que não trouxe nada novo mostra "Já lido" quando outro pacote estava no cartão; logo depois da leitura, o cartão do mesmo pacote não muda.
  - Verificar: `flutter test test/unit/packageSession_test.dart` (grupo "outra olhada no pacote já lido") e no iPhone.
  - Arquivos: `lib/Utils/packageSession.dart`, `lib/screens/packageReader.dart`, `test/unit/packageSession_test.dart`, esta spec

- [x] **8d. A releitura é só da etiqueta na mão, e pacote novo vem primeiro**
  A revisão da 8c achou o furo: no CD os pacotes ficam empilhados, e o QR da vizinha incompleta decodifica no canto do quadro. Relida a cada segundo, ela pegava o endereço da etiqueta que está na mão (o OCR acha "Endereço:" no quadro, não ao lado do QR), tomava o cartão e os botões R/C/A, e várias vizinhas podiam ocupar o OCR sem deixar o pacote novo ser lido.
  - Aceite:
    - `pickLabel` (puro, em `packageSession.dart`) escolhe no máximo uma etiqueta por captura: **pacote novo primeiro**; depois outra olhada pelo `LookBudget`; depois "tirado da carga" (que não esconde mais o pacote novo ao lado); depois "Já lido", de preferência o da mira.
    - Passada a rajada, só é relida a etiqueta **apresentada**: a única da captura com o QR inteiro na mira (`windowForRead`). A rajada logo depois da leitura continua como antes.
    - Uma olhada só mexe no cartão, na vibração e nos botões R/C/A quando é o pacote na mão — o apresentado, ou o que o cartão já mostra. A de outro pacote completa a sessão em silêncio.
    - CEPs de duas cidades não pedem outra olhada pelo bairro: nenhuma leitura os desfaz.
  - Verificar: `flutter test test/unit/packageSession_test.dart` (grupos "outra olhada no pacote já lido" e "qual etiqueta da captura ler"). O comportamento do cartão entra nos testes de tela da 16.
  - Arquivos: `lib/Utils/packageSession.dart`, `lib/screens/packageReader.dart`, `test/unit/packageSession_test.dart`, esta spec
  - Fica para depois, já existia antes: na primeira leitura, com duas etiquetas no quadro, o endereço pode vir da vizinha, porque a âncora "Endereço:" é procurada no quadro inteiro. Ancorar o endereço na etiqueta lida (perto do QR, ou dentro da mira) é decisão própria.

- [x] **8e. A rajada também é só do pacote na mão, e o cartão responde pela etiqueta da mira**
  A revisão da 8d achou o que sobrou: a rajada ainda relia a vizinha recém-posta na pilha (agora em silêncio, com o endereço do pacote na mão), e um pacote tirado da carga, ainda à vista, tomava o cartão do pacote na mão com "Contar de novo".
  - Aceite:
    - **Apresentada** é a única etiqueta com o QR inteiro na mira **e nenhum outro código de envio encostando nela** (`shipmentIdOfCode`, `codeTouches` em `packageLabel.dart`): o QR da etiqueta na mão pode não decodificar num quadro, e o código de cima dela, encostado na mira, impede que a da pilha passe por ela. A chave da DANFE não conta.
    - A rajada vale para o apresentado ou para o pacote do cartão quando nenhum outro está apresentado (`LookBudget.allows(…, cardPackage:)`); passada a rajada, só o apresentado.
    - Entre pacotes novos, o apresentado é lido primeiro.
    - O cartão responde pelo apresentado ("Já lido" ou "tirado da carga"); sem apresentado, pelo pacote do cartão; só então pelo primeiro tirado ou já lido.
    - Uma olhada que completa um pacote sem tomar o cartão atualiza a barra.
  - Verificar: `flutter test test/unit/packageSession_test.dart` (rajada com outra etiqueta na mira; tirado da carga ao lado do pacote na mão; código encostando; chave da DANFE; dois novos).
  - Arquivos: `lib/Utils/packageSession.dart`, `lib/Utils/packageLabel.dart`, `lib/screens/packageReader.dart`, `test/unit/packageSession_test.dart`

  **Checkpoint B (aparelho, antes da tela nova):**
  - Preparar: `df -h` antes do build iOS. iPhone **por cabo** (Developer Mode, `flutter run -d <id>`) e S21.
  - Com uma das fotos na tela do computador:
    - QR coberto e código de cima dentro da mira → conta com "?" e ✓;
    - o mesmo fora da mira, no fosco → não conta;
    - só a chave da DANFE à vista → nada, e nenhum "não é uma etiqueta";
    - QR e 1D juntos → "1D=QR sim" no log;
    - endereço tapado e uma segunda etiqueta fora da mira → "CEP não";
    - em depuração, os cantos do 1D caem em cima do código nas duas plataformas.
  - Se os cantos não caírem no código, o `capture.size` não é o espaço deles naquela plataforma. A correção é em `coverToFrame`, antes da 10.
  - Anotar o tempo por leitura: com `code128`, um quadro só com a chave também vira JPEG.

- [x] **9. Cores e frases num lugar só**
  Todas as cores e frases do leitor num arquivo, sem mudar nada na tela ainda, e o vidro sem segundo desfoque.
  - Aceite:
    - `lib/Utils/packageStyle.dart` é novo, no molde de `routeStyle.dart`.
    - `ChipEmphasis` e `emphasisOf` saem de `packageCounterBar.dart` (L17–28), que os reexporta: os testes de hoje continuam importando de lá.
    - `ReaderTone` reúne todas as cores do leitor.
    - `enum ReaderSurface { dark, glass }` e `chipColors(ChipEmphasis, {required ReaderSurface surface}) → ({fill, border, text})`:
      - `dark` reproduz exatamente o chip de hoje (`_emphasisColor` L30–39 e o `switch` L211–224);
      - `glass` é o conjunto novo, escolhido **junto** para o vidro claro. O âmbar e o R branco de hoje somem no branco.
    - `badgeColors(PackageType?)` tem um conjunto só, já o novo: o badge é um quadrado cheio, legível sobre qualquer fundo.
    - Nenhum widget troca de cor aqui. O badge troca com o cartão (11). O chip troca com o painel de vidro (13), que tira o `dark` junto. Assim nenhum commit põe chip feito para fundo claro sobre o painel preto.
    - As frases:
      - `bairroSourceLine(PackageEntry) → ({String text, bool warn})`, com "lido na etiqueta", "etiqueta e CEP · confirmado", "pelo CEP · confirmado pela rua", "pelo CEP · sem confirmação", "etiqueta e CEP discordam", "escolhido por você", 'lido "X", fora da lista', 'lido "X", de outra cidade' e "endereço ilegível";
      - `shipmentTail(id)`, hoje inline em `packageList.dart:182`;
      - `checkReasonLabel(CheckReason, int)`.
    - `GlassSurface` com `blur: 0` não cria o `BackdropFilter` (L83–86) e mantém recorte, borda, fundo e sombra. Sobre o fosco do `ScanFrame`, um segundo filtro reamostraria a câmera a cada quadro.
  - Verificar: `flutter test test/unit/packageStyle_test.dart test/widget/glassSurface_test.dart test/widget/packageCounterBar_test.dart`, o último sem edição. Testes:
    - `dark` igual às cores de hoje;
    - em `glass`, o forte é cheio, o alerta só tem véu e o normal não tem cor;
    - uma frase por origem e por razão;
    - `blur: 0` sem `BackdropFilter`.
  - Arquivos: `lib/Utils/packageStyle.dart`, `lib/widget/packageCounterBar.dart`, `lib/widget/glassSurface.dart`, `test/unit/packageStyle_test.dart`, `test/widget/glassSurface_test.dart`

  **Resultado no iPhone 13 (iOS 27.2.1), 2026-11-19**, com etiquetas reais e a foto na tela do computador, build de depuração por cabo:
  - "1D=QR sim" em toda captura com os dois códigos; nenhum "não".
  - Pacote contado só pelo código de cima: conta com "?", bairro e parada saem do texto.
  - Letras R, C e A lidas no aparelho, a primeira vez para C e A.
  - CEP lido sem a âncora, dentro da mira, em várias etiquetas onde "Endereço:" não foi achado — os pacotes que a tabela vai resolver.
  - 200–450 ms por leitura; 8,4 s na primeira, com o aquecimento do OCR.
  - Daqui saiu a 8c: o pacote incompleto mostrado de novo não ganhava outra leitura.
  - Falta a confirmação visual de três passos (1D fora da mira não conta; só a chave da DANFE não faz nada; cantos do 1D no desenho de depuração) e o S21.

- [x] **10. A mira pelo espaço que sobra**
  A mira passa a ser calculada pelo que o cartão e o painel ocupam de fato.
  - Aceite:
    - Em `scanFrame.dart`:
      - `typedef ScanGeometry = ({Size view, Rect window})`;
      - `ScanFrame.measured({required ValueListenable<ScanGeometry> geometry})`, ao lado do construtor de `insets`, que sai na 16;
      - `OutsideWindowClipper` com `super(reclip:)` e `_BorderPainter` com `super(repaint:)`;
      - `windowFor` (L35) com guarda para área livre vazia: o retângulo sai com tamanho zero, nunca negativo;
      - as cores do fosco e da borda vêm do `ReaderTone`.
    - `lib/widget/readerLayout.dart` é novo: `ReaderLayout({required camera, required ValueNotifier<ScanGeometry> geometry, required bool overlay, top, bottom, mark, message, debug})`, sobre um `CustomMultiChildLayout`. O delegado:
      - mede o cartão, até 30% da altura;
      - mede o painel, até deixar `minWindow` = 120 para a mira;
      - calcula a janela (chave `mira`) por `windowFor`;
      - escreve `geometry.value` no `performLayout`.
    - **Só ouvintes de pintura** (`reclip`, `repaint`) ouvem esse notifier. Um `ValueListenableBuilder` nele agendaria build durante o layout.
    - `overlay: false` é a câmera com erro:
      - esconde a mira, o `top` e o `mark`, e põe `message` no espaço acima do painel;
      - o `bottom` fica sempre que vier; quem decide é a tela (16).
    - A câmera é sempre o primeiro `LayoutId`, para o elemento do `MobileScanner` sobreviver às trocas.
    - Plano B, se o padrão não passar na revisão: overlay medido com `setState` depois do quadro. Custa um quadro de atraso, e o `ScanFrame` fica intacto.
  - Verificar: `flutter test test/widget/scanFrame_test.dart test/widget/readerLayout_test.dart`. Montagem: topo e painel com altura que cresce com o `textScaler` (1, 2 e 3), numa tela de 390×844 com padding 47/34. Espera-se:
    - a mira nunca passa por baixo do painel nem por cima do cartão;
    - a mira encolhe de 1 para 2, e nunca fica abaixo de 120 em 3;
    - `geometry.value.window` é o retângulo desenhado de `mira`;
    - com `overlay: false`, `message` termina acima do painel e a mira não é desenhada;
    - `takeException()` nulo;
    - os testes de hoje de `windowFor` verdes sem edição.
  - Arquivos: `lib/widget/scanFrame.dart`, `lib/widget/readerLayout.dart`, `test/widget/scanFrame_test.dart`, `test/widget/readerLayout_test.dart`

- [x] **11. O cartão do topo**
  Um cartão de altura fixa, que já mostra a leitura enquanto o OCR trabalha.
  - Aceite:
    - `lib/widget/readerCard.dart` é novo:
      - `ReaderCardData`, nos estados `idle`, `reading(id)`, `read(entry)`, `repeated(entry)`, `removed(id)` e `rejected`;
      - `ReaderCard({required data, required ValueChanged<String> onCountAgain})`, com a chave `cartao`.
    - Duas linhas fixas em **todo** estado: título e subtítulo com `maxLines: 1`, e altura mínima 48. Se a altura mudasse com o que o cartão diz, a mira pularia enquanto o entregador mira.
    - O que cada estado mostra:
      - `reading`: badge `pending`, "…00001" e "lendo a etiqueta";
      - `read`: badge, bairro ("Sem bairro", ou "X ou Y?" num conflito), final do envio e a linha de `bairroSourceLine`;
      - `repeated`: "Já lido · …";
      - `removed`: "Tirado da carga · …00001", com "Contar de novo" (chave `contar-de-novo`);
      - `rejected`: "Não é etiqueta do Mercado Livre". O texto sai de cima do painel (`packageReader.dart:553–564`), onde mudava a altura dele.
    - A superfície segue a ênfase, com as cores do `ReaderTone`:
      - A é cheio, com "AGÊNCIA" em caixa alta;
      - C tem véu;
      - R, "?" e os estados neutros ficam em `GlassSurface(blur: 0)`.
    - `PackageTypeBadge` passa a `badgeColors` e ganha a variante `pending`, com uma ampulheta **estática**: um spinner prenderia o `pumpAndSettle`.
  - Verificar: `flutter test test/widget/readerCard_test.dart`. Testes:
    - "lendo" e o final do envio aparecem;
    - cada linha de origem aparece;
    - o A está cheio, conferido pela ênfase exposta ou por chave, nunca pela cor do pixel;
    - a altura é a mesma nos seis estados, no mesmo `textScaler`.
  - Arquivos: `lib/widget/readerCard.dart`, `lib/widget/packageCounterBar.dart`, `test/widget/readerCard_test.dart`

- [x] **12. A lista**
  Busca, desfazer e correção de letra e bairro na própria linha.
  - Aceite:
    - `PackageListFilter` (L11) ganha `aConferir`, com o rótulo "A conferir"; `_passes` usa `entry.needsCheck`.
    - Os chips ganham contagem ("Todos 87", "A conferir 6", "A 5"…). O chip de zero fica escondido, a não ser o selecionado.
    - A busca (chave `busca-pacote`, teclado numérico, só dígitos) usa `id.contains`, não `endsWith`: a linha não some enquanto se digitam os últimos dígitos.
    - Deslizar uma linha:
      - guarda `session[id]` antes de `onRemove`;
      - mostra uma barra **dentro da folha** (chave `desfazer`): "Pacote …00001 tirado da carga · Desfazer". Um `SnackBar` sairia no `Scaffold`, por baixo da folha;
      - o vermelho do deslize vem do `ReaderTone`.
    - Tocar na linha a abre no lugar, e o `PopupMenuButton` (L155–172) sai. Na linha aberta:
      - a letra, por `SegmentedSelector<PackageType?>` no tom `light`, porque a folha é branca;
      - num conflito, os dois candidatos com a origem de cada um (`conflictKind` da 7c: "X · na etiqueta", "Y · pelo CEP", ou "lido em outro quadro"), do mesmo tamanho e sem padrão, mais "Outro bairro…";
      - em `cepOnly`, "Confirmar Y";
      - sem bairro, ou com cidade que não bate, 'lido "X"' e "Escolher bairro…";
      - nos outros casos, "Trocar bairro…".
    - A linha corrigida fica na lista, esmaecida e com "conferido", até trocar o filtro ou fechar. Um toque errado se desfaz tocando de novo, como nos favoritos.
    - `Future<String?> showBairroPicker(BuildContext context, {String? current, RegionCity? city})` entra em `selectAdress.dart`, com escolha única, ao lado do `showBairrosMultiSelect`, que fica intocado. É um **diálogo ou uma rota cheia**, nunca uma folha sobre a folha da lista, e oferece primeiro a lista da cidade do CEP (`cityOfCep(entry.cep)`).
    - `PackageList` (L55) ganha `required onSetBairro` e `required onRestore`.
    - Em `packageReader.dart`:
      - `_setBairro`;
      - `_restore`, que faz `_session.restore(entry)` **e** `_removed.remove(id)` no mesmo `setState`. Sem isso, o pacote que voltou mostra "Tirado da carga" sempre que a câmera o vê, porque `_onDetect` olha `_removed` antes da sessão (L156–158);
      - a chamada da lista (L381–386) com os callbacks novos e com `Padding(bottom: viewInsets)`, para o teclado da busca não cobrir as linhas.
    - Se `SegmentedSelector` com `selected: null` não desenhar "nenhum aceso", a letra vai em três botões simples. O seletor compartilhado não é tocado.
  - Verificar: `flutter test test/widget/packageList_test.dart`:
    - `_pump` (L27–45) com os callbacks novos;
    - "tocar na letra corrige o tipo" passa a tocar em `pacote-41111111111` e depois em `letra-41111111111-A`;
    - casos novos:
      - a busca filtra;
      - desfazer devolve o pacote;
      - o conflito mostra dois botões;
      - `cepOnly` confirma;
      - "conferido" fica até trocar o filtro;
      - o seletor de bairro abre como diálogo, com a cidade do CEP primeiro;
    - os outros cinco testes verdes sem edição.

    O "Já lido" depois do Desfazer é testado na tela, na 16.
  - Arquivos: `lib/widget/packageList.dart`, `lib/widget/selectAdress.dart`, `lib/screens/packageReader.dart`, `test/widget/packageList_test.dart`

- [x] **12b. Desfazer a escolha do conflito, e a mira de hoje acima do painel novo**
  Decidido depois das revisões da 12 e da 13.
  - Aceite:
    - Uma linha de conflito corrigida continua mostrando os **dois** candidatos enquanto fica na lista (esmaecida, "conferido"); tocar no outro troca a escolha. A lista guarda os candidatos que mostrou; a sessão não muda. É o "um toque errado se desfaz tocando de novo" valendo também para o bairro.
    - Em `packageReader.dart`, `_frameInsets` reserva embaixo a altura do painel novo (~250 em vez de 210), para a mira desenhada e a que decide não passarem por trás dele. É provisório: a 16 troca os insets pela mira medida da 10.
    - Os comentários de `packageSession.dart` que falam de "o último lido" e de "botões do cartão" passam a dizer o que a 13 decidiu: os botões respondem só pelo pacote do cartão.
  - Verificar: `flutter test test/widget/packageList_test.dart` (escolher X num conflito, depois tocar Y → Y; a linha continua com os dois) e `flutter test test/widget/scanFrame_test.dart`.
  - Arquivos: `lib/widget/packageList.dart`, `test/widget/packageList_test.dart`, `lib/screens/packageReader.dart`, `lib/Utils/packageSession.dart`

- [x] **13. O painel de baixo**
  "A conferir", a lanterna e os botões R/C/A grandes, na zona do polegar.
  - Aceite:
    - `PackageCounterBar` (chave `painel`) ganha:
      - `required bool? torchOn`, em que `null` quer dizer indisponível;
      - `required VoidCallback onTorch`;
      - `String? askLetterFor`;
      - `required void Function(String id, PackageType type) onPickType`.
    - As linhas, de cima para baixo:
      - total e paradas numa linha só (`maxLines: 1` com `FittedBox(scaleDown)`);
      - R, C, A e "?"; o chip "Bairros" (L132–143) sai;
      - "A conferir N" (chave `a-conferir`, abre `aConferir`), sempre presente, com "Nada a conferir" no zero;
      - a lanterna (chave `lanterna`, tooltip "Lanterna", desabilitada com `torchOn == null`) ao lado do Finalizar, que passa a `ConstrainedBox(minHeight: 48)`.
    - Com `askLetterFor`:
      - `PackageTypeButtons` (chaves `escolher-R/C/A`) cobre os chips e o "A conferir";
      - os botões mostram o final do envio ("Letra de …00001"), para o vínculo ficar visível;
      - as duas linhas cobertas ficam no lugar por `Visibility(maintainSize…)`, e a altura do painel não muda.
    - A superfície é `GlassSurface(blur: 0)`, com o conteúdo num `SingleChildScrollView`.
    - O `PackageTypeChip` passa a `chipColors` de `glass`, e `ReaderSurface.dark` sai: o chip só existe neste painel.
    - Todas as cores do painel saem do `ReaderTone`, inclusive o texto do total e das paradas (L97, L101) e o verde do Finalizar (L156–157): branco sobre o vidro claro some. `grep -nE "Colors\.|Color\(0x" lib/widget/packageCounterBar.dart` só imprime `Colors.transparent`.
    - Em `packageReader.dart`, só o necessário para compilar sem botão duplicado:
      - a lanterna sai da AppBar (L486–497);
      - o painel recebe o estado do controller por um `ValueListenableBuilder`; `torchOn` é nulo até a câmera rodar, porque `toggleTorch` lança `controllerUninitialized` antes disso;
      - os botões R/C/A saem do cartão (L672–695).
    - `askLetterFor` é o pacote do cartão, e só ele: `_flash` é uma leitura (`_FlashKind.read`), e esse pacote está sem letra. Ler outro pacote, repetido ou removido, tira os botões. "O último lido sem letra" poria a agência num pacote que já saiu da mão: um palpite de letra por outra via.
  - Verificar: `flutter test test/widget/packageCounterBar_test.dart test/unit/packageStyle_test.dart`:
    - `_pump` (L25–40) com os argumentos novos;
    - "R, C, A e bairros têm o mesmo tamanho" vira R, C, A e "?", com uma sessão que tenha um "?";
    - "bairros conta só os achados" vira "A conferir conta as cinco razões, cada pacote uma vez";
    - a lanterna é descendente do painel e fica desabilitada sem câmera;
    - com `askLetterFor`: `escolher-A` achado, o final do envio à vista, `chip-R` fora do hit test e o retângulo do painel igual;
    - o painel tem a mesma altura com 1 e com 100 pacotes.

    A regra do `askLetterFor` na tela é testada na 16.
  - Arquivos: `lib/widget/packageCounterBar.dart`, `lib/screens/packageReader.dart`, `lib/Utils/packageStyle.dart`, `test/widget/packageCounterBar_test.dart`, `test/unit/packageStyle_test.dart`

- [x] **14. A revisão**
  R, C e A como os três números grandes do topo, o que falta conferir acima de tudo, e um rascunho que sobrevive à ida até a lista.
  - Aceite:
    - `_typeSummary` (L102–106 e L252–256) vira três números grandes de largura igual (chaves `total-R/C/A`). Só a cor da ênfase muda entre eles.
    - O bloco `_unmatched` (L207–247) vira "A conferir" (chave `a-conferir`), acima de Pacotes e Paradas (L110–116):
      - uma linha por razão não zero: `grupo-semBairro`, `grupo-conflito`, `grupo-cepSemConfirmacao`, `grupo-cidadeNaoBate` e `grupo-semLetra`;
      - as frases de hoje ficam: "1 pacote sem bairro reconhecido" e '"X", que não está na lista';
      - o âmbar (L217) vem do `ReaderTone`.
    - O rascunho:
      - `ReviewDraft { removed, added, packages, stops, sessionTotal, sessionStops }` guarda o que o entregador mudou;
      - `PackageReview` ganha `onOpenList`, que hoje não existe (o construtor, L18–24, só tem `session`, `previousBairros`, `onSave` e `onBack`), do tipo `void Function(PackageListFilter, ReviewDraft)?`, e `initialDraft`;
      - a revisão parte da sessão e aplica o rascunho: bairro tirado continua tirado enquanto existir, e bairro posto continua posto;
      - um número digitado volta se o total (ou as paradas) da sessão não mudou. Se mudou, o campo mostra o da sessão com "era N".
    - Com `onOpenList` nulo, as linhas não são tocáveis, e a revisão continua montável sem a lista até a 17.
    - Salvar com conflito pendente é permitido: o pacote só fica sem bairro, que é o "nunca resolvido sozinho".
  - Verificar: `flutter test test/widget/packageReview_test.dart`:
    - "abre com o que a leitura contou" passa a olhar `total-R/C/A` em vez de `'R 3  ·  C 0  ·  A 1'`;
    - os outros oito verdes sem edição;
    - tocar num grupo chama `onOpenList(aConferir, rascunho)`, com o que foi mudado em Editar;
    - com um rascunho que tirou Meireles, a revisão abre sem Meireles;
    - com o total da sessão diferente do rascunho, aparece "era N".
  - Arquivos: `lib/widget/packageReview.dart`, `test/widget/packageReview_test.dart`

- [x] **15. A câmera negada em pt-BR**
  Uma tela de erro própria, com "Abrir ajustes", no lugar do erro do plugin em inglês.
  - Aceite:
    - `lib/widget/cameraError.dart` é novo, com:
      - `enum CameraProblem { denied, unsupported, failed }`;
      - `cameraProblemOf(MobileScannerErrorCode)`: `permissionDenied` → denied, `unsupported` → unsupported, o resto → failed;
      - `CameraErrorView({problem, onOpenSettings, onRetry, onBack})`.
    - Os textos, com frases e cores de `packageStyle`/`ReaderTone`:
      - negada: "Sem acesso à câmera", uma dica por plataforma e "Abrir ajustes" (chave `abrir-ajustes`);
      - sem suporte: "Câmera indisponível";
      - falha: "A câmera não abriu" e "Tentar de novo" (chave `tentar-de-novo`);
      - "Voltar" em todos (chave `voltar`).
    - Nunca mostra `errorDetails.message`, que é inglês e técnico.
    - `onBack` é de quem monta a tela, e o leitor passa `Navigator.maybePop` (16). Um `pop` direto passaria por cima do `PopScope` e descartaria a leitura sem perguntar.
    - `lib/services/appSettings.dart` é novo: `openAppSettings()` chama `Geolocator.openAppSettings()` direto. `location.dart` e o teste dele não mudam.
    - Nenhuma dependência, Kotlin, Swift ou `pbxproj` novos.
  - Verificar: `flutter test test/widget/cameraError_test.dart`. Testes:
    - `cameraProblemOf` sobre todos os códigos;
    - os botões certos para cada problema;
    - nenhum texto com "permission".
  - Arquivos: `lib/widget/cameraError.dart`, `lib/services/appSettings.dart`, `test/widget/cameraError_test.dart`, `lib/Utils/packageStyle.dart` (as frases e uma tinta clara para o fundo preto da câmera, que não pode ser a `darkInk` que sai na 13)

- [x] **16. A tela montada**
  A tela da câmera passa a ser o `ReaderLayout`, com cartão, painel e erro próprio.
  - Aceite:
    - O `build` (L473–577) fica sem AppBar e ganha `AnnotatedRegion(SystemUiOverlayStyle.light)`.
    - Um `ValueListenableBuilder<MobileScannerState>` recebe o `MobileScanner` como `child`, montado **uma vez**. Ele nunca é remontado: o `dispose` dele para o controller, e em debug o `initState` força a plataforma a parar. Remontar deixa a câmera preta.
    - `ReaderLayout(overlay: state.error == null, …)` monta:
      - no topo, o voltar (`GlassCircleButton` com `blur: 0` e `Navigator.maybePop`, que passa pelo `PopScope`), a depuração em `kDebugMode` e o `ReaderCard`;
      - o painel, presente sem erro **ou** com a sessão não vazia. Finalizar funciona com a câmera morta, porque a revisão já a para. Com 87 pacotes lidos, um `start` que falha na volta do app do ML não pode deixar só "Tentar de novo" e "Voltar";
      - em `message`, a `CameraErrorView` com `onBack: Navigator.maybePop`; o `errorBuilder` do plugin desenha só o fundo;
      - o ✓/✗ e o pintor de depuração.
    - O estado "lendo":
      - entra no `_onDetect` antes de `_inFlight` (L175), só para pacote que ainda não está na sessão;
      - é posto direto num `setState` que não toca em `_mark`. Pelo `_show` (L341–345), todo pacote novo piscaria ✗ antes do ✓;
      - contar, ✓ e vibração continuam em `_record`.
    - A mira do `identityFrom` e do `readLabel` passa a ser `coverToFrame(_geometry.value.window, …)`.
    - `_startCamera()` pula se a câmera está rodando ou iniciando, e captura `MobileScannerException`. Hoje L129 e L436 podem lançar `controllerInitializing` sem ninguém pegar.
    - `didChangeAppLifecycleState` (L124):
      - o caminho de hoje fica: com permissão, `resumed` → `_startCamera()` se `!_reviewing`, e `inactive` → `stop`;
      - ganha **um ramo a mais**, antes da checagem de `hasCameraPermission`: com o erro `permissionDenied` e depois do toque em "Abrir ajustes", `resumed` religa a câmera;
      - religar a cada `resumed` mostraria o diálogo de permissão do Android em laço, porque o próprio diálogo causa `inactive` → `resumed`.
    - Saem `_frameInsets` (L583–588), `_flashCard` e `_card` (L590–705), o texto recusado acima do painel e o construtor de `insets` do `ScanFrame`.
    - `ScanMark`, o pintor de depuração e o fundo da tela tiram as cores do `ReaderTone`.
    - O construtor ganha `this.onOpenSettings`, usado como `widget.onOpenSettings ?? openAppSettings`, a costura de `stationsScreen.dart:780`.
  - Verificar: `flutter test test/widget/packageReader_test.dart`, arquivo novo.
    - A montagem:
      - um `MobileScannerPlatform` falso, **estendido** como no teste do próprio `mobile_scanner` 7.4.0: `start` contável e capaz de lançar, `buildCameraView` → `ColoredBox`, `barcodesStream` controlável;
      - `setUpAll` guarda a instância original, e `tearDown` a devolve e chama `MobileScannerController.resetPlatformSessionOwner()`;
      - as capturas usam ids fictícios e bytes sintéticos, nunca foto de etiqueta;
      - uma captura sem imagem conta na hora (L168–172).
    - Casos:
      - negada → "Sem acesso à câmera", sem `cartao`;
      - "Abrir ajustes", depois `paused` → `resumed` → `start` chamado duas vezes; sem o toque, uma vez só;
      - câmera rodando, `inactive` → `resumed` → `stop` uma vez e `start` duas;
      - durante a revisão, `resumed` não chama `start`;
      - sessão com um pacote e `start` lançando `genericError` → `finalizar` presente, e `voltar` abre o diálogo de descarte;
      - captura de um pacote novo com imagem e `pump()` → "…00001" e "lendo", sem `marca-nao-contou`. Nunca `pumpAndSettle` com leitura em voo: a escrita do arquivo temporário não termina no `FakeAsync`, e isso segura o "em voo" sem simular o OCR;
      - com o canal `iter/ocr` simulado (linhas sintéticas) e `runAsync` para o arquivo temporário: A sem letra, depois B com R → `escolher-A` ausente; A sem letra, depois B já lido → ausente;
      - remover pela lista, tocar em Desfazer e repetir a captura → "Já lido", não "Tirado da carga";
      - `lanterna` dentro de `painel`.
    - `scanFrame_test`: "não intercepta toque" (L44–56) passa para `ScanFrame.measured`, com a mesma asserção de `IgnorePointer`.
    - `readerLayout_test`: o `ReaderCard` e o `PackageCounterBar` reais em `textScaler` 1, 2 e 3, e tocar em `finalizar` com o fosco montado chama `onFinish`.
    - `flutter test test/widget/` inteiro.
  - Arquivos: `lib/screens/packageReader.dart`, `lib/widget/scanFrame.dart`, `test/widget/packageReader_test.dart`, `test/widget/scanFrame_test.dart`, `test/widget/readerLayout_test.dart`

- [x] **17. Lista e revisão ligadas**
  A revisão leva à lista filtrada e volta, sem folha dentro de folha e sem perder o que foi mudado.
  - Aceite:
    - `_openList` (L372) vira `_listSheet(filter)` mais o envelope do `_sheetOpen`.
    - `_openReview` (L393–438) vira um laço sobre `_ReviewExit { save(load), back, fix(filter, draft) }`. No `fix`:
      - a revisão fecha;
      - a lista abre já filtrada, com a câmera **ainda parada**;
      - uma revisão nova é montada a partir da sessão, com `initialDraft: draft` (14).

      Assim não há folha dentro de folha nem total velho. E uma correção feita em Editar não volta em silêncio para `adress` e `pacotesPorBairro`.
    - `await _inFlight` continua antes de tudo.
  - Verificar: `flutter test test/widget/packageReader_test.dart`:
    - Finalizar → revisão → `grupo-semLetra` → lista em "A conferir" → corrigir a letra → fechar → revisão com um grupo a menos, sem o `start` da câmera chamado no meio;
    - Editar tira Meireles → "A conferir" → corrigir → a revisão nova continua sem Meireles.
  - Arquivos: `lib/screens/packageReader.dart`, `test/widget/packageReader_test.dart`

  **Checkpoint C:**
  - `flutter test` inteiro e `flutter analyze`.
  - Cores num lugar só: `grep -nE "Colors\.|Color\(0x" lib/screens/packageReader.dart lib/widget/{readerCard,readerLayout,packageCounterBar,packageList,packageReview,cameraError,scanFrame}.dart` não imprime nada além de `Colors.transparent`.
  - Aparelhos: iPhone por cabo (Developer Mode; `kill -USR1 <pid>` faz hot reload, e mudança no canal nativo pede um run novo) e S21. Conferir:
    - com a fonte do sistema no máximo, a mira encolhe e nunca passa por baixo do painel;
    - "lendo" aparece na primeira leitura (~2,5 s de aquecimento do OCR);
    - a lanterna fica no polegar;
    - câmera negada → "Abrir ajustes" → voltar. No S21, a câmera abre sem o diálogo em laço. No iOS, mudar a permissão mata o app, e reabrir o leitor basta, porque a sessão estava vazia;
    - a barra de status continua legível sem AppBar;
    - **o vidro claro, visto num lugar escuro, decide a escolha do vidro.** Se ofuscar, a saída é opacidade ou tinta no `ReaderTone`, nunca um vidro escuro novo.

  **Rodado em parte, em 2026-11-26** (iPhone 13, iOS 27.2.1, por cabo, debug):
  - Passou: `flutter test` (2137 verdes, só o `widget_test.dart` de sempre), `flutter analyze` sem erro nem aviso, o grep das cores limpo. No aparelho: a barra de status legível sem AppBar, a mira entre o cartão e o painel (fonte padrão), a lanterna no canto do painel, o conflito "Joaquim Távora ou Aldeota?" indo para "A conferir", e nenhuma exceção no log.
  - Visto e corrigido: "A 0" em vermelho cheio → tarefa 17c.
  - **Não visto:** fonte no máximo, "lendo" na primeira leitura, o vidro claro no escuro, câmera negada → "Abrir ajustes". O iPhone pausou a carga por superaquecimento (cabo + depuração + câmera) antes deles. No S21 (2026-11-27) o `flutter run` desinstalou o iter da Play e a conexão caiu logo depois de abrir: nenhum item visto.
  - Os itens não vistos vão para a 25, com build de release instalado uma vez e usado sem cabo (eles não precisam do log de depuração).

  **S21, em 2026-12-14** (SM-G991B, debug por cabo, com a 17c):
  - Os cinco itens que faltavam, feitos pelo Wesley: câmera negada → "Abrir ajustes" → voltar, "lendo", contadores no zero, fonte no máximo e vidro no escuro. Segundo ele, passaram. No log, a câmera voltou com permissão e não houve exceção do leitor.
  - Tirar a permissão nos Ajustes **mata o processo** também no Android, não só no iOS: o `flutter run` perde a conexão, e `flutter attach` volta a ela.
  - Fonte no máximo (escala 2,0): ele viu estouro em todas as telas. O único que o log identifica é o selo de status de `routeCard.dart:207`, na lista de rotas, fora do leitor. O Flutter só detalha o primeiro estouro, e os outros cinco saíram sem o widget. Fica como dívida fora desta spec.
  - **Primeiro dado do Android para a 25**: 7 leituras, de 546 a 1563 ms (a primeira, com o aquecimento). O código de cima contou 3 pacotes, "1D=QR sim" em 3 etiquetas R, e a tabela deu bairro (`both` e `cepOnly`). Foi a primeira vez do código de cima e da tabela num Android. C e A não foram lidos, e 7 leituras não medem taxa nenhuma.

**O download, antes da 18 (Wesley).** Cadastro e download em https://www.cepaberto.com/downloads/new: Ceará, partes 1–5, e cidades (`cities.csv`). Descompactar na pasta da régua, fora do repositório, e anotar a data. Ela vira o `--baixado-em` da 24 e o "baixado em" do cabeçalho do asset.

- [x] **17b. A sessão esvaziada na lista da revisão volta para a câmera**
  Decidido pelo Wesley em 2026-11-19, depois das revisões da 16 e da 17.
  - Aceite:
    - No `fix` do laço da revisão, se a sessão ficou vazia quando a lista fecha, o laço não abre uma revisão de 0 pacotes: sai como `back` ("Voltar a ler") e a câmera volta a ler.
    - Com pelo menos um pacote, nada muda: a revisão nova abre com o rascunho.
    - Ficam como estão, também por decisão dele: os botões R/C/A somem quando o cartão mostra um QR que não é do Mercado Livre, e o painel mantém "Letra de …" com a câmera em erro.
  - Verificar: `flutter test test/widget/packageReader_test.dart`: Finalizar → revisão → "A conferir" → tirar o único pacote na lista → fechar → nenhuma revisão aberta, `start` da câmera chamado de novo uma vez, e o cartão de volta.
  - Arquivos: `lib/screens/packageReader.dart`, `test/widget/packageReader_test.dart`

- [x] **17c. O zero não acende**
  Visto no iPhone, no checkpoint C (2026-11-26): o painel mostrava "A 0" em vermelho cheio, porque o destaque vinha só do tipo (`emphasisOf`). Aprovado pelo Wesley em 2026-12-14.
  - Aceite:
    - `counterEmphasis(type, count)` em `packageStyle.dart`: com 0 pacotes, o contador fica `normal`, como o R; a partir de 1, o destaque do tipo. Vale para o A e para o C, uma regra só. É o mesmo motivo de o "?" só aparecer quando existe: um vermelho que acende sempre ensina a ser ignorado.
    - Só a cor muda: o chip mantém o tamanho e o lugar quando o primeiro A chega.
    - O cartão de cima e a revisão continuam com `emphasisOf`: ali sempre existe um pacote.
  - Verificar: `flutter test test/unit/packageStyle_test.dart test/widget/packageCounterBar_test.dart`. O teste "o zero não acende, e o primeiro acende no lugar" falha com `emphasisOf(type)` no painel (conferido).
  - Arquivos: `lib/Utils/packageStyle.dart`, `lib/widget/packageCounterBar.dart`, `test/unit/packageStyle_test.dart`, `test/widget/packageCounterBar_test.dart`, `docs/specs/leitor-de-pacotes-2.md`

- [x] **18. A tabela de CEPs, com TSV escrito à mão**
  O parse do asset e o nome dos Correios → lista, testados com linhas inventadas. É a primeira tarefa depois do download.
  - Aceite:
    - Em `cepTable.dart`:
      - `class CepEntry { cep, city, correiosBairro, street; String? get bairro; bool get coversLocality }`. `bairro` é derivado por `bairroFromCorreios` a cada leitura, então mexer na lista ou nos apelidos nunca pede regerar o asset;
      - `class CepTable { factory CepTable.parse(String tsv); operator [](String? cep); length; entries; header; malformedLines }`, sobre um `Map<int, CepEntry>`. Num CEP duplicado, fica o primeiro, e o outro conta em `malformedLines`;
      - `stripCorreiosQualifier`, que tira só o parêntese final;
      - `bairroFromCorreios(RegionCity city, String name, {overrides = correiosOverrides})`. Tira o qualificador e tenta, nesta ordem, `correiosOverrides` (**antes** do exato), o exato em `bairroKeysOf` e `correiosAliases`. **Nunca o aproximado**;
      - `const cepAbertoNotice`.
    - Em `bairros.dart`:
      - `correiosOverrides` (`Map<RegionCity, Map<String, String>>`), só para o caminho da tabela, com São João do Tauape → Tauape em Fortaleza;
      - `correiosNamesWithoutBairro` (`Map<RegionCity, Set<String>>`), vazio, para a 21 preencher.
  - Verificar: `flutter test test/unit/cepTable_test.dart test/unit/bairros_test.dart`, só com CEPs fictícios. Testes:
    - o parse:
      - linhas `#` e vazias são puladas;
      - linha de 3 campos e CEP de 7 dígitos contam como malformadas;
      - bairro vazio → `correiosBairro` nulo;
      - logradouro vazio → `coversLocality`;
    - `bairroFromCorreios`:
      - "Rodolfo Teófilo";
      - "Dionisio Torres", a grafia do CEP Aberto → "Dionísio Torres";
      - "Toco (Jurema)" em Caucaia → "Toco";
      - "Ellery" e "Sapiranga-Coité";
      - "Centro" nas três cidades;
      - "Meirelles" → `null`: o aproximado, nunca. Fica no lugar do "Catuana" da spec, que o D5 traz para a lista;
      - "Área Rural de Caucaia" → `null`;
      - "São João do Tauape" → "Tauape";
    - um override injetado (`{fortaleza: {'Papicu': 'Aldeota'}}`) vence o exato;
    - uma invariante nova: todo alvo de override está na lista da cidade.
  - Arquivos: `lib/Utils/cepTable.dart`, `lib/Utils/bairros.dart`, `test/unit/cepTable_test.dart`, `test/unit/bairros_test.dart`

- [x] **19. A evidência do CEP: a tabela e a rua**
  `readLabel` passa a consultar a tabela e a conferir a rua, só no bloco do endereço do destinatário.
  - Aceite:
    - `streetSeen` confere a rua **só no bloco do endereço do destinatário**, por geometria:
      - com âncora, nas linhas de `_addressOf` (L312–334);
      - sem âncora, nas linhas logo acima da linha do CEP rotulado: alinhadas à esquerda dela (a tolerância `lineHeight * 1.5` de L324), contíguas (a folga `lineHeight * 1.2` de L327) e no máximo três;
      - linha com o centro fora da mira não conta.
    - Palavras que nunca confirmam:
      - as do molde da etiqueta: endereco, complemento, cidade, destino, fortaleza, caucaia, maracanau, ceara, despachar, venda, retira e referencia;
      - as de tipo: Rua, Avenida, Travessa, Alameda, Rodovia, Estrada, Praça…;
      - as de título: Doutor, Padre, Senador, Presidente, Coronel…
    - A rua confirma com **duas** palavras distintas do logradouro, de 4 letras ou mais depois de `normalizeKey`, encontradas no bloco. Rua com menos de duas palavras que contam nunca confirma e fica `cepOnly`, o lado de mais marca.
    - `readLabel({…, CepTable? ceps})` encadeia: o CEP (2), a cidade (3), o nome na cidade (4) e `ceps?[cep]`. Daí saem `cepBairro`, `street` e `streetConfirmed`, e a origem desta leitura, por `decideBairro` (6).
    - O pacote vira parada própria quando `entry?.coversLocality ?? isDistrictCep(cep)`.
    - O lado do CEP é uma unidade: `cep`, `cepBairro`, `street` e `streetConfirmed` vêm sempre da **mesma** leitura, a primeira que trouxe um CEP. Hoje (7) cada campo pega o primeiro não nulo, então o CEP de uma leitura pode ficar ao lado da rua de outra. Uma leitura posterior com outro valor de CEP:
      - com bairro pela tabela diferente → conflito, como qualquer discordância do mesmo lado;
      - com o mesmo bairro → nada muda;
      - se a primeira não estava na tabela e a nova está → a unidade inteira passa a ser a da nova, mas no máximo `cepOnly`, porque dois CEPs lidos para o mesmo pacote quer dizer que um deles está errado.
    - Teste: leitura 1 com um CEP fora da tabela, leitura 2 com outro CEP na tabela e a rua confirmada → `cepOnly`, com `cep` e `street` da leitura 2.
    - Com `ceps: null`, bairro, texto lido, letra e parada saem iguais aos da 7 em todos os fixtures.
  - Verificar: `flutter test test/unit/packageLabel_test.dart`, com tabelas de teste inline e CEPs fictícios. Testes:
    - critério 1: foto1, foto2 e as duas fotos novas sem as linhas do endereço, com a do CEP e com a mira → o bairro certo, `cepOnly`; com o endereço inteiro → `both`;
    - o dígito errado, com duas linhas feitas à mão e soltas de qualquer fixture (CEP n → Henrique Jorge, CEP n+10 → Pici): o texto "Henrique Jorge" com o CEP vizinho → conflito;
    - foto1 sem o endereço, contra tabelas cuja rua é "Rua Ceará" e "Rua Paula Ney" → `cepOnly`, nunca `cepStreet` (as duas caem pela regra das duas palavras);
    - foto1 sem o endereço, contra uma tabela cuja rua é feita de duas palavras do sobrenome do destinatário da foto1 (packageLabel_test.dart:55–56), as duas com 4 letras ou mais → `cepOnly`. As duas palavras estão dentro da mira e fora do bloco do endereço: sem as linhas do endereço, a linha do nome fica a ~3 alturas de linha do CEP e não é contígua. Só este caso falha se `streetSeen` ler o quadro inteiro. O nome não é copiado para a spec;
    - as fotos novas sem o rótulo "Endereço:", com a rua fictícia delas na tabela → `cepStreet`;
    - a rua de uma vizinha fora da mira não confirma;
    - um CEP de logradouro vazio na tabela vira parada própria.
  - Arquivos: `lib/Utils/packageLabel.dart`, `test/unit/packageLabel_test.dart`

- [x] **19b. Dois lados que discordam sempre marcam**
  Três ajustes que as revisões da 19 acharam, aprovados pelo Wesley em 2026-11-19. Os três só acrescentam marca: nenhum faz um bairro errado passar sem aviso.
  - Aceite:
    - **Bairro impresso sem âncora.** No bloco sem "Endereço:" (as linhas que `streetSeen` lê acima do CEP), se uma linha casa **exato** com um nome da lista da cidade do CEP e esse nome é diferente do bairro da tabela, a leitura fica no máximo `cepOnly`, mesmo com a rua confirmada. É a regra do "Nome antigo" estendida ao caso sem âncora (a redivisão de Maracanaú: etiqueta Santo Sátiro, tabela Acaracuzinho). O mesmo teste fecha a rua com nome de bairro confirmando um CEP lido errado.
    - **Dois CEPs, as duas ordens.** Quando o mesmo pacote recebe dois valores de CEP diferentes, ele fica no máximo `cepOnly`, qualquer que seja a ordem. Hoje só "primeiro fora da tabela, depois na tabela" marca; "primeiro na tabela com a rua, depois outro fora dela" fica `cepStreet`.
    - **A parada nesse caso.** Com dois valores de CEP diferentes no mesmo pacote, `stopKey` vira nulo: o pacote é parada própria. O erro vai para mais paradas, nunca junta dois endereços.
    - Fica como está: o primeiro CEP na tabela com bairro fora da lista conta como "fora da tabela" (os dois caminhos marcam).
  - Verificar: `flutter test test/unit/packageLabel_test.dart test/unit/packageSession_test.dart`, com tabelas inline e CEPs fictícios:
    - sem âncora, "Papicu" impresso acima do CEP, tabela diz Aldeota com a rua confirmada → `cepOnly`; com o bairro impresso igual ao da tabela → `cepStreet` (os fixtures sem rótulo da 19 continuam `cepStreet`, sem edição);
    - CEP A na tabela com a rua (`cepStreet`), depois CEP B fora da tabela → `cepOnly`; a ordem inversa continua `cepOnly`;
    - dois CEPs diferentes → `stopKey` nulo; o mesmo CEP duas vezes → a parada de sempre.
  - Arquivos: `lib/Utils/packageLabel.dart`, `lib/Utils/packageSession.dart`, `test/unit/packageLabel_test.dart`, `test/unit/packageSession_test.dart`

- [x] **19c. O bairro impresso sem âncora, no leiaute real**
  A revisão da 19b mostrou que a regra "uma linha inteira casa exato" quase nunca dispara: na etiqueta real o bairro vem depois da vírgula, na linha da rua, e quebra para a linha de baixo ("…, Rodolfo" / "Teófilo"). Nas duas etiquetas anonimizadas, sem "Endereço:" e com a tabela dizendo outro bairro, o resultado ainda é `cepStreet`, sem marca. O que o Wesley aprovou foi a intenção, "marcar como já acontece quando a etiqueta tem Endereço:", e esta tarefa faz a 19b cumprir isso.
  - Aceite:
    - No bloco sem âncora (as mesmas linhas de `streetSeen`, dentro da mira), as linhas são juntadas como `_addressOf` junta as da âncora, e o texto depois da última vírgula é comparado com a lista da cidade do CEP; depois, cada linha inteira. Se dois textos derem nomes diferentes, vale o que discorda do bairro da tabela (só acrescenta marca).
    - O casamento é o da cidade do CEP: exato, os apelidos da cidade e, **só para a marca**, a tolerância da cidade (`_onlyNear`, o único candidato), a mesma que o caminho com âncora já usa. O OCR que lê "Hentque Jorge" no lugar de "Henrique Jorge" ainda é o bairro impresso. Um nome parecido nunca vira o bairro do pacote: ele só decide se a leitura fica no máximo `cepOnly`. Igual ao da tabela → nada muda.
    - O bairro impresso continua sem virar o bairro da etiqueta e sem criar conflito, como na 19b.
    - Mudam, por decisão do orquestrador sobre a intenção aprovada (só mais marcas), dois testes existentes: o da 19b "só o nome exato marca: um parecido, não" ("Papicv" com a tabela Aldeota passa a ser `cepOnly`, com `printedBairro` Papicu), e a segunda asserção do da 19 "a rua de uma vizinha fora da mira não confirma" (com o quadro inteiro, a rua confirma e o "Centro" depois da vírgula marca: `cepOnly`). O ponto desse teste, a mira barrar a vizinha, continua na primeira asserção.
  - Verificar: `flutter test test/unit/packageLabel_test.dart test/unit/packageSession_test.dart`:
    - as duas etiquetas anonimizadas sem o rótulo "Endereço:", com a rua fictícia na tabela e a tabela dizendo outro bairro da lista → `cepOnly`; com a tabela dizendo o bairro impresso → `cepStreet`;
    - foto1 e foto2 sem o rótulo: `printedBairro` é o bairro delas;
    - bairro quebrado em duas linhas depois da vírgula → casa;
    - texto depois da vírgula que não chega perto de nome nenhum ("casa 2", "apto 101") → nenhuma marca nova;
    - os demais testes da 19 e da 19b passam sem edição.
  - Arquivos: `lib/Utils/packageLabel.dart`, `test/unit/packageLabel_test.dart`

- [x] **20. A ferramenta que gera o asset**
  `tool/cepTable.dart`, escrita para o formato do download e testada com um CSV inventado.
  - Aceite:
    - É o primeiro `tool/` do repositório, onde a spec já o põe. Uso: `dart run tool/cepTable.dart --cidades <cities.csv> --baixado-em AAAA-MM-DD [--colunas cep=0,logradouro=1,bairro=3,cidade=4] [-o saída] <ce.cepaberto_parte_*.csv…>`.
    - A entrada é CSV sem cabeçalho, posicional:
      - nas partes: `cep, logradouro, complemento, bairro, cidade_id, estado_id`;
      - em `cities.csv`: `cidade_id, nome, estado_id`.
    - Um `parseCsvLine` próprio, RFC 4180. Nada de pacote `csv`.
    - O que entra:
      - só as faixas de `cityOfCep`, conferidas contra o nome em `cities.csv` ("Fortaleza", "Caucaia", "… (Caucaia)", "Maracanaú");
      - `tidy`, função da própria ferramenta, em todo campo: `trim`, e todo `\s+` (tab, CR, LF, NBSP) vira um espaço. Um tab dentro do logradouro abriria uma coluna a mais no TSV;
      - linhas de bairro vazio ficam, porque ainda dão a rua e o sinal de distrito;
      - `complemento` é descartado.
    - A saída sai ordenada por CEP, em UTF-8 escrito como bytes, com LF e sem `DateTime.now()`: mesma entrada, mesmos bytes.
    - O cabeçalho ODbL tem quatro linhas `#`:
      1. o crédito e a URI da licença;
      2. "banco derivado, também sob a ODbL", com "baixado em <data>";
      3. as faixas;
      4. as colunas.
    - No stderr:
      - linhas lidas e contagem por cidade;
      - linhas descartadas, por motivo;
      - o **bloco do D5**: todo nome que `bairroFromCorreios` não casa e que não está em `correiosNamesWithoutBairro`, por cidade e por número de CEPs, pronto para colar.
    - Códigos de saída:
      - 64: uso errado;
      - 65: dado suspeito (mais de 0,5% malformado, cidade sem linha, ou marca de acento combinante, que `normalizeKey` não conhece);
      - 0: o resto.
    - `buildTsv(...)` é testável sem processo.
    - Só importa `dart:io`, `dart:convert`, `cepTable.dart` e `bairros.dart`, e usa `stdout`/`stderr`, não `print`.
    - `.gitignore` ganha `*.cepaberto_parte_*.csv` e `cities.csv`, para o download cru nunca entrar.
  - Verificar: `flutter test test/unit/cepTableTool_test.dart`, que importa `'../../tool/cepTable.dart' as tool`. Testes:
    - `parseCsvLine` com vírgula entre aspas, `""` e aspas desbalanceadas;
    - a tabela gerada de um CSV inventado de seis linhas, uma fora das faixas e uma de bairro vazio;
    - `tidy` com tab, CR e NBSP no meio do logradouro → um espaço só;
    - a guarda de pureza: o texto de `cepTable.dart`, `bairros.dart` e `text.dart` não contém `package:flutter` nem `dart:ui`. `dart run` não está no `flutter test`, e a ferramenta pararia de compilar sem ninguém ver.

    Mais:
    - `flutter analyze` com um `info` de `file_names` a mais, como os outros;
    - rodar sobre o download real sai com 0.
  - Arquivos: `tool/cepTable.dart`, `test/unit/cepTableTool_test.dart`, `.gitignore`

- [x] **21. A lista de bairros (D5)**
  Os nomes que a tabela e a etiqueta usam e a lista não tem, um por um, com o diff aprovado. A pergunta do Parque Santa Maria foi respondida (apelido de Santa Maria). No download de 2026-11-19, o bloco do D5 trouxe 20 nomes de Fortaleza, 17 de Caucaia e 3 de Maracanaú.
  - Aceite:
    - Cada nome do bloco do stderr da 20 vira um destes:
      - uma linha nova na lista da cidade (L21, L147 ou L202);
      - um apelido em `correiosAliases`;
      - um "conhecido sem bairro" em `correiosNamesWithoutBairro`.

      Rodar de novo até o bloco sair vazio. No espelho, entrariam 15 nomes de Fortaleza, 7 de Caucaia e 2 de Maracanaú.
    - Já decidido (ver "Decidido no plano"):
      - entram os nomes que a etiqueta imprime e a tabela não tem: Carrapicho, Santo Sátiro, Pajuçara Park, Parque Tropical, Senador José Afonso Sancho e Santa Edwiges;
      - entram os distritos de Caucaia: Catuana, Bom Princípio, Guararu, Mirambé, Tucunduba e Sítios Novos;
      - Boa Vista-Castelão vira apelido de Boa Vista;
      - Granja Lisboa (Caucaia), Área Rural de Caucaia e Área Rural de Maracanaú ficam como "conhecidos sem bairro";
      - os apelidos de grafia aparecem no diff para aprovação: Manuel Sátiro → Manoel Sátiro, Manoel Dias Branco → Manuel Dias Branco, Guajiru → Guajeru, Parque Genibaú → Genibaú e Parque São Gerardo → São Gerardo - Caucaia;
      - o Parque Santa Maria de Fortaleza vira apelido de Santa Maria (resposta de 2026-11-19).
    - **Aprovado pelo Wesley em 2026-11-19**, sobre o bloco do D5 do download de 2026-11-19 (é a aprovação nome por nome; o diff não pode ter nome fora desta lista):
      - Fortaleza, linhas novas (bairros oficiais que faltavam): Lagoa Redonda, Álvaro Weyne, Monte Castelo, Aracapé, Jóquei Clube, Novo Mondubim, Ancuri, Alto da Balança, Padre Andrade, Parquelândia, Coaçu, José Bonifácio, Jardim Cearense, Parque Presidente Vargas e Moura Brasil. O Ancuri volta à lista de Fortaleza: os 87 CEPs com esse nome são da faixa de Fortaleza.
      - Caucaia, linhas novas: Padre Júlio Maria, São Miguel, Tabapuá Brasília, Paumirim, Padre Romualdo, Urucutuba e Junco. Apelido: Tabapuá Brasília II → Tabapuá Brasília. O qualificador "(Jurema)" sai por `stripCorreiosQualifier`.
      - Maracanaú, linhas novas: Menino Jesus de Praga e Santo Antônio.
      - Os já decididos no plano: Carrapicho, Santo Sátiro, Pajuçara Park, Parque Tropical, Senador José Afonso Sancho e Santa Edwiges; os distritos de Caucaia (Catuana, Bom Princípio, Guararu, Mirambé, Tucunduba e Sítios Novos); os apelidos Boa Vista-Castelão → Boa Vista, Manuel Sátiro → Manoel Sátiro, Manoel Dias Branco → Manuel Dias Branco, Guajiru → Guajeru, Parque Genibaú → Genibaú, Parque Santa Maria → Santa Maria (Fortaleza) e Parque São Gerardo → São Gerardo - Caucaia; e os conhecidos sem bairro Granja Lisboa (Caucaia), Área Rural de Caucaia e Área Rural de Maracanaú.
      - A cidade de cada nome que a etiqueta imprime e a tabela não tem é a que o plano mediu; nome que colidir com outra cidade ganha o sufixo dela, como "Centro - Caucaia".
    - Nada é renomeado nem removido. "Jereissati" sem I/II não entra, e "Jurema" fica. Nome que colide com o de outra cidade nunca entra sem sufixo (o invariante da 3 acusa).
    - O Wesley aprova o diff de `bairros.dart` nome por nome antes do commit.
  - Verificar:
    - `dart run tool/cepTable.dart …` sem bloco do D5 no stderr;
    - `flutter test test/unit/cepTable_test.dart test/unit/bairros_test.dart test/unit/packageLabel_test.dart`, com:
      - `bairroFromCorreios` em cada apelido novo;
      - "Parque Santa Maria" lido com CEP de Fortaleza → Santa Maria, e com CEP de Maracanaú → o Parque Santa Maria de lá;
      - os fixtures das fotos verdes **sem edição**. Nome novo alarga a vizinhança do aproximado, e a regra do único pode transformar um acerto de hoje em `null`.
  - Arquivos: `lib/Utils/bairros.dart`, `test/unit/cepTable_test.dart`, `test/unit/packageLabel_test.dart`

- [x] **21b. Itaitinga, a quarta cidade**
  Pedido do Wesley em 2026-11-19: o Ancuri de lá e o resto da cidade precisam existir no app.
  - Aceite:
    - `RegionCity.itaitinga('Itaitinga')`, com `itaitinga_bairros` em `bairros.dart` e em `bairrosDaRegiao`. Todo `switch` sobre `RegionCity` ganha o caso, sem `default`.
    - `cityOfCep`: Itaitinga é 61880000–61889999 (faixa dos Correios; no download de 2026-11-19, os 10 CEPs desse bloco são todos de Itaitinga, id 4361 no `cities.csv`). A ferramenta da 20 passa a aceitar "Itaitinga" e "… (Itaitinga)" pelo nome, e o teste das faixas continua conferindo `cepRanges` contra `cityOfCep` em cada borda.
    - A lista. O CEP Aberto só tem 10 CEPs da cidade, porque quase toda ela usa o CEP geral 61880-000; a lista vem dos nomes do CEP Aberto e da relação pública de cepsbrasil.com.br (2026-11-19), que diz 20 bairros e nomeia estes 19: Ancuri, Angorá, Antônio Miguel, Barrocão, Boa Esperança, Caracanga, Carapió, Centro, Gereraú, Jabuti, Jibóia, Lagoa de Dentro, Parque Dom Pedro, Parque Genezaré, Parque Santo Antônio, Pedras, Ponta da Serra, Riachão e Vila Machado. Nome que já existe em outra cidade ganha o sufixo: "Ancuri - Itaitinga", "Centro - Itaitinga", "Boa Esperança - Itaitinga", "Pedras - Itaitinga" e o que mais o invariante acusar. Nada de outra cidade é renomeado.
    - Grafias do CEP Aberto: Jubuti → Jabuti e Parque Dom Pedro II → Parque Dom Pedro, em `correiosAliases`. "Área Rural de Itaitinga" fica em `correiosNamesWithoutBairro`.
    - O CEP geral 61880-000 cobre a cidade: na tabela ele vem sem logradouro (`coversLocality`), e `isDistrictCep` passa a devolver `true` para ele também, para a parada ficar certa sem a tabela. Quase toda Itaitinga é esse CEP, e CEP + número juntaria a "Rua A, 100" com a "Rua B, 100".
    - Fora da faixa, nada muda: um CEP de Itaitinga lido antes desta tarefa caía em "sem cidade"; agora casa só com a lista de Itaitinga.
  - Verificar: `flutter test test/unit/bairros_test.dart test/unit/cepTable_test.dart test/unit/cepTableTool_test.dart test/unit/packageLabel_test.dart`:
    - `cityOfCep` nas bordas 61879999, 61880000, 61889999 e 61890000;
    - "Ancuri" com CEP de Fortaleza → Ancuri; com CEP de Itaitinga → "Ancuri - Itaitinga"; "Centro" com CEP de Itaitinga → "Centro - Itaitinga";
    - `bairroFromCorreios(itaitinga, 'Jubuti')` → Jabuti; `'Gereraú'` → Gereraú;
    - `isDistrictCep('61880000')` e uma etiqueta com 61880-000 → parada própria;
    - os invariantes de colisão e de override com a cidade nova; os fixtures das fotos sem edição.
  - Arquivos: `lib/Utils/bairros.dart`, `lib/Utils/cepTable.dart`, `tool/cepTable.dart`, os testes deles e, se o compilador pedir um caso novo, o arquivo do `switch`.

- [x] **22. O carregador**
  O leitor carrega a tabela num isolate quando a tela abre. Sem o asset, recebe `null` e segue como hoje.
  - Aceite:
    - `lib/services/cepTableAsset.dart` é novo, com `const cepTableAsset = 'assets/data/ceps_rmf.tsv'` e `Future<CepTable?> loadCepTableAsset({AssetBundle? bundle})` de nível superior:
      - lê com `bundle.load`, não com `loadString`, que o `CachingAssetBundle` guarda pela vida do app: seria 1 MB residente;
      - faz o parse com `Isolate.run(() => CepTable.parse(utf8.decode(bytes)))`, sem capturar `State`;
      - qualquer erro → `null`, com só o `runtimeType` em `kDebugMode`.
    - `PackageReader` ganha `final Future<CepTable?> Function()? cepTableLoader`, nulo por padrão e usado como `widget.cepTableLoader ?? loadCepTableAsset`, o padrão de `stationsScreen.dart:780`.
    - `late final Future<CepTable?> _cepTable` é disparado no `initState` (L103–107), nunca no `build`.
    - `_read` espera por ele e passa `ceps:` ao `readLabel`. Os ~50 ms somem atrás do aquecimento do OCR.
    - Sem o asset, até a 24, o carregador devolve `null`, e o leitor é exatamente o da 17.
  - Verificar:
    - `flutter test test/unit/cepTableAsset_test.dart`, num `test()` comum: sob o `FakeAsync` do `testWidgets`, `Isolate.run` pediria `runAsync`. Casos:
      - um `load` que lança → `null`;
      - os bytes de um TSV de três linhas → `length == 3`;
    - `flutter test test/widget/packageReader_test.dart`: o carregador injetado é chamado uma vez por tela. O `_pump` desse teste passa `cepTableLoader: () async => null`, ou uma tabela inline, em todos os casos. Nenhum teste de widget usa o carregador real: depois da 24 ele faria `Isolate.run` sobre o asset, e isso não termina no `FakeAsync`.
  - Arquivos: `lib/services/cepTableAsset.dart`, `lib/screens/packageReader.dart`, `test/unit/cepTableAsset_test.dart`, `test/widget/packageReader_test.dart`

- [x] **23. O crédito da ODbL**
  Uma linha de crédito visível, antes de o asset existir.
  - Aceite:
    - Na revisão, perto de "Substitui…" (L162–171), entra uma linha `bodySmall` (chave `atribuicao-cep`): "Bairros pelo CEP: contém informações do CEP Aberto (cepaberto.com), sob a licença ODbL."
    - A linha só aparece com `session.usedCepTable`. É como o crédito do OpenStreetMap no mapa: visível, nunca atrás de um botão.
    - Sem `LicenseRegistry`, porque nada no app mostra a página de licenças. O crédito é esta linha, o cabeçalho do asset e a oferta da tabela derivada no Hosting (24).
    - A tarefa vem **antes** do asset de propósito: nenhum build carrega a tabela sem o crédito.
  - Verificar: `flutter test test/widget/packageReview_test.dart`: a linha aparece com um pacote `cepOnly` na sessão e some sem nenhum.
  - Arquivos: `lib/widget/packageReview.dart`, `test/widget/packageReview_test.dart`

- [x] **24. O asset**
  O commit de dados: tabela, cópia no Hosting, `pubspec` e teste do asset, juntos.
  - Aceite, em ordem:
    1. **Gerar.** `mkdir -p assets/data`, depois `dart run tool/cepTable.dart … -o assets/data/ceps_rmf.tsv` sai com 0. Nunca com `>`: o `dart run` do Dart 3.11 escreve "Running build hooks..." no stdout antes do `main`, e isso iria parar na frente do cabeçalho. Esperado: ~20 mil linhas e ~1 MB; o espelho de 2023-09 deu 20.193 linhas e 1.013.326 bytes.
    2. **Cobertura.** Medir contra a amostra ViaCEP, com o script fora do repositório.
       - A régua: presente **e** com o mesmo bairro ≥ 80% na região. No espelho, foram 89,4% presentes e 83,4% concordando.
       - Abaixo da régua, parar e voltar com os números, pela regra do D2.
       - Caucaia e Maracanaú abaixo da régua não param a tarefa (Decidido no plano).
       - **Medido em 2026-11-23, sobre o download de 2026-11-19.** O asset gerado tem 20.220 CEPs (Fortaleza 16.195, Caucaia 2.453, Maracanaú 1.562, Itaitinga 10), 1.015.240 bytes, nenhuma linha malformada e nenhum nome no bloco do D5. Contra os 6.130 CEPs da amostra ViaCEP, lidos o asset pelo `CepTable.parse` e os dois lados pelo `bairroFromCorreios` do próprio app:

         | cidade | amostra | presente | presente e mesmo bairro, nome cru | presente e mesmo bairro, pela lista | os dois na lista, discordando |
         |---|---|---|---|---|---|
         | **região** | 6.130 | **89,4%** | **83,3%** | **86,6%** | 77 (1,3%) |
         | Fortaleza | 4.076 | 93,9% | 88,3% | 93,4% | 21 (0,5%) |
         | Caucaia | 1.137 | 75,0% | 73,1% | 73,1% | 6 (0,5%) |
         | Maracanaú | 917 | 87,5% | 73,6% | 73,6% | 50 (5,5%) |
         | Itaitinga | 0 | — | — | — | — |

         - A região passa a régua pelos dois critérios.
         - "Nome cru" é o critério da régua de 2026-11-18: sem parênteses, pela chave normalizada. O script antigo dá 83,4% sobre o mesmo download, porque conta bairro vazio igual a vazio. "Pela lista" é o bairro que o app grava: só conta quando os dois lados dão o mesmo nome da lista. A diferença está toda em Fortaleza, onde os apelidos e o override juntam grafias.
         - Caucaia e Maracanaú ficam abaixo, como no espelho, e não param a tarefa. Os 50 discordantes de Maracanaú são todos a redivisão: Acaracuzinho/Santo Sátiro (18), Alto Alegre II/Senador José Afonso Sancho (15), Pajuçara/Pajuçara Park (10) e Pajuçara/Parque Tropical (7). É o risco "A tabela velha de Maracanaú", que a 25 conta.
         - A amostra não tem nenhum CEP de Itaitinga: foi coletada por rua em Fortaleza, Caucaia e Maracanaú. A cidade fica sem medida.
    3. **Commit único.** O Flutter quebra o build com asset declarado e ausente, e o carregador devolve `null` em silêncio com asset presente e não declarado. Por isso entram juntos:
       - o TSV;
       - a cópia idêntica em `site/dados/ceps_rmf.tsv`, que é a oferta da tabela derivada exigida pela ODbL;
       - a linha `- assets/data/ceps_rmf.tsv` no `pubspec.yaml` (L106–110). É o **arquivo**, não a pasta, para nada mais que caia em `assets/data/` embarcar;
       - o grupo do asset em `cepTable_test.dart`, que confere:
         - o arquivo existe;
         - o cabeçalho tem "CEP Aberto", "ODbL", a URI e "baixado em";
         - `malformedLines == 0` e `length > 15000`;
         - os CEPs são estritamente crescentes;
         - a cidade de cada linha é a de `cityOfCep`;
         - todo bairro dos Correios casa ou está em `correiosNamesWithoutBairro`, e a falha lista **todos** os nomes com a contagem;
         - o `pubspec.yaml` declara o arquivo;
         - a cópia do `site/` tem os mesmos bytes;
       - na spec, os números medidos (região e por cidade) e a data do download.
       - **O grep de privacidade não olha os dois TSV; uma prova mais forte olha.** Decidido pelo Wesley em 2026-11-23. A tabela traz toda rua da região, então traz também as linhas do CEP Aberto dos dois CEPs reais das fotos, com as ruas reais. É dado público, sem nome nem número, e nada no repositório diz quais linhas estavam nas fotos. Tirar essas linhas faria o contrário: um buraco em 2 de 20.220 apontaria para os destinatários. O lugar do grep, nos dois arquivos, é a prova de que nada das etiquetas entrou neles: regerar com a ferramenta a partir do download, fora do repositório, e `cmp` com os dois, que têm de ser idênticos byte a byte. No resto do repositório o grep vale como antes: `git diff HEAD -- . ':!assets/data/ceps_rmf.tsv' ':!site/dados/ceps_rmf.tsv' | grep -F -f <lista>` não imprime nada.
    4. **Deploy do Hosting, só com o ok do Wesley:** `firebase deploy --only hosting --project iter-mn`. Feito com o ok dele em 2026-11-23 (release do canal live às 16:25 UTC), junto com o link na página inicial, o endereço do site no crédito do leitor e o parágrafo das etiquetas na política de privacidade, os três também aprovados por ele. É o único passo voltado para fora.
  - Verificar:
    - `flutter test test/unit/cepTable_test.dart`;
    - `df -h` e depois `flutter build apk --release`, anotando o aumento do pacote (~200 KB esperados).
    - **Medido em 2026-11-23, em `bbd14c7`:** o build passou (9,1 GB livres antes, 5,7 GB depois). No APK, o TSV de 1.015.240 bytes ocupa 199.532 bytes comprimido (80% de compressão), que é o aumento do pacote. O APK universal ficou com 116,6 MB.
  - Arquivos: `assets/data/ceps_rmf.tsv`, `site/dados/ceps_rmf.tsv`, `pubspec.yaml`, `test/unit/cepTable_test.dart`, `docs/specs/leitor-de-pacotes-2.md`

  **Checkpoint D:**
  - `flutter test` inteiro e `flutter analyze`.
  - Critério 5: `git diff --stat d993051 -- lib/controller/routeController.dart test/unit/routeController_test.dart` não imprime nada.
  - Critério 6: o grep abaixo, sobre todo arquivo que o leitor importa, não imprime nada:

    ```bash
    grep -rln -E "package:http|HttpClient|services/(geocoding|overpass|openWeather|fipe|stationsCache)" \
      lib/screens/packageReader.dart \
      lib/widget/{readerCard,readerLayout,cameraError,packageList,packageReview,packageCounterBar,scanFrame,selectAdress,glassSurface,glassNavBar,segmentedSelector}.dart \
      lib/Utils/{packageLabel,packageSession,cepTable,packageStyle,bairros,text,insucessoBairro}.dart \
      lib/services/{cepTableAsset,appSettings,textReader}.dart
    ```
  - No iPhone, em modo avião:
    - a foto com a linha do endereço tapada dá "pelo CEP · sem confirmação";
    - destapada, dá "etiqueta e CEP · confirmado";
    - a revisão mostra o crédito.
  - Depois do deploy, `https://iter-mn.web.app/dados/ceps_rmf.tsv` serve o arquivo.

  **Rodado em 2026-12-14, a parte que não precisa de aparelho:**
  - `flutter test` (2140 verdes, só o `widget_test.dart` de sempre) e `flutter analyze` sem erro nem aviso.
  - Critério 5: o diff de `routeController` desde `d993051` vem vazio.
  - Critério 6: o grep não imprime nada.
  - `https://iter-mn.web.app/dados/ceps_rmf.tsv` responde 200 e é idêntico ao asset (`cmp`).
  - **Falta o iPhone em modo avião** (endereço tapado → "pelo CEP · sem confirmação"; destapado → "etiqueta e CEP · confirmado"; o crédito na revisão). Vai junto com a 25.

- [ ] **25. Carga real no CD, iPhone e S21**
  A carga real decide os limiares e mede o critério 7.
  - Aceite:
    - Pelo menos 30 etiquetas por aparelho, incluindo gastas, C e A.
    - Linha de base: a mesma carga lida antes com o build de `d993051`, no mesmo aparelho.
    - O critério 7 inteiro:
      - "sem bairro" cai;
      - na conferência à mão, pela lista da sessão e antes de salvar, **nenhum** bairro aceito sem marca está errado;
      - nenhum pacote deixa de contar por QR ilegível.
    - **1D = QR.** É preciso "1D=QR sim" em etiquetas R, C e A antes de confiar no 1D. Se der "não" em algum leiaute, o pacote lido só pelo 1D continua contando, mas entra em "A conferir" como possível duplicata.
    - A 25 só mede e anota. Cada ajuste de código que o campo pedir vira uma tarefa própria (25a, 25b…), com no máximo cinco arquivos, Aceite e Verificar, antes da 26. Vale para um limiar, uma tolerância ou a razão nova de possível duplicata do 1D.
    - O S21 confirma que os cantos do 1D e o `capture.size` estão no mesmo espaço.
    - O que o checkpoint C não viu no iPhone: fonte do sistema no máximo, "lendo" na primeira leitura, o vidro claro no escuro (no próprio CD, que é o lugar escuro de verdade) e câmera negada → "Abrir ajustes" → voltar. No S21, os cinco foram feitos em 2026-12-14 (ver o checkpoint C).
    - Dois builds, porque o log de leitura (`Leitura: … ms … 1D=QR …`) só existe com `kDebugMode` (`packageReader.dart`):
      - **release**, instalado uma vez e usado sem cabo, para a carga e os itens do C, que não precisam de log. As taxas de bairro por origem saem da lista da sessão, onde cada pacote diz de onde veio o bairro. Cabo + depuração + câmera superaqueceram o iPhone no C;
      - **debug, por cabo e em sessões curtas**, só para o tempo por leitura e o "1D=QR".
    - No S21, conferir antes de instalar se o iter dele veio da Play: uma assinatura diferente faz o `flutter run` desinstalar o app da loja. Reinstalar da Play ao terminar.
    - Anotar na spec, por aparelho:
      - as taxas de bairro por origem;
      - a taxa do 1D;
      - o tempo por leitura;
      - quantos conflitos a tabela velha de Maracanaú custou.
    - Quando chegarem as fotos de Caucaia e Maracanaú: fixtures anonimizados pela regra da 5, e o teste do critério 2 rodando contra eles.
    - Cada limiar ajustado (palavras da rua, tolerâncias, janela da mira) vira caso de teste na tarefa que o criou.
    - Sem o cadastro, a carga roda sem a parte do CEP.
  - Verificar: o critério 7, e os logs de depuração só com sim/não.
  - Arquivos: `docs/specs/leitor-de-pacotes-2.md` e `test/unit/packageLabel_test.dart` (os fixtures de Caucaia e Maracanaú, quando as fotos chegarem)

- [ ] **26. Documentação**
  O CLAUDE.md e a spec com o que a entrega mudou e o que o campo ensinou.
  - **Feito em 2026-12-14, antes da 25** (cada afirmação conferida no código, com arquivo e linha):
    - no `CLAUDE.md`: a subseção "Leitor 2" com os itens abaixo, a letra que não é gravada, o Android (o OCR rodou no S21; o 1D e a tabela não), Itaitinga na descrição do projeto, e "Known incomplete work" com as quatro listas, a regra do sufixo, o "Centro" pela cidade do CEP (e o de Fortaleza sem CEP) e o segundo leiaute sem prova;
    - na spec: "Desvios decididos durante a implementação", o comando real e o cabeçalho real (a ferramenta, rodada de novo, deu bytes iguais às duas cópias), a linha da seção 3, as duas dívidas do CLAUDE.md e a premissa do Parque Santa Maria (nota 28);
    - três comentários velhos no código: `bairros.dart` dizia que de um "Centro" o leitor sempre tira o de Fortaleza, `cepTableAsset.dart` citava a tarefa 24 como futura, e o nome de um teste de `bairros_test.dart` dizia "três listas".
  - **Falta, depois da 25:** o que o campo ensinar (limiares, 1D=QR nos dois aparelhos, o S21), o status final e marcar a tarefa.
  - Aceite:
    - Na seção do leitor no `CLAUDE.md` (L851), o que não é óbvio:
      - o código de cima é o `id` do QR (10 a 12 dígitos), só conta dentro da mira, e os cantos dele nunca vão para a letra;
      - o CEP só é lido sem a âncora dentro da mira e dá a cidade pela faixa;
      - o casamento é restrito à cidade, e sem cidade é o de hoje, sem apelido;
      - a decisão é recalculada sobre a evidência dos dois lados, e só manual e conflito ficam presos;
      - o CEP sozinho nunca vence o nome lido;
      - a rua só confirma no bloco do endereço, e com duas palavras;
      - o nome da tabela casa exato, nunca aproximado, e `correiosOverrides` só vale no caminho da tabela;
      - `cepTable.dart`, `bairros.dart` e `text.dart` não importam Flutter, porque a ferramenta os importa;
      - a ODbL: o cabeçalho do asset, a linha na revisão e a cópia em `site/dados/`, com teste de bytes iguais;
      - o asset é declarado como arquivo, no mesmo commit do teste;
      - o `null` do carregador quer dizer "não deu para saber";
      - nunca remontar o `MobileScanner`;
      - o notifier da mira só tem ouvintes de pintura;
      - a câmera só religa sozinha depois de "Abrir ajustes".
    - Corrige as duas imprecisões que a spec lista, e a spec passa a dizer que esta entrega as corrige:
      - a letra **não** é gravada (L910 diz que é);
      - o OCR já rodou no S21 (L1146 diz que nunca rodou num Android).
    - Em "Known incomplete work" (L1127–1146):
      - o segundo leiaute ganha o CEP;
      - o "Centro" de Caucaia deixa de virar o de Fortaleza;
      - o Ancuri volta à lista, se a 21 o trouxe.
    - Na spec:
      - o status. Sem o cadastro, ele diz que o bairro pelo CEP não foi entregue;
      - os "Desvios":
        - `BairroSource.manual`;
        - `cidadeNaoBate` como quinta razão de "A conferir";
        - `decideBairro` sobre a evidência, não sobre `CepEntry` e linhas;
        - o 1D com 10 a 12 dígitos em vez de 6 a 20;
        - a rua só no bloco do endereço, com duas palavras;
        - o CEP sem âncora só dentro da mira;
        - o rascunho no laço da revisão;
        - a regra do nome antigo;
        - `correiosOverrides`;
        - "baixado em" no lugar de "safra";
        - "Meirelles" no lugar de "Catuana → `null`";
        - `correiosNamesWithoutBairro` em `bairros.dart`;
        - o crédito sem `LicenseRegistry`, e a oferta no Hosting;
        - com âncora, o CEP é só o primeiro rotulado abaixo dela (`_cepBelow`), mesmo quando é o único da etiqueta. A seção 1 dizia "um só CEP rotulado → ele";
      - o comando real no lugar do `dart run tool/cepTable.dart <arquivo-da-fonte> …` de Commands, e o cabeçalho real no lugar do exemplo de Estrutura. Citar pelo conteúdo, porque a inserção do plano desloca as linhas;
      - a linha da seção 3 que cita `SegmentedTone.glass` passa a citar o `GlassSurface`, como decidido no plano;
      - o Status (L3) deixa de dizer "plano e tarefas em revisão".
  - Verificar: leitura.
  - Arquivos: `CLAUDE.md`, `docs/specs/leitor-de-pacotes-2.md`