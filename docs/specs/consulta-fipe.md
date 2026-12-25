# Spec: Consulta à Tabela FIPE

Status: **implementada e aprovada pelo dono no iPhone** · Escrita em 2026-12-25 ·
Usa a API de `docs/specs/cadastro-veiculo.md`

## Objetivo

Um item **"Tabela FIPE"** no menu da conta abre uma tela que diz quanto vale um
carro ou uma moto, pela **marca, modelo e ano**. É grátis, na API que o cadastro
de veículo já usa.

Sucesso = o motorista que pensa em trocar de carro descobre o valor em menos de
um minuto, sem sair do iter.

**A consulta por placa ficou de fora** (dono, 2026-12-25): só há serviço pago, e
ele não quer esse custo agora. A pesquisa está no fim, para não ser refeita.

### O que muda na decisão 10 do cadastro

`cadastro-veiculo.md` deixou placa e valor FIPE de fora porque não entram em
conta nenhuma. **Isso continua valendo para o cadastro**: nada daqui é gravado no
veículo nem entra em custo, provisão ou lucro. Esta tela é uma consulta avulsa.

## O que existe

Conferido em 2026-12-25.

### Marca, modelo e ano: `parallelum.com.br/fipe/api/v1`

Testado chamada por chamada:

```
GET /carros/marcas/59/modelos/5940/anos/2014-3
{"TipoVeiculo":1,"Valor":"R$ 86.170,00","Marca":"VW - VolksWagen",
 "Modelo":"AMAROK High.CD 2.0 16V TDI 4x4 Dies. Aut","AnoModelo":2014,
 "Combustivel":"Diesel","CodigoFipe":"005340-6",
 "MesReferencia":"dezembro de 2026","SiglaCombustivel":"D"}
```

| fato | consequência |
|---|---|
| Sem chave; o cabeçalho informa limite de 500 por dia | a consulta custa 4 chamadas e sai do aparelho, sem servidor |
| Zero km vem como ano **32000** (`"32000 Flex"`) | a tela escreve "Zero km" |
| Combinação que não existe: HTTP 404 | "sem preço", que não é "sem conexão" |
| Código de modelo inexistente: HTTP 500 | cai em falha |
| Histórico estendido: HTTP 402, só assinante | sem gráfico de histórico |

## Layout

### O menu

"Tabela FIPE" entra entre "Relatório do MEI" e "Sair", com um ícone de carro: a
navegação continua acima das ações de sessão.

### A tela

```
┌──────────────────────────────────────┐
│ ←  Tabela FIPE                       │
│  [     Carro      |     Moto      ]  │
│ ┌──────────────────────────────────┐ │
│ │ Marca         VolksWagen       › │ │
│ │ Modelo        Polo Track 1.0   › │ │
│ │ Ano           2024 Flex        › │ │
│ └──────────────────────────────────┘ │
│ ┌ VALOR NA TABELA FIPE ── azul ────┐ │
│ │ R$ 78.450,00                     │ │
│ │ VolksWagen Polo Track 1.0 Flex   │ │
│ │ 12V 5p · 2024 · Flex             │ │
│ │ Código 005540-9 · dezembro de    │ │
│ │ 2026                             │ │
│ └──────────────────────────────────┘ │
│ Preço médio de referência. O valor   │
│ de venda muda com o estado do carro, │
│ os quilômetros e a região.           │
└──────────────────────────────────────┘
```

- O valor do desenho é ilustrativo.
- Peças que já existem: `FormHeadCard`, `FormDetailCard`, `FormDetailRow`,
  `showFipePicker`, `GlassTabs`. Nenhum azul novo.
- **Carro | Moto são as abas de vidro** do período dos Gráficos (dono,
  2026-12-25).
- **A folha segue a de bairros da Nova rota**, sem a caixa de marcar: o toque na
  linha escolhe e fecha, e o item que está valendo fica em azul e negrito. A
  busca ignora acento. É a mesma folha do cadastro de veículo, que muda junto.
