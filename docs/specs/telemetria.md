# Spec: Telemetria com o Firebase Analytics

Status: **aprovada em 2026-12-25, em implementação** · Escrita em 2026-12-25

## Objetivo

Saber **como o iter é usado**, para decidir o que melhorar com número e não com
palpite. Só o dono vê, no console do Firebase.

Cada dado coletado responde a uma destas perguntas. O que não responde a
nenhuma não é coletado:

| pergunta | de onde sai |
|---|---|
| Quais telas são mais abertas? Quais ninguém abre? | telas |
| Quem abre "Nova rota" chega a salvar? | tela `nova_rota` contra ação `rota_salva` |
| Que recursos são usados de verdade (leitor, FIPE, MEI, mural)? | ações |
| Quantos usam por dia e por mês? Voltam? | automático |
| A versão nova fez gente desinstalar? | automático, só no Android |

Sucesso = um mês depois de publicada, o dono responde às cinco sem abrir o
Firestore.

**É grátis** (o Analytics está nos produtos sem custo do Firebase) e não usa
Function nem Firestore.

## O que existe hoje

Conferido em 2026-12-25.

- **O Analytics não está no projeto**: nem o pacote, nem o serviço no
  `google-services.json`. O dono precisa ativá-lo no console.
- **Quase nenhuma tela tem nome.** São abertas com `MaterialPageRoute` sem
  `RouteSettings`. O `FirebaseAnalyticsObserver` do pacote só envia quando há nome
  e, sem ele, **não envia nem avisa** (lido no código da 12.6.1).
- **As quatro abas da Home não são rotas**, nem Amigos, Ranking e Mural. O
  observador não as vê. Ao voltar de uma tela para a Home ele diria só `/`.
- **O rastreio automático do SDK** vê a tela nativa, e no Flutter ela é uma só.

## O que é coletado

### Telas

Um enum, `AppScreen`, com o nome que aparece no console:

```
login
graficos · lista · resumo · amigos · ranking · mural              (abas)
nova_rota · editar_rota · leitor_pacotes
abastecimento · manutencao · gastos
veiculos · veiculo
postos_regiao · buscar_local · mapa_postos · postos_favoritos
historico_precos
tabela_fipe · relatorio_mei
adicionar_amigo · ler_qr_amigo · nova_publicacao
excluir_conta
```

Folhas e diálogos não são telas. O que importa neles aparece como ação.

### Ações

| evento | parâmetros | quando |
|---|---|---|
| `login` | | entrou com o Google |
| `rota_salva` | `modo`, `empresa`, `status` | a rota foi gravada |
| `rota_status` | `status` | mudou pelo deslize da lista; o Desfazer não conta |
| `pacotes_salvos` | | o leitor gravou a contagem |
| `abastecimento_salvo` | `modo`, `tipo` (combustivel, recarga) | |
| `manutencao_salva` | `modo`, `tipo` (reparo, substituicao) | |
| `veiculo_salvo` | `modo`, `tipo` (carro, moto) | |
| `posto_escolhido` | `origem` (perto, outro_local, favoritos) | na lista do abastecimento |
| `posto_favoritado` | | a estrela acendeu |
| `como_chegar` | | no mapa de postos |
| `periodo_trocado` | `periodo` (mes, semana, personalizado) | Gráficos e Resumo |
| `fipe_consultada` | `tipo`, `resultado` (preco, sem_preco, falha) | |
| `mei_pdf` | | o PDF foi gerado |
| `post_publicado` · `comentario_enviado` · `curtida` | | |
| `convite_enviado` · `convite_aceito` | | |

`modo` é `criar` ou `editar`. São 18 eventos, e o limite é 500.

### Automático

Primeira abertura, sessões, tempo de uso, versão do app, modelo do aparelho,
sistema, região aproximada e, no Android, desinstalação.

### O que nunca sai do aparelho por aqui

**Valor, lucro, KM, litros, preço, bairro, endereço, CEP, posto, modelo do
veículo, texto digitado, nome, e-mail, @apelido e `uid`.**

