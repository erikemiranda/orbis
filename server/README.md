# Orbis — backend local de workspace

PHP 8.1+ 64 bits, JSON e arquivos binários, sem banco externo. Este backend é executado pelo host Windows do Orbis; nenhum servidor de hospedagem pessoal é necessário.

## Instalação e proteção dos dados

O host gera uma configuração privada por instalação, token proprietário aleatório e certificado TLS local. `ORBIS_CONFIG` deve apontar para o arquivo de configuração privado que fica fora da raiz de documentos HTTP; o PHP rejeita configuração/dados dentro da raiz pública. O host coloca o backend e a interface em uma raiz de execução separada. No Windows, as permissões do diretório do próprio perfil protegem os arquivos dos outros usuários do computador. O host encaminha a API por HTTPS na rede local, e por HTTP somente no loopback do próprio computador. Não encaminhe a porta do host para a internet.

- `initial_space_name` cria o primeiro espaço pessoal após o primeiro acesso proprietário autenticado; o conteúdo existente nunca é substituído.
- `quota_bytes` é a cota alocada ao aplicativo (60 GiB por padrão); alertas em 15 GiB. Não representa o espaço livre total do disco. Reserve espaço físico suficiente também para montagem de arquivos grandes.
- O código de pareamento contém endereço privado, impressão digital SHA-256 do certificado e código proprietário. Trate-o como senha; não o publique. A API nunca aceita credenciais na URL.
- As atualizações opcionais podem ser instaladas com manifestos locais de hash/tamanho e mesma assinatura (Android), nunca por servidor externo obrigatório.

## API v1 e segurança

Base `/api.php` no host local. Todos os endpoints necessitam bearer. O contrato principal está em `../API.md`.

- GET `?action=session`: role owner/read/write e lista de espaços acessíveis, armazenamento, indicadores de IA. O proprietário vê global; um código read/write vê somente seu espaço, e a cota/disponibilidade global fica `null` (não revela uso de outros espaços). Bridge é uma credencial independente e não pode usar session.
- POST `?action=space_create` owner-only. Primeiro espaço pessoal é padrão (proteção contra remoção). POST `space_token` cria token read/write de espaço único, entregue uma vez. POST `bridge_token` cria token para processamento local de IA. GET `space_tokens` mostra metadados/revogação, nunca o token ou hash. POST `space_token_revoke` (ou `bridge_token_revoke` para bridge) revoga imediatamente. Não enviar códigos por query string.
- POST `space_delete` owner-only JSON `{"spaceId":"...","confirm":true}`: somente espaço não padrão e sem itens ativos, nenhum arquivo retido (inclui lixeira), nenhuma transferência pendente ou job de IA pendente. Remove apenas metadados vazios/na lixeira e revoga os códigos daquele espaço; **nunca purga bytes**.
- GET `state&space=...`: estado daquele único espaço e revision. Mutação concorrente usa lock privado e rename atômico; a revisão incrementa em alterações de entidades/arquivos. Uploads em progresso não alteram a revisão do catálogo (storage mostra partes). Links pertencem ao próprio espaço. Campos de root/refs ausentes aceitam null ou vazio; retornam `""` para root. IDs 32 hex ou UUID. Datas de calendário são normalizadas UTC; dates de tarefas são YYYY-MM-DD.
- POST `mutate&space=...` JSON `{entity,op,item}`, aceita upsert/delete/restore. Exclusão é soft-delete; itens da lixeira continuam no estado com deletedAt. Uma pasta não pode ser excluída com filhos/arquivos ativos; mova antes. Referências novas são validadas no espaço; links históricos para itens na lixeira não impedem editar outro campo.
- GET `storage`: `usedBytes` (committed+staged), `committedBytes`, `stagedBytes`, `reservedBytes` (partes ainda não recebidas), `quotaBytes`, `freeBytes` (cota menos uso), `availableBytes` (menos reservas), `warningBytes`, `warning`, breakdown por espaço permitido. POST `storage_config` apenas proprietário.
- POST `upload_start&space=...`: metadata, tamanho, sha256, chunkSize, totalChunks, folderId. Idempotente para mesmos dados, responde received indices + uploadId. Reservas evitam concorrência ultrapassar cota. POST `upload_chunk&space=...&uploadId=...&index=N`: corpo binário bruto, header `X-Content-SHA256`; cada parte validada por tamanho e SHA. Parts podem chegar fora de ordem. POST `upload_finish&space=...` JSON `{uploadId}`: combina, confere cada part e SHA-256 final antes de expor ao catálogo. Repetição idempotente. Parte danificada é marcada ausente para nova tentativa. Montagem exclusiva com lease de 1h evita bloqueio global durante copiar arquivos; se montagem foi interrompida, espere expirar a lease e tente de novo. POST `upload_cancel`: cancelamento explícito de estágio já não em montagem, não de arquivo final.
- GET/HEAD `download&space=...&id=...`: autorização, bytes exatos originais, Content-Length, SHA-256 ETag, Accept-Ranges/206/416. Attachment por padrão. `inline=1` ou `disposition=inline` somente para imagem passiva com MIME e cabeçalho/dimensões realmente verificados; SVG/HTML ou MIME forjado não abrem inline. Sem conversão. No client, arquivos e links do usuário devem ser tratados como dados não confiáveis.
- POST `file_move`, `file_trash`, `file_restore`, `file_purge` com space; purge aceita apenas arquivo já na lixeira e JSON `{id,confirm:true}` após confirmação explícita da interface. Purge remove bytes e referências remanescentes de anexos/mural; arquivos em lixeira retêm a cota até isso.

