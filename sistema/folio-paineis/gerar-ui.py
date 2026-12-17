#!/usr/bin/env python3
"""Omarchy Tweaks: interface local do Folio (Files) e do seletor do portal.

Extrai os componentes QML do binário instalado do Folio, aplica
alterações ancoradas e grava o resultado em um diretório de cache ligado à
versão do binário. Imprime esse diretório; sem saída (código 1) se o Folio
mudou de um jeito que alguma âncora não encaixa: o lançador então abre o
Folio original, sem mudanças.

Resultado:
  * divisória entre a barra lateral e as pastas: arrastável (duplo clique volta
    ao padrão);
  * divisória entre os dois painéis (Ctrl+Alt+N): arrastável, guarda a
    proporção;
  * divisórias da visão em colunas: arrastáveis, largura única para todas as
    colunas.
As medidas ficam em ~/.config/folio/folio.conf, grupo [GcpLayout].

Cada recurso obedece ao plugin "Omarchy Tweaks" (albertini.omarchy-tweaks):
o singleton Recursos lê ${XDG_STATE_HOME}/omarchy-tweaks/efetivo.json
ao vivo; sem o arquivo, tudo fica ligado. Recursos: divisorias, abas, etiquetas,
ultimo-destino, nome-por-clique, ocultar-extensoes, permissoes, colunas.

Também mostra em português os nomes das pastas padrão da pasta pessoal
(Pictures → Imagens, Projects → Projetos...), só na tela: nada é renomeado.
Se já existe uma pasta com o nome traduzido, mostra "Documentos (Documents)".
O mapa (nomes.js) é refeito a cada abertura.

Uso: gerar-ui.py [--binario /usr/bin/folio] [--forcar]
"""
import fcntl
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

BIN = "/usr/bin/folio"
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "gcp-folio-ui")
QML_LOCAL = ["GcpTagMenu.qml", "GcpTagResults.qml", "GcpListHeader.qml", "GcpFolderTabs.qml",
             "GcpColorDialog.qml", "GcpPermissionsDialog.qml", "GcpIconDialog.qml"]


def falhar(msg):
    print(f"gcp-folio-ui: {msg}", file=sys.stderr)
    sys.exit(1)


def extrair(binario):
    """Devolve os textos QML embutidos (planos e comprimidos com zstd)."""
    data = open(binario, "rb").read()
    textos = []
    for m in re.finditer(rb"\x28\xb5\x2f\xfd", data):
        p = subprocess.run(["zstd", "-dcq"], input=data[m.start():m.start() + 2_000_000],
                           capture_output=True)
        if b"import Qt" in p.stdout[:4000]:
            textos.append(p.stdout.decode("utf-8", "replace"))
    for m in re.finditer(rb"(?:// [^\n]*\n)*import QtQuick[^\x00]{200,}?(?=\x00)", data):
        textos.append(m.group(0).decode("utf-8", "replace"))
    return textos


def achar(textos, *marcas):
    achados = [t for t in textos if all(m in t for m in marcas)]
    return achados[0] if len(achados) == 1 else None


def trocar(texto, velho, novo, nome):
    return repetir(texto, velho, novo, nome, 1)


def repetir(texto, velho, novo, nome, quantidade):
    if texto.count(velho) != quantidade:
        falhar(f"âncora inesperada em {nome}: {velho[:60]!r}")
    return texto.replace(velho, novo)


def localizar(texto):
    """Fora do qrc, o arquivo perde a importação implícita da sua pasta."""
    texto = texto.replace("GcpNomes.nome(", "GcpNomes.nome(Recursos.estado['nomes-pastas'] !== false, ")
    linhas = texto.split("\n")
    ultimo = max(i for i, l in enumerate(linhas) if l.startswith("import "))
    linhas.insert(ultimo + 1, 'import "qrc:/FolioUI"')
    if "GcpNomes." in texto:
        linhas.insert(ultimo + 2, 'import "nomes.js" as GcpNomes')
    if any(marca in texto for marca in ("Tags.", "FilesLocal.", "FolderOrder {", "Recursos.")):
        linhas.insert(ultimo + 2, "import GcpFolio 1.0")
    texto = "\n".join(linhas)
    # Caminhos relativos (Loader.source, diálogos) passam a apontar para o qrc.
    texto = re.sub(r'"([A-Z][A-Za-z]+\.qml)"', r'"qrc:/FolioUI/\1"', texto)
    # Scripts importados pelo caminho relativo também ficam no qrc.
    return re.sub(r'^import "(?!nomes\.js")([A-Za-z]+\.js)"', r'import "qrc:/FolioUI/\1"', texto, flags=re.M)


# Alça invisível sobre uma divisória de 1 px. `onDrag(dx)` recebe o
# deslocamento desde o clique, em coordenadas da janela.
ALCA = '''
    // Omarchy Tweaks: alça para arrastar uma divisória.
    component GcpSplitHandle: MouseArea {
        id: gcpHandle
        enabled: Recursos.estado['divisorias'] !== false
        visible: enabled
        signal dragStarted()
        signal dragged(real dx)
        signal reset()
        property real gcpStartX: 0
        width: 9
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        height: parent ? parent.height : 0
        z: 100
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.SplitHCursor
        onPressed: (mouse) => { gcpStartX = mapToItem(null, mouse.x, 0).x; dragStarted() }
        onPositionChanged: (mouse) => { if (pressed) dragged(mapToItem(null, mouse.x, 0).x - gcpStartX) }
        onDoubleClicked: reset()
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 3
            height: parent.height
            color: theme.accent
            opacity: gcpHandle.pressed ? 0.5 : gcpHandle.containsMouse ? 0.25 : 0
        }
    }
'''


def patch_main(t):
    n = "Main.qml"
    t = trocar(t, "ApplicationWindow {\n    id: win\n", "ApplicationWindow {\n    id: win\n" + ALCA + '''
    // Omarchy Tweaks: larguras escolhidas arrastando as divisórias.
    Settings {
        id: gcpLayout
        category: "GcpLayout"
        property int sidebarWidth: 0
        property real splitRatio: 0.5
    }
    readonly property alias gcpColumnSettings: gcpColumns
    Settings {
        id: gcpColumns
        category: "GcpList"
        property string visibleColumns: "size,modified"
        property string widths: "{}"
    }
    readonly property bool gcpDividers: Recursos.estado['divisorias'] !== false
    function gcpUseFileName(path, isDir, modifiers) {
        if (Recursos.estado['nome-por-clique'] !== false && chooserBar.item && !isDir && modifiers === Qt.NoModifier)
            chooserBar.item.gcpUseFileName(path)
    }
    readonly property int gcpSidebarDefault: Math.round(190 * theme.textScale)
    readonly property int gcpSidebarMin: Math.round(140 * theme.textScale)
    function gcpSidebarClamp(w) {
        return Math.round(Math.max(gcpSidebarMin, Math.min(w, Math.max(gcpSidebarMin, win.width - Math.round(360 * theme.textScale)))))
    }
''', n)
    t = trocar(t, "Layout.preferredWidth: Math.round(190 * theme.textScale)",
               "Layout.preferredWidth: win.gcpSidebarClamp(win.gcpDividers && gcpLayout.sidebarWidth > 0 ? gcpLayout.sidebarWidth : win.gcpSidebarDefault)", n)
    t = trocar(t,
               "Rectangle { Layout.topMargin: parent.parent.barHeight; Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(theme.foreground, 0.12) }",
               '''Rectangle {
                Layout.topMargin: parent.parent.barHeight; Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(theme.foreground, 0.12)
                z: 10
                GcpSplitHandle {
                    property int gcpStart: 0
                    onDragStarted: gcpStart = sidebar.width
                    onDragged: (dx) => gcpLayout.sidebarWidth = win.gcpSidebarClamp(gcpStart + dx)
                    onReset: gcpLayout.sidebarWidth = 0
                }
            }''', n)
    t = trocar(t, "        RowLayout {\n            anchors.fill: parent\n",
               "        RowLayout {\n            id: gcpRow\n            anchors.fill: parent\n", n)
    t = trocar(t, '''                barLeft: sidebar.width + 1
                Layout.fillWidth: true''',
               '''                barLeft: sidebar.width + 1
                // Omarchy Tweaks: dividido, a largura segue a proporção escolhida.
                readonly property int gcpPanes: gcpRow.width - sidebar.width - 2
                Layout.fillWidth: !win.split
                Layout.preferredWidth: win.split ? Math.round(Math.max(0.15, Math.min(0.85, win.gcpDividers ? gcpLayout.splitRatio : 0.5)) * gcpPanes) : -1''', n)
    t = trocar(t,
               "Rectangle { visible: win.split; Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(theme.foreground, 0.12) }",
               '''Rectangle {
                visible: win.split; Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(theme.foreground, 0.12)
                z: 10
                GcpSplitHandle {
                    property int gcpStart: 0
                    onDragStarted: gcpStart = leftPane.width
                    onDragged: (dx) => {
                        if (leftPane.gcpPanes > 0)
                            gcpLayout.splitRatio = Math.max(0.15, Math.min(0.85, (gcpStart + dx) / leftPane.gcpPanes))
                    }
                    onReset: gcpLayout.splitRatio = 0.5
                }
            }''', n)
    t = trocar(t, "return activePane && activePane.paneBackend.title.length > 0 ? activePane.paneBackend.title : qsTr(\"Files\")",
               "return activePane && activePane.paneBackend.title.length > 0 ? GcpNomes.nome(activePane.paneBackend.path, activePane.paneBackend.title) : qsTr(\"Files\")", n)
    t = trocar(t, "            Sidebar {\n                id: sidebar", "            GcpSidebar {\n                id: sidebar", n)
    t = trocar(t, "            FolderPane {\n                id: leftPane", "            GcpFolderPane {\n                id: leftPane", n)
    t = trocar(t, "    property string viewMode: \"columns\"", '''    property string gcpTag: ""
    function gcpCloseTags() {
        if (!gcpTag)
            return
        gcpTag = ""
        activePane.focusView()
    }
    function gcpShowTag(id) {
        gcpTag = id
        if (gcpTag) {
            tagResults.refresh()
            tagResults.focusResults()
        }
    }

    property string viewMode: "columns"''', n)
    t = trocar(t, "    function moveKeyboard(step) {\n", '''    function moveKeyboard(step) {
        if (gcpTag) {
            if (sidebar.activeFocus)
                tagResults.focusResults()
            else
                sidebar.focusSidebar()
            return
        }
''', n)
    t = trocar(t, "    Shortcut { sequence: \"?\";", '''    Shortcut {
        sequence: "Escape"
        enabled: !!win.gcpTag && !win.helpVisible
        onActivated: win.gcpCloseTags()
    }
    Shortcut { sequence: "?";''', n)
    t = trocar(t, "                id: leftPane\n                barLeft:", '''                id: leftPane
                enabled: !win.gcpTag
                opacity: win.gcpTag ? 0 : 1
                barLeft:''', n)
    t = trocar(t, "                id: splitHost\n", '''                id: splitHost
                enabled: !win.gcpTag
                opacity: win.gcpTag ? 0 : 1
''', n)
    t = trocar(t, 'sequence: "Ctrl+Alt+N"; enabled: !win.typing', 'sequence: "Ctrl+Alt+N"; enabled: !win.typing && !win.gcpTag', n)
    t = trocar(t, 'sequence: "Ctrl+W"; enabled: win.split', 'sequence: "Ctrl+W"; enabled: !win.gcpTag && win.split', n)
    t = trocar(t, '    onActiveChanged: if (active && activePane) activePane.paneBackend.keepWorkingDirectory()', '''    onActiveChanged: {
        if (active && activePane) {
            activePane.paneBackend.keepWorkingDirectory()
            if (gcpTag)
                tagResults.refresh()
        }
    }''', n)
    t = trocar(t, "        Loader {\n            id: chooserBar", '''        GcpTagResults {
            id: tagResults
            tagId: win.gcpTag
            visible: !!tagId
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.left: parent.left
            anchors.leftMargin: sidebar.width + 1
            onDismissed: win.gcpCloseTags()
            onFailed: sidebar.target.showMessage("Não foi possível remover a cor.")
            onRevealed: (path) => {
                win.gcpCloseTags()
                win.activePane.paneBackend.showItem(path)
            }
            onOpened: (path, folder) => {
                win.gcpCloseTags()
                if (folder)
                    sidebar.go(path)
                else if (chooser)
                    win.activePane.paneBackend.showItem(path)
                else
                    win.activePane.paneBackend.open(path)
            }
        }

        Loader {
            id: chooserBar''', n)
    t = trocar(t, "sourceComponent: ChooserBar {", "sourceComponent: GcpChooserBar {", n)
    return t


