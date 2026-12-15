import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import GcpFolio 1.0
import "qrc:/FolioUI"
import "nomes.js" as GcpNomes

Rectangle {
    id: results
    required property string tagId
    signal dismissed()
    signal revealed(string path)
    signal opened(string path, bool folder)
    signal failed()
    color: theme.background

    property int refreshCount: 0
    readonly property var tag: tagId ? Tags.palette.find(entry => entry.id === tagId) : null
    readonly property var items: {
        if (!tag)
            return []
        Tags.revision
        refreshCount
        return Tags.entries(tagId)
    }
    function refresh() { ++refreshCount }
    function focusResults() { list.forceActiveFocus() }
    onTagIdChanged: list.currentIndex = 0

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Math.round(18 * theme.textScale)
        spacing: 12

        RowLayout {
            spacing: 10
            Rectangle {
                width: Math.round(12 * theme.textScale)
                height: width
                radius: width / 2
                color: results.tag ? results.tag.color : "transparent"
            }
            FolioText {
                Layout.fillWidth: true
                text: results.tag ? results.tag.name : ""
                size: 19
                color: theme.foreground
            }
            IconButton {
                glyph: "close"
                text: "Fechar filtro (Esc)"
                onClicked: results.dismissed()
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: results.items
            ScrollBar.vertical: FolioScrollBar {}

            function openCurrent() {
                const entry = results.items[currentIndex]
                if (entry)
                    results.opened(entry.path, entry.folder)
            }
            Keys.onReturnPressed: openCurrent()
            Keys.onEnterPressed: openCurrent()

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                width: ListView.view.width
                height: Math.round(49 * theme.textScale)

                Rectangle {
                    anchors.fill: parent
                    anchors.rightMargin: 8
                    radius: Math.min(5, theme.radius)
                    color: row.ListView.isCurrentItem ? Qt.alpha(theme.accent, 0.16)
                         : hover.hovered ? Qt.alpha(theme.foreground, 0.06) : "transparent"
                }
                HoverHandler { id: hover }
                TapHandler {
                    onTapped: {
                        list.currentIndex = row.index
                        results.focusResults()
                    }
                    onDoubleTapped: results.opened(row.modelData.path, row.modelData.folder)
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 15
                    spacing: 10

                    Glyph {
                        name: row.modelData.folder ? "folder" : "file"
                        color: results.tag ? results.tag.color : theme.foreground
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        FolioText {
                            Layout.fillWidth: true
                            text: GcpNomes.nome(Recursos.estado['nomes-pastas'] !== false, row.modelData.path, row.modelData.name)
                            color: theme.foreground
                            elide: Text.ElideMiddle
                        }
                        FolioText {
                            Layout.fillWidth: true
                            text: row.modelData.parent
                            color: theme.secondaryForeground
                            elide: Text.ElideMiddle
                            size: 11
                        }
                    }
                    IconButton {
                        glyph: "close"
                        text: "Remover cor"
                        onClicked: if (!Tags.assign([row.modelData.path], "")) results.failed()
                    }
                    IconButton {
                        glyph: "open"
                        text: "Mostrar na pasta"
                        onClicked: results.revealed(row.modelData.path)
                    }
                }
            }

            FolioText {
                anchors.centerIn: parent
                visible: list.count === 0
                text: "Nenhum arquivo ou pasta com esta cor."
                color: theme.secondaryForeground
            }
        }
    }
}
