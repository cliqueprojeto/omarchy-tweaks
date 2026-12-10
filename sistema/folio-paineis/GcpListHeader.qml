import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import GcpFolio 1.0
import "qrc:/FolioUI"

RowLayout {
    id: header
    required property var settings
    required property var listing
    spacing: 0
    implicitHeight: Math.round(32 * theme.textScale)

    readonly property var options: [
        { key: "size", title: "Tamanho", width: 105 },
        { key: "type", title: "Tipo", width: 95 },
        { key: "created", title: "Criação", width: 150 },
        { key: "modified", title: "Modificação", width: 150 },
        { key: "perm", title: "Permissões", width: 105 },
        { key: "owner", title: "Dono", width: 95 }
    ]
    // A ordem das colunas é a ordem gravada em visibleColumns (global, em
    // folio.conf [GcpList]): mover uma coluna reordena a lista.
    readonly property var available: options.filter(c => (c.key !== "perm" && c.key !== "owner")
                                                       || Recursos.estado["permissoes"] !== false)
    readonly property var columns: settings.visibleColumns.split(",").filter(Boolean)
        .map(key => available.find(c => c.key === key)).filter(Boolean)
    readonly property var savedWidths: JSON.parse(settings.widths)
    readonly property int menuWidth: Math.round(108 * theme.textScale)
    readonly property real metaSpace: Math.max(0, width - Math.max(Math.round(190 * theme.textScale), width * 0.28) - 14)
    readonly property real desiredSpace: columns.reduce((sum, col) => sum + preferred(col), 0)

    function preferred(col) {
        return (savedWidths[col.key] || col.width) * theme.textScale
    }
    function columnWidth(col) {
        return Math.floor(preferred(col) * Math.min(1, metaSpace / Math.max(1, desiredSpace)))
    }
    function toggle(key) {
        const keys = settings.visibleColumns.split(",").filter(Boolean)
        settings.visibleColumns = (keys.includes(key) ? keys.filter(k => k !== key) : keys.concat(key)).join(",")
    }
    function move(key, step) {
        const keys = settings.visibleColumns.split(",").filter(Boolean)
        const from = keys.indexOf(key)
        const to = from + step
        if (from < 0 || to < 0 || to >= keys.length)
            return
        keys.splice(to, 0, keys.splice(from, 1)[0])
        settings.visibleColumns = keys.join(",")
    }
    property string menuKey: ""

    component Heading: AbstractButton {
        id: button
        required property string key
        required property string caption
        hoverEnabled: true
        text: caption
        onClicked: header.listing.gcpSort(key)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            enabled: button.key !== "name"
            onClicked: mouse => {
                header.menuKey = button.key
                headingMenu.popup(button, mouse.x, mouse.y)
            }
        }
        background: Rectangle {
            color: Qt.alpha(theme.foreground, button.hovered || button.activeFocus ? 0.12 : 0.05)
        }
        contentItem: FolioText {
            leftPadding: 6
            rightPadding: 6
            text: button.caption + (header.listing.gcpKey === button.key
                ? (header.listing.gcpDescending ? " ↓" : " ↑") : "")
            elide: Text.ElideRight
            color: theme.foreground
            size: 12
            verticalAlignment: Text.AlignVCenter
        }
    }

    FolioMenu {
        id: headingMenu
        readonly property int at: header.columns.findIndex(c => c.key === header.menuKey)
        FolioMenuItem {
            text: "Mover para a esquerda"
            enabled: headingMenu.at > 0
            onTriggered: header.move(header.menuKey, -1)
        }
        FolioMenuItem {
            text: "Mover para a direita"
            enabled: headingMenu.at >= 0 && headingMenu.at < header.columns.length - 1
            onTriggered: header.move(header.menuKey, 1)
        }
        MenuLine {}
        FolioMenuItem {
            text: "Ocultar coluna"
            onTriggered: header.toggle(header.menuKey)
        }
        FolioMenuItem {
            text: "Largura padrão"
            onTriggered: {
                const widths = Object.assign({}, header.savedWidths)
                delete widths[header.menuKey]
                header.settings.widths = JSON.stringify(widths)
            }
        }
    }

    Heading {
        key: "name"
        caption: "Nome"
        Layout.fillWidth: true
        Layout.fillHeight: true
    }
    PlainButton {
        id: columnButton
        text: "Colunas"
        Layout.preferredWidth: header.menuWidth
        Layout.fillHeight: true
        onClicked: columnsMenu.popup(columnButton, 0, height)
        FolioMenu {
            id: columnsMenu
            Instantiator {
                model: header.available
                delegate: FolioMenuItem {
                    required property var modelData
                    text: (header.columns.includes(modelData) ? "✓  " : "     ") + modelData.title
                    onTriggered: header.toggle(modelData.key)
                }
                onObjectAdded: (index, object) => columnsMenu.insertItem(index, object)
                onObjectRemoved: (index, object) => columnsMenu.removeItem(object)
            }
            MenuLine {}
            FolioMenuItem {
                text: "Clique direito num título para mover a coluna"
                enabled: false
            }
            FolioMenuItem {
                text: "Usar ordenação da pasta"
                onTriggered: header.listing.gcpKey = ""
            }
        }
    }
    Repeater {
        model: header.columns
        Heading {
            id: heading
            required property var modelData
            key: modelData.key
            caption: modelData.title
            Layout.preferredWidth: header.columnWidth(modelData)
            Layout.fillHeight: true

            MouseArea {
                width: 8
                height: parent.height
                anchors.right: parent.right
                cursorShape: Qt.SplitHCursor
                preventStealing: true
                property real startX
                property real startWidth
                onPressed: mouse => {
                    startX = mapToItem(header, mouse.x, 0).x
                    startWidth = header.preferred(heading.modelData)
                }
                onPositionChanged: mouse => {
                    if (!pressed)
                        return
                    const dx = mapToItem(header, mouse.x, 0).x - startX
                    const widths = Object.assign({}, header.savedWidths)
                    widths[heading.key] = Math.round(Math.max(54, Math.min(600, (startWidth + dx) / theme.textScale)))
                    header.settings.widths = JSON.stringify(widths)
                }
                onDoubleClicked: {
                    const widths = Object.assign({}, header.savedWidths)
                    delete widths[heading.key]
                    header.settings.widths = JSON.stringify(widths)
                }
                Rectangle {
                    anchors.right: parent.right
                    width: 1
                    height: parent.height
                    color: Qt.alpha(theme.foreground, 0.16)
                }
            }
        }
    }
    Item { Layout.preferredWidth: 14 }
}
