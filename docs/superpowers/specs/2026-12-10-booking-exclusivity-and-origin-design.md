# Exclusividade de agenda e origem do agendamento

## Intenção

Corrigir a agenda compartilhada da NutriBroow e identificar de forma confiável o link/parceiro de origem. Às segundas-feiras, o presencial da UrbanFit Guaratiba (`parceiro-02`) é exclusivo nos horários efetivamente cadastrados; durante esses intervalos nenhum link pode oferecer on-line ou outro local presencial.

## Evidências atuais

- A produção usa slots de 45 minutos. A agenda presencial UrbanFit de segunda tem slots começando às 07:00, 08:00, 09:00, 10:00 e 13:00 até 20:00, com intervalo de 15 minutos entre consultas.
- A agenda on-line geral tem slots de segunda às 09:00, 10:00, 11:00 e 13:00–18:00. Os horários 09:00, 10:00 e 13:00–18:00 coincidem com slots UrbanFit; 11:00–11:45 não coincide.
- O link geral e Labudega 1/2 resolvem o presencial para Consultório Campo Grande, cujos slots de segunda conflitam com os horários presenciais da UrbanFit.
- A disponibilidade e a reserva checam sobreposição entre reservas, mas não aplicam os slots UrbanFit como bloqueio recorrente. A trava de reserva usa apenas o horário inicial exato, portanto inícios distintos parcialmente sobrepostos não são serializados.
- `reservations.academy_id` é usado ora como parceiro de origem, ora como local presumido. O payload de e-mail não inclui origem e a mesma mensagem é enviada ao paciente e à clínica.
- O formulário ainda contém o campo opcional `Academia:`. Os dados históricos devem continuar armazenados e compatíveis.

## Abordagens consideradas

1. Filtrar somente a interface: simples, mas a RPC de reserva ainda aceitaria chamadas diretas e concorrentes conflitantes. Rejeitada.
2. Desativar os slots conflitantes de forma permanente: reduz a flexibilidade da agenda e apaga a distinção entre horário não cadastrado, bloqueio recorrente e reserva. Rejeitada.
3. Manter os slots cadastrados como fonte de verdade e aplicar as regras em ambos os lados do backend: a RPC de disponibilidade oculta intervalos conflitantes e a RPC transacional de reserva repete as validações sob trava global/por dia. Persistir origem em campos próprios e gerar payloads separados para paciente e nutricionista. Escolhida na proposta aprovada pelo usuário.

## Regras aprovadas

- Usar a agenda presencial ativa de `parceiro-02` como fonte dos intervalos exclusivos, comparando os intervalos completos em fuso `America/Sao_Paulo`; não codificar a segunda inteira nem fixar manualmente horários já presentes na agenda.
- Na segunda, somente o QR/link `parceiro-02` pode devolver slots presenciais UrbanFit. Todos os outros links devolvem somente on-line, e a disponibilidade on-line de todos os links exclui qualquer consulta que se sobreponha a um slot presencial UrbanFit.
- Fora desses intervalos, manter as agendas cadastradas e aprovadas das outras unidades. Parceiros sem local/agenda presencial habilitados seguem sem vagas presenciais.
- Reservas confirmadas e temporárias/em pagamento ainda válidas bloqueiam globalmente qualquer slot sobreposto. Expiração e cancelamento liberam o intervalo; não alteram os slots de exclusividade.
- A proteção de concorrência deve cobrir slots com horários de início diferentes e intervalos parcialmente sobrepostos.
- Gravar origem de link separadamente do local físico. Identificadores de parceiro vêm do código resolvido no backend; o link geral é “Agendamento direto — link do nutricionista”. Para reservas antigas sem evidência inequívoca, usar origem não identificada.
- Renomear “Indicado por:” para “Encaminhado por:” e manter opcional. Remover “Academia:” de formulário, validação nova e comunicações, sem apagar valores históricos nem quebrar contratos antigos.
- Apresentar a origem no e-mail e nas mensagens dirigidas ao nutricionista; não incluir a origem no e-mail destinado ao paciente. Manter modalidade, endereço/local e horário de atendimento separados da origem.
- QR codes devem continuar apontando a `?unidade=<código>` correto. Preservar os aliases existentes (YouFit `parceiro-01`) e o mapeamento de `parceiro-02` a UrbanFit.

## Fora de escopo

- Alterar preços, duração de consultas, janelas de antecedência ou horários aprovados fora da segunda-feira.
- Apagar a coluna histórica `referrer_academy` ou inferir parceiro antigo apenas a partir do local.
- Alterar a agenda física da UrbanFit sem uma mudança aprovada do cadastro.

## Validação e publicação

Antes de publicar, validar disponibilidade do link geral e dos QR codes, reserva direta e tentativas simultâneas/parcialmente sobrepostas, bloqueios e liberações por estado, campos do formulário, persistência da origem durante pagamento, separação entre payloads do paciente e do nutricionista, calendário, horários e compatibilidade histórica. Publicar migração e Edge Function(s) necessários somente após todos os testes passarem; depois, repetir verificações de leitura e chamadas seguras na produção.

## Notas de implementação

- Confirmar/reconciliar a migração `urbanfit_monday_availability` aplicada em produção e ausente do diretório local antes de executar o mecanismo de publicação de migrações.
- Conferir os QR assets impressos, já que o manifesto `print/partners.json` lista apenas `parceiro-03` a `parceiro-09`, enquanto `01` e `02` aparecem como códigos legados na documentação.