def patch_colunas(t):
    n = "FolderColumns.qml"
    t = trocar(t, "import QtQuick.Controls\n", "import QtQuick.Controls\nimport QtCore\n", n)
    t = trocar(t, "FocusScope {\n    id: view\n", "FocusScope {\n    id: view\n" + ALCA + '''
    // Omarchy Tweaks: uma largura para todas as colunas, escolhida arrastando.
    Settings {
        id: gcpCols
        category: "GcpLayout"
        property int columnWidth: 0
    }
    readonly property int gcpColumnMin: Math.round(150 * theme.textScale)
    function gcpColumnClamp(w) { return Math.round(Math.max(gcpColumnMin, Math.min(w, Math.round(900 * theme.textScale)))) }
''', n)
    t = trocar(t, "const preferred = Math.round(260 * theme.textScale)",
               "const preferred = Recursos.estado['divisorias'] !== false && gcpCols.columnWidth > 0 ? view.gcpColumnClamp(gcpCols.columnWidth) : Math.round(260 * theme.textScale)", n)
    t = trocar(t,
               "component Separator: Rectangle { width: 1; height: parent ? parent.height : 0; color: Qt.alpha(theme.foreground, 0.1) }",
               '''component Separator: Rectangle {
        width: 1; height: parent ? parent.height : 0; color: Qt.alpha(theme.foreground, 0.1)
        z: 10
        // Todas as colunas mudam juntas: a divisória anda tantas vezes o
        // deslocamento quantas colunas houver à sua esquerda na tela.
        GcpSplitHandle {
            property int gcpStart: 0
            property int gcpCount: 1
            onDragStarted: {
                gcpStart = view.columnWidth
                const left = mapToItem(flick, 0, 0).x
                gcpCount = Math.max(1, Math.round(left / view.columnStep))
            }
            onDragged: (dx) => gcpCols.columnWidth = view.gcpColumnClamp(gcpStart + dx / gcpCount)
            onReset: gcpCols.columnWidth = 0
        }
    }''', n)
    t = trocar(t, "                        here.forceActiveFocus()\n                    }\n                    onActivated:", """                        here.forceActiveFocus()
                        view.Window.window.gcpUseFileName(path, isDir, modifiers)
                    }
                    onActivated:""", n)
    t = trocar(t, "function pickItem(path, modifiers, scenePos)", "function pickItem(path, isDir, modifiers, scenePos)", n)
    t = trocar(t, "        backend.showItem(path)\n        lastPickedPath", """        backend.showItem(path)
        view.Window.window.gcpUseFileName(path, isDir, modifiers)
        lastPickedPath""", n)
    return t.replace("delegate: FileRow {", "delegate: GcpFileRow {").replace(
        "pickItem(path, modifiers, tapScenePosition)", "pickItem(path, isDir, modifiers, tapScenePosition)")


# --- Nomes em português, só na tela -------------------------------------

PASTAS_PADRAO = {
    "Desktop": "Área de Trabalho",
    "Documents": "Documentos",
    "Music": "Música",
    "Pictures": "Imagens",
    "Videos": "Vídeos",
    "Projects": "Projetos",
    "Templates": "Modelos",
    "Public": "Público",
    "Wallpapers": "Papéis de parede",
}


# Textos dos ajustes: português no Files em português, inglês nos demais
# idiomas. Cada literal conhecido vira GcpTr.t("…") nos QML gerados.
TRADUCOES = {'Não foi possível remover a cor.': "Couldn't remove the color.", 'Filtros': 'Filters', 'Renomear…': 'Rename…', 'Restaurar nome': 'Restore Name', 'Renomear cor': 'Rename Color', 'Salvar': 'Save', 'Vazio volta ao nome padrão': 'Empty restores the default name', 'Aba ': 'Tab ', 'Abrir em nova aba': 'Open in New Tab', 'Ações': 'Actions', 'Algumas permissões não puderam ser alteradas.': "Some permissions couldn't be changed.", 'Aplicar': 'Apply', 'Buscar ícone (ex.: music, work, star, code)': 'Search icons (e.g. music, work, star, code)', 'Categorias': 'Categories', 'Clássicos': 'Classic', 'Clique direito num título para mover a coluna': 'Right-click a header to move the column', 'Clique num ícone; dois cliques aplicam.': 'Click an icon; double-click applies it.', 'Colunas': 'Columns', 'Copiar nome': 'Copy Name', 'Copiar nome (sem extensão)': 'Copy Name (without extension)', 'Cor': 'Color', 'Cor da pasta': 'Folder Color', 'Cores': 'Colors', 'Criação': 'Created', 'Criar': 'Create', 'Criar e aplicar': 'Create and Apply', 'Dispositivos': 'Devices', 'Dono': 'Owner', 'Dono: ': 'Owner: ', '  ·  Grupo: ': '  ·  Group: ', 'Emblemas': 'Emblems', 'Emoções': 'Emotes', 'Escrever': 'Write', 'Estado': 'Status', 'Este local (drive montado ou rede) não tem lixeira. ': 'This location (mounted drive or network) has no trash. ', 'No GCP-Drive, os itens excluídos vão para a lixeira do Google Drive, onde podem ser restaurados por 30 dias. ': "In GCP-Drive, deleted items go to Google Drive's trash, where they can be restored for 30 days. ", 'Ex.: Clientes, Urgente, Arquivo morto': 'e.g. Clients, Urgent, Archive', 'Excluir…': 'Delete…', 'Excluir cor personalizada': 'Delete Custom Color', 'Excluir permanentemente…': 'Delete Permanently…', 'Executar': 'Execute', 'Executável': 'Executable', 'Fechar': 'Close', 'Fechar aba': 'Close Tab', 'Fechar filtro (Esc)': 'Close filter (Esc)', 'Filtrar pela cor ': 'Filter by color ', 'Grupo': 'Group', 'Ícone da pasta': 'Folder Icon', 'Ícone da pasta…': 'Folder Icon…', 'Ícone das pastas…': 'Folder Icons…', 'Ícone de ': 'Icon for ', 'Ícone padrão': 'Default Icon', 'Interface': 'Interface', 'Largura padrão': 'Default Width', 'Leitura para todos': 'Readable by All', 'Ler': 'Read', 'Locais': 'Places', 'Miniapps': 'Applets', 'Modificação': 'Modified', 'Mostrar extensões dos arquivos': 'Show File Extensions', 'Mostrar na pasta': 'Show in Folder', 'Mover para a direita': 'Move Right', 'Mover para a esquerda': 'Move Left', 'Não foi possível abrir a nova janela.': "Couldn't open the new window.", 'Não foi possível alterar as permissões.': "Couldn't change the permissions.", 'Não foi possível atualizar a etiqueta de cor após renomear.': "Couldn't update the color label after renaming.", 'Não foi possível criar a cor.': "Couldn't create the color.", 'Não foi possível gravar a cor.': "Couldn't save the color.", 'Não foi possível gravar o ícone.': "Couldn't save the icon.", 'Nenhuma cor personalizada': 'No custom colors', 'Nenhum arquivo ou pasta com esta cor.': 'No files or folders with this color.', 'Nenhum ícone encontrado.': 'No icons found.', 'Nome': 'Name', 'Nova aba': 'New Tab', 'Nova aba (Ctrl+T)': 'New Tab (Ctrl+T)', 'Nova cor personalizada': 'New Custom Color', 'Nova cor personalizada…': 'New Custom Color…', 'Ocultar coluna': 'Hide Column', 'Ocultar extensões dos arquivos': 'Hide File Extensions', 'Os itens têm permissões diferentes; o valor do primeiro é mostrado.': "The items have different permissions; the first one's are shown.", 'Outros': 'Others', 'Outros usuários': 'Other users', 'Pasta': 'Folder', 'Permissões': 'Permissions', 'Permissões…': 'Permissions…', 'Permissões de ': 'Permissions of ', 'Permissões de “': 'Permissions of “', 'Preferências': 'Preferences', 'Privado': 'Private', 'Rápido:': 'Quick:', 'Remover': 'Remove', 'Remover cor': 'Remove Color', 'Solte para abrir em nova janela': 'Drop to open in a new window', 'Somente leitura: apenas o dono pode mudar as permissões (links simbólicos ficam de fora).': 'Read only: only the owner can change permissions (symbolic links are left out).', 'Sugeridos': 'Suggested', 'Tamanho': 'Size', 'Tipo': 'Kind', 'Tipos': 'Types', 'Usar ordenação da pasta': 'Use Folder Sort Order', ' itens selecionados': ' items selected', '1 item selecionado': '1 item selected', ' itens': ' items'}


