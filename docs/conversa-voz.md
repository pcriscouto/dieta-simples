# Ditado na Conversa

[Experimentar a prévia](conversa-voz.html)

A voz serve exclusivamente para inserir texto. O chat continua respondendo por escrito e com os cartões visuais existentes. O ditado substitui a conversa falada na aba Conversa.

## Fluxo implementado

1. Tocar no microfone do campo de mensagem. Manter a conversa e os anexos visíveis.
2. Transcrever no próprio campo, com a luz e as ondas da voz. Uma pausa para pensar nunca envia texto.
3. Tocar em **Concluir** para encerrar a captura. Ao detectar silêncio prolongado, parar e conservar o rascunho. **Cancelar ditado** recupera exatamente o texto anterior.
4. Corrigir com o teclado ou ditar mais. No app, inserir no cursor e atualizar somente o trecho em ditado.
5. Tocar em **Enviar**. O texto segue o mesmo fluxo de uma mensagem digitada. A resposta aparece na tela. O microfone permanece desligado.

## Registro de decisões

| Impacto e estado | Decisão e motivo |
| --- | --- |
| Média · corrigida | Retirar a proposta de síntese de voz, escuta contínua, respostas faladas e comandos de confirmação. A pessoa quer somente transcrever. “Pode”, “confirmar” e “enviar” entram como texto literal. |
| Média · implementada | Separar concluir de enviar. A transcrição não altera o diário, a dieta nem os cartões. Nenhum trecho parcial segue ao chat. |
| Pequena · implementada | Preservar o rascunho e anexos ao ditar mais. Em interrupção, conservar o trecho disponível para revisão. Se o microfone estiver indisponível, manter o teclado acessível. |
| Pequena · implementada | Manter o estado em texto, com rótulos para VoiceOver e movimento reduzido. A prévia usa frases simuladas acrescentadas ao fim do campo. Trocar o exemplo preserva o rascunho. |
| Média · implementada | O ditado encerra após cinco segundos sem palavras novas ou dez segundos sem nenhuma fala. O intervalo maior permite pensar durante uma lista. A aba Hoje conserva as pausas próprias. |

## Validação prevista no iPhone

Testar pausas, negação de permissão, transcrição interrompida, correção de quantidade, cancelamento com texto prévio e envio único. Ditar “pode confirmar” com uma alteração pendente deve apenas preencher o campo.

### Refinamento visual

**Média · implementada.** A Conversa é uma cena só. O painel de ditado, com título, divisória e botões próprios, foi retirado: trocava o campo por outro objeto e fazia a tela pular.

- O campo nunca sai do lugar. O “+” gira e vira cancelar, o microfone vira as ondas, e o botão verde passa de ditar a concluir, enviar e parar no mesmo ponto.
- Enquanto ouve, uma luz com as cores da comida acompanha a voz em volta do campo e se apaga devagar no silêncio que vai encerrar o ditado. Os pratos da abertura reagem junto.
- As letras surgem do desfoque (`ArrivingText`), no ditado e na resposta.
- Ao enviar, o texto parte de onde estava escrito e vira o balão; o prato da abertura vira o prato vivo da espera.
- O que rola se desfaz antes do título e atrás do campo, sem corte.
- Tudo usa a mesma mola (`Animation.flow`, em `DesignSystem/Flow.swift`). Com Reduzir Movimento, luz e ondas ficam paradas e o texto aparece direto.
