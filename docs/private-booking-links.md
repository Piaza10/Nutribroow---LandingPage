# Links privados de agendamento

Os links novos usam `?u=<identificador-aleatorio>-<numero>`. A associação com a unidade fica na tabela `booking_link_tokens` do Supabase. A tabela permite leitura pelo servidor e por administradores do projeto. O navegador não recebe a associação.

Os identificadores foram gerados no banco e não fazem parte do repositório. Guarde a planilha e os QR codes gerados em um local privado. O número no final do link é visível e pode permitir reconhecer a unidade quando a numeração anterior já é conhecida. O local de uma consulta presencial também precisa aparecer para o paciente.

Os links antigos com `?unidade=` continuam aceitos. Os novos QR codes precisam ser distribuídos para que novos acessos usem os identificadores aleatórios.

Para gerar os arquivos novamente, exporte os registros da tabela com os campos `template`, `name` e `token` para um `links.json` em uma pasta fora do repositório. `template` deve conter o número de 01 a 09 usado pelos cartazes existentes. Execute `node scripts/generate-private-booking-qrs.mjs <pasta-privada>` a partir da raiz do projeto. O script grava os QR codes, cartazes e a planilha nessa pasta.