A trava é a forma, não a disciplina: os parâmetros são **enums**, e nenhuma função
aceita texto livre nem número. A mesma ideia da denúncia, que tem lista fechada de
motivos.

## Privacidade

1. **Sem `setUserId`.** O Google recebe um código da instalação, e o iter não o
   liga à conta. O dono vê "300 pessoas abriram a FIPE", nunca "o João abriu".
2. **Sem ID de publicidade e sem personalizar anúncio.** Os anúncios do iter são
   não personalizados, e a telemetria não pode virar a porta dos fundos disso:
   - Android, no manifesto: desligar a coleta do ID de publicidade e os sinais de
     personalização;
   - iOS: o pacote sem suporte ao ID (`$FirebaseAnalyticsWithoutAdIdSupport` no
     Podfile) e os sinais desligados no `Info.plist`;
   - no console, **Google Signals desligado**.
3. **Um interruptor "Dados de uso"** no menu da conta, com a frase: "Ajuda a
   melhorar o iter. Conta as telas e as ações, nunca seus valores, rotas ou
   endereços."
   - Nasce **ligado** (decisão 1). Desligar para tudo na hora.
   - Vale por aparelho, num arquivo local. **O valor do SDK não basta**: ele
     persiste, mas o app decide a coleta a cada abertura e passaria por cima da
     escolha.
4. **O app começa com a coleta desligada no manifesto** e só liga depois de ler o
   interruptor. Do contrário, a primeira tela escaparia de quem desligou.
5. **Sem conseguir ler a escolha, não coleta.** "Não deu para saber" não vira
   "pode".
6. **Excluir a conta chama `resetAnalyticsData()`**, que troca o código da
   instalação. Como nada leva `uid`, não há o que apagar no servidor por pessoa.
7. **Antes da versão ir ao ar:** a política de privacidade ganha o Google
   Analytics (os termos dele exigem o aviso), e a ficha **Segurança dos dados** da
   Play é revista.

## Regras

1. **A telemetria nunca atrapalha o app.** Nenhuma tela espera por ela, e toda
   falha é engolida com um `debugPrint` do tipo do erro.
2. **Ação só conta depois de dar certo**, no mesmo ponto do aviso de sucesso.
   Tocar em salvar com campo faltando não é `rota_salva`.
3. **Só o build de release coleta.** Em debug, só com
   `--dart-define=TELEMETRIA_DEBUG=true`, para o DebugView.
4. **O uso do dono suja o número** com a base pequena. Ele desliga o interruptor
   nos próprios aparelhos.
5. **Tela nova sem nome não passa**: um teste falha com `MaterialPageRoute(` fora
   de `appRoute.dart`. É o mesmo defeito silencioso do pacote, resolvido na fonte.
6. **Voltar para a Home conta a aba que está na tela**, nunca `/`.
7. **A mesma tela duas vezes seguidas conta uma.** Tocar na aba já aberta não é
   visita.
8. **Renomear um evento perde a história dele.** Os nomes são contrato, como os
   enums gravados no Firestore, e têm teste.

## Onde o dono olha

- **Telas:** Analytics → Relatórios → Engajamento → Páginas e telas.
- **Ações:** Engajamento → Eventos.
- **Funil da Nova rota:** Explorar → Análise de funil (`nova_rota` → `rota_salva`).
- **Ao vivo:** DebugView, com o aparelho em modo de depuração.

Três coisas para não estranhar:

- **Nada é retroativo.** Só conta a partir da versão nova.
- **Não é na hora.** O aparelho junta os eventos por cerca de uma hora e envia; o
  relatório demora mais.
- **Base pequena esconde linha.** O Google pode omitir dados quando há poucos
  usuários. Um período maior ajuda.

## Decisões

**Confirmadas pelo dono em 2026-12-25:**

1. **Ligada por padrão, com aviso na política e interruptor.** A alternativa é
   perguntar na primeira abertura: é mais conservadora, e muita gente diria não,
   o que com a base de hoje deixaria os números sem valor. A base legal seria o
   legítimo interesse, a mesma dos anúncios. É opinião técnica, não jurídica.
