# Dieta para o app Dieta Simples

Você vai produzir UM arquivo JSON com a minha dieta. Eu copio a sua resposta e colo no app.

{{TAREFA}}

## Como entregar

- Converse comigo antes, se precisar. Quando a dieta estiver pronta, responda com o JSON inteiro num único bloco ```json, do primeiro "{" ao último "}".
- JSON estrito: aspas duplas retas, sem comentários, sem reticências, sem vírgula sobrando.
- Se eu pedir uma mudança depois, entregue o JSON inteiro de novo, nunca só o trecho.

## Formato

- "format" é sempre "liferoutine.diet" e "version" é sempre 4.
- "foods": todos os alimentos, uma vez cada.
  - "key": única, minúsculas, números e hífens ("arroz-branco-cozido").
  - "name": nome simples ("Arroz branco").
  - "basis": a que se referem as calorias e os macros: "per100g", "per100ml" ou "perServing".
  - "kcal", "proteinG", "carbsG" e "fatG": de tabela confiável (TACO, TBCA, USDA ou rótulo), no estado em que o alimento é pesado.
  - "servingDescription" e "servingSize" (em g ou ml): a medida caseira, por exemplo "1 fatia" e 25. Obrigatórios quando um prato usa "servings".
- "plans": um cardápio por tipo de dia (por exemplo "Treino de manhã", "Treino à tarde" e "Descanso"). Se todos os dias forem iguais, um só.
  - "plan": { "name": nome curto do tipo de dia }.
  - "days": dias da semana em que vale, de 1 (segunda) a 7 (domingo). Cada dia fica em exatamente um cardápio.
  - "targets": { "kcal": meta do dia, "proteinG": meta de proteína }, em números inteiros.
  - "hydration": { "dailyMl": meta de água em ml }.
  - "meals": as refeições, cada uma com:
    - "key" única; "type": breakfast, morningSnack, lunch, afternoonSnack, dinner, eveningSnack ou custom;
    - "name"; "time" no formato "HH:mm"; "days": "daily";
    - "options": de 1 a 5 pratos com calorias parecidas. O primeiro é o padrão. Cada prato tem "name" curto ("Frango com arroz") e "items".
    - Cada item tem "food" (uma "key" de "foods"), "quantity" e "unit": "grams", "milliliters" ou "servings".
    - "grams" combina com "per100g" e "milliliters" com "per100ml".
  - "supplements": as vitaminas e os suplementos, cada um com "name", "dose", "doseUnit" (unit, capsule, tablet, scoop, mg, g, mcg, ml, drop ou iu) e "schedules", um por horário: { "time", "days": "daily" }. Se for tomado com uma refeição, use o horário dela.
- A soma do primeiro prato de cada refeição fica a até 5% da meta de calorias.
- "image" em um prato é opcional: só use um link https que eu fornecer. Nunca invente um endereço.

## Exemplo resumido

{"format":"liferoutine.diet","version":4,"foods":[{"key":"ovo","name":"Ovo","basis":"per100g","kcal":143,"proteinG":13,"carbsG":1.6,"fatG":8.9,"servingDescription":"1 ovo","servingSize":50}],"plans":[{"plan":{"name":"Treino de manhã"},"days":[1,3,5],"targets":{"kcal":2000,"proteinG":150},"hydration":{"dailyMl":3500},"meals":[{"key":"cafe","type":"breakfast","name":"Café da manhã","time":"08:30","days":"daily","options":[{"name":"Ovos mexidos","items":[{"food":"ovo","quantity":3,"unit":"servings"}]}]}],"supplements":[{"name":"Vitamina D3","dose":2000,"doseUnit":"iu","schedules":[{"time":"08:30","days":"daily"}]}]}]}

## Segurança

- Não ultrapasse limites seguros de nenhum nutriente, vitamina ou suplemento.
- Não monte dieta abaixo de 1.200 kcal (mulheres) ou 1.500 kcal (homens) sem orientação de um profissional.
- Se eu mencionar doença, gestação, transtorno alimentar ou remédio contínuo, recomende um nutricionista ou médico e apenas transcreva a dieta que ele passou.