def traduzir(texto):
    usados = False
    for pt in sorted(TRADUCOES, key=len, reverse=True):
        lit = json.dumps(pt, ensure_ascii=False)
        if lit not in texto:
            continue
        partes = texto.split(lit)
        saida = partes[0]
        for parte in partes[1:]:
            if saida.endswith("GcpTr.t("):
                saida += lit + parte
            else:
                saida += "GcpTr.t(" + lit + ")" + parte
                usados = True
        texto = saida
    if not usados:
        return texto
    linhas = texto.split("\n")
    ultimo = max(i for i, l in enumerate(linhas) if l.startswith("import "))
    linhas.insert(ultimo + 1, 'import "traducao.js" as GcpTr')
    return "\n".join(linhas)


def gerar_traducao(destino):
    with open(os.path.join(destino, "traducao.js"), "w", encoding="utf-8") as f:
        f.write(".pragma library\n// Gerado por gerar-ui.py.\nvar en = " + json.dumps(TRADUCOES, ensure_ascii=False)
                + "\nvar pt = Qt.locale().name.indexOf(\"pt\") === 0\n"
                "function t(s) { return pt ? s : (en[s] || s) }\n")


def gerar_nomes(destino):
    casa = os.path.realpath(os.path.expanduser("~"))
    casas = {casa, os.path.normpath(os.path.expanduser("~"))}
    try:
        presentes = {e.name for e in os.scandir(casa) if e.is_dir()}
    except OSError:
        presentes = set()
    minusculas = {n.casefold() for n in presentes}
    mapa = {}
    for original, traduzido in PASTAS_PADRAO.items():
        if original not in presentes:
            continue
        rotulo = f"{traduzido} ({original})" if traduzido.casefold() in minusculas else traduzido
        for c in casas:
            mapa[os.path.join(c, original)] = rotulo
    texto = (".pragma library\n// Gerado por gerar-ui.py (Omarchy Tweaks): rótulos em português, só na tela.\n"
             f"var mapa = {json.dumps(mapa, ensure_ascii=False, sort_keys=True)};\n"
             "var pt = Qt.locale().name.indexOf(\"pt\") === 0;\n"
             "function nome(ligado, caminho, original) {\n"
             "    if (!ligado || !pt) return original;\n"
             "    var c = String(caminho || \"\");\n"
             "    while (c.length > 1 && c.charAt(c.length - 1) === \"/\") c = c.slice(0, -1);\n"
             "    var t = mapa[c];\n"
             "    return t === undefined ? original : t;\n"
             "}\n")
    alvo = os.path.join(destino, "nomes.js")
    try:
        if open(alvo, encoding="utf-8").read() == texto:
            return
    except OSError:
        pass
    with open(alvo + ".tmp", "w", encoding="utf-8") as f:
        f.write(texto)
    os.replace(alvo + ".tmp", alvo)


def patch_sidebar(t):
    n = "Sidebar.qml"
    velho = "                    text: modelData.name\n                    glyph: modelData.icon"
    if t.count(velho) != 2:
        falhar(f"âncora não encontrada em {n}")
    t = t.replace(velho, """                    text: GcpNomes.nome(modelData.path, modelData.name)
                    tagColor: (chooser && Recursos.estado['seletor-completo'] === false) || Recursos.estado['etiquetas'] === false ? "" : Tags.color((Tags.revision, Tags.tag(modelData.path)))
                    glyph: modelData.icon""")
    t = trocar(t, "name: row.mark && row.mark.icon ? row.mark.icon : row.glyph",
               "name: (!(chooser && Recursos.estado['seletor-completo'] === false) && row.dropPath && (Recursos.iconesRev, Recursos.icone(row.dropPath))) || (row.mark && row.mark.icon ? row.mark.icon : row.glyph)", n)
    t = trocar(t, "    function go(path) {\n", '''    readonly property var host: ApplicationWindow.window
    function go(path) {
        sidebar.host.gcpCloseTags()
''', n)
    t = trocar(t, "    readonly property var rows: [].concat(places.places, places.pinned, places.views, places.devices, pluginRows)",
               '''    readonly property var tagRows: (chooser && Recursos.estado['seletor-completo'] === false) || Recursos.estado['etiquetas'] === false ? [] : Tags.palette
    readonly property var rows: [].concat(tagRows, places.places, places.pinned, places.views, places.devices, pluginRows)''', n)
    t = trocar(t, "    readonly property int pinnedAt: places.places.length", '''    readonly property int homeAt: tagRows.length
    readonly property int pinnedAt: homeAt + places.places.length''', n)
    t = trocar(t, "        let at = 0\n", "        let at = Math.min(homeAt, Math.max(0, rows.length - 1))\n", n)
    t = trocar(t, ": cursor < pinnedAt ? homeRows.itemAt(cursor)",
               ": cursor < homeAt ? null\n                                    : cursor < pinnedAt ? homeRows.itemAt(cursor - homeAt)", n)
    t = trocar(t, "                    rowIndex: index\n", "                    rowIndex: sidebar.homeAt + index\n", n)
    t = trocar(t, "        for (let i = 0; i < rows.length; ++i)\n", '''        if (host.gcpTag) {
            cursor = tagRows.findIndex(tag => tag.id === host.gcpTag)
            forceActiveFocus()
            return
        }
        for (let i = 0; i < rows.length; ++i)
''', n)
    t = trocar(t, "        if (row.root !== undefined)\n            sidebar.target.open(row.path)",
               '''        if (i < homeAt) {
            host.gcpShowTag(row.id)
            return
        }
        if (row.root !== undefined) {
            host.gcpCloseTags()
            sidebar.target.open(row.path)
        }''', n)
    t = trocar(t, "        if (pane)\n            pane.focusView()", '''        if (host.gcpTag)
            host.gcpCloseTags()
        if (pane)
            pane.focusView()''', n)
    t = trocar(t, '        source: "PlaceMenu.qml"', '        sourceComponent: GcpPlaceMenu {}', n)
    t = trocar(t, "sourceComponent: ViewButtons { pane: sidebar.pane }", "sourceComponent: GcpViewButtons { pane: sidebar.pane }", n)
    t = trocar(t, '        property string glyph\n', '''        property string glyph
        property string tagColor
''', n)
    # Folio 0.8 usa row.hovered; versões novas, row.pointerHovered.
    for hover in ("row.hovered", "row.pointerHovered"):
        velho = (f"                opacity: !row.glyph ? 0 : row.dimmed && !{hover} && !row.keyed ? 0.65 : 1\n"
                 "                color: row.active ? theme.brightForeground")
        if t.count(velho) == 1:
            t = t.replace(velho, velho.replace("color: row.active", "color: row.tagColor ? row.tagColor : row.active"))
            break
    else:
        falhar(f"âncora inesperada em {n}: cor do ícone da linha")
    t = trocar(t, "        let best = \"\"\n", "        if (host.gcpTag)\n            return \"\"\n        let best = \"\"\n", n)
    t = trocar(t, "        active: !!sidebar.pane\n", "        active: !!sidebar.pane && !sidebar.host.gcpTag\n", n)
    t = trocar(t, "                            onClicked: sidebar.target.open(modelData.path)", '''                            onClicked: {
                                sidebar.host.gcpCloseTags()
                                sidebar.target.open(modelData.path)
                            }''', n)
    t = trocar(t, "                Layout.topMargin: 0\n                text: qsTr(\"Home\")",
               "                Layout.topMargin: sidebar.tagRows.length ? 16 : 0\n                text: qsTr(\"Home\")", n)
    return trocar(t, "            // The section's label is home itself:", '''            SectionLabel {
                Layout.topMargin: 0
                text: "Filtros"
                visible: sidebar.tagRows.length > 0
            }
            GridLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                visible: sidebar.tagRows.length > 0
                columns: width >= 140 * theme.textScale ? 7 : 4
                columnSpacing: 2
                rowSpacing: 2
                Repeater {
                    model: sidebar.tagRows
                    AbstractButton {
                        id: tagButton
                        required property var modelData
                        required property int index
                        readonly property bool keyed: sidebar.activeFocus && sidebar.cursor === index
                        readonly property bool chosen: sidebar.host.gcpTag === modelData.id
                        onKeyedChanged: if (keyed) sidebar.reveal(this)
                        Layout.fillWidth: true
                        implicitWidth: Math.round(18 * theme.textScale)
                        implicitHeight: Math.round(25 * theme.textScale)
                        hoverEnabled: true
                        focusPolicy: Qt.NoFocus
                        text: modelData.name
                        Accessible.name: "Filtrar pela cor " + text.toLocaleLowerCase()
                        onClicked: sidebar.host.gcpShowTag(modelData.id)
                        background: Rectangle {
                            radius: Math.min(4, theme.radius)
                            color: tagButton.chosen || tagButton.hovered
                                   ? Qt.alpha(tagButton.modelData.color, 0.18) : "transparent"
                            border.width: tagButton.keyed || tagButton.chosen ? 1 : 0
                            border.color: tagButton.modelData.color
                        }
                        contentItem: Item {
                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.round(10 * theme.textScale)
                                height: width
                                radius: width / 2
                                color: tagButton.modelData.color
                            }
                        }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: {
                                gcpTagMenu.tag = tagButton.modelData
                                gcpTagMenu.index = tagButton.index
                                gcpTagMenu.popup()
                            }
                        }
                        FolioToolTip {
                            visible: tagButton.hovered || tagButton.keyed
                            delay: 250
                            text: tagButton.text + (tagButton.text !== tagButton.modelData.standardName
                                                    ? " (" + tagButton.modelData.standardName + ")" : "")
                        }
                    }
                }
                // Omarchy Tweaks: renomear e ordenar os filtros de cor.
                FolioMenu {
                    id: gcpTagMenu
                    property var tag: null
                    property int index: -1
                    FolioMenuItem {
                        text: "Renomear…"
                        shown: !!sidebar.pane
                        onTriggered: sidebar.pane.gcpEditColor(gcpTagMenu.tag)
                    }
                    FolioMenuItem {
                        text: "Restaurar nome"
                        shown: !!gcpTagMenu.tag && !gcpTagMenu.tag.custom && gcpTagMenu.tag.name !== gcpTagMenu.tag.standardName
                        onTriggered: Tags.editColor(gcpTagMenu.tag.id, "", "")
                    }
                    FolioMenuItem {
                        text: "Mover para a esquerda"
                        shown: gcpTagMenu.index > 0
                        onTriggered: Tags.moveColor(gcpTagMenu.tag.id, -1)
                    }
                    FolioMenuItem {
                        text: "Mover para a direita"
                        shown: gcpTagMenu.index >= 0 && gcpTagMenu.index < sidebar.tagRows.length - 1
                        onTriggered: Tags.moveColor(gcpTagMenu.tag.id, 1)
                    }
                }
            }

            // The section's label is home itself:''', n)