2. **`empresa` entra em `rota_salva`.** Diz se o app é mais usado para Mercado
   Livre, Amazon ou Shopee. É o dado mais próximo do trabalho da pessoa nesta
   lista; se incomodar, sai sem prejuízo.
3. **A lista de ações** acima.

**Técnicas:**

4. **Observador próprio, e não o do pacote**, pelas abas e pela regra 6.
5. **Um serviço só, `Telemetry`**, mudo até ser ligado. Os testes de tela que já
   existem não precisam saber dele.
6. **Sem BigQuery.** Os relatórios prontos respondem às cinco perguntas.

## Tech Stack

`firebase_analytics` **12.6.0**, presa. A 12.6.1 sobe o `firebase_core` para
4.15.2, que no iOS pede o `FirebaseAppCheck` 12.19.3, e essa versão não existe no
CocoaPods. Com a 12.6.0 o resto do Firebase fica onde está. É nativo: pede build
nas duas plataformas.

## Comandos

```bash
flutter pub add firebase_analytics:12.6.0
cd ios && pod install
flutter analyze
flutter test test/unit
flutter test test/widget

# DebugView no Android
flutter run --dart-define=TELEMETRIA_DEBUG=true
adb shell setprop debug.firebase.analytics.app com.mna.iter
adb shell setprop debug.firebase.analytics.app .none.
```

`flutter run` no S21 pode desinstalar o app da Play: pedir ok antes.

## Estrutura

```
lib/Utils/appScreen.dart         enum AppScreen: tela → nome no console
lib/Utils/usageEvent.dart        os 18 eventos e seus parâmetros, só enums
lib/services/telemetry.dart      Telemetry: ligar, tela, ação, interruptor
lib/services/appRoute.dart       appRoute() e o observador
lib/main.dart                    liga a telemetria; navigatorObservers
lib/screens/home.dart            abas; "Dados de uso" abre a folha
lib/screens/friendsScreen.dart   Amigos, Ranking e Mural
lib/widget/accountMenu.dart      + "Dados de uso"
lib/widget/usageDataSheet.dart   a folha do interruptor
android/app/src/main/AndroidManifest.xml · ios/Runner/Info.plist · ios/Podfile
site/privacidade.html
```

## Estilo

```dart
// Tela: o nome vai junto da rota, e não há como esquecer.
Navigator.of(context).push(
  appRoute(AppScreen.tabelaFipe, (_) => const FipeScreen()),
);

// Ação: depois do sucesso, sem await. Cada evento é um construtor, e seus
// parâmetros são enums do app.
Telemetry.instance.log(
  UsageEvent.rotaSalva(mode: SaveMode.criar, company: company, status: status),
);
```

## Estratégia de teste

- **Unitário (eventos):** nomes com até 40 letras, só minúsculas e `_`, sem os
  prefixos reservados `firebase_`, `google_` e `ga_`; a **lista inteira escrita no
  teste**, para renomear exigir intenção; valores de parâmetro sempre de enum.
- **Unitário (`Telemetry`):** desligada não envia; falha do SDK não lança; o
  interruptor sobrevive a reabrir; debug não coleta sem a flag.
- **Widget (observador):** empilhar conta a tela; voltar conta a aba; folha e
  diálogo não contam; tela repetida conta uma vez.
- **Fonte:** nenhum `MaterialPageRoute(` fora de `appRoute.dart`.
- **Ações:** a rota salva envia um evento, e a rota inválida nenhum; o mesmo nos
  outros formulários. Nenhum evento leva valor, KM ou bairro.
- **No aparelho:** percorrer o app com o DebugView aberto e comparar com a lista.

## Fronteiras

- **Sempre:** parâmetro de lista fechada; ação depois do sucesso; interruptor
  respeitado antes do primeiro envio.
- **Perguntar antes:** evento ou parâmetro novo; `setUserId`; exportar para o
  BigQuery; vincular o AdMob ou o Google Ads; Crashlytics.
- **Nunca:**
  - dado pessoal, valor, localização ou texto livre num evento;
  - esperar a telemetria para mostrar ou gravar algo;
  - ligar ID de publicidade ou personalização.

