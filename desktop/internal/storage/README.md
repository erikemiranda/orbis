# Armazenamento central: NAS / SMB / disco local

O Orbis Equipe continua sendo um aplicativo de **um host administrador**. A
pasta selecionada contém dados ativos; o host Windows mantém a API, autentica os
membros e grava no NAS. Os outros PCs e celulares se conectam ao host por HTTPS.
Não execute um servidor Orbis por computador contra a mesma pasta e não
sincronize o banco de dados com Google Drive, OneDrive ou similares. Use uma
pasta sincronizada em nuvem para cópias de backup, não para o catálogo ativo.

## Escolher a pasta ativa

1. No computador que ficará responsável pelo host, autentique a sessão de
   administrador. Conecte o NAS por UNC (`\\NAS\equipe\orbis`) ou por volume de rede
   mapeado e crie uma pasta dedicada, **vazia**. Garanta que a conta Windows
   responsável pelo host possa criar, gravar, renomear arquivos e manter bloqueios
   exclusivos SMB nesse caminho.
2. Finalize ou cancele todos os envios incompletos. As transferências em andamento
   não serão migradas parcialmente.
3. Selecione a pasta de armazenamento central e confirme a migração. O Orbis
   cria um filho exclusivo `OrbisData-<data UTC>-<ID>`, copia o catálogo intacto
   (incluindo membros, permissões, tokens de membros, IDs e tarefas) e os
   originais confirmados, inclusive os que estão na lixeira. Confere tamanho e
   SHA-256 de cada original e verifica a estabilidade do catálogo. O perfil
   local mantém a identidade TLS e a credencial do administrador. Esses
   segredos do host não são copiados ao NAS.
4. O servidor local encerra após a migração; abra o Orbis novamente no mesmo
   computador para servir o caminho escolhido. Não há exclusão automática
   da origem. Preserve essa cópia antiga até validar o destino; depois trate-a
   como uma cópia de segurança antiga, não como um segundo banco ativo.
5. Se o NAS deixar de estar acessível, reconecte o mesmo caminho de rede e
   reabra o Orbis. O programa **não** volta silenciosamente a uma cópia local
   antiga e não cria um banco novo no lugar do catálogo escolhido. Uma pasta
   remapeada para outro destino, sem a identidade original do armazenamento,
   também é recusada.

## Segurança operacional

- A pasta contém dados privados e hashes de acesso de membros. Restrinja suas
  permissões SMB/NTFS ao host responsável e aos responsáveis autorizados pelo
  backup; não conceda acesso direto à pasta a todos os usuários da rede. O
  Orbis não controla as permissões externas do NAS.
- O identificador do host e o identificador aleatório do armazenamento ficam
  no marcador `.orbis-owner.json`. O arquivo `.orbis-host.lock` mantém um
  bloqueio exclusivo durante a vida do processo. No Windows utiliza um handle
  sem compartilhamento através de SMB. Esses controles reduzem o risco de duas
  instâncias gravarem no mesmo catálogo; não equivalem a autorização contra um
  administrador do filesystem capaz de editar os dados diretamente.
- Cada chamada de API verifica o marcador de armazenamento, e o host continua
  sendo o único ponto de acesso. O desligamento fecha o servidor/PHP e libera
  o bloqueio do armazenamento.
- O Orbis usa atualização de catálogo mediante renomeação atômica. O seletor
  testa a criação/substituição de arquivos e o bloqueio concorrente no destino.
  NAS e permissões SMB reais devem ser verificados antes de depender dele.

A migração é diferente de um ZIP de backup: a migração preserva os registros
ativos e os tokens de membros; o backup portátil exclui credenciais. Use backup
em pasta privada e independente para recuperar dados em outra instalação.
