# Orbis Windows 1.1.2 — edição local

Abra `Orbis.exe` em Windows 10/11 x64. O primeiro início extrai o runtime PHP incorporado em uma pasta de aplicativo e inicia o servidor de trabalho privado no computador. Não requer uma conta em nuvem nem conexão com servidores do projeto original.

- Os dados ficam em `%LOCALAPPDATA%\Orbis\data`, e a identidade privada em `identity.json` no mesmo diretório-pai. Faça backup do diretório Orbis com o servidor fechado. Nunca compartilhe a identidade ou a pasta de dados.
- O navegador padrão é usado se Edge ou Chrome não estiverem instalados. O programa usa apenas HTTP em loopback (127.0.0.1:39370) e HTTPS fixado por certificado nas interfaces privadas 192.168/16, 10/8 ou 172.16/12 (porta 39371). Não faz encaminhamento pelo roteador, túnel ou descoberta pública.
- No Windows Firewall, permita Orbis **somente em redes privadas** se solicitado. Abra Configurações e copie/escaneie o código de pareamento no Android; cada código contém a identidade criptográfica do servidor e uma chave de acesso. Não compartilhe publicamente.
- PC e celular precisam estar na mesma rede privada, com Orbis aberto no PC para sincronizar. Não é necessário ter internet. Se o IP do PC mudar, reabra Orbis e pareie de novo. O telefone pode consultar o cache conforme suportado pelo app; a sincronização em si nunca funciona com o servidor desligado.
- A instância do servidor continua executando enquanto a interface está aberta ou fechada. Para desligar, use Configurações > Desligar servidor (quando disponível) ou feche o processo Orbis.exe. Não é instalada como serviço. Ao abrir novamente, os dados são preservados.
- A IA é opcional. Para uso local com Ollama, execute `Orbis-AI-Bridge.exe`, gere um código específico da ponte em Configurações e cole-o quando solicitado. A ponte só consulta o host loopback Orbis e Ollama local. Nenhuma chave ou chamada externa é necessária. Ao abrir, o PC consulta em segundo plano somente o manifesto público de lançamentos do GitHub. Isso não envia identidade, dados, chaves ou telemetria do aplicativo. Sem conexão, o Orbis continua funcionando. O download do executável exige confirmação, confere tamanho, SHA-256 e formato Windows x64, e nunca substitui ou executa arquivos automaticamente. A instalação Android 1.1.2 assinada também permanece incorporada ao programa e disponível por HTTPS autenticado para celulares pareados.
- É necessário o Microsoft Visual C++ Redistributable x64 se o Windows ainda não o tiver. O runtime PHP está no executável; não precisa instalar PHP manualmente. Se o servidor PHP encerrar logo no início, instale o redistribuível oficial da Microsoft e abra Orbis novamente: https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist
- Este executável não tem assinatura Authenticode. Compare o SHA-256 distribuído e não desative as verificações do Windows. Não foi executado em Windows físico neste ambiente.

## Build reproduzível

Go 1.24, Python 3, zip. PHP 8.4.29 NTS VS17 x64 (arquivo oficial HTTPS, SHA-256 fixado a partir do download de 22/12/2026). O build faz extração de uma lista explícita de componentes do runtime oficial, preservando sua licença e SBOM; não inclui em código ou pacote nenhuma credencial pessoal. Para gerar recursos do Windows novamente use `resources/rebuild-resources.sh` com goversioninfo.

```sh
GO_BIN=/caminho/go PHP_WIN_ZIP=/caminho/php-8.4.29-nts-Win32-vs17-x64.zip ./build.sh
```

## Backup opcional em uma pasta sincronizada

No PC, abra Configurações > Backup local. Escolha uma pasta existente no Explorador, por exemplo a pasta sincronizada pelo Google Drive para computador. Confirme manualmente: Orbis cria um ZIP datado, sem alterar os dados ativos. O arquivo contém dados de trabalho e arquivos originais em texto não criptografado pelo Orbis; a pasta/conta Google e o dispositivo precisam estar protegidos. O programa não se conecta ao Google Drive nem faz upload por conta própria. Se a pasta tiver sincronização externa habilitada, o aplicativo oficial do Drive pode enviar o backup para sua conta.

A cópia é consistente com a base de dados de um único momento; durante a geração do snapshot, novas operações de sincronização podem ficar temporariamente indisponíveis. Se uma transferência estiver demorando, a ação poderá informar que o workspace está ocupado; aguarde e tente novamente. Identidade, certificado, tokens, trabalhos pendentes de IA e fragmentos de uploads incompletos não entram no backup. Nenhum backup anterior é sobrescrito. Evite usar a pasta ativa do Orbis como destino.

O Google Drive é uma opção de cópia de segurança, não sincronização do celular: a sincronização PC↔Android continua na rede local, com o servidor Orbis em execução.