def patch_pathbar(t):
    n = "PathBar.qml"
    t = trocar(t, "text: crumb.modelData.name", "text: GcpNomes.nome(crumb.modelData.path, crumb.modelData.name)", n)
    return trocar(t, "backend.crumbs[backend.crumbs.length - 1].name",
                  "GcpNomes.nome(backend.crumbs[backend.crumbs.length - 1].path, backend.crumbs[backend.crumbs.length - 1].name)", n)


def patch_pane(t):
    n = "FolderPane.qml"
    t = trocar(t, "    PathBar {", "    GcpPathBar {", n)
    t = trocar(t, '        source: "FileMenu.qml"', '        sourceComponent: GcpFileMenu {}', n)
    t = trocar(t, 'function onRenamed(from, to) { places.renamed(from, to) }', '''function onRenamed(from, to) {
            places.renamed(from, to)
            if (!Tags.renamed(from, to))
                backend.showMessage("Não foi possível atualizar a etiqueta de cor após renomear.")
        }''', n)
    t = trocar(t, '        function onPathChanged() {\n', '''        function onPathChanged() {
            if (pane.active && pane.host && pane.host.gcpTag)
                pane.host.gcpCloseTags()
''', n)
    return patch_pane_controls(t, n)


def patch_row(t):
    n = "FileRow.qml"
    t = trocar(t, "readonly property string glyph: Format.itemGlyph(row)",
               "readonly property string glyph: (row.isDir && !(chooser && Recursos.estado['seletor-completo'] === false) && (Recursos.iconesRev, Recursos.icone(row.path))) || Format.itemGlyph(row)", n)
    t = trocar(t, "text: row.name", "text: (Recursos.ocultarExtensoes, Recursos.semExtensao(GcpNomes.nome(row.path, row.name), row.isDir))", n)
    t = trocar(t, "    id: row\n", '''    id: row
    readonly property string gcpColor: (chooser && Recursos.estado['seletor-completo'] === false) || Recursos.estado['etiquetas'] === false ? "" : Tags.color((Tags.revision, Tags.tag(path)))
''', n)
    t = trocar(t, "color: row.isDir && !row.cut ? theme.accent : theme.secondaryForeground",
               "color: row.isDir && !row.cut ? (row.gcpColor || theme.accent) : theme.secondaryForeground", n)
    t = trocar(t, "        // The size and date columns grow", '''        Rectangle {
            visible: !row.isDir && !!row.gcpColor
            implicitWidth: Math.round(8 * theme.textScale)
            implicitHeight: implicitWidth
            radius: width / 2
            color: row.gcpColor || "transparent"
        }
        // Omarchy Tweaks: estado de sincronização do GCP-Drive.
        Image {
            readonly property string gcpEstado: (Recursos.driveRev, Recursos.estadoDrive(row.path))
            visible: status === Image.Ready && gcpEstado.length > 0
            source: gcpEstado ? Recursos.emblemaDrive(gcpEstado) : ""
            sourceSize: Qt.size(Math.round(14 * theme.textScale), Math.round(14 * theme.textScale))
            Layout.preferredWidth: visible ? sourceSize.width : 0
            Layout.preferredHeight: sourceSize.height
            Layout.alignment: Qt.AlignVCenter
            smooth: true
        }
        // The size and date columns grow''', n)
    t = trocar(t, "    property bool detailed: false", "    property bool detailed: false\n    property var gcpHeader: null", n)
    t = trocar(t, "            Layout.minimumWidth: 120", "            Layout.minimumWidth: row.gcpHeader ? 20 : 120", n)
    t = trocar(t, "            visible: row.showSize", "            visible: !row.gcpHeader && row.showSize", n)
    t = trocar(t, "            visible: row.showDate", "            visible: !row.gcpHeader && row.showDate", n)
    return trocar(t, "        // Points to where the next column opens.", '''        Row {
            visible: !!row.gcpHeader
            Repeater {
                model: row.gcpHeader ? row.gcpHeader.columns : []
                FolioText {
                    required property var modelData
                    width: row.gcpHeader ? row.gcpHeader.columnWidth(modelData) : 0
                    leftPadding: 6
                    rightPadding: 6
                    color: theme.secondaryForeground
                    size: 12
                    elide: Text.ElideRight
                    text: {
                        translator.language
                        switch (modelData.key) {
                        case "size":
                            return row.kind === "item" ? row.extension : row.isDir ? Format.count(row.itemCount) : Format.size(row.size)
                        case "type":
                            return row.isDir ? "Pasta" : (row.extension || row.mime || "—")
                        case "created":
                            const date = FilesLocal.created(row.path)
                            return !date || isNaN(date.getTime()) ? "—" : Format.stamp(date, translator.dateLocale)
                        case "modified":
                            return row.modified ? Format.stamp(row.modified, translator.dateLocale) : "—"
                        case "perm":
                            return FilesLocal.modeText(row.path)
                        case "owner":
                            return FilesLocal.owner(row.path) || "—"
                        default:
                            return ""
                        }
                    }
                }
            }
        }
        // Points to where the next column opens.''', n)



def patch_tile(t):
    n = "FileTile.qml"
    t = trocar(t, "text: tile.name", "text: (Recursos.ocultarExtensoes, Recursos.semExtensao(GcpNomes.nome(tile.path, tile.name), tile.isDir))", n)
    t = trocar(t, "    id: tile\n", '''    id: tile
    readonly property string gcpColor: (chooser && Recursos.estado['seletor-completo'] === false) || Recursos.estado['etiquetas'] === false ? "" : Tags.color((Tags.revision, Tags.tag(path)))
''', n)
    t = trocar(t, "    Component {\n        id: folderArt", '''    Rectangle {
        visible: !tile.isDir && !!tile.gcpColor
        anchors.top: artBox.top
        anchors.right: artBox.right
        width: Math.round(10 * theme.textScale)
        height: width
        radius: width / 2
        color: tile.gcpColor || "transparent"
    }
    Image {
        readonly property string gcpEstado: (Recursos.driveRev, Recursos.estadoDrive(tile.path))
        visible: status === Image.Ready && gcpEstado.length > 0
        source: gcpEstado ? Recursos.emblemaDrive(gcpEstado) : ""
        anchors.left: artBox.left
        anchors.bottom: artBox.bottom
        sourceSize: Qt.size(Math.round(18 * theme.textScale), Math.round(18 * theme.textScale))
        smooth: true
    }

    Component {
        id: folderArt''', n)
    t = trocar(t, "                PathSvg { path: tile.folderPath(tile.iconRadius) }\n            }\n", '''                PathSvg { path: tile.folderPath(tile.iconRadius) }
            }
            // Omarchy Tweaks: ícone escolhido para a pasta, sobre ela.
            Glyph {
                readonly property string gcpIcon: (chooser && Recursos.estado['seletor-completo'] === false) ? "" : (Recursos.iconesRev, Recursos.icone(tile.path))
                visible: gcpIcon.length > 0
                name: gcpIcon || "folder"
                x: (128 - size) / 2
                y: 92 * 0.58 - size / 2
                size: 38
                scaled: false
                stroke: 1.4
                color: tile.current ? theme.accent : Qt.alpha(theme.brightForeground, 0.85)
            }
''', n)
    return trocar(t, "fillColor: tile.current || tile.dropLit ?", '''fillColor: tile.gcpColor ? Qt.tint(theme.folderFill, Qt.alpha(tile.gcpColor, 0.65))
                    : tile.current || tile.dropLit ?''', n)


