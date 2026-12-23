# Orbis — Android 1.1.15

Package independente: `com.orbisdesk.workspace`, Android 8.0+ (API 26). O perfil pessoal e os espaços locais podem ser usados sem computador. Para entrar em um projeto compartilhado, o computador anfitrião é o servidor; não há hospedagem ou conta pública necessária. Não usa conta ou chave de assinatura de outro aplicativo.

## Primeiro acesso e espaços pessoais

Crie seu perfil (nome, avatar, cargo e empresa), sem código nem internet. O perfil abre um espaço Pessoal; você pode criar outros espaços offline com a mesma interface modular do modo conectado: notas, tarefas, Kanban, agenda, cronograma, mensagens pessoais, arquivos, rede de notas, quadros de referências e leitores. O idioma inicial é inglês; português, francês e espanhol são escolhidos em Settings / Language. A fonte padrão é IBM Plex Sans e o tema Claro / Âmbar. O tema automático dia/noite é opcional, com temas e horários configuráveis. Preferências salvas são preservadas. A seleção de idioma é gravada no armazenamento nativo mesmo quando o WebView bloqueia localStorage; o menu recolhido continua acessível como uma barra de ícones com botão de expansão. Os registros têm armazenamento local criptografado separado do pareamento e não são importados automaticamente para um projeto remoto. Colaboração de equipe e IA por servidor requerem conexão; widgets externos ainda apontam para o PC.

Para entrar em projeto compartilhado, toque em **Entrar em projeto por código ou QR**. Após a validação do convite e do certificado TLS, você pode enviar apenas seu nome, avatar, cargo e empresa. Se o acesso já tiver identidade configurada, o aplicativo informa isso antes de substituir; o cargo não altera permissões. A opção **Meu espaço pessoal** retorna ao modo local sem apagar seus projetos pessoais. Um pareamento preexistente é mantido nas atualizações do APK.

## Como conectar
1. Execute o Orbis no Windows. Autorize sua rede **privada** no firewall caso o Windows solicite.
2. No Orbis do PC, abra Configurações e gere o QR/código de sincronização. Mantenha o PC e celular na mesma rede Wi-Fi.
3. Instale e abra `Orbis-1.1.15.apk`; toque em **Escanear QR Code** (só usa a câmera após autorização) ou cole o código completo e toque em **Conectar computador**. O decoder de QR funciona localmente, sem transferir imagens.
4. O PC precisa continuar ligado para edição, chat, gravação e sincronização. Fora da rede, a tela de conexão oferece consulta **somente leitura** da última sincronização do último espaço (notas, tarefas e calendário, limitado a 60/250/200 entradas, trechos de notas; não armazena anexos/chat nesse cache). Não há fila de alterações offline; reconecte e edite.
5. Para mudar a conexão, utilize Trocar computador na tela de erro ou a opção nas Configurações. Isso desconecta e limpa as cópias locais; não muda os dados no PC. Se o IP mudar após reiniciar o roteador, gere outro código.

## Segurança
O código de pareamento inclui endereço HTTPS privado IPv4, porta, SHA-256 do certificado DER do computador e token de acesso. É secreto: não publique, não envie para desconhecidos. O app valida o certificado exato antes de enviar o token e nunca segue redirecionamentos no cliente nativo. Apenas o endereço/certificado pareado recebem as consultas. A WebView permite apenas a origem e arquivos da interface, rejeita links e recursos externos salvo ação explícita, e aceita certificado autoassinado apenas se a impressão digital conferir. Sem cleartext HTTP, sem depuração WebView, sem geolocalização. A configuração de pareamento e a cópia offline são criptografadas com AES-GCM e chaves no Android Keystore; o cache é vinculado ao código/identidade do PC. O app não guarda imagem de QR. O cache de widgets usa armazenamento privado do app e exibe informação na tela inicial se o usuário escolher os widgets.

