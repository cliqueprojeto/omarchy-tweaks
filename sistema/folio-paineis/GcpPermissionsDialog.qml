import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import GcpFolio 1.0
import "qrc:/FolioUI"

// Omarchy Tweaks: permissões de leitura, escrita e execução de arquivos e
// pastas, em uma grade Dono / Grupo / Outros. Só itens do próprio usuário
// podem mudar; os demais aparecem para consulta.
FolioDialog {
    id: dialog

    property var paths: []
    property int bits: 0
    property bool mixed: false
    readonly property bool editable: paths.length > 0 && paths.every(path => FilesLocal.canChangeMode(path))
    readonly property string first: paths.length ? paths[0] : ""
    readonly property bool folder: paths.length > 0 && paths.every(path => FilesLocal.isDir(path))
    readonly property var who: [
        { shift: 6, name: "Dono" },
        { shift: 3, name: "Grupo" },
        { shift: 0, name: "Outros" }
    ]
    readonly property var what: [
        { bit: 4, name: "Ler" },
        { bit: 2, name: "Escrever" },
        { bit: 1, name: "Executar" }
    ]

    signal changed(int count)
    // Remover: a pasta decide (lixeira ou, em drive montado, exclusão
    // permanente) e sempre pergunta antes.
    signal removeRequested(var paths)
    readonly property bool noTrash: paths.length > 0 && Recursos.semLixeira(paths)

    title: paths.length === 1 ? "Permissões de “" + first.slice(first.lastIndexOf("/") + 1) + "”"
                              : "Permissões de " + paths.length + " itens"
    cardWidth: 500
    visible: false
    onScrimClicked: close()
    Keys.onEscapePressed: close()

    function ask(items) {
        paths = (items || []).filter(path => path.startsWith("/"))
        if (!paths.length)
            return
        const modes = paths.map(path => FilesLocal.mode(path) & 0o777)
        bits = modes[0]
        mixed = modes.some(m => m !== modes[0])
        visible = true
        applyButton.forceActiveFocus()
    }
    function close() { visible = false }
    function toggle(mask) { bits = bits ^ mask; mixed = false }
    function preset(value) { bits = value; mixed = false }
    function accept() {
        if (editable)
            changed(FilesLocal.setMode(paths, bits))
        close()
    }

    FolioText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: theme.secondaryForeground
        size: 12
        text: {
            const owner = FilesLocal.owner(dialog.first)
            const group = FilesLocal.group(dialog.first)
            const base = paths.length === 1 ? "Dono: " + (owner || "—") + "  ·  Grupo: " + (group || "—") : ""
            if (!dialog.editable)
                return base + (base ? "\n" : "") + "Somente leitura: apenas o dono pode mudar as permissões (links simbólicos ficam de fora)."
            return base + (dialog.mixed ? (base ? "\n" : "") + "Os itens têm permissões diferentes; o valor do primeiro é mostrado." : "")
        }
    }

    TextMetrics { id: gcpLabelMetrics; font.pixelSize: Math.round(14 * theme.textScale); text: "Outros usuários" }
    readonly property real labelWidth: Math.max(Math.round(110 * theme.textScale), Math.ceil(gcpLabelMetrics.advanceWidth) + 16)
    GridLayout {
        Layout.fillWidth: true
        columns: 4
        rowSpacing: 8
        columnSpacing: 12

        // A coluna dos nomes (Dono, Grupo, Outros) tem largura própria, para as
        // caixas de seleção não avançarem sobre o texto.
        Item {
            Layout.preferredWidth: dialog.labelWidth
            Layout.minimumWidth: dialog.labelWidth
            implicitHeight: 1
        }
        Repeater {
            model: dialog.what
            FolioText {
                required property var modelData
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: modelData.name
                color: theme.secondaryForeground
                size: 12
            }
        }

        Repeater {
            model: dialog.who.length * 4
            Item {
                id: cell
                required property int index
                readonly property var person: dialog.who[Math.floor(index / 4)]
                readonly property int column: index % 4
                readonly property int mask: column === 0 ? 0 : dialog.what[column - 1].bit << person.shift
                Layout.fillWidth: column > 0
                Layout.preferredWidth: column === 0 ? dialog.labelWidth : -1
                Layout.minimumWidth: column === 0 ? dialog.labelWidth : implicitWidth
                implicitWidth: column === 0 ? dialog.labelWidth : Math.round(32 * theme.textScale)
                implicitHeight: Math.round(32 * theme.textScale)
                FolioText {
                    visible: cell.column === 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: cell.person.name
                    color: theme.foreground
                    elide: Text.ElideRight
                }
                FolioCheckBox {
                    visible: cell.column > 0
                    anchors.centerIn: parent
                    enabled: dialog.editable
                    checked: cell.column > 0 && (dialog.bits & cell.mask) !== 0
                    onClicked: dialog.toggle(cell.mask)
                    Accessible.name: cell.person.name + ": " + (cell.column > 0 ? dialog.what[cell.column - 1].name : "")
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: dialog.editable
        FolioText { text: "Rápido:"; color: theme.secondaryForeground; size: 12 }
        PlainButton { text: "Privado"; onClicked: dialog.preset(dialog.folder ? 0o700 : 0o600) }
        PlainButton { text: "Leitura para todos"; onClicked: dialog.preset(dialog.folder ? 0o755 : 0o644) }
        PlainButton { text: "Executável"; visible: !dialog.folder; onClicked: dialog.preset(dialog.bits | 0o111) }
        Item { Layout.fillWidth: true }
    }

    FolioText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        color: theme.secondaryForeground
        size: 12
        font.family: "monospace"
        text: {
            let t = ""
            for (const s of [6, 3, 0])
                t += ((dialog.bits >> s) & 4 ? "r" : "-") + ((dialog.bits >> s) & 2 ? "w" : "-") + ((dialog.bits >> s) & 1 ? "x" : "-") + (s ? " " : "")
            return t + "   (" + dialog.bits.toString(8).padStart(3, "0") + ")"
        }
    }

    actions: [
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: dialog.noTrash ? "Excluir…" : "Remover"
            onClicked: { const items = dialog.paths.slice(); dialog.close(); dialog.removeRequested(items) }
        },
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: dialog.editable ? qsTr("Cancel") : "Fechar"
            onClicked: dialog.close()
        },
        PlainButton {
            id: applyButton
            visible: dialog.editable
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: "Aplicar"
            primary: true
            onClicked: dialog.accept()
        }
    ]
}
