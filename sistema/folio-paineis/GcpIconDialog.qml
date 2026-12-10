import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import GcpFolio 1.0
import "qrc:/FolioUI"

// Omarchy Tweaks: escolhe um ícone do sistema para pastas (lista, grade, abas e
// barra lateral). Os ícones são os simbólicos dos temas instalados (Adwaita,
// Breeze…), desenhados pelo Glyph do Folio na cor do tema.
FolioDialog {
    id: dialog

    property var paths: []
    property string chosen: ""
    property string group: ""
    property var all: []
    readonly property var groups: {
        const seen = {}
        for (const icon of all) seen[icon.grupo] = (seen[icon.grupo] || 0) + 1
        return Object.keys(seen).filter(g => seen[g] >= 4).sort()
    }
    readonly property var groupNames: ({
        places: "Locais", mimetypes: "Tipos", categories: "Categorias", apps: "Apps", devices: "Dispositivos",
        emblems: "Emblemas", status: "Estado", actions: "Ações", legacy: "Clássicos", ui: "Interface",
        applets: "Miniapps", emotes: "Emoções", preferences: "Preferências"
    })
    // Sugestões que fazem sentido em pastas, mostradas primeiro.
    readonly property var suggested: ["folder", "folder-documents", "folder-download", "folder-music", "folder-pictures",
        "folder-videos", "folder-projects", "folder-templates", "folder-publicshare", "folder-remote", "user-home",
        "user-bookmarks", "starred", "emblem-favorite", "emblem-important", "emblem-documents", "emblem-photos",
        "emblem-music", "emblem-system", "applications-games", "applications-graphics", "applications-science",
        "applications-engineering", "applications-multimedia", "applications-utilities", "applications-office",
        "accessories-text-editor", "drive-harddisk", "network-workgroup", "mail-unread", "x-office-spreadsheet",
        "x-office-presentation", "x-office-document", "camera-photo", "audio-x-generic", "video-x-generic",
        "package-x-generic", "text-x-generic", "web-browser", "preferences-system", "security-high", "weather-clear",
        "emoji-food", "emoji-travel", "emoji-nature", "emoji-activities", "emoji-objects", "emoji-people"]
    readonly property var shown: {
        const query = search.text.trim().toLowerCase()
        let list = all
        if (group)
            list = list.filter(icon => icon.grupo === group)
        if (query)
            return list.filter(icon => icon.nome.toLowerCase().indexOf(query) >= 0).slice(0, 600)
        if (!group) {
            const byName = {}
            for (const icon of all) byName[icon.nome] = icon
            const first = suggested.map(name => byName[name]).filter(icon => !!icon)
            return first.concat(list.filter(icon => suggested.indexOf(icon.nome) < 0)).slice(0, 600)
        }
        return list.slice(0, 600)
    }

    signal failed()

    title: paths.length > 1 ? "Ícone de " + paths.length + " pastas" : "Ícone da pasta"
    cardWidth: 620
    visible: false
    onScrimClicked: close()
    Keys.onEscapePressed: close()

    function ask(items) {
        paths = (items || []).filter(path => path.startsWith("/"))
        if (!all.length)
            all = Recursos.iconesSistema()
        chosen = paths.length === 1 ? Recursos.icone(paths[0]) : ""
        search.text = ""
        group = ""
        visible = true
        search.forceActiveFocus()
    }
    function close() { visible = false }
    function apply(svg) {
        if (!Recursos.definirIcone(paths, svg))
            failed()
        close()
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Rectangle {
            implicitWidth: Math.round(44 * theme.textScale)
            implicitHeight: implicitWidth
            radius: Math.min(8, theme.radius + 2)
            color: Qt.alpha(theme.foreground, 0.06)
            border.width: 1
            border.color: Qt.alpha(theme.foreground, 0.14)
            Glyph {
                anchors.centerIn: parent
                name: dialog.chosen || "folder"
                size: 26
                color: theme.accent
            }
        }
        PlainField {
            id: search
            Layout.fillWidth: true
            placeholderText: "Buscar ícone (ex.: music, work, star, code)"
            onAccepted: if (dialog.shown.length) dialog.chosen = dialog.shown[0].caminho
        }
    }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: [""].concat(dialog.groups)
            AbstractButton {
                id: chip
                required property string modelData
                readonly property bool current: dialog.group === modelData
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                implicitWidth: chipText.implicitWidth + 18
                implicitHeight: chipText.implicitHeight + 8
                onClicked: dialog.group = modelData
                background: Rectangle {
                    radius: height / 2
                    color: chip.current ? Qt.alpha(theme.accent, 0.2) : chip.hovered ? Qt.alpha(theme.foreground, 0.08) : "transparent"
                    border.width: 1
                    border.color: chip.current ? theme.accent : Qt.alpha(theme.foreground, 0.15)
                }
                contentItem: FolioText {
                    id: chipText
                    text: chip.modelData ? (dialog.groupNames[chip.modelData] || chip.modelData) : "Sugeridos"
                    color: chip.current ? theme.accent : theme.foreground
                    size: 12
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
    GridView {
        id: grid
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(300 * theme.textScale)
        clip: true
        cellWidth: Math.floor(width / Math.max(1, Math.floor(width / Math.round(52 * theme.textScale))))
        cellHeight: Math.round(52 * theme.textScale)
        model: dialog.shown
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { }
        delegate: AbstractButton {
            id: cell
            required property var modelData
            width: grid.cellWidth
            height: grid.cellHeight
            hoverEnabled: true
            focusPolicy: Qt.NoFocus
            Accessible.name: modelData.nome
            readonly property bool current: dialog.chosen === modelData.caminho
            onClicked: dialog.chosen = modelData.caminho
            onDoubleClicked: dialog.apply(modelData.caminho)
            background: Rectangle {
                anchors.fill: parent
                anchors.margins: 3
                radius: Math.min(6, theme.radius + 1)
                color: cell.current ? Qt.alpha(theme.accent, 0.22) : cell.hovered ? Qt.alpha(theme.foreground, 0.08) : "transparent"
                border.width: cell.current ? 1 : 0
                border.color: theme.accent
            }
            contentItem: Item {
                Glyph {
                    anchors.centerIn: parent
                    name: cell.modelData.caminho
                    size: 22
                    color: cell.current ? theme.accent : theme.foreground
                }
            }
            FolioToolTip { visible: cell.hovered; text: cell.modelData.nome }
        }
    }
    FolioText {
        Layout.fillWidth: true
        text: dialog.shown.length ? (dialog.chosen ? dialog.chosen.split("/").pop().replace("-symbolic.svg", "") : "Clique num ícone; dois cliques aplicam.")
                                  : "Nenhum ícone encontrado."
        color: theme.secondaryForeground
        size: 12
        elide: Text.ElideMiddle
    }
    actions: [
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: "Ícone padrão"
            onClicked: dialog.apply("")
        },
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Cancel")
            onClicked: dialog.close()
        },
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: "Aplicar"
            primary: true
            enabled: !!dialog.chosen
            onClicked: dialog.apply(dialog.chosen)
        }
    ]
}
