# Navegador rápido interno — Windows

Janela auxiliar WinForms nativa com mecanismo WebView2 embutido, não uma chamada ao navegador externo. A aplicação Ruby/Wx permanece independente. O navegador é opcional e possui a sua própria janela; não é uma aba de conteúdo da sessão de trabalho.

## Integração
1. Aplicar browser-integration.patch no checkout ruby-desktop, ou portar manualmente seus trechos se o checkout mudou.
2. Incluir todos os seis arquivos de payload/ no diretório quick-browser/ da raiz instalada, antes de gerar manifestos/hashes. Incluir quick_browser.rb nos fontes Ruby.
3. Windows x64 com .NET Framework 4.8/4.8.1 e Microsoft Edge WebView2 Evergreen Runtime instalado. Windows 11 normalmente já inclui ambos. Se o runtime estiver indisponível, a janela mostra erro sem abrir outro navegador. O binário é unsigned; não exige elevação.
4. Barra de endereço, voltar, avançar, recarregar, parar; Ctrl+L, F5, Alt+Left/Right. Abre em branco. Temas do workspace não são encaminhados à janela privada.

## Limites de segurança
Perfil novo e InPrivate, limpeza de diretório temporário no encerramento normal (melhor esforço), sem ponte Ruby/JS, sem token/cookie/caminho do workspace, sem credenciais no ambiente do subprocesso, sem SSO do sistema. Navegação externa, certificados inválidos, autenticação básica, downloads e permissões negados. Restringe destinos a HTTPS/443 com nome de domínio público e verifica os IPs resolvidos; as requisições interceptadas limitam-se a GET/HEAD. Isso protege a aplicação e evita destinos privados comuns, mas não constitui firewall contra DNS rebinding, proxies, mecanismos não interceptados ou páginas hostis. Sites podem exibir/desencorajar consultas quando login, POST ou JavaScript especial é indispensável. Nunca informe dados confidenciais no site. Não se passa sessão de trabalho nem arquivos do workspace; um usuário ainda pode interagir conscientemente com a página, e não se afirma que todos os mecanismos de envio de dados de um navegador foram desabilitados.

## Build e testes
SDK WebView2 1.0.3405.78 e referências .NET Framework 4.8 1.0.3, pacotes oficiais NuGet. O script build.sh verifica os SHA-256 dos arquivos de entrada antes de compilar com Roslyn/.NET SDK; DOTNET e CSC podem ser substituídos pelo ambiente. Não distribuir os pacotes NuGet ou as bibliotecas de referência; somente payload/ contém os componentes necessários e avisos de licença. SHA256SUMS.txt registra hashes do payload.
57 testes de política de URL, método e endereço IP passaram em .NET 10/Linux. Compilação cruzada .NET Framework 4.8/x64 passou. Ainda é necessário teste real de renderização e carregamento no Windows; não há confirmação de execução real do browser.
 
Fontes oficiais:
- https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/security
- https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/distribution
- https://learn.microsoft.com/en-us/dotnet/framework/install/on-windows-11
- https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/multi-profile-support


# Inline áudio desktop
MCI reproduzia o áudio remoto usando tipo autodetectado por extensão; WebM/Opus (web) e AAC/M4A (Android) são formatos que não se deve presumir que MCI aceite. O erro 277 é compatível com falha de inicialização, mas não foi reproduzido fisicamente no Windows.
 
A nova linha no cartão nativo de chat usa um processo separado WebView2/WebAudio, compartilhado por todas as janelas do mesmo aplicativo. Baixa apenas o original por ID de arquivo, com verificação de tamanho/SHA-256 existente, grava em diretório temporário aleatório, aceita somente sufixos de áudio de uma lista fixa, e gera 64 picos reais de waveform após decodificação. Controles: reproduzir/pausar, clicar no waveform para buscar, posição/duração. Sem modal no chat, sem MCI para reprodução. O gravador Windows continua separado (NativeVoice).
 
Copiar payload/AudioEngine.exe para quick-browser/ ao lado dos DLLs WebView2 existentes, antes de gerar os hashes do instalador. Aplicar inline-audio.patch. O host usa origem virtual .invalid e HTML confiável de compilação, restringe navegação/recursos, não recebe token/cookie do app, e não envia áudio a serviços externos. A janela é oculta, sem superfície de navegador. Limite de 32MB / 15 minutos, decodificação local amostrada a 24 kHz visando mensagens de voz. O mecanismo WebView2 pode usar serviços internos de runtime do sistema; não há promessa de bloqueio absoluto de rede em nível de firewall. Arquivos temporários são removidos ao substituir/fechar normalmente, melhor esforço em caso de falha abrupta.
 
Testes: C# .NET Framework 4.8/x64 cross-compile; 3 arquivos Ruby syntax OK; patch dry-run; 5 codecs WebAudio em Chromium headless (WAV, WebM/Opus, M4A/AAC, MP3, Ogg/Opus), testes adicionais Ruby. Windows real: WebView2 Runtime, redirecionamento stdin/stdout, foco/controles e reprodução em alto falante devem ser validados fisicamente antes de prometer correção comprovada.
 
Fonte oficial: https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/working-with-local-content