## IA: desabilitada por padrão e separada da produtividade

IA não é necessária para nenhum recurso acima. A aplicação pode usar apenas dados e notas sem provedor.

- Local: proprietário pode emitir bearer de bridge, diferente de owner/read/write; esse bearer só permite GET `ai_claim` e POST `ai_result`. O bridge se conecta ao host local e chama somente o motor local em loopback. Quando o usuário envia pedido local, anexa apenas notas/tarefas/arquivos/trechos explicitamente selecionados. O servidor não lê arbitrariamente documentos, não busca contexto em outras áreas e não executa instruções do modelo. O job fornece somente `{id,model,prompt,context}` (context é string delimitada). Lease de 10 min, só o bridge que claimou pode concluir; revogação impede qualquer novo acesso e permite reatribuir job. Um bridge não consulta estado, dados, downloads, token/instaladores ou armazenamento. Resposta é texto, não mutação; usuário decide se salva/copiar como item. O status localAvailable indica polling recente de um bridge autorizado, não garante que o modelo esteja instalado.
- Online: config não configura provedor por padrão. Somente após configurar explicitamente `allowed_provider => 'openai'` no arquivo privado, usuário clicar/consentir envio da seleção, informar uma chave própria naquela requisição e escolher modelo, o servidor usa exclusivamente HTTPS `https://api.openai.com/v1/chat/completions` com cURL TLS verificado, sem redirects, sem tools, sem URL arbitrária e com limite de resposta. Não guarda, registra, retorna ou embute chave; redige o código da sessão e a chave caso o usuário os tenha colado acidentalmente na seleção. Não é integração de assinatura ChatGPT; chamadas API podem ser cobradas pelo provedor. A opção é desligada inicialmente e não há chamadas automáticas/conta de faturamento embutida. Sem consentimento, configuração ou credencial, responde erro claro. Em testes não foram realizadas chamadas externas ou gastos.

## Testes locais

Usar PHP 8.1+ CLI e Python 3 + Pillow; os testes iniciam PHP usando `-n` em porta loopback, configuração privada isolada e fixtures sintéticos. Nenhuma chave real, arquivo de trabalho ou chamada online. Exemplo:

```bash
mkdir -p testing
PHP="$(command -v php)" python tests/test_api.py
php -l public/api.php
```

153 verificações reais HTTP aprovadas (autenticação, isolamento, mutações/revisões, links, calendário UTC, hierarquia, uploads retomáveis e recuperação de parte danificada, quotas/alerta, ranges exatos, lixeira/purga/remoção segura de espaços, IA local determinística, provedor online desabilitado, chave nunca guardada, updates privados). Online externo e integração física do cliente ficam para validação posterior com consentimento. Teste real da hospedagem é necessário.

Limites: 128 espaços, 10 mil registros de cada entidade por espaço, 32 MiB de índice de metadados, 256 uploads simultaneamente pendentes, 50 mil chunks por arquivo, chunk máximo 4 MiB. Arquivos binários são separados e limitados pela cota. Nenhum dado do usuário é removido automaticamente.
