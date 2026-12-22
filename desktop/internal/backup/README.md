# Snapshots locais do Orbis

O botão de backup cria um ZIP independente na pasta selecionada (que pode ser uma
pasta sincronizada pelo Google Drive para computador). O aplicativo não acessa a
conta Google nem usa o Drive como banco de dados. O arquivo é **sem criptografia**:
qualquer pessoa com acesso à pasta poderá ler as notas, conversas e arquivos. Use
somente uma pasta privada e não compartilhe o arquivo inadvertidamente.

O ZIP contém `index.json`, os originais `blobs/<id>.blob` (inclusive itens na
lixeira), e `manifest.json` com tamanhos e hashes SHA-256. Ficam de fora a
identidade e chaves TLS do computador, credenciais de compartilhamento, trabalhos
pendentes de IA e transferências ainda incompletas. Os dados ativos permanecem na
pasta do Orbis. Um snapshot nunca substitui o anterior. Não é uma sincronização
de alterações entre dispositivos; é uma cópia dos dados confirmados no PC.
Aguarde o cliente do Drive indicar que enviou o ZIP antes de depender da cópia
remota.

## Recuperação, sem substituir os dados em uso

1. Faça download do ZIP completo, se necessário. Use a opção de verificação
   `Orbis.exe --verify-backup "C:\caminho\arquivo.zip"`. O manifesto valida a
   integridade, não a autoria: restaure apenas os seus próprios backups.
2. Crie uma pasta **vazia e separada do perfil ativo**. Use
   `Orbis.exe --extract-backup "C:\caminho\arquivo.zip" "C:\caminho\restauracao"`.
   A extração verifica a integridade antes e durante a cópia, recusa pastas com
   conteúdo e nunca sobrescreve arquivos. Não extrai chaves ou credenciais.
3. No aplicativo principal, encerre o servidor local e feche o Orbis; não basta
   fechar a aba do navegador. Confirme que nenhuma instância está em execução.
4. Guarde a pasta `data` antiga (por exemplo, renomeie para
   `data-antes-da-restauracao`, escolhendo um nome que não exista). Não precise
   apagar nada. Mova a pasta restaurada para o lugar de `data` dentro do perfil
   local. Mantenha a identidade/configuração existentes do computador. O ZIP
   restaurado não inclui códigos de compartilhamento nem trabalhos de IA
   pendentes; gere novos códigos, caso necessário.
5. Inicie o Orbis e confira notas/arquivos; mantenha a cópia antiga até validar.
   Em outra máquina, primeiro inicie e encerre o Orbis para gerar uma identidade
   nova e então siga esses passos; o novo código de pareamento será independente.

A restauração não dispara automaticamente ao receber uma alteração do Drive. Não
é seguro apontar dois servidores para o mesmo catálogo ativo.
