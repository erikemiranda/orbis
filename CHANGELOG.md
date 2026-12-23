# Orbis — Changelog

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