- **Escolher o ano já consulta.** Não há botão a mais.
- **Um anúncio fixo no rodapé** (dono, 2026-12-25), com ou sem consulta feita,
  fora da rolagem. É o `FeedBannerSlot` do mural e dos postos, com um pedido por
  abertura da tela. Sem anúncio, o espaço some. A tela rola até a resposta
  quando ela chega, para o anúncio não a esconder num celular baixo. Ver
  `docs/specs/anuncios-no-feed.md`.
- O card azul só aparece com resultado. Antes dele, nenhum "R$ 0,00".

## Regras

1. **Nada é gravado no aparelho nem no veículo.** Fechou a tela, acabou.
2. **O valor é o texto que a API mandou.** O app não faz conta com ele.
3. **O mês de referência aparece sempre** junto do valor.
4. **Trocar Tipo ou Marca limpa o que vem abaixo e o resultado.** Um preço velho
   embaixo de um modelo novo é um preço errado.
5. **Resposta atrasada não vale.** Se o motorista trocou de modelo antes de ela
   chegar, é descartada.
6. **Sem o "Não encontrou? Digite"** do seletor: veículo digitado não tem código,
   e sem código não há preço. O cadastro continua com ele.
7. **Ano 32000 vira "Zero km"** no seletor e no resultado.

## Estados

1. **Vazio:** os seletores, sem card azul.
2. **Consultando:** espaço do card com progresso.
3. **Resultado.**
4. **Sem preço** (404): "A FIPE não tem preço para este ano."
5. **Falha:** "Não foi possível consultar.", com "Tentar de novo". `null` é "não
   deu para saber", a regra do `getWeather`, e nunca vira "não encontrado".

## Decisões

**1. Só a consulta grátis; a placa fica para depois** (dono).

**2. Sem gráfico de histórico.** A API cobra por ele.

## Tech Stack

Nenhum pacote novo, nenhuma Function e nenhuma regra do Firestore.

## Comandos

```bash
flutter analyze
flutter test test/unit/fipe_test.dart
flutter test test/widget/fipeScreen_test.dart
flutter test test/widget/accountMenu_test.dart
flutter test
```

## Estrutura

```
lib/services/fipe.dart          + FipePrice, FipePriceResult, parseFipePrice,
                                  FipeService.price, fipeYearLabel
lib/widget/fipePicker.dart      + allowManual (padrão true)
lib/screens/fipeScreen.dart     a tela; os quatro leitores injetáveis
lib/widget/accountMenu.dart     + AccountAction.fipe
lib/screens/home.dart           abre a tela
```

## Estilo

O retorno separa "sem preço" de "não deu para saber":

```dart
/// `null` é "não deu para saber"; [FipePriceResult.price] nulo é a FIPE
/// respondendo que não tem preço para esse ano.
static Future<FipePriceResult?> price(
  VehicleType type, String brandCode, String modelCode, String yearCode,
)
```

Nomes em inglês, comentários e textos em pt-BR, arquivos em camelCase.

## Estratégia de teste

- **Unitário (`fipe`):** a resposta real acima; zero km; 404 contra 500 contra
  corpo ilegível; `fipeYearLabel` com "32000 Flex" e "2024 Flex".
- **Widget (`fipeScreen`):** escolher o ano consulta uma vez; trocar a marca limpa
  tudo; resposta atrasada descartada; os cinco estados; o seletor sem o campo de
  digitar, e o do cadastro ainda com ele.
- **Widget (menu):** o item novo, sua ordem e sua ação.
- **No aparelho:** o caminho inteiro, com a fonte grande.

## Fronteiras

- **Sempre:** mês de referência junto do valor; falha diferente de "não existe".
- **Perguntar antes:** contratar serviço de placa; gravar o valor no veículo.
- **Nunca:** usar o valor FIPE em custo, provisão ou lucro.

## Critérios de sucesso

1. Do menu ao valor, por marca e modelo, em quatro escolhas.
2. O valor é igual ao do site da FIPE no mesmo mês, em três carros e uma moto.
3. O cadastro de veículo se comporta como antes.
4. Nenhum preço fica na tela depois de trocar o modelo.
5. `flutter analyze` sem aviso novo e a suíte verde (fora `widget_test.dart`).

## Fora de escopo e dívidas

