# SincronizaÃ§Ã£o automÃ¡tica

## Fluxo do RH

1. Criar o ciclo com datas e participantes corretos.
2. Vincular os formulÃ¡rios da conta institucional. FormulÃ¡rios conhecidos recebem o mapeamento jÃ¡ conferido; outros exigem conferir as perguntas antes de salvar.
3. Distribuir o link de preenchimento. Google Forms continua sendo a coleta.
4. A rotina de servidor consulta as respostas a cada dois minutos, mesmo com o painel fechado, **apÃ³s a ativaÃ§Ã£o do agendador**.
5. O painel aberto consulta os resultados salvos a cada 30 segundos. O botÃ£o Sincronizar permanece para antecipar uma consulta.

Respostas precisam estar dentro das datas do ciclo, identificar pessoas cadastradas e respeitar os vÃ­nculos e as escalas. Respostas incompatÃ­veis sÃ£o informadas como rejeitadas; nÃ£o sÃ£o atribuÃ­das por aproximaÃ§Ã£o de nomes. Uma resposta invÃ¡lida nÃ£o deve impedir a importaÃ§Ã£o das vÃ¡lidas. Resultados jÃ¡ importados sÃ£o preservados quando deixam de aparecer na consulta ao Google.

## AtivaÃ§Ã£o pelo responsÃ¡vel tÃ©cnico

- Aplicar `supabase/schemas/04_automatic_sync.sql` no projeto institucional.
- Configurar `SUPABASE_SECRET_KEY` (ou a chave legada `SUPABASE_SERVICE_ROLE_KEY`) exclusivamente no servidor da Vercel. Nunca usar prefixo NEXT_PUBLIC.
- Configurar `CRON_SECRET` aleatÃ³rio, com pelo menos 32 caracteres, no servidor.
- Guardar o mesmo CRON_SECRET no Supabase Vault, com nome `cardiofitness_sync_secret`.
- Publicar a versÃ£o do sistema e aplicar `supabase/schedule-automatic-sync.sql`.
- Verificar o retorno HTTP do agendador e a data da Ãºltima sincronizaÃ§Ã£o da avaliaÃ§Ã£o. O simples disparo de um job nÃ£o comprova importaÃ§Ã£o bem-sucedida.

## Teste de aceitaÃ§Ã£o

Usar formulÃ¡rio, pessoas e ciclo claramente identificados como TESTE, separados de Outubro. Enviar uma resposta pelo Google Forms; aguardar o agendador, sem clicar em Sincronizar; comprovar resposta e pontuaÃ§Ã£o no painel. Verificar mais uma execuÃ§Ã£o para garantir ausÃªncia de duplicaÃ§Ã£o. Manter os registros para conferÃªncia e remover somente quando solicitado.

## SituaÃ§Ã£o desta entrega

Ativada em produÃ§Ã£o em 09/10/2026: migraÃ§Ã£o 04 aplicada, credenciais somente no servidor da Vercel e Supabase Vault, agendador cardiofitness-forms-sync ativo a cada dois minutos. Deploy de ativaÃ§Ã£o: 5UKQJvZthaqhY1rXopWEqq1omkcG (commit 7815040). Primeira execuÃ§Ã£o comprovada Ã s 16:40 UTC: HTTP 200, trÃªs avaliaÃ§Ãµes consultadas, trÃªs sincronizadas, nenhuma falha.

Teste real em formulÃ¡rio separado: resposta enviada pelo Google Forms e importada pelo agendador, sem clicar em Sincronizar. Resultado no painel: uma resposta, 100% de participaÃ§Ã£o, mÃ©dia 3,00/4, respondente e lÃ­der fictÃ­cios corretos. Outubro mantÃ©m os 33 participantes oficiais; os dois cadastros de teste estÃ£o separados em ciclo sem validade oficial e permanecem para revisÃ£o do responsÃ¡vel. NÃ£o distribuir o formulÃ¡rio de teste ao RH.

Segunda execuÃ§Ã£o automÃ¡tica comprovada Ã s 16:42 UTC: data da sincronizaÃ§Ã£o avanÃ§ou e a contagem permaneceu em uma resposta, sem duplicaÃ§Ã£o.

## Respostas de texto

A partir da migração `05_text_answers.sql`, os campos de resposta curta e parágrafo do Forms são importados junto das notas. Campos usados para identificação não são duplicados como feedback. Perguntas sem resposta e seções condicionais não preenchidas não aparecem. O conteúdo é preservado como texto, sem executar HTML.

No resultado da avaliação, a seção **Respostas de texto** mostra pergunta, resposta, respondente, pessoa avaliada, data e perspectiva. Os filtros de pessoa e perspectiva também se aplicam aos textos. Apenas RH autorizado acessa o conteúdo.

A sincronização consulta novamente o histórico dos ciclos elegíveis, preenchendo os textos das respostas já importadas sem exigir novo envio. As regras de período, identificação, vínculos e deduplicação permanecem. Textos não alteram médias.

## Perguntas por setor/seÃ§Ã£o
A migraÃ§Ã£o 06 guarda os tÃ­tulos reais das seÃ§Ãµes do Google Forms como metadados separados do mapeamento. Resultado da avaliaÃ§Ã£o e detalhe individual agrupam perguntas por essas seÃ§Ãµes e mostram somente perguntas respondidas no recorte atual. Perguntas de mesmo tÃ­tulo continuam distintas pelo ID, com mÃ©dias e quantidade de respostas prÃ³prias. Nenhuma nota Ã© unificada por tÃ­tulo.
