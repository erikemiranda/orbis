# Orbis

[English](README.md)

![Orbis](assets/monogram.png)

**Seu espaço de trabalho, em seu próprio dispositivo.**

Orbis reúne notas, tarefas, calendário, projetos, arquivos, conversas e referências em uma interface modular, sem exigir uma conta externa ou um serviço de trabalho remoto. Cada instalação tem identidade e armazenamento próprios. Use sozinho, conecte seus dispositivos pela rede local quando desejar ou participe de equipes com permissões por projeto.

**[Baixar Orbis para Windows (2.0.6)](https://github.com/erikemiranda/orbis/releases/download/v2.0.6/Orbis-Setup.exe)** · **[Baixar APK para Android (1.1.15)](https://github.com/erikemiranda/orbis/releases/download/v1.1.15/Orbis-1.1.15.apk)** · [Histórico de versões](https://github.com/erikemiranda/orbis/releases)

**[Manual visual em inglês (PDF · 33 páginas)](https://github.com/erikemiranda/orbis/releases/download/v2.0.1/Orbis-User-Manual-EN-2.0.1-1.1.13.pdf)**

## Veja o Orbis em funcionamento

As demonstrações mostram a interface real em inglês em tela ampla e retrato, com dados de um projeto inteiramente fictício. A aparência inicial é **Claro / Âmbar, IBM Plex Sans**. As cinco primeiras cenas usam a implementação desktop nativa para Windows 2.0.6, registrada em ambiente de teste Linux. As cenas em retrato usam as interfaces conectada e pessoal local de Android 1.1.15 em ambiente responsivo de teste.

### Workspace modular

Arraste ferramentas, divida o espaço em até quatro painéis redimensionáveis e salve suas disposições como perfis de tela.

![Demonstração de painéis e perfis de tela](docs/demos/en/01_modular-workspace.gif)

### Notas conectadas e organização

Escreva notas em Markdown com salvamento automático opcional; relacione ideias e navegue pelo grafo de notas.

![Demonstração de notas e rede de conhecimento](docs/demos/en/02_notes-and-graph.gif)

Planeje com tarefas, Kanban, calendário e cronograma, sem alternar entre aplicativos.

![Demonstração de Kanban, calendário e cronograma](docs/demos/en/03_kanban-calendar-timeline.gif)

Organize imagens e anotações em um quadro livre de referências.

![Demonstração do quadro de referências](docs/demos/en/04_reference-board.gif)

### Personalize o seu espaço

Escolha entre mais de 30 combinações prontas de aparência (32 prévias na interface web a partir de quatro bases visuais e oito cores de destaque; 30 temas curados no Windows), cor personalizada, fontes e tamanhos de texto. O tema padrão é claro com destaque âmbar e IBM Plex Sans; JetBrains Mono e fontes do sistema também estão disponíveis. Configure temas diurno e noturno, horários e alternância automática. Inglês é o idioma inicial; português, francês e espanhol estão nas configurações.

![Demonstração da personalização visual](docs/demos/en/05_themes-customization.gif)

### Orbis no Android

A interface se adapta à orientação vertical e horizontal, com controles próprios para toque, menus estilizados, reprodutores internos e visualização de arquivos.

<p align="center">
  <img src="docs/demos/en/06_android-tasks.gif" alt="Criar tarefa e consultar agenda no Android" width="315">
  <img src="docs/demos/en/07_android-chat-pdf.gif" alt="Chat, reprodução de áudio e leitor PDF no Android" width="315">
</p>
<p align="center">
  <img src="docs/demos/en/08_android-files-video.gif" alt="Miniaturas, imagem ampliada e vídeo no Android" width="315">
  <img src="docs/demos/en/09_android-personal-mode.gif" alt="Criar perfil, nota local e consultar conexão opcional no Android" width="315">
</p>

## Comece sem conectar nada

- **Windows:** abra o Orbis e configure seu espaço de trabalho. O armazenamento local e o host da instalação são próprios; não é necessária uma conta na nuvem.
- **Android:** instale o APK e configure seu perfil no próprio aparelho, com nome, avatar, cargo e empresa opcionais. Crie espaços e utilize as ferramentas pessoais sem PC e sem conexão com a internet. Notas, tarefas, calendário, Kanban, cronograma, rede de notas, referências, lembretes/chat pessoal e arquivos ficam no aparelho.
- **Conexão é opcional:** quando quiser usar um projeto do computador no Android ou participar de uma equipe, escolha a opção de conexão no aplicativo. Os projetos pessoais locais não são automaticamente enviados nem substituídos ao entrar em um projeto compartilhado.

A conexão ao PC exige que o host esteja ligado e acessível pela rede local. No Windows, abra Configurações → Sincronização local e gere o código de conexão. No Android, selecione Conectar ao PC e use o código ou QR. O código contém a identidade do host e a credencial de acesso; mantenha-o privado. Não encaminhe portas para a internet. Redes de convidados podem bloquear a comunicação entre aparelhos.

O Orbis também permite entrar em equipes com convite individual. O perfil identifica os participantes; o código determina quais espaços e operações cada pessoa pode acessar. O conteúdo de equipe fica no host e não deve ser confundido com o espaço pessoal independente do dispositivo.

## Ferramentas

- **Notas:** Markdown, vínculos, referências bidirecionais, rede visual de ideias, rascunhos preservados e opção de salvamento automático ou manual.
- **Tarefas:** lista, subtarefas, prazos e horários, prioridades, recorrência e calendário. Organize o trabalho em Kanban com colunas personalizáveis ou consulte o cronograma.
- **Workspace modular:** até quatro ferramentas encaixadas, dimensões ajustáveis, múltiplas disposições salvas como perfis de tela e instâncias de ferramentas conforme o modo suportado.
- **Quadros de referências:** organize imagens e anotações, mova, redimensione e amplie o canvas.
- **Chat e lembretes:** mensagens, gravações e reprodução de áudio inline com posição/duração, fotos, PDFs, vídeos e anexos originais. Em equipes, salas privadas e autoria.
- **Arquivos:** lista ou grade com miniaturas sob demanda de imagens, PDFs e vídeos, organização por pastas e verificação de integridade dos originais.
- **Visualizadores internos:** imagens e vídeos com zoom, PDFs com páginas contínuas, miniaturas, busca e modo de uma ou duas páginas, e controles de expansão de visualização. Formatos dependem dos codecs disponíveis e dos limites de leitura local.
- **Aparência:** mais de 30 prévias prontas, cor personalizada, IBM Plex Sans, JetBrains Mono, fontes do sistema e escalas de texto.
- **Android:** interface responsiva com menus, controles por toque e modo pessoal local. Widgets externos de tarefas, calendário e chat vinculados ao PC (ainda não mostram dados do modo pessoal).
- **Equipes (conectado):** convites individuais, identidade dos membros, permissões de leitura/edição, atribuição de tarefas, salas privadas, personalização do espaço e painel de gestão.
- **IA opcional:** a organização funciona sem qualquer IA. Recursos conectados podem usar a ponte local ou um provedor de IA configurado conscientemente pelo usuário.

## Equipes e gestão

O proprietário cria um espaço de equipe, abre Equipes e gera um convite para cada colaborador. Cada convite possui a identidade do host e uma credencial restrita, não a senha do proprietário. O administrador pode revogar acessos individualmente, criar chats privados, atribuir tarefas e reorganizar a estrutura do Kanban.

Mensagens e arquivos identificam a origem quando aplicável. O painel de gestão apresenta informações registradas sobre tarefas, prazos, conclusão e tempo decorrido, com recorte por período. Não mede horas efetivamente trabalhadas. O host central permanece na rede privada; não há retransmissão pública pela internet.

## Armazenamento central / NAS (Windows)

O administrador pode selecionar uma pasta vazia em um disco ou NAS mapeado em Configurações → Armazenamento central / NAS. O host copia e verifica o catálogo e os arquivos originais; a origem permanece intacta. Conclua ou cancele transferências antes da mudança e reinicie o Orbis para usar o novo local.

A pasta OrbisData pertence a um único host, com associação e bloqueio de escrita. Os demais dispositivos usam a API desse host, não o NAS diretamente. Restrinja as permissões da pasta ao administrador/conta do host. Se o compartilhamento desaparecer, o host recusa iniciar com uma cópia alternativa.

## Backup opcional (Windows)

O Orbis pode criar um ZIP local verificado com o catálogo e os originais. Se escolher uma pasta sincronizada pelo Google Drive para computador, o Drive fará a sincronização do arquivo de backup. O ZIP não é criptografado pelo Orbis; proteja sua conta e pasta. Isso não substitui a conexão local entre PC e Android.

Consulte `desktop/README.md` para os detalhes de verificação e restauração a uma pasta vazia. Preserve os dados existentes antes de qualquer restauração.

## Segurança e atualizações

O host usa credenciais e certificado HTTPS próprios. O Android valida a identidade do PC indicada no código de conexão. Compartilhe instaladores, não códigos, chaves ou catálogos privados.

Os originais de arquivos são preservados e as transferências validadas por SHA-256. A cota do workspace e o espaço livre do disco são distintos; o aplicativo não apaga arquivos automaticamente por falta de espaço. Os dados e rascunhos do modo pessoal Android usam armazenamento local protegido.

A verificação pública de atualização consulta o manifesto de versões sem enviar credenciais ou arquivos do workspace. A instalação da atualização permanece uma escolha do usuário.

## Desenvolvimento

O código da interface nativa Ruby para Windows, Android e web está na main. Veja [ruby-desktop](ruby-desktop/). Veja `desktop/README.md`, `android/README.md`, `server/README.md` e `API.md`. Este é o repositório público do Orbis. As chaves privadas de assinatura não fazem parte do código-fonte.

As licenças de componentes de terceiros acompanham seus respectivos arquivos, incluindo IBM Plex Sans, JetBrains Mono, PDF.js, Go e PHP.

**Criado por Erike Miranda.**