- **O valor dos carros cadastrados com um toque.** "Meus veículos" já guarda os
  códigos da FIPE, então mostrar o valor do seu carro sem escolher nada é barato.
  É o próximo passo mais útil.
- **O bloco de anúncio do iOS** ainda é o do feed. O do Android é próprio
  (`banner-fipe`, 2026-12-25); falta vê-lo servir numa versão de produção.
- **Zero km no cadastro de veículo.** Defeito que já existe: escolher "32000 Flex"
  no cadastro grava `year: 32000`. Esta spec corrige só a tela nova; o cadastro
  merece correção à parte.
- Comparar carros, histórico de preço e caminhões.
- **Consulta por placa**, abaixo.

## Se a placa voltar: a pesquisa de 2026-12-25

Não achamos fonte grátis.

A FIPE não conhece placas. Os serviços abaixo ligam a placa ao veículo e o
veículo à FIPE. A consulta oficial (Senatran, pelo Serpro) exige contrato, e a
página da loja traz faixas a partir de R$ 0,74. As outras linhas vêm das
páginas dos próprios fornecedores; **nenhum foi testado com placa real**.

| | Placa & FIPE | Simples API | FIPE Placa |
|---|---|---|---|
| Placa + FIPE | **R$ 0,09** (promoção; cheio R$ 0,18) | R$ 0,10 | R$ 0,16 (duas chamadas) |
| Recarga mínima | R$ 25, não expira | R$ 20 | R$ 30 |
| Teste grátis | 5 consultas | R$ 5,00 | não encontrado |
| Placa não encontrada | não cobra | **cobra** | não cobra |
| Repetir a mesma placa | grátis por 30 dias | não encontrado | não encontrado |
| Motos | sim | sim | não diz |
| Dados do dono do veículo | não fornece | não fornece | não fornece |
| Empresa identificada | **não encontrada** | CNPJ no rodapé | não encontrada |

O API Placas anuncia R$ 0,05, mas o site bloqueou a leitura.

**Recomendação: Placa & FIPE**, pelo preço, por não cobrar o que não acha e pela
repetição grátis. O ponto fraco é não dizer que empresa é. Se o dono preferir um
fornecedor com CNPJ, é a Simples API, e muda **um arquivo** (`placa.js`).

Fontes: `placaefipe.com.br` (docs e termos), `simplesapi.com.br` (docs e termos),
`fipeplaca.com.br/api-docs`, `loja.serpro.gov.br/consultadenatran`.

**Quanto custaria:**

| consultas por mês | a R$ 0,09 | a R$ 0,18 |
|---|---|---|
| 100 | R$ 9 | R$ 18 |
| 500 | **R$ 45** | R$ 90 |
| 1.000 | R$ 90 | R$ 180 |

**O que não pode faltar, se voltar:**

- a chave paga fica numa Cloud Function, nunca no app, nem no `.env`, que é um
  asset e se extrai;
- login, App Check e limite por pessoa e por mês, contados no servidor **antes**
  de chamar o serviço; saldo pré-pago, sem recarga automática;
- ao serviço vai só a placa; ela não se grava nem se imprime em log, e cidade, cor
  e chassi não saem do servidor;
- no iPhone, com a conta Apple gratuita, não há App Attest: a placa só
  funcionaria em debug.

---

# Tarefas

- [x] **1. A leitura do preço** *(2026-12-25: o 404 é "sem preço"; 500 e corpo
  ilegível são falha. Conferida na API com três carros e uma moto)*
  - Verificar: `flutter test test/unit/fipe_test.dart`.
- [x] **2. A tela** *(2026-12-25: a resposta atrasada é descartada por número de
  consulta, e tirar essa guarda faz o teste falhar)*
  - Verificar: `flutter test test/widget/fipeScreen_test.dart
    test/widget/addVehicle_test.dart`.
- [x] **3. O menu** *(2026-12-25)*
  - Verificar: `flutter test test/widget/accountMenu_test.dart`; suíte inteira.
- [ ] **4. No aparelho** *(dono)*
  - Aceite: critério 2, com três carros e uma moto contra o site da FIPE; zero
    km; modo avião; fonte grande.