### Recuperação manual, sem sobrescrever a base atual

1. Salve/apague alterações pendentes, encerre o servidor nas Configurações e confirme que Orbis.exe terminou no Gerenciador de Tarefas. Feche também a ponte de IA.
2. Abra o PowerShell na pasta do instalador e verifique a cópia:
   `./Orbis.exe --verify-backup "G:\Meu Drive\Orbis-backup-....zip"`.
   A janela deve confirmar todos os hashes; se falhar, não prossiga.
3. Crie uma pasta vazia existente fora de Orbis, por exemplo `C:\RestaurarOrbis`. Extraia somente os dados conferidos com `./Orbis.exe --extract-backup "G:\Meu Drive\Orbis-backup-....zip" "C:\RestaurarOrbis"`; a extração recusa pastas não vazias e nunca escreve dentro do perfil ativo. Preserve a pasta existente `%LOCALAPPDATA%\Orbis\data`: renomeie-a para `data-antes-da-restauracao` (escolha outro nome se já existir). **Não delete a pasta original.**
4. Crie uma pasta nova `data` no mesmo diretório-pai e copie somente `index.json` e a pasta `blobs` do backup validado. Orbis recriará pastas auxiliares na próxima abertura. Preserve `identity.json` e `config.php` da instalação atual.
5. Reabra Orbis, verifique notas e arquivos. Se não estiver correto, encerre Orbis, mova a nova pasta para outro nome e recoloque a pasta original no nome `data`. Como o backup não inclui tokens, códigos de compartilhamento/ponte precisam ser criados novamente.

## Equipes (1.1.0)

Em um PC que hospedará a equipe, crie/selecione o espaço compartilhado, gere um convite de membro e envie-o apenas à pessoa autorizada. O convite contém o endereço LAN, uma impressão SHA-256 do certificado e um token revogável limitado a um único espaço. Não compartilhe o código de proprietário. A outra pessoa abre Orbis e cola o convite em Configurações > Equipes. O computador dela mantém seu próprio workspace separado; a interface de equipe abre em outro endereço de loopback e acessa apenas o host privado por HTTPS com certificado fixado. Convites de proprietário, destinos públicos e redirecionamentos não são aceitos; permissões de leitura/edição são conferidas no servidor e em cada operação. 

Se o convite foi aceito, é guardado com Windows DPAPI no perfil local, sem entrar nos ZIPs de backup. Ao reiniciar Orbis, reconectará se o host estiver acessível; caso contrário, abrirá o workspace próprio, com a opção de tentar o convite salvo novamente. Remova o convite nas Configurações do workspace próprio para esquecê-lo e fechar o proxy. Revogue o membro no host para retirar acesso. É necessária conectividade de rede local privada entre os PCs; não há servidor remoto pela internet, VPN automática, encaminhamento no roteador ou sincronização offline de equipe.

No Orbis 1.1.1, o anfitrião gerencia as colunas personalizadas do Kanban, os canais de chat e suas permissões e os relatórios de gestão. Membros compartilham somente os espaços e canais autorizados, de acordo com sua permissão de leitura ou edição.

## Armazenamento central / NAS (1.1.0)

Na primeira abertura, escolha a pasta local padrão ou outra pasta para os dados; a escolha também está disponível em Configurações > Armazenamento central. O PC anfitrião pode escolher uma pasta existente e vazia em um disco ou NAS acessível ao Windows (letra de unidade ou caminho UNC disponível para o usuário). Nessa pasta dedicada, o programa cria uma subpasta OrbisData datada nova. Confirme a cópia integral dos dados ativos; o Orbis bloqueia novas operações durante a migração, verifica a integridade, preserva a pasta anterior e registra o novo local somente após sucesso. Ao acabar, reabra o programa. A identidade, o certificado e os convites continuam pertencendo ao mesmo anfitrião; funcionários ainda se conectam via HTTPS ao PC anfitrião.

Nunca execute duas instâncias apontando para o mesmo armazenamento ou exponha a pasta NAS indiscriminadamente aos membros. Um bloqueio exclusivo mantido pelo anfitrião protege o catálogo. Se o NAS ficar inacessível ou o volume for trocado, o Orbis para de encaminhar operações: não abre silenciosamente um banco local alternativo. Restabeleça o acesso ao NAS antes de reabrir. Não use a pasta sincronizada por Google Drive para o catálogo ativo; use-a apenas para backups ZIP manuais. Faça backups independentes e preserve a pasta anterior após migração. O NAS real e o Windows físico não foram testados neste ambiente.

Ao atualizar, encerre o servidor anterior em Configurações antes de abrir o novo EXE. Em caso de falha temporária, a tela de pareamento tenta novamente e explica como restabelecer o serviço.