## Funcionalidades
WebView com editor do PC, arquivos originais e voz AAC/M4A nativa do Android, envio/recebimento por Wi-Fi. Arquivos exportados após verificação SHA-256, em Downloads/Orbis ou seletor de arquivos do sistema (Android 8/9).
Widgets: Orbis · Tarefas, Calendário e Chat. Cada um escolhe espaço autorizado; o chat é somente atalho, sem prévia de mensagens. Tarefas pendentes e compromissos têm cache sinalizado quando offline. Atualização ao abrir, editar ou pressionar ↻; atualização periódica pode ser adiada pelo Android.
O app consulta automaticamente o manifesto público fixo em https://raw.githubusercontent.com/erikemiranda/orbis/main/releases/latest.json ao abrir (mesmo sem computador pareado). Não transmite código, token, espaço, perfil nem arquivos ao GitHub. Mostra se a versão está atualizada, se há atualização ou se a consulta está indisponível; não instala sozinho. O download é feito somente após sua escolha, exclusivamente das releases públicas do repositório oficial, seguindo redirecionamentos HTTPS de armazenamento de releases do GitHub validados. Confere tamanho, SHA-256, pacote, versão e a mesma assinatura antes de abrir o instalador do Android. O servidor de sincronização local não é consultado para atualizações nesta edição. Dados e pareamento permanecem ao instalar a nova versão sobre a anterior.

## Build e testes
Android SDK API 36, build-tools contendo aapt2/d8/zipalign/apksigner, ECJ 3.39 ou compatível, Java, OpenSSL e zip. Configure `ANDROID_PLATFORM_JAR`, `ANDROID_BUILD_TOOLS` e `ECJ_JAR` caso não use a estrutura padrão do SDK. Execute `bash build.sh`.
A primeira build gera uma chave exclusiva em `signing-private/`, ou `ORBIS_SIGNING_DIR` (salve a chave privada em backup separado, nunca a publique). APK em `build/Orbis-1.1.15.apk`.
Decoder QR ZXing 3.5.3 está em `libs/`, licença Apache-2.0. JetBrains Mono sob OFL.
Testes: `bash tests/test-native.sh`, `bash tests/test-pin.sh`, `bash tests/test-qr.sh`, `bash tests/test-widget.sh`, `bash tests/test-foreground-updates.sh`. A renderização e permissões da câmera/Android Keystore dependem de verificação no aparelho físico.

## Convites de equipe (1.1.0)
Use o QR/código de convite gerado para o membro e espaço de equipe no computador (leitura ou edição), da mesma forma que o pareamento pessoal. O perfil e nome são configurados na interface compartilhada. O token de cada perfil é separado: trocar de perfil desconecta e remove as cópias locais e widgets anteriores. O aplicativo nativo verifica se o convite tem exatamente um espaço autorizado, se é leitura ou edição e não permite gravação ou consulta nativa de outro espaço. O servidor confirma novamente todas as operações. Ao receber uma resposta 401/403 de sessão, a conexão e o cache são removidos e o app solicita novo convite. Sem conexão não há como verificar revogação; a cópia já sincronizada permanece somente leitura até reconectar.

Testes adicionais do atualizador público: `bash tests/test-public-release.sh` (configure `JSON_JAR` com org.json para JVM). O APK nunca é instalado sem confirmação; erro de rede não bloqueia a interface nem altera a conexão local.

## Layout responsivo 1.1.3
Estilo local do APK, servido exclusivamente como recurso CSS GET na origem pareada e verificada. Nenhuma mudança no site/servidor do computador nem nas regras HTTPS, certificado, navegação, token ou widgets. O celular e a tela externa estreita usam colunas verticais sem rolagem horizontal da janela; o tablet em paisagem mantém painel modular e menu permanente onde há espaço. O canvas, Kanban e cronograma mantêm suas próprias interações e rolagens internas.
Validação simulada em Chromium com dados fictícios: oito tamanhos de 285×340 até 1920×1080, todos os 13 módulos em 285×340, restauração do layout após rotação e tablet Full HD com densidade 2x. Teste Java cobre origem, método, navegação e pareamento revogado. APK assinado com mesmo certificado de 1.1.2; não testado fisicamente no Android.
SHA-256: `7cfdd50a6a0ea5b882b7d51c03175c369d85ed8dbae9a36bbdfc590543baed78`.

