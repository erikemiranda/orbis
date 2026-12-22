# Orbis

![Orbis](assets/monogram.png)

**[Baixar a última versão para Windows ou Android](https://github.com/erikemiranda/orbis/releases/latest)**

A verificação de atualização consulta apenas o manifesto público de versões, sem enviar credenciais, arquivos, dados da equipe ou telemetria.

Orbis é um espaço de trabalho pessoal e modular, projetado para organizar tarefas, projetos, notas e arquivos sem depender de um serviço remoto. O programa usa identidade, armazenamento e credenciais próprios por instalação, sem depender de uma conta na nuvem.

## Começar

1. No Windows, abra o **Orbis**. O host local inicia e abre o microsetup: escolha onde salvar ou entre em uma equipe existente. O tour opcional explica ferramentas e painéis. O armazenamento é local por padrão, sem conta externa.
2. Para usar no celular, instale o APK **Orbis**. No PC, abra Configurações → Sincronização local e copie o código gerado para o endereço de rede do computador.
3. Com o PC e o celular na mesma rede Wi-Fi/LAN, cole o código no Android. A conexão usa HTTPS com a impressão digital do certificado do PC indicada no código. O código dá acesso aos dados; não o publique.
4. Mantenha o PC e o host Orbis ligados para sincronizar. Windows e Android verificam a versão pública no GitHub ao abrir. A instalação de uma atualização é sempre uma escolha do usuário; o Android também aceita o APK assinado servido pelo host local. Sem internet, o workspace continua funcionando na rede local. No Android, a consulta offline usa apenas a última cópia local de notas, tarefas e calendário; edição e transferência de arquivos precisam da conexão. Não configure encaminhamento de portas para a internet. Redes de convidados podem bloquear a comunicação entre dispositivos.
5. O servidor salva alterações e arquivos originais no PC. Faça backup de %LOCALAPPDATA%\Orbis com o host fechado, antes de grandes atualizações.

## Ferramentas

- Notas e links, grafo de referências e mural visual.
- Lista de tarefas, horários, calendário, Kanban e cronograma. Configure colunas por espaço, renomeie e reordene; crie Backlog, Sprint, Revisão e outras etapas sem perder cartões.
- Chat geral e salas privadas por equipe, áudio, fotos, miniaturas, originais para download e gerenciador de arquivos. O servidor aplica a mesma permissão de acesso às mensagens e aos anexos da sala.
- Até quatro ferramentas encaixadas, redimensionáveis, movidas pelo arrasto das abas.
- Aparência personalizável: quatro temas, cores de destaque predefinidas ou personalizadas, opções de fonte e três tamanhos de texto. Preferências locais por dispositivo.
- Widgets Android de tarefas, calendário e chat.
- IA opcional: o núcleo funciona independentemente de qualquer modelo ou API.

## Equipes
O proprietário cria um espaço de equipe ou usa um já existente, abre Equipes e gera um convite individual para cada colaborador (edição ou leitura). Cada convite tem a mesma identidade criptográfica do host e uma credencial restrita ao espaço, nunca a senha de proprietário. No Android, use o QR ou cole o código no pareamento; no Windows, use Equipes → Entrar em uma equipe. O participante configura nome e avatar. Mensagens identificam o autor; tarefas identificam criador e responsável. O administrador pode revogar um acesso individual, criar chats privados e designar participantes, personalizar o nome e logo do espaço e reorganizar a estrutura do Kanban. Os membros cadastram nome, avatar, cargo e empresa. O painel Gerência apresenta volume, prazos, conclusão e tempo decorrido registrado, com recorte por período. Não mede horas efetivamente trabalhadas. A rede privada e o host central precisam estar disponíveis; não há servidor público ou retransmissão pela internet.

## Armazenamento central / NAS

O administrador pode escolher uma pasta vazia (por exemplo, uma pasta de compartilhamento NAS mapeada no Windows) em Configurações → Armazenamento central / NAS. O host copia e verifica todo o catálogo ativo, incluindo membros e permissões, e todos os arquivos originais, criando uma pasta OrbisData. A origem é mantida intacta. Antes disso, conclua ou cancele transferências pendentes. Reinicie o Orbis para usar o novo local. Não abra a pasta OrbisData diretamente em outro servidor Orbis: um único host possui a associação e o bloqueio de escrita, e os demais dispositivos usam a API desse host. Restrinja as permissões da pasta NAS ao administrador/conta do host; contém dados e metadados de acesso. Se o compartilhamento desaparecer, o host recusa iniciar com uma cópia alternativa. Não há acesso remoto direto ao NAS pelo Android; o host deve estar ativo.

## Backup opcional em Google Drive

No Windows, abra Configurações → Backup local / Google Drive e escolha uma pasta existente. Se o Google Drive para computador sincronizar essa pasta, o arquivo de backup será sincronizado pelo próprio Drive. Cada ZIP é uma cópia verificada, com os originais e o catálogo, sem tokens/identidade da instalação ou transferências incompletas. O Orbis só cria a cópia após confirmação; ela não é criptografada pelo aplicativo. Proteja sua conta e pasta. O backup não é a sincronização direta do celular fora da rede local. Consulte desktop/README.md para verificação e extração em uma pasta vazia, preservando dados existentes.

## Segurança e dados

O host gera configuração própria, código secreto aleatório e certificado HTTPS local; não é necessária conta online. O Android valida o certificado fornecido no código. Apenas o navegador do próprio PC pode solicitar o código de pareamento do host. Guarde o backup do perfil privado e só compartilhe os instaladores, nunca seu código, catálogo ou chaves.

A cota de arquivos e o espaço livre do disco são distintos; a interface avisa sobre pouco espaço. Não há exclusão automática. Uploads preservam os originais e validam SHA-256.

## Desenvolvimento

Veja `desktop/README.md`, `android/README.md`, `server/README.md` e `API.md`. Este é o repositório público exclusivo do Orbis. Os binários e chaves de assinatura não são código-fonte.

Licenças de terceiros acompanham os respectivos componentes (JetBrains Mono, PDF.js, Go e PHP).