def patch_file_menu(t):
    n = "FileMenu.qml"
    t = trocar(t, "    signal renameRequested(var target)", '''    signal renameRequested(var target)
    signal tabRequested(string path)
    signal gcpPermissionsRequested(var paths)
    signal gcpColorRequested(var paths)
    signal gcpIconRequested(var paths)''', n)
    t = trocar(t, ': entry.subMenu === openWithMenu ? canOpenWith : true',
               ': entry.subMenu === openWithMenu ? canOpenWith\n'
               '                            : entry.subMenu === tagMenu ? !!tagMenu.paths.length : true', n)
    t = trocar(t, '    // A folder of home', '''    GcpTagMenu {
        id: tagMenu
        paths: !(chooser && Recursos.estado['seletor-completo'] === false) && Recursos.estado['etiquetas'] !== false && fileMenu.forFiles && !fileMenu.trashView
               ? fileMenu.paths.filter(path => path.startsWith("/") && !fileOps.inTrash(path)) : []
        onFailed: backend.showMessage("Não foi possível gravar a cor.")
        onCreateRequested: fileMenu.gcpColorRequested(paths)
    }
    // A folder of home''', n)
    t = trocar(t, "    // Every app that says it can open", '''    // Omarchy Tweaks: abre a pasta inteira numa nova aba, como num navegador.
    FolioMenuItem {
        shown: !chooser && Recursos.estado['abas'] !== false && fileMenu.forFolder && fileMenu.forFiles && !fileMenu.trashView
        text: "Abrir em nova aba"
        keys: "Ctrl+T"
        onTriggered: fileMenu.tabRequested(fileMenu.target.path)
    }
    // Every app that says it can open''', n)
    t = trocar(t, '''        onTriggered: fileOps.yank(fileMenu.forItem ? fileMenu.paths : [fileMenu.folder])
    }''', '''        onTriggered: fileOps.yank(fileMenu.forItem ? fileMenu.paths : [fileMenu.folder])
    }
    FolioMenuItem {
        shown: fileMenu.forItem && fileMenu.forFiles
        text: Recursos.ocultarExtensoes ? "Copiar nome (sem extensão)" : "Copiar nome"
        onTriggered: Recursos.copiarTexto(fileMenu.paths.map(path => {
            const name = path.slice(path.lastIndexOf("/") + 1)
            return Recursos.semExtensao(name, FilesLocal.isDir(path))
        }).join("\\n"))
    }
    FolioMenuItem {
        shown: !(chooser && Recursos.estado['seletor-completo'] === false) && Recursos.estado['permissoes'] !== false && fileMenu.forItem && fileMenu.forFiles && !fileMenu.trashView
        text: "Permissões…"
        onTriggered: fileMenu.gcpPermissionsRequested(fileMenu.paths)
    }
    FolioMenuItem {
        shown: !(chooser && Recursos.estado['seletor-completo'] === false) && Recursos.estado['icones-pastas'] !== false && fileMenu.forItem && fileMenu.forFiles && !fileMenu.trashView
               && fileMenu.paths.every(path => path.startsWith("/") && FilesLocal.isDir(path))
        text: fileMenu.paths.length > 1 ? "Ícone das pastas…" : "Ícone da pasta…"
        onTriggered: fileMenu.gcpIconRequested(fileMenu.paths)
    }''', n)
    t = trocar(t, """        readonly property bool forGood: fileMenu.shifted || fileMenu.trashView""",
               """        readonly property bool forGood: fileMenu.shifted || fileMenu.trashView || fileMenu.gcpNoTrash""", n)
    t = trocar(t, """        onTriggered: forGood ? fileMenu.deleteRequested(fileMenu.paths) : fileOps.trash(fileMenu.paths)
    }""", """        onTriggered: forGood ? fileMenu.deleteRequested(fileMenu.paths) : fileOps.trash(fileMenu.paths)
    }
    // Omarchy Tweaks: excluir de vez sem precisar segurar Shift. Em drives
    // montados (sem lixeira) o item acima já exclui, depois de perguntar.
    FolioMenuItem {
        shown: fileMenu.forItem && fileMenu.forFiles && !fileMenu.trashView && !fileMenu.shifted && !fileMenu.gcpNoTrash
        text: "Excluir permanentemente…"
        keys: "Shift+Delete"
        onTriggered: fileMenu.deleteRequested(fileMenu.paths)
    }""", n)
    t = trocar(t, "    readonly property bool trashView: fileOps.inTrash(folder)",
               "    readonly property bool trashView: fileOps.inTrash(folder)\n"
               "    readonly property bool gcpNoTrash: forItem && forFiles && !trashView && Recursos.semLixeira(paths)", n)
    return t


ACAO_MENU = """        delegate: FolioMenuItem {
            required property var modelData
            text: modelData.label
            onTriggered: backend.perform(modelData.plugin, modelData.id, fileMenu.paths)
        }
        onObjectAdded: (index, object) => fileMenu.insertItem(fileMenu.afterBurn() + index, object)"""


ACAO_MODELO = 'model: fileMenu.actions.filter(action => action.menu === "main" && !action.targets)'
ACAO_SUBMENUS = """        delegate: ActionSubMenu { }
        // Submenus go after the plain entries, whichever are made first.
        onObjectAdded: (index, object) => fileMenu.insertMenu(fileMenu.afterBurn() + mainActions.count + index, object)
        onObjectRemoved: (index, object) => fileMenu.removeMenu(object)
    }
"""
ACAO_RAIZ = "FolioMenu {\n    id: fileMenu\n"


def patch_acoes_icones(t):
    """Ações rápidas (plugin omarchy-tweaks-acoes do Folio): um submenu por
    aplicativo, com o ícone dele, e o ícone de cada ação.

    O Folio continua filtrando cada ação pelo tipo dos itens; aqui só se juntam
    as que sobraram. Opcional: se o Folio mudar estes trechos, as ações
    aparecem como ele as mostra e o resto dos ajustes continua valendo."""
    if any(t.count(a) != 1 for a in (ACAO_MENU, ACAO_MODELO, ACAO_SUBMENUS, ACAO_RAIZ)):
        return t
    t = t.replace(ACAO_RAIZ, ACAO_RAIZ + """    // Entrada com o ícone pequeno de uma ação ou do aplicativo de um submenu.
    component GcpItem: FolioMenuItem {
        id: gcpItem
        property string gcpIcone: subMenu && subMenu.gcpIcone ? subMenu.gcpIcone : ""
        leftPadding: gcpIcone ? 40 : 14
        Image {
            visible: !!gcpItem.gcpIcone && status === Image.Ready
            source: gcpItem.gcpIcone
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            sourceSize.width: 36
            sourceSize.height: 36
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
        }
    }
    delegate: GcpItem { }
    // As ações rápidas que aplicam, juntas por aplicativo, na ordem em que vêm.
    readonly property bool gcpAgrupar: Recursos.estado['acoes-submenus'] !== false
    function gcpGrupos(lista) {
        const grupos = [], porNome = {}
        if (Recursos.iconesRev < 0 || !gcpAgrupar)
            return grupos
        for (const a of lista) {
            if (a.menu !== "main" || a.targets)
                continue
            const g = Recursos.grupoAcao(a.plugin, a.id)
            if (!g)
                continue
            if (!porNome[g]) {
                porNome[g] = { nome: g, acoes: [] }
                grupos.push(porNome[g])
            }
            porNome[g].acoes.push(a)
        }
        return grupos
    }
""")
    t = t.replace(ACAO_MODELO, 'model: fileMenu.actions.filter(action => action.menu === "main" && !action.targets && !(fileMenu.gcpAgrupar && Recursos.grupoAcao(action.plugin, action.id)))')
    t = t.replace(ACAO_MENU, """        delegate: GcpItem {
            required property var modelData
            gcpIcone: Recursos.iconesRev >= 0 ? Recursos.iconeAcao(modelData.plugin, modelData.id) : ""
            readonly property string gcpGrupo: fileMenu.gcpAgrupar ? "" : Recursos.grupoAcao(modelData.plugin, modelData.id)
            text: gcpGrupo ? gcpGrupo + " — " + modelData.label : modelData.label
            onTriggered: backend.perform(modelData.plugin, modelData.id, fileMenu.paths)
        }
        onObjectAdded: (index, object) => fileMenu.insertItem(fileMenu.afterBurn() + index, object)""")
    t = t.replace(ACAO_SUBMENUS, ACAO_SUBMENUS + """    Instantiator {
        id: gcpSubmenus
        model: fileMenu.gcpGrupos(fileMenu.actions)
        delegate: FolioMenu {
            id: gcpGrupo
            required property var modelData
            readonly property string gcpIcone: Recursos.iconesRev >= 0 ? Recursos.iconeAcao("omarchy-tweaks-acoes", "grupo:" + modelData.nome) : ""
            title: modelData.nome
            delegate: GcpItem { }
            Repeater {
                model: gcpGrupo.modelData.acoes
                GcpItem {
                    required property var modelData
                    gcpIcone: Recursos.iconesRev >= 0 ? Recursos.iconeAcao(modelData.plugin, modelData.id) : ""
                    text: modelData.label
                    onTriggered: backend.perform(modelData.plugin, modelData.id, fileMenu.paths)
                }
            }
        }
        // Logo depois das ações soltas, antes dos submenus dos plugins.
        onObjectAdded: (index, object) => fileMenu.insertMenu(fileMenu.afterBurn() + mainActions.count + index, object)
        onObjectRemoved: (index, object) => fileMenu.removeMenu(object)
    }
""")
    return t


