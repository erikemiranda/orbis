# Orbis — Changelog

## 2.0.6 e Android 1.1.15 — Interface modular, idioma e desempenho
- Android: a escolha do idioma persiste no armazenamento nativo mesmo quando o WebView bloqueia o armazenamento do navegador. Barra compacta de ícones, acesso aos módulos, expansão e encaixe por toque; interface conectada e local compartilham os ícones.
- Windows nativo: navegação por ícones, proporções refinadas, controles arredondados e redimensionamento dos painéis com prévia nativa em espaços densos. A lista de tarefas mantém todos os registros, carregados em lotes visíveis; rascunhos e permissões são preservados. Colunas Kanban se reorganizam em linhas verticais e o arraste entre linhas continua funcional. O chat compacto mantém histórico e compositor acessíveis com um seletor de salas em linha, inclusive com aviso de armazenamento. O processamento de eventos ociosos do wx é limitado aos controles que o solicitam, reduzindo sobrecarga medida em ambiente sintético.
- Renderização Direct2D experimental é opcional e limitada à rede de notas e ao quadro de referências; permanece desativada por padrão, sem promessa de desempenho ou aceleração comprovada.
- Host local inclui exatamente o APK assinado 1.1.15 e as novas ferramentas conectadas. Versões antigas continuam disponíveis; os dados não são redefinidos.
- Antes de instalar no Windows, use Configurações → Rede e armazenamento → Encerrar servidor, confirmando a desconexão dos dispositivos, e feche a ponte de IA se estiver em execução. Se o instalador pedir, aguarde o encerramento e escolha Repetir. O atualizador não força a parada do servidor ou da ponte; o instalador verificado preservado pode ser aberto manualmente.
- Instalador Windows com aparência Claro / Âmbar baseada no tema atual do Orbis, arte em IBM Plex Sans e controles nativos acessíveis; ícone original preservado no executável e no instalador. A identidade da barra de tarefas usa o executável com a marca Orbis, inclusive para fixação e reabertura. Atalhos novos correspondem à identidade do aplicativo. Atalhos antigos fixados com o ícone do Ruby podem precisar ser desafixados e fixados novamente pelo usuário; a instalação não altera pins existentes.
- Testes sintéticos de interface, permissões e instalação. Aceitação visual e desempenho físico Windows/Android ainda sujeitos a validação.

## 2.0.5 estável — Refinamento da interface nativa Windows
- A aparência nativa solicita o modo claro ou escuro da interface conforme o tema efetivo do Orbis, evitando forçar barras escuras no tema claro. Mantém controles de rolagem nativos; a disponibilidade é determinada pelo sistema e pelo wxWidgets.
- O tema automático dia/noite passa a integrar Aparência. Horários locais, temas diurno/noturno e preferência manual permanecem separados e persistentes.
- Botões com foco visual, cantos arredondados e pintura em buffer; o quadro de referências reutiliza miniaturas redimensionadas em cache limitado, sem prometer aceleração por GPU não verificada.
- Rótulos de categorias, seções e temas ajustados nos quatro idiomas. Dados e nomes definidos pelo usuário preservados.
- Testes nativos wxGTK com rolagem por roda e arraste, quatro temas/idiomas, quadro de referências e regressão de instalação sintética. Validação visual e do comportamento das barras no Windows físico permanece pendente. Android permanece inalterado.

## 2.0.4 estável — Abertura do instalador Windows
- Abre o instalador verificado pelo Windows ShellExecuteW, sem shell de comandos, respeitando os avisos de segurança do Windows.
- Revalida tamanho, SHA-256 e cabeçalho de formato MZ antes de abrir. Se a abertura falhar, mantém o Orbis aberto e oferece acesso à pasta do instalador verificado para instalação manual.
- Localiza os perfis de tela, seus menus e alguns rótulos da visão geral; substitui os glifos ausentes por ícone vetorial.
- Android 1.1.14 e os recursos de encaixe permanecem inalterados.

## 2.0.3 estável e Android 1.1.14 — Encaixe suave
- Indicador azul de destino de encaixe acompanha o novo alvo com transições breves de posição e opacidade; o layout é aplicado imediatamente, sem interromper o gesto.
- O painel encaixado recebe acomodação elástica discreta na interface compartilhada; na interface Ruby nativa, o destaque do cabeçalho se acomoda suavemente sem mover os controles reais.
- Movimento reduzido respeitado; gestos cancelados não podem criar painéis.
- Android: atualização em cartão não modal no canto, percentual e kbps medidos, cancelamento e verificação antes de abrir instalador. A abertura do instalador aguarda o retorno ao aplicativo quando em segundo plano.
- Inclui as correções de confirmação e transferência do Windows 2.0.2. Dados, layout e preferências anteriores preservados.

## 2.0.2 estável — Atualizador Windows
- Confirmações nativas centralizadas na área da janela, sem camada translúcida separada que possa interceptar cliques; Escape e o botão Cancelar são seguros por padrão.
- Download do instalador em painel de canto não modal com porcentagem real, velocidade medida em kbps e cancelamento. O instalador ainda é validado e requer confirmação antes de executar.
- Android 1.1.13 e seu manifesto permanecem inalterados.
- Testes em wx/Linux com servidor e transferência sintéticos, incluindo hash inválido e cancelamento; teste Windows físico pendente.

