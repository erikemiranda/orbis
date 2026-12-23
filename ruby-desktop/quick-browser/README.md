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
