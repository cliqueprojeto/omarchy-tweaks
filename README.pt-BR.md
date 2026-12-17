# Omarchy Tweaks

<p align="center"><img src="preview.png" alt="Omarchy Tweaks" width="100%"></p>

*Desenvolvido por [Bruno Albertini | Gestão Cultural Pro](https://github.com/cliqueprojeto/) · [Read in English](README.md)*

Plugin do Omarchy, de **Bruno Albertini**, que reúne num só painel os ajustes
do Files (Folio), das janelas e das cores. Cada recurso tem ícone, descrição curta e uma chave
para ligar ou desligar, com as cores do tema aplicado.

## Onde fica

- **Barra:** o ícone 󱧼 fica à direita. O clique esquerdo abre o painel na última aba usada e o
  direito abre direto *Janelas abertas*.
- **Aplicativos:** procure *Omarchy Tweaks* no lançador.
- **Configurar:** fica em *Setup › Omarchy Tweaks*, e a seção *Setup › Plugins* liga, desliga ou remove o plugin.
- **Linha de comando:** `omarchy-shell omarchy-tweaks recursos|janelas|cores`.

## Abas

| Aba | Conteúdo |
|---|---|
| Recursos | Ajustes por seção (Files, Janelas, Diálogos, Cores), com chave de ligar/desligar |
| Janelas abertas | O Wall: todas as janelas, de todos os monitores e áreas, com miniaturas e × para fechar. Enquanto o recurso estiver ligado, ele substitui o ícone avulso do Wall. |
| Cores | Estúdio de cores, descrito abaixo |

## Recursos

| Recurso | O que faz |
|---|---|
| Divisórias arrastáveis | Barra lateral, painéis divididos e colunas do Files. A largura vale para todas as janelas. |
| Abas de pastas | Clique direito › *Abrir em nova aba*. Para mudar a ordem, arraste a aba para o lado. Para abri-la em janela separada, arraste-a para baixo, como num navegador. **Ctrl+T** abre, **Ctrl+Tab** alterna, **Ctrl+Shift+W** fecha. |
| Cores de pastas | Cores prontas e personalizadas. Em **Filtros**, na barra lateral, cada bolinha lista tudo com aquela cor: passe o mouse para ver o nome, clique direito para renomear (ex.: *Roxo → Urgente*) ou mudar de lugar, e tire a cor de um item direto na lista. Também nas janelas de salvar e abrir. |
| Ícones de pastas | Clique direito › *Ícone da pasta…*, também na barra lateral. Mostra os ícones simbólicos do sistema (Adwaita, Breeze…), com busca e grupos, na cor do tema. Aparecem na lista, na grade, nas abas e na barra lateral. |
| Lembrar a última pasta ao salvar | O seletor de arquivos abre onde você salvou da última vez. |
| Nome do arquivo com um clique | Ao salvar, um clique num arquivo copia o nome para o campo. |
| Botão de ocultar extensões | O botão **.ext** esconde as extensões dos nomes e guarda a escolha. |
| Permissões rápidas | Ler, Escrever e Executar por Dono, Grupo e Outros, mais as colunas Permissões e Dono. |
| Colunas e ordenação | Inclua, remova, reordene e ordene colunas. A ordem se atualiza sozinha quando arquivos são salvos ou baixados. O arranjo vale para todas as janelas. |
| Ações rápidas no Files | Clique direito em arquivos mostra as ações rápidas dos aplicativos instalados, cada aplicativo num submenu com o ícone dele (quem tem uma ação só fica direto no menu) e sem repetições (menus de serviço do KDE/Dolphin, ações do Nemo e do file-manager-actions, ações do Thunar, scripts do Nautilus/Nemo/Caja), só as que servem para os tipos selecionados. |
| Ações rápidas por aplicativo | Junta as ações rápidas de cada aplicativo num submenu próprio, com o ícone pequeno dele, para o menu não ficar enorme. Desligado: todas as ações vão direto no menu, como “Aplicativo — Ação”. |
| Files em todo o sistema | Pastas e *Mostrar na pasta* de qualquer aplicativo (Chrome, Firefox, editores, portais) abrem no Files, com todos os ajustes. Os outros gerenciadores de arquivos instalados ficam ocultos no lançador e em *Abrir com*, sem serem desinstalados; desligado, eles voltam com o padrão anterior. |
| Barras de rolagem largas | As barras de rolagem finas do Files ficam mais largas com o mouse em cima ou ao arrastar, fáceis de pegar com o mouse. |
| Nomes das pastas no seu idioma | Com o Files em português, as pastas padrão (Music, Pictures, Projects, Videos...) aparecem com o nome traduzido na barra lateral, no caminho, na lista e nas abas. Só a exibição muda: no disco as pastas mantêm o nome e o ícone do sistema. |
| Files completo ao salvar e abrir | As janelas de salvar e abrir de todos os aplicativos mostram o Files como ele é: etiquetas de cor, filtros por cor na barra lateral, ícones das pastas e os menus de cor, ícone e permissões. Desligado, o seletor fica simples. |
| GCP-Drive no Files | Nas pastas do GCP-Drive, cada arquivo e pasta mostra o estado de sincronização com os ícones do próprio aplicativo: só na nuvem, neste computador, mantido off-line ou sincronizando. Excluir ali funciona e manda os itens para a lixeira do Google Drive, onde podem ser restaurados por 30 dias. |
| Clique traz a janela para a frente | Um clique em qualquer parte da janela, em qualquer monitor, dá o foco e traz para a frente. O mouse continua chegando às janelas de trás (rolagem, destaque), então nenhuma janela fica travada. |
| Alt+Tab pela ordem de uso | Segure Alt e aperte Tab para percorrer as janelas de todos os monitores (tela estendida), pela ordem de uso, inclusive as que estão atrás de uma maximizada; solte Alt para escolher. Uma janela maximizada passa à frente das flutuantes. Um clique reinicia a sequência. **Super+Tab** faz o mesmo, como o ⌘+Tab do Mac. |
| Janelas flutuantes livres | Numa área de trabalho no modo flutuante, as janelas nunca viram rolagem ou mosaico. Arraste até a borda esquerda ou direita para ocupar metade da tela, até um canto para um quarto, ou até o topo para maximizar; ao arrastar de volta, ela recupera o tamanho. O botão de mosaico da barra de título (e **Super+T**) abre os **layouts de encaixe** como no Windows 11, com animação, e a janela continua flutuante. |
| Janelas reabrem como você deixou | Como no Windows: feche uma janela flutuante e, na próxima vez que o app abrir, ela volta com o mesmo tamanho e no mesmo lugar (maximizada, se fechou maximizada). Com vários monitores, ela abre no monitor onde foi fechada, mesmo com o foco em outro; se esse monitor não estiver ligado, abre no atual, ajustada à tela. Várias janelas podem ficar maximizadas na mesma área, como no Windows: ao voltar a uma (clique, Alt+Tab, dock), ela é maximizada de novo, e o botão de restaurar devolve o tamanho original. Avisos, seletores de arquivo e janelas extras de um app já aberto abrem como sempre. Os tamanhos ficam em `~/.local/state/omarchy-tweaks/janelas.tsv`. |
| Wall de janelas | Mostra as janelas abertas na aba *Janelas abertas*. |
| Avisos no tamanho certo | Avisos como *Salvar alterações?* mantêm o próprio tamanho, em vez de abrir do tamanho de um seletor de arquivos. |
| Diálogos no tema do sistema | As janelas GTK seguem a paleta do tema. *Mapear diálogos* aponta os que estão fora do padrão. |
| Estúdio de cores | Seletor de cores, captura da tela, formatos, contraste, paletas e cores salvas com nome. |
| Avisar de atualizações | Uma vez por dia procura uma versão nova no GitHub e mostra uma notificação. No painel, o botão **Atualizar** busca a versão nova direto do commit da versão imutável no GitHub (conferido com o commit que o GitHub informa para a etiqueta) e a aplica sem desinstalar; se algo falhar, a versão anterior volta. Desligado, nada é verificado. |

## Estúdio de cores

- **Seletor:** saturação e brilho, matiz e transparência.
- **Capturar da tela:** usa o hyprpicker.
- **Formatos:** HEX, RGB, HSL, HSV, OKLCH e `Qt.rgba`. Um clique copia.
- **Contraste:** WCAG, com texto branco e preto sobre a cor.
- **Paletas que combinam:** calculadas em OKLCH. Os tipos são complementar, análogas, tríade, tétrade, complementar dividida, monocromática, tons e interface (fundo, superfície, texto, destaque e realce). Dá para copiar ou salvar a paleta inteira.
- **Cores salvas com nome e recentes:** ficam em `~/.local/state/omarchy-tweaks/cores.json`.

## Instalar

**Instalador de arquivo único** (o mais simples):

```bash
bash omarchy-tweaks-<versão>-instalador.run           # instala ou atualiza
bash omarchy-tweaks-<versão>-instalador.run --remover # desinstala
```

**Pelo pacote:** extraia `omarchy-tweaks-<versão>.tar.gz` e rode `./instalar.sh` dentro da pasta.

**Pelo Omarchy, com um repositório git:** `omarchy plugin add https://github.com/cliqueprojeto/omarchy-tweaks --enable`.

**Atualizar:** quando sai uma versão nova, chega uma notificação; abra o painel e clique em **Atualizar**. O botão *Verificar atualizações*, no rodapé do painel, procura na hora.
Vale para as duas formas de instalação e mantém as suas escolhas. No terminal: `gcp-explorador atualizar`.

Ao carregar, o plugin instala sozinho as partes de sistema na conta do usuário, sem tocar em `/usr`.
São estas:

- o comando `~/.local/bin/gcp-explorador`;
- o módulo `~/.config/hypr/gcp-explorador.lua`;
- a unidade `gcp-explorador.path`, que aplica o estado quando o plugin é habilitado, desabilitado ou removido;
- o temporizador diário `gcp-explorador-atualizacoes.timer`, que procura versões novas (só com *Avisar de atualizações* ligado);
- com *Files em todo o sistema*: a linha `inode/directory` em `~/.config/mimeapps.list`, o serviço `org.freedesktop.FileManager1` ("Mostrar na pasta") e cópias ocultas dos atalhos de outros gerenciadores de arquivos (`gcp-explorador pastas` mostra o estado);
- o plugin do Folio `~/.local/share/folio/plugins/omarchy-tweaks-acoes/`, gerado com as ações rápidas dos aplicativos instalados;
- o atalho em Aplicativos e o item em Configurar;
- a interface do Files, vinda de `sistema/folio-paineis`.

Com o plugin desabilitado ou removido, tudo volta ao padrão: os recursos desligam, o ícone avulso do Wall
volta à barra e saem o atalho e o item de menu. As preferências ficam guardadas.
`gcp-explorador desinstalar` retira também as partes de sistema.

## Privacidade

A única conexão de rede é a verificação de atualizações: uma vez por dia o plugin pergunta ao GitHub
qual é a última versão. Nada sobre você ou seus arquivos é enviado, e desligar *Avisar de atualizações*
interrompe a verificação. Não usa `sudo`.

## Requisitos

Omarchy 4.6 ou mais novo, Hyprland com configuração em Lua, Folio 0.8.7, `jq`, `python3`, `hyprpicker`
e `wl-copy`. Para compilar a interface do Files: `g++`, `qt6-base` e `qt6-declarative`.

## Limites

- As mudanças no Files valem para janelas novas. Feche todas as janelas do Files e abra de novo.
- O Folio guarda a interface dentro do binário. Se uma versão nova mudar os pontos de ajuste, o Files
  abre como o original e `gcp-explorador verificar` avisa.
- Programas com textos próprios em inglês não são traduzidos. O mapeamento só aponta onde isso acontece.

Licença MIT · © 2026 Bruno Albertini
