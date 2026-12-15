import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import GcpFolio 1.0
import "qrc:/FolioUI"

// Omarchy Tweaks: cria uma cor personalizada e já a aplica aos itens escolhidos.
FolioDialog {
    id: dialog

    property var paths: []
    // Com editId, edita uma cor existente em vez de criar.
    property string editId: ""
    property bool editCustom: true
    property string chosen: "#4fb3a9"
    readonly property bool valid: (editId && !editCustom) || (/^#[0-9a-fA-F]{6}$/.test(chosen) && nameField.text.trim().length > 0)
    readonly property var swatches: [
        "#e05561", "#f26368", "#f28b82", "#ef9949", "#f6b26b", "#eac552", "#c9d65b", "#8bc34a",
        "#59c68b", "#3fb68b", "#4fb3a9", "#4dd0e1", "#65a9f5", "#5c7cfa", "#7e6bf2", "#b68af5",
        "#d580e8", "#f06292", "#a1887f", "#8d6e63", "#9ba6b4", "#78909c", "#cfd8dc", "#5f6b7a"
    ]

    signal failed()

    title: editId ? "Renomear cor" : "Nova cor personalizada"
    cardWidth: 460
    visible: false
    onScrimClicked: close()
    Keys.onEscapePressed: close()

    function edit(tag) {
        paths = []
        editId = tag.id
        editCustom = !!tag.custom
        chosen = tag.color
        nameField.text = tag.name
        hexField.text = tag.color
        visible = true
        nameField.forceActiveFocus()
        nameField.selectAll()
    }
    function ask(items) {
        paths = items || []
        editId = ""
        editCustom = true
        nameField.text = ""
        hexField.text = chosen
        visible = true
        nameField.forceActiveFocus()
    }
    function close() { visible = false }
    function accept() {
        if (!valid)
            return
        if (editId) {
            if (!Tags.editColor(editId, nameField.text, editCustom ? chosen : ""))
                failed()
            close()
            return
        }
        const id = Tags.addColor(nameField.text, chosen)
        if (!id || (paths.length && !Tags.assign(paths, id)))
            failed()
        close()
    }

    FolioText {
        Layout.fillWidth: true
        text: "Nome"
        color: theme.secondaryForeground
        size: 12
    }
    PlainField {
        id: nameField
        Layout.fillWidth: true
        placeholderText: dialog.editId && !dialog.editCustom ? "Vazio volta ao nome padrão" : "Ex.: Clientes, Urgente, Arquivo morto"
        maximumLength: 40
        onAccepted: dialog.accept()
    }
    FolioText {
        Layout.fillWidth: true
        visible: !dialog.editId || dialog.editCustom
        text: "Cor"
        color: theme.secondaryForeground
        size: 12
    }
    GridLayout {
        Layout.fillWidth: true
        visible: !dialog.editId || dialog.editCustom
        columns: 8
        rowSpacing: 6
        columnSpacing: 6
        Repeater {
            model: dialog.swatches
            AbstractButton {
                id: swatch
                required property string modelData
                Layout.fillWidth: true
                implicitHeight: Math.round(26 * theme.textScale)
                focusPolicy: Qt.TabFocus
                Accessible.name: modelData
                onClicked: {
                    dialog.chosen = modelData
                    hexField.text = modelData
                }
                background: Rectangle {
                    radius: Math.min(5, theme.radius)
                    color: swatch.modelData
                    border.width: dialog.chosen.toLowerCase() === swatch.modelData || swatch.visualFocus ? 2 : 0
                    border.color: theme.brightForeground
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !dialog.editId || dialog.editCustom
        spacing: 10
        Rectangle {
            implicitWidth: Math.round(30 * theme.textScale)
            implicitHeight: implicitWidth
            radius: implicitWidth / 2
            color: /^#[0-9a-fA-F]{6}$/.test(dialog.chosen) ? dialog.chosen : "transparent"
            border.width: 1
            border.color: Qt.alpha(theme.foreground, 0.3)
        }
        PlainField {
            id: hexField
            Layout.fillWidth: true
            placeholderText: "#rrggbb"
            maximumLength: 7
            onTextEdited: dialog.chosen = text.trim()
            onAccepted: dialog.accept()
        }
    }
    actions: [
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Cancel")
            onClicked: dialog.close()
        },
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: dialog.editId ? "Salvar" : dialog.paths.length ? "Criar e aplicar" : "Criar"
            primary: true
            enabled: dialog.valid
            onClicked: dialog.accept()
        }
    ]
}
