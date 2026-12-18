# Conversa 2.0

## A primeira tela

A abertura da [Conversa Mágica](conversa-magica.html) coloca as ações sobre a dieta no primeiro plano. O prato central abre as opções da refeição em andamento. Os seis atalhos permitem explorar pratos, iniciar pedidos de troca e ajustes, cozinhar com ingredientes disponíveis, criar uma dieta e consultar resultados. O campo de mensagem e o microfone continuam disponíveis.

A galeria usa as opções do cardápio ou as ideias recebidas para uma refeição. A pessoa pode deslizar, usar as setas, conferir porções e localizar os extremos de calorias e proteína. A comparação mostra o prato escolhido, a alternativa e o efeito da decisão sobre o dia. Fechar preserva a dieta.

O total previsto soma o que foi registrado, incluindo extras, e as opções das refeições em aberto. Uma refeição pulada fica fora. Se o prato não cabe mais hoje, a comparação usa a opção habitual e omite a projeção de hoje. Medidas incompletas aparecem como traço.

## Prévia interativa

Abra [Comparações e porções](conversa-previa.html) no navegador. Os números são ilustrativos. Troque a medida entre proteína, calorias e água. No segundo cartão, use os botões de meia porção para ver o saldo passar de abaixo para acima da meta. A prévia usa a foto local do projeto e não grava alterações.

## Arquitetura e critérios de entrega

A primeira etapa usa `ConversationStart` em `DietApplication`. A tela observa as preferências, o relógio e o diário. A refeição segue `DayOverview.nextMeal`, o resumo vem de `DayRecord` e o destaque final vem de `DayBalance`. `ChatStart` reutiliza `Plate`, `DishGallery` e `DayCard`. Abrir a aba não chama o modelo nem grava dados. Os atalhos passam a uma coluna quando o texto cresce.

As próximas etapas são incrementais. Cada uma deve funcionar com as anteriores e preservar o diário quando a pessoa cancelar.

| Etapa | Interação e desenho | Implementação e teste de aceitação |
| --- | --- | --- |
| 2 · Comparações | Duas semanas lado a lado, linhas por medida, datas e quantidade de dias válidos | Calcular no núcleo com 14 dias encerrados. Excluir dias incompletos da média de comida e mostrar a cobertura de cada período. Se faltar uma base válida, omitir a variação percentual. Testar semanas sem dados e mudanças de meta. |
| 3 · Simulação | Prato, porção ajustável e colunas “Agora” e “Com o prato” | Projetar sobre uma cópia do registro. Separar adição e substituição. Recalcular antes de confirmar se o diário mudar. Testar cancelamento, duplo toque e virada de dia. |
| 4 · Padrões | Uma observação curta com gráfico e acesso às datas de origem | Comparar períodos equivalentes. Exibir frequência e tamanho da amostra. Evitar atribuir causa a coincidências. Testar lacunas e refeições puladas. |
| 5 · Histórico da conversa | Lista por data, busca e exclusão | Persistência local opcional, separada do diário. Excluir anexos por padrão. Respeitar a conta e as permissões atuais ao retomar. Testar troca de conta e exclusão. |
| 6 · Foto | Foto, itens e porções editáveis antes de registrar | Reutilizar o anexo escolhido pela pessoa. Indicar o que foi estimado. Conferir o total após cada edição e exigir confirmação. |
| 7 · Relatórios | Destaque semanal na abertura, com opção de dispensar | Gerar localmente sob demanda. Avisos externos só com adesão. Testar recusa, fuso horário e repetição. |

## Registro de decisões

| Impacto e estado | Decisão e motivo |
| --- | --- |
| Média · implementada | Destacar a mesma refeição que a regra de Hoje seleciona pelo horário. A foto central substitui o cartão verde da primeira proposta. |
| Média · implementada | Calcular o destaque somente quando dieta e registros estiverem liberados. A refeição em aberto revela informações de ambos. |
| Pequena · implementada | Usar uma pergunta de abertura sem inferir o nome da pessoa. Manter atalhos de escrita e de voz e apresentar as opções e o resumo na própria aba. |
| Média · planejada | A comparação de semanas e a simulação de porções continuam independentes da comparação de pratos. Memória e avisos ficam para etapas próprias, pois alteram a retenção e a exposição de informações. |
| Média · implementada | Reutilizar a galeria para pratos locais e sugestões de uma refeição. Para pedidos explícitos de vários cardápios, preservar a inclusão conjunta para que nenhum destino seja ignorado. |
| Média · implementada | Guardar a troca temporária no registro do dia, com o prato completo. Isso preserva a escolha após reabrir o diário sem ampliar as opções permanentes. Revalidar a comparação na confirmação e proteger escolhas posteriores ao desfazer. |
| Média · implementada | Separar adicionar e tornar habitual. A primeira ação preserva a escolha atual. A segunda troca o padrão do cardápio e mantém o prato anterior como opção. Refeições já registradas conservam seu conteúdo. |
| Pequena · implementada | Usar a imagem disponível para o prato. Na ausência de foto, mostrar um ingrediente reconhecido ou um símbolo. As imagens de exemplo ficam restritas à decoração da abertura. |
| Pequena · implementada | A abertura varia pelo dia e a cada nova conversa iniciada após uma troca de mensagens. A seleção local mantém o texto estável enquanto a pessoa lê no mesmo contexto. O contador da sessão reinicia ao fechar o app. |
| Média · implementada | Usar a refeição em aberto e o encerramento do diário somente quando dieta e registro estiverem liberados. Até 30 minutos antes da refeição, vale a regra de Hoje. Mais de 90 minutos depois do horário planejado, preferir perguntas sobre o registro, pois a refeição pode ter acontecido sem marcação. Em horários mais distantes antes da refeição, convidar a planejar. |