def patch_place_menu(t):
    n = "PlaceMenu.qml"
    t = trocar(t, """        text: menu.shifted ? qsTr("Delete…") : qsTr("Trash")
        onTriggered: menu.shifted ? menu.deleteRequested(menu.place.path) : menu.trashRequested(menu.place.path)""",
               """        readonly property bool forGood: menu.shifted || (!!menu.place.path && Recursos.semLixeira([menu.place.path]))
        text: forGood ? qsTr("Delete…") : qsTr("Trash")
        onTriggered: forGood ? menu.deleteRequested(menu.place.path) : menu.trashRequested(menu.place.path)
    }
    FolioMenuItem {
        shown: !menu.shifted && !!menu.place.path && menu.place.path.startsWith("/") && !Recursos.semLixeira([menu.place.path])
        text: "Excluir permanentemente…"
        onTriggered: menu.deleteRequested(menu.place.path)""", n)
    t = trocar(t, '        syncShift(ignoreInitialShift)\n', '''        syncShift(ignoreInitialShift)
        for (let i = 0; i < count; ++i) {
            const entry = itemAt(i)
            if (entry && entry.subMenu === tagMenu)
                entry.shown = !!tagMenu.paths.length
        }
''', n)
    t = trocar(t, '    MenuLine { }', '''    GcpTagMenu {
        id: tagMenu
        paths: !(chooser && Recursos.estado['seletor-completo'] === false) && Recursos.estado['etiquetas'] !== false && menu.place.path && menu.place.path.startsWith("/")
               && !fileOps.inTrash(menu.place.path) ? [menu.place.path] : []
        onFailed: sidebar.target.showMessage("Não foi possível gravar a cor.")
        onCreateRequested: if (sidebar.pane) sidebar.pane.gcpAskColor(paths)
    }
    MenuLine { }''', n)
    return trocar(t, '    FolioMenuItem {\n        text: qsTr("Rename…")', '''    FolioMenuItem {
        shown: !chooser && Recursos.estado['abas'] !== false
        text: "Abrir em nova aba"
        onTriggered: if (sidebar.pane) sidebar.pane.gcpOpenTab(menu.place.path)
    }
    FolioMenuItem {
        shown: !(chooser && Recursos.estado['seletor-completo'] === false) && Recursos.estado['icones-pastas'] !== false && !!menu.place.path && menu.place.path.startsWith("/")
        text: "Ícone da pasta…"
        onTriggered: if (sidebar.pane) sidebar.pane.gcpAskIcon([menu.place.path])
    }
    FolioMenuItem {
        text: qsTr("Rename…")''', n)


TABS_PANE = '''    // Omarchy Tweaks: abas de pastas (recurso "abas" do plugin).
    property var gcpTabs: []
    property int gcpTabIndex: 0
    readonly property bool gcpTabsOn: !chooser && Recursos.estado['abas'] !== false

    Component.onCompleted: gcpTabs = [backend.path]
    function gcpRecordLocation() {
        const tabs = gcpTabs.slice()
        tabs[gcpTabIndex] = backend.path
        gcpTabs = tabs
    }
    function gcpSwitchTab(index) {
        if (index !== gcpTabIndex && gcpTabs[index]) {
            const expected = gcpTabs[index]
            const previous = gcpTabIndex
            gcpTabIndex = index
            if (expected !== backend.path)
                backend.navigate(expected)
            if (backend.path === gcpTabs[previous] && backend.path !== expected)
                gcpTabIndex = previous
        }
        focusView()
    }
    function gcpOpenTab(path) {
        if (!gcpTabsOn || !path)
            return
        const tabs = gcpTabs.concat(path)
        gcpTabs = tabs
        gcpSwitchTab(tabs.length - 1)
        if (gcpTabIndex !== tabs.length - 1)
            gcpTabs = tabs.slice(0, -1)
    }
    function gcpCloseTab(index) {
        if (gcpTabs.length <= 1)
            return
        if (index === gcpTabIndex) {
            gcpSwitchTab(index > 0 ? index - 1 : 1)
            if (index === gcpTabIndex)
                return
        }
        if (index < gcpTabIndex)
            --gcpTabIndex
        gcpTabs = gcpTabs.filter((_, i) => i !== index)
    }
    function gcpAskColor(paths) { gcpColors.ask(paths) }
    function gcpAskIcon(paths) { gcpIcons.ask(paths) }
    // Arrastar abas: mudar a ordem, ou soltar fora para abrir numa janela nova.
    function gcpMoveTab(from, to) {
        if (from === to || from < 0 || to < 0 || from >= gcpTabs.length || to >= gcpTabs.length)
            return
        const tabs = gcpTabs.slice()
        const moved = tabs.splice(from, 1)[0]
        tabs.splice(to, 0, moved)
        const current = gcpTabs[gcpTabIndex]
        let index = gcpTabIndex
        if (gcpTabIndex === from) index = to
        else if (from < gcpTabIndex && to >= gcpTabIndex) index = gcpTabIndex - 1
        else if (from > gcpTabIndex && to <= gcpTabIndex) index = gcpTabIndex + 1
        gcpTabs = tabs
        gcpTabIndex = index
    }
    function gcpDetachTab(index) {
        const path = gcpTabs[index]
        if (!path || !Recursos.novaJanela(path)) {
            backend.showMessage("Não foi possível abrir a nova janela.")
            return
        }
        if (gcpTabs.length > 1)
            gcpCloseTab(index)
    }
    function gcpAskPermissions(paths) { gcpPerms.ask(paths) }

    Shortcut {
        sequence: "Ctrl+T"
        enabled: pane.gcpTabsOn && pane.paneKeys && !pane.host.gcpTag
        onActivated: {
            const item = pane.current
            pane.gcpOpenTab(item && item.isDir && item.path ? item.path : backend.path)
        }
    }
    Shortcut {
        sequence: "Ctrl+Tab"
        enabled: pane.gcpTabsOn && pane.paneKeys && pane.gcpTabs.length > 1
        onActivated: pane.gcpSwitchTab((pane.gcpTabIndex + 1) % pane.gcpTabs.length)
    }
    Shortcut {
        sequences: ["Ctrl+Shift+Tab", "Ctrl+Shift+Backtab"]
        enabled: pane.gcpTabsOn && pane.paneKeys && pane.gcpTabs.length > 1
        onActivated: pane.gcpSwitchTab((pane.gcpTabIndex + pane.gcpTabs.length - 1) % pane.gcpTabs.length)
    }
    Shortcut {
        sequence: "Ctrl+Shift+W"
        enabled: pane.gcpTabsOn && pane.paneKeys && pane.gcpTabs.length > 1
        onActivated: pane.gcpCloseTab(pane.gcpTabIndex)
    }
'''


def patch_pane_controls(t, n):
    t = trocar(t, """        if (pane.inTrash)
            confirmDelete(paths)
        else
            fileOps.trash(paths)""", """        if (pane.inTrash || Recursos.semLixeira(paths))
            confirmDelete(paths)
        else
            fileOps.trash(paths)""", n)
    t = trocar(t, """        openConfirm(qsTr("Delete for good?"),
                    paths.length === 1 ? qsTr("%1 will be deleted permanently. This can't be undone.").arg(name)
                                       : qsTr("%Ln items will be deleted permanently. This can't be undone.", "", paths.length),""",
               """        const gcpDrive = !pane.inTrash && Recursos.semLixeira(paths)
        openConfirm(qsTr("Delete for good?"),
                    (gcpDrive ? (Recursos.noDrive(paths) ? "No GCP-Drive, os itens excluídos vão para a lixeira do Google Drive, onde podem ser restaurados por 30 dias. "
                                                         : "Este local (drive montado ou rede) não tem lixeira. ") : "")
                    + (paths.length === 1 ? qsTr("%1 will be deleted permanently. This can't be undone.").arg(name)
                                          : qsTr("%Ln items will be deleted permanently. This can't be undone.", "", paths.length)),""", n)
    t = trocar(t, "    property bool closable: false", TABS_PANE + "    property bool closable: false", n)
    t = trocar(t, "    property bool closable: false\n", "    property bool closable: false\n    function gcpEditColor(tag) { gcpColors.edit(tag) }\n", n)
    t = trocar(t, "    readonly property bool asking: (!!dialogLoader.item && dialogLoader.item.visible)",
               "    readonly property bool asking: (!!dialogLoader.item && dialogLoader.item.visible) || gcpColors.visible || gcpPerms.visible || gcpIcons.visible", n)
    t = trocar(t, "            if (pane.active && pane.host && pane.host.gcpTag)",
               "            pane.gcpRecordLocation()\n            if (pane.active && pane.host && pane.host.gcpTag)", n)
    t = trocar(t, "        function onPinRequested(path) { pane.togglePin(path) }", '''        function onPinRequested(path) { pane.togglePin(path) }
        function onTabRequested(path) { pane.gcpOpenTab(path) }
        function onGcpPermissionsRequested(paths) { gcpPerms.ask(paths) }
        function onGcpColorRequested(paths) { gcpColors.ask(paths) }
        function onGcpIconRequested(paths) { gcpIcons.ask(paths) }''', n)
    t = trocar(t, '''        source: "ClashDialog.qml"
    }
''', '''        source: "ClashDialog.qml"
    }

    // Omarchy Tweaks: nova cor personalizada e permissões.
    GcpColorDialog {
        id: gcpColors
        anchors.fill: parent
        onFailed: backend.showMessage("Não foi possível criar a cor.")
        onVisibleChanged: if (!visible) pane.focusView()
    }
    GcpIconDialog {
        id: gcpIcons
        anchors.fill: parent
        onFailed: backend.showMessage("Não foi possível gravar o ícone.")
        onVisibleChanged: if (!visible) pane.focusView()
    }
    GcpPermissionsDialog {
        id: gcpPerms
        anchors.fill: parent
        onRemoveRequested: paths => { if (pane.inTrash || Recursos.semLixeira(paths)) pane.confirmDelete(paths); else fileOps.trash(paths) }
        onChanged: count => {
            if (count < paths.length)
                backend.showMessage(count ? "Algumas permissões não puderam ser alteradas." : "Não foi possível alterar as permissões.")
            backend.folder.reload()
        }
        onVisibleChanged: if (!visible) pane.focusView()
    }
''', n)
    t = trocar(t, "        // Columns, list or grid:", '''        GcpFolderTabs {
            pane: pane
            visible: pane.gcpTabsOn && pane.gcpTabs.length > 1
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            Layout.bottomMargin: 4
        }

        Loader {
            id: gcpHeaders
            active: Recursos.estado['colunas'] !== false && pane.viewMode === "list" && !!view.item && typeof view.item.gcpSort === "function"
            onActiveChanged: if (!active && view.item && typeof view.item.gcpSort === "function") view.item.gcpKey = ""
            visible: active
            Layout.fillWidth: true
            Layout.leftMargin: 20
            Layout.rightMargin: 24
            Layout.bottomMargin: 2
            sourceComponent: GcpListHeader { settings: pane.host.gcpColumnSettings; listing: view.item }
        }

        // Columns, list or grid:''', n)
    t = trocar(t, "            // A new view picks up the selection", '''            Binding {
                target: view.item
                property: "gcpHeader"
                value: gcpHeaders.item
                when: !!view.item && typeof view.item.gcpSort === "function"
            }
            // A new view picks up the selection''', n)
    t = trocar(t, "        }\n    }\n\n    // Drawn over the window's top bar.", '''        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.round(26 * theme.textScale)
            visible: backend.folder.selectedCount > 0
            color: Qt.alpha(theme.foreground, 0.05)
            FolioText {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 14
                color: theme.foreground
                size: 12
                text: backend.folder.selectedCount === 1 ? "1 item selecionado"
                      : backend.folder.selectedCount + " itens selecionados"
            }
        }
    }

    // Drawn over the window's top bar.''', n)
    return t.replace("view.item.currentIndex", "pane.gcpSourceRow()").replace(
        "    readonly property int currentIndex:", '''    function gcpSourceRow() {
        const item = view.item
        return item ? (typeof item.gcpSourceIndex === "number" ? item.gcpSourceIndex : item.currentIndex) : -1
    }
    readonly property int currentIndex:''', 1)