## Critérios de sucesso

1. As 26 telas aparecem no DebugView com o nome certo, abas incluídas.
2. Os 18 eventos aparecem, cada um uma vez por ação.
3. Com "Dados de uso" desligado, nada chega, nem ao reabrir o app.
4. O APK de release não coleta o ID de publicidade pela telemetria.
5. Sem conexão, o app se comporta como antes.
6. A política no ar cita o Google Analytics **antes** da versão nova.
7. `flutter analyze` sem aviso novo e a suíte verde (fora `widget_test.dart`).

## Riscos

| risco | mitigação |
|---|---|
| Vazar dado pessoal num parâmetro | parâmetros só de enum, com teste |
| O pacote nativo novo quebrar login, push ou App Check | versão que não mexe no `firebase_core`; os três conferidos nos aparelhos |
| O `google-services.json` novo quebrar o login | conferir os clientes OAuth e as digitais antes de trocar o arquivo |
| O dono desligar no aparelho e achar que não funciona | a conferência é pelo DebugView |
| Medir demais e não olhar nada | cinco perguntas; evento que não responde a uma, sai |

## Fora de escopo

- **Crashlytics** (falhas e travamentos). Complementa bem, e pode ser a próxima
  spec: "onde quebra" é outra pergunta.
- **Teste A/B e Remote Config.**
- **Receita de anúncio por tela.** O AdMob já separa por bloco no Android.
- **Painel próprio** no `/admin`.

---

# Plano e tarefas

```
console → pacote e chaves → serviço → telas → ações → privacidade → publicar
  (1)          (2)            (3)      (4)     (5)        (6)          (7)
```

- [x] **1. Ativar no console** *(já estava ativo; os arquivos de configuração não precisaram mudar)*
  - Aceite: Google Analytics ativo no `iter-mn`, fuso de Fortaleza, moeda BRL,
    Google Signals desligado, retenção em **14 meses** (o padrão é 2);
    `google-services.json` e `GoogleService-Info.plist` baixados de novo.
  - Verificar: comparar os dois arquivos com os atuais antes de trocar; o
    `REVERSED_CLIENT_ID` não pode mudar.
- [ ] **2. O pacote e as chaves nativas** *(login conferido no iPhone; falta o Android, com push e anúncio)*
  - Aceite: coleta desligada de fábrica nas duas plataformas; sem ID de
    publicidade e sem rastreio automático de tela. As chaves do Android foram conferidas no binário do
    `play-services-measurement`: a página da documentação só mostra as do iOS.
  - Verificar: build nas duas; login, push, App Check e anúncio funcionando.
- [x] **3. O serviço e os eventos**
  - Aceite: `Telemetry`, `AppScreen` e `UsageEvent`, com os testes unitários.
  - Verificar: `flutter test test/unit`.
- [x] **4. As telas**
  - Aceite: todas as rotas por `appRoute`; abas da Home e de Amigos; o teste de
    fonte.
  - Verificar: testes do observador; suíte inteira.
- [x] **5. As ações** *(no DebugView do iPhone: `login` e `rota_salva`)*
  - Aceite: os 18 eventos nos pontos de sucesso. Em duas partes: trabalho (rota,
    leitor, gastos, veículo) e resto (postos, FIPE, MEI, social).
  - Verificar: testes de cada tela; DebugView.
- [x] **6. O interruptor e a política** *(política no ar e interruptor conferido no iPhone em 2026-12-25)*
  - Aceite: a folha "Dados de uso"; `resetAnalyticsData()` na exclusão da conta;
    texto da política pronto.
  - Verificar: critério 3 no aparelho.
- [ ] **7. Publicar, nesta ordem** *(com o ok do dono em cada passo)*
  - Política no ar → ficha de Segurança dos dados → versão na Play.
  - No console, registrar como dimensões personalizadas `modo`, `empresa`,
    `status`, `tipo`, `origem`, `periodo` e `resultado`: sem isso os parâmetros
    chegam e não aparecem nos relatórios.
  - Seção no `CLAUDE.md`.
