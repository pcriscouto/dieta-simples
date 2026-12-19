# Dieta Simples

Refeições, água e vitaminas do dia. iPhone, iOS 26, SwiftUI, sem servidor próprio. Entrar com o ChatGPT é opcional.

Código aberto sob a licença MIT (`LICENSE`). O nome, o logo e as fotos dos pratos ficam de fora (`MARCA.md`).

```bash
xcodegen generate          # cria o projeto do Xcode
cd Core && swift test      # testa tudo que não é tela, no Mac e sem simulador
```

Os caminhos principais das telas (marcar, editar e importar) têm testes em `AppUITests/`: rode com ⌘U no Xcode. Eles usam uma pasta e um relógio próprios (`App/Launch.swift`), então não tocam na dieta de ninguém. O GitHub roda os dois conjuntos a cada push na `main` e em cada pull request.

Veja o [projeto visual e técnico da Conversa](docs/conversa-2.md) e a [prévia interativa da galeria de pratos](docs/conversa-magica.html).

## Camadas

Cada camada de `Core/` é um módulo. Uma só enxerga as que estão abaixo dela, e o compilador garante isso.

| Camada | Cuida de | Conhece |
| --- | --- | --- |
| `App/Sources` | Telas em SwiftUI | `DietApplication`, `DietExchange`, `ChatGPT`, `DietDomain` |
| `DietApplication` | Estado do app: `AppModel`, `PhotoLibrary` e o que as telas mais cheias mostram | `DietStorage`, `DietDomain` |
| `DietStorage` | Disco e rede: diário, pasta de fotos, downloads | `DietDomain` |
| `DietExchange` | Conversa com a IA: pedidos, importação, exportação | `DietDomain` |
| `ChatGPT` | Login com o ChatGPT, sessão e pedidos no plano da pessoa. Não sabe o que é uma dieta | nada |
| `DietGlance` | O resumo do dia que os widgets leem, e o que mostrar em cada hora | `DietDomain` |
| `DietDomain` | Regras: dieta, dia, vitaminas, textos em português | nada |

O caminho de uma ação: a tela chama `model.edit("água") { $0.addWater(250, on: $1) }`, o `Diary` muda, e a tela lê de volta um `DayOverview`. A gravação vem depois, fora da thread principal (`DiaryWriter`). O nome da ação vai para o histórico de atividade.

O que acontece fora do diário (avisos, fotos, histórico) se inscreve com `model.observe` e recebe um `Change` a cada mudança.

## Telas

- `App/`: entrada, abas, boas-vindas e "Sobre o app" (privacidade, ajuda e fontes das calorias).
- `Features/`: uma pasta por tela. Uma tela não usa arquivos de outra.
- `Dishes/`: foto do prato, ícone do cardápio e a montagem de um prato com alimentos, usados por várias telas.
- `Widgets/`, fora de `App/`: a extensão com os widgets, os botões da Central de Controle e os lembretes ao vivo. Só desenha: recebe um resumo pronto e fotos pequenas pelo App Group.
- `DesignSystem/`: cores, botões e layouts. Não conhece dieta.

Telas e folhas falam com o `AppModel`. Linhas e cartões recebem valores e avisam por closures; a exceção é o `DishChoice`, que cuida da própria foto.

As abas são duas, Hoje e Plano (a semana em barras, `WeekStrip`, com o quanto de cada dia já foi; as refeições com as vitaminas de cada uma e, no fim, as vitaminas de hoje para marcar, em `VitaminsSection`). Elas não usam o `TabView`: em `RootView`, as duas telas ficam vivas uma sobre a outra, e só a aberta aparece e recebe toques. Assim a rolagem continua no lugar, e a troca é animada: a tela que sai some depressa, e a que chega desliza um pouco do lado da aba. Por cima das duas há um `Dock` só (em `AskBar.swift`), de vidro líquido sem tinta, com as abas numa pílula e o pedido ao lado. A aba aberta traz o nome, a outra só o ícone, e um único verde desliza entre elas (`matchedGeometryEffect`). As telas reservam o lugar do dock com `safeAreaInset` (`Dock.height`).