## 2.0.1 estável e Android 1.1.13 — Idiomas e tema automático
- Inglês como idioma inicial; português (Brasil), francês e espanhol selecionáveis nas configurações e persistidos localmente. Os rótulos e mensagens estáticos são localizados; textos, arquivos e nomes enviados pelos usuários não são traduzidos.
- Tema automático opcional, desativado por padrão. Configure horários, tema diurno e tema noturno; a escolha manual é preservada e restaurada ao desativar.
- UI web conectada, Android local/pareado e interface nativa Ruby atualizadas. Widgets reais respeitam o idioma do aplicativo; nomes/prévias na seleção de widgets seguem o idioma do sistema Android.
- Validação sintética em Chromium nos quatro idiomas, UI Ruby e dados PHP isolados, build Android e validação de fontes/instalador; teste em dispositivos físicos permanece pendente.

## 2.0.0 estável e Android 1.1.12 — Aparência padrão
- IBM Plex Sans é a nova fonte padrão, incorporada ao aplicativo para uso offline com licença SIL OFL. As opções anteriores continuam disponíveis.
- Tema Claro com destaque Âmbar é aplicado no primeiro acesso e ao restaurar aparência padrão. Preferências que já foram salvas continuam intactas.
- Workspace conectado, Android local e Windows Ruby usam os mesmos padrões visuais.
- Correções de área segura da versão Android 1.1.11 estão incluídas.

## Android 1.1.11 — Área segura
- O workspace local aplica os limites das barras do sistema, recortes e teclado. Menu visível e cartões da visão geral adaptados ao retrato; botão para recolher dentro da própria barra lateral nos modos local e conectado.

## 2.0.0-preview.11 e Android 1.1.10 — Workspace local e avatares
- Fotos de perfil e miniaturas circulares, com antialiasing no Windows e recorte nativo no Android.
- Compatibilidade com fotos existentes preservada; arquivo original não é alterado.
- Android independente: a mesma interface modular do Orbis conectado funciona com os próprios dados do dispositivo, sem precisar conectar ao PC. Notas, tarefas, Kanban, calendário, cronograma, chat pessoal, arquivos, rede de notas, quadros de referência, leitores, aparência e perfis de tela.
- Migração não destrutiva dos registros pessoais e rascunhos existentes para catálogo local criptografado; arquivos armazenados em partes autenticadas. Conexão com PC explícita e opcional.
- Recursos exclusivos da colaboração/equipe e IA por servidor dependem da conexão. Widgets externos da tela inicial continuam identificados como PC; ainda não exibem registros locais.
- Testes sintéticos Chromium com origem local e CSP, migração, arquivos SHA, PDF, layout e zero tráfego externo aprovados; teste físico Android permanece pendente.
- Testes de renderização wxGTK e de perfil com API isolada; compilação APK.

## 2.0.0-preview.10 — Windows e web
- Notas: salvamento automático ligado por padrão, atualização de título e prévia ao digitar, rascunhos protegidos quando desligado e botão Salvar agora somente no modo manual.
- Miniaturas de PDF/vídeo, expansão nos leitores de imagem/vídeo/PDF/áudio; áudio no chat sem nome do arquivo, nome do remetente prefixado no arquivo para novos envios.
- Barra de módulos recolhível com preferência preservada; seletor visual próprio no Android vertical.
- Kanban: editar título e cor pastel da coluna inteira; cores persistentes, independentes do tema.
- Colunas personalizadas do Orbis podem ser excluídas somente após confirmar; cartões migrados com segurança.
- Testes em API real isolada, Chromium e wxGTK; validação física Windows/Android pendente.

## Android 1.1.9
- Notas em retrato com editor ampliado, controles acessíveis em telas estreitas e seletor próprio.
- Espaço pessoal independente: notas com autosave opcional, rascunho local seguro e seletores estilizados em retrato.

## 2.0.0-preview.9 — Windows
- Quadro de referências: quatro alças, arraste de itens, Espaço + arraste para navegação, Ctrl +/− zoom.
- Encaixe na borda externa divide o workspace inteiro e preserva divisões internas, até quatro painéis; proporções salvas e destacáveis.
- PDF no chat abre no leitor pelo nome; mídia abre no conteúdo e seta separada baixa o original.
- Atalho Checar atualizações acima de Configurações.
- Zoom Ctrl +/−/0 em imagem, vídeo e PDF; controles de vídeo independentes da superfície ampliada.
- Testes Linux/wx e navegador com dados fictícios passaram; validação física Windows/Android dos codecs e gestos permanece necessária.

## Android 1.1.8
- Controles de referência e encaixe externo por toque, pinch zoom em imagem/vídeo/PDF focado no conteúdo, miniaturas PDF com altura compacta. Modo retrato e paisagem preservados.