def patch_chooser(t):
    n = "ChooserBar.qml"
    t = trocar(t, "    function answer(items) {", '''    // The native portal applies its initial path after constructing the window.
    Component.onCompleted: Qt.callLater(gcpRestoreSaveFolder)
    function gcpRestoreSaveFolder() {
        if (!chooser.mode.startsWith("save") || Recursos.estado['ultimo-destino'] === false)
            return
        const folder = FilesLocal.lastSaveFolder()
        if (folder && folder !== pane.paneBackend.path)
            pane.paneBackend.navigate(folder)
    }

    function gcpUseFileName(path) {
        if (naming && !waiting) {
            gcpSetName(path.slice(path.lastIndexOf("/") + 1))
            focusName()
        }
    }

    // Botão .ext ligado: o campo mostra só o nome; a extensão fica guardada e
    // volta ao salvar, para o arquivo não perder o tipo. Desligado, o campo
    // mostra o nome completo, como sempre.
    property string gcpExt: ""
    readonly property bool gcpHideExt: naming && Recursos.ocultarExtensoes
    function gcpSetName(full) {
        const name = String(full || "")
        const dot = fileOps.extensionStart(name, false)
        if (gcpHideExt && dot > 0) {
            gcpExt = name.slice(dot)
            nameField.text = name.slice(0, dot)
        } else {
            gcpExt = ""
            nameField.text = name
        }
    }
    function gcpFullName() {
        const typed = nameField.text
        if (!gcpExt || !typed.trim().length || typed.toLowerCase().endsWith(gcpExt.toLowerCase()))
            return typed
        return typed + gcpExt
    }
    onGcpHideExtChanged: gcpSetName(gcpFullName())
    Connections {
        target: chooser
        ignoreUnknownSignals: true
        function onNameChanged() { root.gcpSetName(chooser.name) }
    }

    function gcpAccept(paths) {
        if (chooser.mode.startsWith("save") && Recursos.estado['ultimo-destino'] !== false)
            FilesLocal.rememberSave(paths[0])
        chooser.accept(paths)
    }

    function answer(items) {''', n)
    t = trocar(t, "            chooser.accept(paths)", "            gcpAccept(paths)", n)
    t = trocar(t, "const paths = chooser.answer(backend.path, items, nameField.text)",
               "const paths = chooser.answer(backend.path, items, root.gcpFullName())", n)
    t = trocar(t, """        const dot = fileOps.extensionStart(nameField.text, false)
        nameField.select(0, dot > 0 ? dot : nameField.text.length)""",
               """        const dot = root.gcpExt ? -1 : fileOps.extensionStart(nameField.text, false)
        nameField.select(0, dot > 0 ? dot : nameField.text.length)""", n)
    t = trocar(t, """                text: chooser.name
                placeholderText: qsTr("Name")""", """                Component.onCompleted: root.gcpSetName(chooser.name)
                placeholderText: qsTr("Name")""", n)
    t = trocar(t, "() => chooser.accept(paths)", "() => root.gcpAccept(paths)", n)
    return trocar(t, '''                nameField.text = path.slice(path.lastIndexOf("/") + 1)
                root.focusName()''', '                root.gcpUseFileName(path)', n)


def patch_lista(t):
    n = "FolderList.qml"
    t = trocar(t, "    function select(row, keep) { selecting.select(row, keep) }", '''    property var gcpHeader: null
    property string gcpKey: ""
    property bool gcpDescending: false
    readonly property int gcpSourceIndex: order.sourceRow(currentIndex)

    function select(row, keep) { selecting.select(order.visualRow(row), keep) }
    function gcpSort(key) {
        const reverse = gcpKey === key ? !gcpDescending : false
        gcpDescending = reverse
        gcpKey = key
    }
    function gcpApplyOrder() {
        const cursorPath = selecting.cursorPath
        selecting.quiet = true
        order.orderBy(gcpKey, gcpDescending, backend.folder.foldersFirst)
        if (cursorPath)
            selecting.moveTo(selectionAdapter.indexOfPath(cursorPath))
        else
            selecting.quiet = false
        selecting.anchor = selectionAdapter.indexOfPath(selecting.anchorPath)
    }
    onGcpKeyChanged: Qt.callLater(gcpApplyOrder)
    onGcpDescendingChanged: Qt.callLater(gcpApplyOrder)
    Connections {
        target: backend.folder
        function onFoldersFirstChanged() { Qt.callLater(list.gcpApplyOrder) }
        function onSortModeChanged() { list.gcpKey = "" }
    }

    FolderOrder {
        id: order
        sourceModel: backend.folder
        // Arquivos salvos ou baixados entram na ordem escolhida sem outro clique.
        onStale: if (list.gcpKey !== "") Qt.callLater(list.gcpApplyOrder)
    }
    QtObject {
        id: selectionAdapter
        readonly property string path: backend.folder.path
        readonly property int selectedCount: backend.folder.selectedCount
        function get(row) { return backend.folder.get(order.sourceRow(row)) }
        function indexOfPath(path) { return order.visualRow(backend.folder.indexOfPath(path)) }
        function selectOnly(row) { backend.folder.selectOnly(order.sourceRow(row)) }
        function toggleSelected(row) { backend.folder.toggleSelected(order.sourceRow(row)) }
        function isSelected(row) { return backend.folder.isSelected(order.sourceRow(row)) }
        function clearSelection() { backend.folder.clearSelection() }
        function selectRows(rows) { backend.folder.selectRows(rows.map(row => order.sourceRow(row))) }
        function selectRange(from, to, adding) {
            const rows = []
            const first = Math.min(from, to), last = Math.max(from, to)
            if (adding)
                for (let i = 0; i < list.count; ++i)
                    if ((i < first || i > last) && isSelected(i))
                        rows.push(i)
            for (let i = first; i <= last; ++i)
                rows.push(i)
            selectRows(rows)
        }
    }''', n)
    t = trocar(t, "    Selecting { id: selecting; view: list;", "    GcpSelecting { id: selecting; view: list; folder: selectionAdapter;", n)
    t = trocar(t, "    Band { view: list; rowHeight: list.rowHeight }",
               "    GcpBand { view: list; folder: selectionAdapter; rowHeight: list.rowHeight }", n)
    t = trocar(t, "    model: backend.folder", "    model: order", n)
    t = repetir(t, "const item = backend.folder.get(currentIndex)", "const item = selectionAdapter.get(currentIndex)", n, 2)
    t = repetir(t, "backend.folder.setExpanded(currentIndex,", "backend.folder.setExpanded(order.sourceRow(currentIndex),", n, 2)
    t = trocar(t, "backend.folder.get(currentIndex + 1)", "selectionAdapter.get(currentIndex + 1)", n)
    t = trocar(t, "currentIndex = backend.folder.parentRow(currentIndex)", "currentIndex = order.visualRow(backend.folder.parentRow(order.sourceRow(currentIndex)))", n)
    t = trocar(t, "    delegate: FileRow {", "    delegate: GcpFileRow {\n        gcpHeader: list.gcpHeader", n)
    t = trocar(t, "backend.folder.setExpanded(index, !expanded)", "backend.folder.setExpanded(order.sourceRow(index), !expanded)", n)
    return trocar(t, "        onClicked: (modifiers) => { selecting.click(index, modifiers); list.forceActiveFocus() }", '''        onClicked: (modifiers) => {
            selecting.click(index, modifiers)
            list.forceActiveFocus()
            list.Window.window.gcpUseFileName(path, isDir, modifiers)
        }''', n)


def patch_view_buttons(t):
    n = "ViewButtons.qml"
    return trocar(t, "    // Shows the current view; clicking moves to the next one.", '''    // Omarchy Tweaks: mostrar ou ocultar as extensões dos nomes (estado global).
    AbstractButton {
        id: gcpExtensions
        visible: Recursos.estado['ocultar-extensoes'] !== false
        implicitWidth: Math.round(buttons.buttonSize * 1.35)
        implicitHeight: buttons.buttonSize
        focusPolicy: Qt.NoFocus
        hoverEnabled: true
        text: Recursos.ocultarExtensoes ? "Mostrar extensões dos arquivos" : "Ocultar extensões dos arquivos"
        Accessible.name: text
        onClicked: Recursos.ocultarExtensoes = !Recursos.ocultarExtensoes
        FolioToolTip { visible: gcpExtensions.hovered; text: gcpExtensions.text }
        background: Rectangle {
            radius: Math.min(4, theme.radius)
            color: Recursos.ocultarExtensoes ? Qt.alpha(theme.accent, 0.18)
                   : gcpExtensions.hovered ? Qt.alpha(theme.foreground, 0.08) : "transparent"
        }
        contentItem: FolioText {
            text: ".ext"
            size: 10
            font.strikeout: Recursos.ocultarExtensoes
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: Recursos.ocultarExtensoes ? theme.accent
                   : gcpExtensions.hovered ? theme.foreground : Qt.alpha(theme.secondaryForeground, 0.8)
        }
    }
    // Shows the current view; clicking moves to the next one.''', n)