A Conversa não é uma aba. Com o ChatGPT ligado, tocar em "Peça ou conte" faz o próprio pedido esticar, com mola, até virar o cartão da Conversa, enquanto as abas se recolhem e a tela de baixo escurece um pouco. É uma forma só e sólida, da cor do pedido, que nasce exatamente sobre ele (medido com `onGeometryChange`) levando dentro o "Peça ou conte" e o microfone, colados embaixo; eles viram o campo da Conversa, que entra logo atrás. O cartão abre na altura toda, mostrando os caminhos, sem o teclado por cima; o teclado só sobe com um toque no campo. A tela de baixo ignora o teclado e fica parada. O microfone abre a Conversa a meio caminho, já ouvindo. Fechar (o ×, um toque fora ou arrastar a alça para baixo) faz o caminho de volta, e o pedido de verdade só reaparece quando a forma pousa. Uma dieta pronta para conferir espera a Conversa voltar ao dock antes de abrir a conferência, e a Conversa volta quando a conferência fecha. A abertura da Conversa não tem fotos de pratos: uma aura pequena (`Aura`, em `ChatStart`), com as cores da comida girando devagar, respira e pulsa com a voz, e é dela que nasce o ponto que pensa. O título, os atalhos e as sugestões entram em sequência, subindo de leve. A tela de trás, fora da vez, não existe para o VoiceOver.O ✦ do cartão de Hoje leva à Conversa um pedido pronto, "Três ideias para o almoço de hoje…" (`askChatGPT`, no ambiente).

As horas aparecem como se escreve no dia a dia, "7h" e "19h30" (`Format.time`). Os arquivos de dieta e o que vai para o ChatGPT continuam com "07:00" (`Format.hhmm`).

Na faixa do dia, os pratos têm sempre o mesmo tamanho, quantas paradas houver: o que não cabe rola de lado, e o último à vista aparece pela metade para mostrar que a fila continua. O "+" na hora de agora diz "agora". O cartão da vez mostra "Agora" ou "A seguir"; os cartões vizinhos só aparecem no arrasto, inteiros. Trocar de prato faz o novo chegar girando, como quem serve à mesa (`Served`), e o anel desliza até ele. O ✦ é o último círculo da fileira de pratos.

Ao marcar "Comi", o prato voa do cartão até a faixa do dia (`LandingPlate`); o registro já foi gravado quando ele sai. Tocar nas calorias abre o `CaloriesPanel` por cima da tela, com os macros.

A tela Hoje não rola num iPhone comum: o `MealCard` ocupa a altura que sobra, e o que não couber rola dentro dele. Ele segue o protótipo: o prato no centro, o nome em serifa itálica (`.dish`), as calorias e os macros nas cores deles (`.protein`, `.carbs`, `.fat`), os outros pratos da refeição em miniatura para trocar num toque, as vitaminas num botão só, e "Comi este" ao lado de "Outra coisa". O botão do canto do prato, ou um toque no prato, abre a folha do prato (`DishSheet`), como no protótipo: as calorias e a parte de cada macro nelas, a porção (½, 1, 1½, 2), cada ingrediente com a quantidade e as calorias, e quanto do dia os macros e as calorias ocupam. A porção vale para o dia (`Diary.setPortion`, guardada no `DayLog` por refeição): o cartão mostra "1½ porção" junto das calorias, e o "Comi", a marca e as contas usam o prato nessa porção (`MealEntry.served`). Uma refeição já comida corrige a marca; outra coisa no lugar do prato fica como foi registrada, e a folha não oferece a porção. No alto (`TodayHeader`), a data pequena, o dia grande, a água (`WaterPill`) e o anel das calorias. Hoje e Plano têm o fundo `Meadow`, de creme a verde-claro. Arrastar para os lados passa de uma refeição para outra (`MealPager`). Verde cheio marca a ação principal ou a escolha atual; azul, só a água. Sem foto, o prato mostra o ícone do momento da refeição (`MealSymbol`), e os alimentos viram o destaque.

