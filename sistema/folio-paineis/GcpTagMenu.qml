import QtQuick
import QtQuick.Layouts
import GcpFolio 1.0
import "qrc:/FolioUI"

// Omarchy Tweaks: cores de pastas e arquivos. As sete cores prontas, as cores
// personalizadas do usuário, Nova cor… e Remover cor.
FolioMenu {
    id: menu
    title: "Cor da pasta"
    property var paths: []
    signal failed()
    signal createRequested()

    function apply(id) {
        if (!Tags.assign(paths, id))
            failed()
    }

    Instantiator {
        model: Tags.palette
        delegate: FolioMenuItem {
            id: choice
            required property var modelData
            text: modelData.name
            onTriggered: menu.apply(modelData.id)
            readonly property bool assigned: {
                Tags.revision
                return menu.paths.length > 0 && menu.paths.every(path => Tags.tag(path) === modelData.id)
            }
            contentItem: RowLayout {
                spacing: 10
                Rectangle {
                    width: Math.round(10 * theme.textScale)
                    height: width
                    radius: width / 2
                    color: choice.modelData.color
                }
                FolioText {
                    Layout.fillWidth: true
                    text: choice.text
                    color: theme.foreground
                }
                Glyph {
                    visible: choice.assigned
                    name: "check"
                    size: 13
                    color: theme.accent
                }
            }
        }
        onObjectAdded: (index, object) => menu.insertItem(index, object)
        onObjectRemoved: (index, object) => menu.removeItem(object)
    }
    MenuLine {}
    FolioMenuItem {
        text: "Nova cor personalizada…"
        onTriggered: menu.createRequested()
    }
    FolioMenu {
        id: removeMenu
        title: "Excluir cor personalizada"
        Instantiator {
            model: Tags.customColors
            delegate: FolioMenuItem {
                id: custom
                required property var modelData
                text: modelData.name
                onTriggered: if (!Tags.removeColor(modelData.id)) menu.failed()
                contentItem: RowLayout {
                    spacing: 10
                    Rectangle {
                        width: Math.round(10 * theme.textScale)
                        height: width
                        radius: width / 2
                        color: custom.modelData.color
                    }
                    FolioText {
                        Layout.fillWidth: true
                        text: custom.text
                        color: theme.foreground
                    }
                }
            }
            onObjectAdded: (index, object) => removeMenu.insertItem(index, object)
            onObjectRemoved: (index, object) => removeMenu.removeItem(object)
        }
        FolioMenuItem {
            shown: Tags.customColors.length === 0
            text: "Nenhuma cor personalizada"
            enabled: false
        }
    }
    FolioMenuItem {
        text: "Remover cor"
        enabled: {
            Tags.revision
            return menu.paths.some(path => Tags.tag(path) !== "")
        }
        onTriggered: menu.apply("")
    }
}