## Widget de calendário mensal 1.1.4
O calendário mostra a grade do mês real, começando domingo, com hoje destacado e pontos indicando datas de tarefas pendentes e eventos. O cálculo ocorre na data e no fuso do dispositivo. Toque num dia para abrir o calendário no app; a atualização e escolha do espaço continuam no próprio widget. Não inclui títulos ou detalhes de compromissos no novo cache mensal; utiliza exclusivamente o endpoint de widget que já existia, sem mudanças no servidor. A visualização continua mesmo sem dados, com indicação de última consulta e necessidade de atualizar ao trocar de mês. O calendário suporta de 4 a 6 semanas e formato compacto; para legibilidade, use pelo menos 180×200dp.
9 testes de geometria/datas/fuso e os 29 testes anteriores de widget passaram. APK assinado com o mesmo certificado da versão anterior; verificação física do launcher Android ainda pendente.
SHA-256: `a75fb7c321623b611633b9b5bca6f0847b64f25f7178fa1321e453d57862053c`.

## Verificação 1.1.5
11 testes JVM do modelo pessoal e testes anteriores de segurança, escopo, layout, QR, atualização e widgets passaram. O APK compila e conserva o certificado original; a primeira abertura, Android Keystore e a aparência ainda exigem teste no aparelho físico.

## Refinamentos 1.1.6
- A interface conectada usa o título da nova tarefa em foco, histórico do chat flexível, arraste por toda a superfície do item de navegação e colunas Kanban que quebram em novas linhas.
- O editor de notas sincroniza após uma breve pausa e mantém rascunhos criptografados, limitados à sessão e ao espaço autenticados. O bridge Android não expõe o token nem rascunhos de outro acesso. A recuperação de rascunhos depende de autenticação válida; revogação/saída do acesso exclui os rascunhos associados. A interface separa versões em conflito detectável em vez de sobrescrever automaticamente.
- A interface conectada depende dos arquivos web atualizados no computador anfitrião (Orbis) ou na hospedagem privada (Mirandesk); o APK não substitui essa implantação. Testes automatizados em Chromium/CSS Android e JVM; a instalação/gestos físicos e Android Keystore ainda requerem teste em aparelho.
- No modo pessoal independente, as notas são salvas automaticamente no armazenamento local criptografado.

## Navegador rápido e rascunhos protegidos
O navegador rápido usa uma Activity em processo e perfil WebView separados, sem a ponte, dados privados ou credenciais do workspace. Requer Android 9 (API 28); aceita HTTPS com verificação TLS, bloqueia destinos privados comuns, downloads e permissões. Os rascunhos de notas conectadas são criptografados e limitados ao escopo verificado da sessão. A nova interface web depende da atualização do host.
O perfil pessoal permite foto selecionada de até 20 MiB; apenas uma nova miniatura JPEG 128×128 é armazenada/enviada. Os registros locais não são mesclados automaticamente a projetos compartilhados.


### 1.1.7
Compatibilidade do shell com a interface de mídia e PDF contínuo, servida pelo host autorizado.


### 1.1.8
Compatibilidade do cliente conectado com o novo encaixe externo, controles de referências e leitores de mídia atualizados do host.

### 1.1.9

- Atalho de voltar prioriza o seletor visual próprio em retrato, sem alterar a navegação normal.

### 1.1.10

- Avatares de foto recortados em círculo no perfil e na prévia pessoal, sem alterar o JPEG reduzido armazenado.

- Workspace pessoal completo offline, mesma UI e módulos do Orbis conectado. Conexão com computador opcional; nenhum token remoto na interface local.
- Catálogo separado e criptografado, migração do armazenamento pessoal anterior sem apagar registros. Arquivos ficam no dispositivo; exportação é explícita.
- Build: android/local-ui/prepare.sh gera os assets offline a partir da UI do repositório, aplica overlay explícito e inclui licenças. A pasta gerada não é versionada.
- Testes: após gerar assets, execute android/tests/test_local_workspace.py e test_local_first_run.py com Playwright, Pillow e ReportLab. CHROMIUM pode apontar para um Chromium instalado. Os testes usam bridge sintética; validação física AndroidKeystore, SAF, microfone e widgets não foi executada.
- Widgets Android externos continuam vinculados ao PC; a interface identifica a origem.

### 1.1.11

- Respeita as barras do sistema, recortes e teclado no modo local, com botão de navegação sempre alcançável. Visão geral em retrato usa duas colunas legíveis. Botão × dentro da barra lateral recolhe a navegação em retrato e paisagem, no modo local e conectado.