def patch_selecting(t):
    n = "Selecting.qml"
    return trocar(t.replace("backend.folder", "selecting.folder"), "    required property var view",
                  "    required property var view\n    required property var folder", n)


def patch_band(t):
    return trocar(t, "readonly property bool ownsSelection: folder === backend.folder",
                  "readonly property bool ownsSelection: true", "Band.qml")


def patch_barra(t):
    """A barra de rolagem fina do Folio (4 px) engrossa para 10 px com o mouse
    em cima ou arrastando, numa faixa de 14 px fácil de acertar."""
    n = "FolioScrollBar.qml"
    t = trocar(t, "ScrollBar {\n    id: bar\n    padding: 2\n", "ScrollBar {\n    id: bar\n    padding: 2\n" + BARRA_PROPS, n)
    t = trocar(t, "    contentItem: Rectangle {\n        implicitWidth: 4\n        implicitHeight: 4\n"
                  "        radius: Math.min(2, theme.radius)\n"
                  "        color: Qt.alpha(theme.foreground, bar.pressed ? 0.5 : 0.28)\n",
               "    contentItem: Item {\n        implicitWidth: 4\n        implicitHeight: 4\n" + BARRA_TRACO, n)
    return t


BARRA_PROPS = """    // Omarchy Tweaks: mais larga com o mouse em cima, para clicar e arrastar.
    readonly property bool gcpLigada: Recursos.estado['barras-largas'] !== false
    readonly property bool gcpLarga: gcpLigada && (bar.hovered || bar.pressed)
    implicitWidth: orientation === Qt.Vertical ? (gcpLigada ? 14 : 8) : implicitContentWidth + leftPadding + rightPadding
    implicitHeight: orientation === Qt.Horizontal ? (gcpLigada ? 14 : 8) : implicitContentHeight + topPadding + bottomPadding
"""

BARRA_TRACO = """        Rectangle {
            anchors.right: bar.orientation === Qt.Vertical ? parent.right : undefined
            anchors.bottom: bar.orientation === Qt.Horizontal ? parent.bottom : undefined
            width: bar.orientation === Qt.Vertical ? (bar.gcpLarga ? 10 : 4) : parent.width
            height: bar.orientation === Qt.Horizontal ? (bar.gcpLarga ? 10 : 4) : parent.height
            radius: bar.gcpLarga ? Math.min(5, Math.max(2, theme.radius)) : Math.min(2, theme.radius)
            color: Qt.alpha(theme.foreground, bar.pressed ? 0.5 : bar.gcpLarga ? 0.4 : 0.28)
            Behavior on width { NumberAnimation { duration: 90 } }
            Behavior on height { NumberAnimation { duration: 90 } }
        }
"""


def patch_lista_base(t):
    return trocar(t, "ScrollBar.vertical: FolioScrollBar { }", "ScrollBar.vertical: GcpScrollBar { }", "FileListView.qml")


def barras(t):
    """Nos arquivos gerados, a barra larga no lugar da do Folio."""
    return t.replace("FolioScrollBar {", "GcpScrollBar {").replace("FileListView {", "GcpFileListView {")


def patch_grade(t):
    n = "FolderGrid.qml"
    t = trocar(t, "delegate: FileTile {", "delegate: GcpFileTile {", n)
    return trocar(t, "        onClicked: (modifiers) => { selecting.click(index, modifiers); grid.forceActiveFocus() }", '''        onClicked: (modifiers) => {
            selecting.click(index, modifiers)
            grid.forceActiveFocus()
            grid.Window.window.gcpUseFileName(path, isDir, modifiers)
        }''', n)


def main():
    os.makedirs(CACHE, exist_ok=True)
    trava = os.path.join(CACHE, ".gerar.lock")
    if os.path.islink(trava):
        os.unlink(trava)
    fd = os.open(trava, os.O_WRONLY | os.O_CREAT | os.O_APPEND | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "a") as lock:
        # Outra janela gerando a mesma interface: espera um pouco, nunca para
        # sempre. Sem a trava, o Files original abre.
        for _ in range(300):
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                time.sleep(0.1)
        else:
            falhar("outra geração da interface em andamento")
        gerar()


def gerar():
    args = sys.argv[1:]
    binario = args[args.index("--binario") + 1] if "--binario" in args else BIN
    st = os.stat(binario)
    pasta = Path(__file__).resolve().parent
    h = hashlib.sha256(f"{st.st_size}:{st.st_mtime_ns}:".encode() + Path(__file__).read_bytes())
    complementos = {nome: (pasta / nome).read_text(encoding="utf-8") for nome in QML_LOCAL}
    for nome, texto in complementos.items():
        h.update(nome.encode() + texto.encode())
    assinatura = pasta / "assinatura"
    if assinatura.is_file():
        h.update(assinatura.read_bytes())
    chave = h.hexdigest()[:16]
    destino = os.path.join(CACHE, chave)
    if os.path.exists(os.path.join(destino, ".falhou")) and "--forcar" not in args:
        falhar(f"versão marcada como falha em {destino}")
    if os.path.exists(os.path.join(destino, ".ok")) and "--forcar" not in args:
        gerar_nomes(destino)
        print(destino)
        return

    textos = extrair(binario)
    fontes = {
        "Main": achar(textos, "ApplicationWindow {", "id: win", "FolderPane {", "Sidebar {"),
        "FolderColumns": achar(textos, "// Columns, as in the macOS Finder", "component Separator"),
        "Sidebar": achar(textos, "// Home's folders, pinned folders"),
        "PathBar": achar(textos, "// The breadcrumb path from the left edge"),
        "FolderPane": achar(textos, "// One folder pane: its path bar"),
        "FileRow": achar(textos, "// One item as a row, for the list and column views"),
        "FileTile": achar(textos, "// One item in the grid: a preview on top"),
        "FolderList": achar(textos, "// The folder as a list, and a tree"),
        "FolderGrid": achar(textos, "// The folder as a grid of tiles with real previews."),
        "FileMenu": achar(textos, "// The right-click menu. On an item:", "id: fileMenu"),
        "ChooserBar": achar(textos, "// What a file chooser's window adds"),
        "Selecting": achar(textos, "// How a view selects"),
        "Band": achar(textos, "// Rubber-band selection"),
        "PlaceMenu": achar(textos, "// The menu of a folder in the sidebar's Home or Pinned section"),
        "ViewButtons": achar(textos, "// The buttons for how a folder is shown, and the ? for the shortcuts"),
        "ScrollBar": achar(textos, "// A thin scroll bar that shows while scrolling"),
        "FileListView": achar(textos, "// A folder's items one per row"),
    }
    faltando = [k for k, v in fontes.items() if not v]
    if faltando:
        falhar("não encontrados no binário: " + ", ".join(faltando))

    painel = localizar(barras(patch_pane(fontes["FolderPane"])))
    # Main, FolderColumns, FolderList, FolderGrid e FolderPane são carregados
    # pelo nome original (a biblioteca troca a URL). Os demais ganham nome
    # próprio (Gcp*) para não disputar com os do qrc.
    arquivos = {
        "Main.qml": localizar(patch_main(fontes["Main"])),
        "FolderColumns.qml": localizar(barras(patch_colunas(fontes["FolderColumns"]))),
        "FolderList.qml": localizar(barras(patch_lista(fontes["FolderList"]))),
        "FolderGrid.qml": localizar(barras(patch_grade(fontes["FolderGrid"]))),
        "FolderPane.qml": painel,
        "GcpFolderPane.qml": painel,
        "GcpSidebar.qml": localizar(patch_sidebar(fontes["Sidebar"])),
        "GcpPathBar.qml": localizar(patch_pathbar(fontes["PathBar"])),
        "GcpFileRow.qml": localizar(patch_row(fontes["FileRow"])),
        "GcpFileTile.qml": localizar(patch_tile(fontes["FileTile"])),
        "GcpFileMenu.qml": localizar(patch_acoes_icones(patch_file_menu(fontes["FileMenu"]))),
        "GcpPlaceMenu.qml": localizar(patch_place_menu(fontes["PlaceMenu"])),
        "GcpChooserBar.qml": localizar(patch_chooser(fontes["ChooserBar"])),
        "GcpSelecting.qml": localizar(patch_selecting(fontes["Selecting"])),
        "GcpBand.qml": localizar(patch_band(fontes["Band"])),
        "GcpViewButtons.qml": localizar(patch_view_buttons(fontes["ViewButtons"])),
        "GcpScrollBar.qml": localizar(patch_barra(fontes["ScrollBar"])),
        "GcpFileListView.qml": localizar(patch_lista_base(fontes["FileListView"])),
        **complementos,
    }
    tmp = destino + ".tmp"
    os.makedirs(tmp, exist_ok=True)
    for nome, texto in arquivos.items():
        with open(os.path.join(tmp, nome), "w", encoding="utf-8") as f:
            f.write(traduzir(texto))
    gerar_nomes(tmp)
    gerar_traducao(tmp)
    open(os.path.join(tmp, ".ok"), "w").close()
    if os.path.exists(destino):
        subprocess.run(["rm", "-rf", destino], check=True)
    os.rename(tmp, destino)
    # Uma janela aberta ainda pode carregar algum QML da sua geração antiga.
    print(destino)


if __name__ == "__main__":
    main()