Uma refeição que ficou para trás sem marca (ou qualquer uma num dia que passou) mostra "Pulei" ao lado de "Comi este"; "Outra coisa" vira "Comi outra coisa", embaixo. O toque longo é sempre um atalho, nunca o único caminho: nos pratos da fila (`StripActions`) ele marca, pula ou troca sem abrir o cartão; no "+" da água, soma uma garrafa. O VoiceOver tem as mesmas ações. A barra de desfazer fecha com um toque fora do botão.

A lógica de Hoje, do pedido de fotos e do editor de refeição fica em `TodayState`, `PhotoRequest` e `MealEditorState`: valores sem SwiftUI, testados no Mac. As outras telas não precisam disso.

## Onde mexer

- **Ação nova:** um método no `Diary`, chamado com `model.edit` na tela. O `AppModel` não muda.
- **Efeito novo** (avisar outro app, por exemplo): `model.observe`, no `AppDelegate`.
- **Histórico:** tocar na data abre o calendário do mês (`Features/Today/HistorySheet`). O que cada dia registrou sai do `DayRecord`; as semanas que aparecem, a média e os meses que dá para abrir, do `HistoryMonth`. As seis medidas são casos de `Measure`: uma nova entra ali. "Corrigir" abre o dia em Hoje. Num dia que passou sem nenhuma marca, "Segui o plano" marca tudo de uma vez (`Diary.followPlan`); o desfazer só tira o que ele marcou (`unfollow`).
- **Cardápio de um dia só:** o ícone ao lado da data abre o `DaySheet`. Dois cardápios do mesmo tipo teriam o mesmo ícone; aí aparece uma letra do nome (`DayPlan.letter`).
- **Meta de água:** muda na folha da água (`WaterSheet`), por cardápio e de hoje em diante (`Diary.setWaterGoal`).
- **Comida fora do plano:** o "+" da faixa do dia fica na hora de agora e abre um prato vazio (`AddingCard`): falar, escrever, fotografar ou repetir algo já comido. Vira um `Extra`, guardado no `DayLog` com a hora. Até 30 minutos (`Extra.together`) de uma refeição comida, ele entra no cartão dela; longe de todas, ganha um lugar próprio na faixa (`Snack`, `SnackCard`). Quem junta é o `DayLog.gather`, na leitura: desmarcar o almoço não apaga o iogurte. A faixa segue a hora em que cada coisa foi comida (`DayStop`) e tem um tamanho só: o que não cabe rola, com o lugar aberto no centro.
- **Conta de um prato pelo ChatGPT:** `DishCalculator`, usado pelo "+" e por "Comi outra coisa".
- **Regra do dia** (o que conta, o que aparece junto): `DayOverview`. O que muda o registro (comeu, pulou, comeu outra coisa): `Diary`. Um campo novo em `DayLog` precisa aceitar arquivos sem ele.
- **Marca que continua valendo quando o cardápio muda:** `RecordMatcher`, que liga o que foi marcado (`Planned`: o lugar no dia e o horário) à refeição ou dose do mesmo horário.
- **Quantidade de um alimento:** `Amount`, com valor e unidade. O texto só é lido na importação e no que a pessoa escreve.
- **Mudança que pode esconder uma marca:** a tela pergunta antes, com `model.preview`. Desmarcar uma vitamina ou o que foi escrito à mão também pede confirmação (`Unmark`); uma refeição recém-marcada tem "Desfazer" (`MealUndo`), na mesma barra em que dá para marcar as vitaminas dela.
- **Mudança na dieta:** vale de hoje em diante. O `Diary` guarda a dieta em versões com data (`DietVersion`), e cada dia é lido com a que valia nele.
- **Campo novo no formato da dieta:** `DietFile`, depois `DietBuilder` e `pedido.md`.
- **Edição à mão** (horário, dias, prato padrão, pratos, alimentos): as regras, em `MealDraft` e `DayPlan.save`; as telas, em `Features/MealEditor`. Os dias da refeição só podem ser os do cardápio dela; o cartão do Plano resume os que faltam (`Format.mealDays`: "menos sáb", "só seg e qua"). O `DietExporter` leva as mudanças no pedido "Ajustar a atual". As vitaminas da refeição também se escolhem ali, só no cardápio dela (`DayPlan.choose`). Toda mudança no plano vira uma versão nova da dieta, de hoje em diante; o editor diz o número antes de salvar, e "Versões", no menu do Plano, lista todas (`Diary.dietVersions`). No editor, os pratos ficam em grade (`DishTile`): o toque abre o prato, a estrela marca o padrão e o × tira.
- **Alimentos da busca:** `alimentos.json`, da base USDA (domínio público), por 100 g. Quem lê é o `FoodCatalog`. O carboidrato é o total da base, com a fibra.
- **Macros:** `Macros` soma proteína, carboidrato e gordura. Os dois últimos podem faltar num alimento; aí o total do dia é só um mínimo, e a tela diz de quem falta saber. As metas são as da dieta (`targets`) ou a soma dos pratos de sempre. O que foi gravado antes de o app usar esses números é completado ao abrir, pelo `MacroFiller`.
- **Código de barras:** a leitura, em `Dishes/BarcodeFoodView`; a consulta ao Open Food Facts, em `ProductBase`; o que aparece para conferir, em `FoodForm`. Só o código sai do aparelho. O alimento conferido fica no diário (`Diary.remember`), e o mesmo código não precisa mais de internet.
- **Texto do pedido à IA:** `Core/Sources/DietExchange/Resources`.
- **Ditado na Conversa.** O iPhone transcreve no próprio aparelho (`Listener` com `SpeechTranscriber`). `ChatDictation` monta a prévia e `DictationDraft` conserva a seleção inicial. Concluir ou ficar em silêncio apenas deixa o texto no campo. A pessoa pode corrigir, ditar mais e tocar em Enviar. A resposta chega por escrito, com os mesmos cartões das mensagens digitadas. [Fluxo e decisões](docs/conversa-voz.md).
- **Fotos dos pratos:** o login do ChatGPT em outros apps não gera imagens, então quem cria é o iOS, pela folha do Image Playground (`PhotoStudio`), quatro pratos por vez em uma grade de 2×2 que o app recorta. O pedido vai em inglês (`PhotoPrompt`), porque o filtro do iOS recusa palavras comuns em português, como "canela"; com o ChatGPT ligado, é ele que descreve cada prato, como um food stylist descreveria uma foto de revista: textura, brilho e arrumação, e um prato de uma cor só ganha por cima algo que já está nele (`pedido-descricoes.md`). Todo pedido leva também o estilo de foto profissional (`PhotoPrompt.style`): luz de janela, sombras macias, cores vivas. O pedido levado ao ChatGPT ou a outra IA (`pedido-foto.md`) fica como está. Num iPhone sem o Image Playground, ou para usar outra IA, dá para copiar o pedido e trazer a imagem pronta.
- **ChatGPT ligado ao app:** o login e os pedidos, em `Core/Sources/ChatGPT`; a página de login, em `App/ChatGPTPage`; a conta, em `App/ChatGPTSheet`; as telas, em `Features/Import`. É o "Sign in with ChatGPT" da OpenAI, sem chave de API, ainda uma prévia para uso próprio e código aberto: um app pago ou fechado precisa pedir liberação a ela. Antes do login, `ChatGPTButton` diz o que vai para a OpenAI e espera a pessoa concordar; a App Store exige isso. O login volta por um endereço local (`Loopback`) e fica no Keychain. Cada renovação inutiliza a anterior, então só uma acontece por vez. O pedido vai numa mensagem só (`entrega-no-app.md`); se a dieta vier com erros, `DietReading` pede a correção uma vez. Em "Comi outra coisa" (`Features/Today/OtherMealView`), `DishEstimate` pede os alimentos e as quantidades (`pedido-prato.md`); as calorias saem da tabela do app, e só as de um alimento desconhecido ficam com a estimativa. Nos testes de interface, `DIETA_CHATGPT` traz a resposta pronta; uma linha `---` separa as de vários pedidos.
- **Dieta em andamento:** `DietWork` lê, cria ou muda uma dieta, e sobrevive à troca de aba: a cápsula em cima do menu mostra quanto falta. `DietProgress` conta o que já chegou no texto incompleto, e `DietPace` estima o resto pela dieta de antes. Se a internet cair, `DietResumption` pede só o que falta. Com o app fechado, quem mantém o pedido é o iOS (`ContinuedWork`, um `BGContinuedProcessingTask`), com o andamento na tela bloqueada; o simulador não tem isso e só mantém a tela acesa. Nos testes, `DIETA_RITMO` deixa a resposta lenta, e uma que termina em "queda" perde a internet ali.
- **Primeiro uso:** a `WelcomeView` já mostra os três começos (minha dieta, montar do zero, outra IA), e o `ImportView` abre direto no escolhido; montar do zero sem conta passa antes pela entrada no ChatGPT. A conferência (`ReviewStep`) mostra um dia do primeiro cardápio, com as vitaminas na linha do prato. Na primeira dieta, ela tem a chave "Avisar na hora das refeições"; a pergunta do iOS vem ao ligar.
- **Conversa:** `Features/Chat`, um cartão que cresce do pedido do dock e só aparece com o ChatGPT ligado. O serviço não guarda nada, então cada pergunta leva as últimas falas e, nas instruções (`ChatContext`, `pedido-conversa.md`), a dieta, as vitaminas e 30 dias de marcas, conforme as três chaves da conta. A resposta é texto com, às vezes, um bloco ```` ```app ````: `ChatAnswer` o lê e confere, e as telas desenham os cartões. Perguntas sobre um dia, vários dias ou o cardápio são respondidas com um cartão (`DayCard`, `TrendCard`, `MenuCard`, `MealWeekCard`) e uma frase: o ChatGPT só diz o que mostrar, e os números saem do registro (`DayRecord`, `MealWeek`) e da dieta. O que a pessoa conta que comeu (`EatenIdea`) entra em Hoje com um toque no cartão, como comida fora do plano ou no lugar de uma refeição. Uma proposta (`MealChange`) troca um prato, muda um horário ou tira pratos das opções de uma refeição (`removes`, mostrados riscados no `ChangeCard`, com o que fica embaixo), e só entra no cardápio com um toque; só dá para desfazer enquanto nada mais mudou nele. Tirar pratos é sempre uma mudança pequena: as instruções proíbem pedir uma dieta nova para isso, que levaria minutos. Pedidos de opções sem mais detalhes ganham antes uma pergunta ("tem algo em mente?") com respostas prontas. As opções vêm com o porquê, no texto e em cada prato (`OptionIdea.why`, embaixo do nome na `DishGallery`), e miram as metas: a seção "Hoje, frente às metas" (`ChatContext.goals`) leva pronta a conta do que foi comido e de quanto cada refeição em aberto precisa para as metas fecharem. As instruções pedem um insight do registro por resposta, com o número. O cartão se monta enquanto a resposta chega (`ChatProgress`, `BuildingCard`). Uma mudança maior é feita ali mesmo (`DietWorkCard`) e passa pela conferência da importação, como "Montar do zero" (`Features/Import/CreateStep`). A conversa fica só na memória. No campo vazio, tocar no microfone dita para revisar; segurar dita e, ao soltar, envia (`ChatComposer.holdToTalk`). O silêncio nunca envia sozinho.
- **Lembretes:** o que avisar e quando, em `Reminder`; o que a pessoa escolheu, em `ReminderSettings`; a entrega ao iOS e as respostas, em `App/ReminderCenter`; a oferta e os ajustes, em `App/RemindersSheet`. Ao vivo, `App/LiveReminders` agenda as Atividades ao Vivo, e o que o iOS não aceita (são no máximo cinco por app) vai como aviso comum. O desenho delas fica em `Widgets/`; `App/Shared` é compilado nos dois.
- **Logo:** os originais ficam em `logo/final`; o app e os widgets usam `App/Shared/Brand.xcassets`: `Logo`, colorida, e `prato`, o símbolo de uma cor só para abas, tela bloqueada e Central de Controle. Nos avisos, o iOS mostra o ícone do app.
- **Widgets:** o app grava o resumo do dia em `App/WidgetFeed`, a cada mudança. O que aparece em cada hora (a refeição da vez, "Marcado", o caminho do sol) está em `DietGlance`, com testes; o desenho, em `Widgets/`; as cores, em `Look`. Os botões (`App/Shared/WidgetActions`) rodam no processo do app, porque só ele grava o diário.
- **O que é gravado:** leia o comentário de `DiaryFile`. Os testes com `dieta-v1*.json` e `dieta-v2.json` protegem quem já usa o app: antes de mudar o formato, grave um arquivo e o que cada dia mostra (`Summary.swift`) com o código antigo.

## Dados

`dieta.json` guarda a dieta e o histórico. A pasta `fotos` guarda as fotos próprias, já recortadas em quadrado (`PhotoCrop`; `PhotoGrid` separa uma imagem com vários pratos), e o nome do arquivo diz de que prato é. `dieta-copia.json` é a cópia diária: se o arquivo principal estiver ilegível, ele é guardado e a cópia entra no lugar. `atividade.txt` lista as últimas ações, só no iPhone, para descobrir a causa quando um registro some.

A dieta entra por um JSON `liferoutine.diet`, versões 1 a 4, o mesmo do No Pique.

## Registro de decisões

### Conversa · 17/12/2026

- **Média · Cartões e privacidade · Implementada.** O ChatGPT indica o que mostrar. O app consulta o diário e o cardápio para que uma correção apareça nos cartões sem reenviar a pergunta. Cada gráfico conserva as datas da pergunta mesmo depois da virada do dia. Se a pessoa ocultou o registro, o app ignora pedidos de cartões do histórico nessa resposta.
- **Média · Ditado · Implementada.** A voz na Conversa substitui apenas a digitação. O envio automático e os comandos de voz foram retirados da aba. Cancelar preserva o texto anterior e o anexo. Os testes usam falas simuladas. Captura e reconhecimento reais dependem do iPhone.
- **Pequena · Médias · Implementada.** O gráfico segue o arredondamento do calendário, inclusive nas frações de doses. Considera valores positivos da medida e inclui hoje apenas quando não há valores anteriores no período. Um dia vazio aparece como “Sem marca”.
- **Média · Resumo do dia na Conversa · Implementada.** Para consultas diretas de hoje e ontem, `DayRequest` abre o cartão a partir do diário, sem esperar uma resposta do ChatGPT. Pedidos de detalhe usam a data do cartão anterior. A consulta fica no contexto da conversa para perguntas futuras. Anexos, perguntas abertas e pedidos de mudança seguem o fluxo habitual.
- **Pequena · Leitura por refeição · Implementada.** O cartão alterna entre o resumo e a comparação dos pratos. A barra mais longa representa a maior contribuição para a medida escolhida. O horário ajuda a localizar a refeição e os rótulos distinguem refeições puladas das que ficaram sem marca.

### Resumo do dia · 17/12/2026

- **Média · Quando mostrar · Implementada.** Assim que todas as refeições forem marcadas como comidas ou puladas, Hoje mostra o saldo de calorias e um destaque sobre os nutrientes. Água e vitaminas podem continuar pendentes. O resumo também abre pelo histórico e acompanha correções no diário.
- **Média · Como comparar · Implementada.** `DayBalance` usa as metas do cardápio daquele dia e inclui extras. Compara os valores exibidos em gramas e calorias e usa mililitros para a água. O destaque considera a maior diferença proporcional entre os macronutrientes. O cálculo é local e descreve os registros em relação ao plano.
- **Pequena · Dados ausentes · Implementada.** Uma refeição sem marca deixa o balanço de comida parcial. Uma refeição pulada é uma escolha registrada. Quando faltam dados em um alimento, só os nutrientes afetados ficam com a comparação incompleta.