## 2.0.0-preview.8 — Windows
- Chat com áudio inline, forma de onda, progresso e busca temporal; substitui MCI por decodificador local WebView2 isolado. Sem nome de arquivos de imagem/áudio/vídeo nas mensagens.
- Visualizadores internos de imagem (ajuste, zoom, arraste, navegação) e vídeo (reprodução, pausa, busca, volume). Clicar no nome em Arquivos abre o visualizador; baixar é explícito.
- PDF com rolagem vertical contínua e duas páginas, ajuste de altura/largura, miniaturas ativas por padrão e busca. Renderização e cache limitados, sem enviar registros a serviços externos.
- Ícones de categorias e largura adaptável nas Configurações; menu suspenso de perfis com Novo Perfil e layouts nomeados.
- Testes Linux/wx e Chromium com dados fictícios aprovados. Reprodução de mídia pelo runtime/codecs físicos Windows e Android ainda requer validação no dispositivo.

## Android 1.1.7
- Atualização do cliente conectado para a interface de leitores de áudio, vídeo, imagem e PDF contínuo e perfis de tela. Os arquivos seguem autenticados e verificados no aparelho.

## 2.0.0-preview.7 — Windows
- Foco automático no título ao criar tarefa; painéis de chat, referências, notas e grafo aproveitam a altura disponível.
- Arraste por toda a área do botão. Kanban responsivo quebra colunas em novas linhas, com repintura ao redimensionar.
- Notas com salvamento automático, rascunho local criptografado e verificação atômica contra alterações concorrentes.
- Instâncias em janelas independentes e layouts nomeados com restauração de ferramentas, proporções e salas autorizadas.
- Configurações com menu lateral, crédito a Erike Miranda, transições curtas respeitando movimento reduzido.
- Arquivos em lista/grade, miniaturas verificadas, leitor PDF interno (páginas, zoom, ajuste à largura e busca textual; sem OCR ou edição).
- Navegador rápido HTTPS em janela WebView2 separada, sem sessão/arquivos do workspace; requer runtime WebView2 do Windows.
- Galeria de 30 temas nativos, fontes e tamanho de texto aplicados e salvos imediatamente; avatar JPEG local 128×128 a partir de imagem de até 20 MiB; identidade da empresa substitui marca no canto superior esquerdo; autoria registrada em novos arquivos pelo servidor.

## Android 1.1.6
- Interface conectada com autosave, layout responsivo, leitor PDF, lista/grade, categorias e layouts nomeados. Navegador rápido isolado exige Android 9+.
- Criação independente de perfil e espaços pessoais (notas, tarefas, agenda), foto otimizada e entrada voluntária em projeto; monitor de três salas de chat no workspace conectado.
- Testes de regressão com dados fictícios; Android físico e renderização Windows WinRT/WebView2 exigem confirmação no dispositivo.


## Android 1.1.5 (prévia)
- Perfil independente criado antes do convite, com avatar, nome, cargo e empresa.
- Espaços pessoais locais criptografados com notas, tarefas e agenda, sem conexão obrigatória; retorno ao espaço pessoal preserva o projeto conectado.
- Envio opt-in dos dados de apresentação após validação do convite; sem alteração das permissões. Os demais módulos conectados e widgets remotos permanecem disponíveis após pareamento.

## 1.1.2
- Pareamento local com novas tentativas em caso de falha de conexão e recuperação orientada, sem expor códigos antigos.
- Aviso explícito quando outro servidor está em execução; abertura carrega um documento novo e mostra a versão do servidor no topo.

## 1.1.1
- Canal público de releases e verificação de atualização a cada abertura em Windows e Android.
- Kanban por espaço com colunas personalizáveis, reordenação, categorias de andamento e migração segura de cartões.
- Chats restritos por equipe, com membros selecionados pelo gerente, incluindo controle de acesso dos arquivos. Perfil com cargo/empresa, identidade visual compartilhada e painel gerencial com métricas de tarefas e duração registrada.
- Downloads verificados por tamanho e SHA-256, Android também por assinatura original. A instalação é manual e o acesso local não depende da internet.

## 1.1.0
- Equipes com convites individuais por espaço, perfis e avatares, autoria do chat e atribuição de tarefas com escopo validado no servidor.
- Windows entra em um host remoto por proxy HTTPS local com certificado fixado; Android reutiliza o pareamento QR/código.
- Armazenamento central configurável pelo administrador, incluindo pasta da NAS, com migração verificada e dados anteriores preservados.
- Microsetup de primeira abertura com escolha de pasta ou convite de equipe e tour opcional reexibível.
- Atualização Android autenticada a partir do host PC, com manifesto e assinatura verificados.

## 1.0.0
- Edição local independente, identidade visual própria e tipografia ampliada.
- Host Windows guarda os dados no perfil do usuário; pareamento Android pela rede local com autenticação e certificado TLS fixado.
- Notas, tarefas, quadro Kanban, calendário, cronograma, chat, arquivos, rede de notas, referências e até quatro painéis modulares.
- IA opcional local, widgets Android de tarefas, calendário e chat, sem dependência de servidor externo.
- Quatro temas, cores personalizáveis, fontes e três tamanhos, com prévia e persistência local.
- Backup manual verificado e recuperação segura em pasta separada, inclusive em pasta sincronizada pelo Google Drive para computador.
