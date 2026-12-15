import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import GcpFolio 1.0
import "qrc:/FolioUI"
import "nomes.js" as GcpNomes

// Omarchy Tweaks: abas de pastas no painel, como as de um navegador. Cada aba
// guarda a pasta em que está; clique para trocar, × ou clique do meio para
// fechar, + (ou Ctrl+T) para abrir a pasta atual numa nova aba.
// Ctrl+Tab e Ctrl+Shift+Tab alternam; Ctrl+Shift+W fecha a aba atual.
// Arraste uma aba para o lado para mudar a ordem, ou para fora da faixa
// (para baixo) para abri-la numa janela nova, como num navegador.
Item {
    id: strip
    required property var pane
    implicitHeight: Math.round(34 * theme.textScale)

    // Arrasto em andamento: aba de origem, posição de destino e se vai soltar
    // numa janela nova.
    property int dragFrom: -1
    property int dragTo: -1
    property bool detaching: false
    readonly property real slot: repeater.count ? (repeater.itemAt(0) ? repeater.itemAt(0).width + tabs.spacing : 1) : 1

    function trackDrag(index, dx, dy) {
        dragFrom = index
        detaching = Math.abs(dy) > strip.height * 1.4
        dragTo = detaching ? -1 : Math.max(0, Math.min(repeater.count - 1, Math.round(index + dx / slot)))
    }
    function finishDrag() {
        const from = dragFrom, to = dragTo, out = detaching
        dragFrom = -1; dragTo = -1; detaching = false
        if (from < 0)
            return
        if (out)
            strip.pane.gcpDetachTab(from)
        else if (to >= 0 && to !== from)
            strip.pane.gcpMoveTab(from, to)
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Qt.alpha(theme.foreground, 0.12)
    }

    RowLayout {
        anchors.fill: parent
        spacing: 2

        Flickable {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: tabs.width
            contentHeight: height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick

            Connections {
                target: strip.pane
                function onGcpTabIndexChanged() { Qt.callLater(scroll.revealCurrent) }
                function onGcpTabsChanged() { Qt.callLater(scroll.revealCurrent) }
            }
            function revealCurrent() {
                const tab = repeater.itemAt(strip.pane.gcpTabIndex)
                if (tab)
                    contentX = Math.max(0, Math.min(Math.max(contentX, tab.x + tab.width - width), tab.x))
            }

            Row {
                id: tabs
                height: scroll.height
                spacing: 2
                Repeater {
                    id: repeater
                    model: strip.pane.gcpTabs.length
                    AbstractButton {
                        id: tab
                        required property int index
                        readonly property string path: strip.pane.gcpTabs[index] || ""
                        readonly property bool current: index === strip.pane.gcpTabIndex
                        readonly property string label: GcpNomes.nome(Recursos.estado['nomes-pastas'] !== false, path, path.split("/").pop() || "/")
                        height: tabs.height
                        width: Math.min(Math.round(210 * theme.textScale),
                                        Math.max(Math.round(110 * theme.textScale),
                                                 (scroll.width - 2 * strip.pane.gcpTabs.length) / Math.max(1, strip.pane.gcpTabs.length)))
                        hoverEnabled: true
                        focusPolicy: Qt.NoFocus
                        text: label
                        Accessible.name: "Aba " + label
                        onClicked: strip.pane.gcpSwitchTab(index)

                        readonly property bool dragging: tabDrag.active
                        z: dragging ? 10 : 0
                        opacity: dragging && strip.detaching ? 0.55 : 1
                        transform: Translate {
                            x: tab.dragging ? tabDrag.translation.x : 0
                            y: tab.dragging ? tabDrag.translation.y : 0
                        }
                        DragHandler {
                            id: tabDrag
                            target: null
                            dragThreshold: 8
                            cursorShape: Qt.ClosedHandCursor
                            onTranslationChanged: if (active) strip.trackDrag(tab.index, translation.x, translation.y)
                            onActiveChanged: {
                                if (active) strip.trackDrag(tab.index, 0, 0)
                                else strip.finishDrag()
                            }
                        }
                        // Onde a aba arrastada vai cair.
                        Rectangle {
                            visible: strip.dragFrom >= 0 && strip.dragTo === tab.index && strip.dragFrom !== tab.index
                            width: 3
                            height: parent.height - 6
                            anchors.verticalCenter: parent.verticalCenter
                            x: strip.dragFrom < tab.index ? parent.width - 1 : -2
                            radius: 1.5
                            color: theme.accent
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.MiddleButton
                            onClicked: strip.pane.gcpCloseTab(tab.index)
                        }

                        background: Item {
                            Rectangle {
                                anchors.fill: parent
                                anchors.bottomMargin: -radius
                                radius: Math.min(8, theme.radius + 2)
                                color: tab.current ? Qt.alpha(theme.foreground, 0.10)
                                       : tab.hovered ? Qt.alpha(theme.foreground, 0.06) : "transparent"
                                border.width: tab.current ? 1 : 0
                                border.color: Qt.alpha(theme.foreground, 0.14)
                            }
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 2
                                color: tab.current ? theme.accent : "transparent"
                            }
                        }
                        contentItem: RowLayout {
                            spacing: 6
                            Glyph {
                                Layout.leftMargin: 8
                                name: (Recursos.iconesRev, Recursos.icone(tab.path)) || "folder"
                                size: 14
                                color: tab.current ? theme.accent : theme.secondaryForeground
                            }
                            FolioText {
                                Layout.fillWidth: true
                                text: tab.label
                                elide: Text.ElideRight
                                color: tab.current ? theme.brightForeground : theme.foreground
                                size: 12
                            }
                            AbstractButton {
                                id: closer
                                Layout.rightMargin: 4
                                visible: strip.pane.gcpTabs.length > 1
                                implicitWidth: Math.round(18 * theme.textScale)
                                implicitHeight: implicitWidth
                                hoverEnabled: true
                                focusPolicy: Qt.NoFocus
                                Accessible.name: "Fechar aba"
                                opacity: tab.current || tab.hovered ? 1 : 0.45
                                onClicked: strip.pane.gcpCloseTab(tab.index)
                                background: Rectangle {
                                    radius: width / 2
                                    color: closer.hovered ? Qt.alpha(theme.foreground, 0.16) : "transparent"
                                }
                                contentItem: FolioText {
                                    text: "×"
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    color: theme.foreground
                                    size: 14
                                }
                            }
                        }
                        FolioToolTip {
                            visible: tab.hovered || (tab.dragging && strip.detaching)
                            text: tab.dragging && strip.detaching ? "Solte para abrir em nova janela" : tab.path
                        }
                    }
                }
            }
        }

        AbstractButton {
            id: plus
            Layout.preferredWidth: Math.round(28 * theme.textScale)
            Layout.fillHeight: true
            hoverEnabled: true
            focusPolicy: Qt.NoFocus
            Accessible.name: "Nova aba"
            onClicked: strip.pane.gcpOpenTab(strip.pane.paneBackend.path)
            background: Rectangle {
                radius: Math.min(6, theme.radius)
                color: plus.hovered ? Qt.alpha(theme.foreground, 0.08) : "transparent"
            }
            contentItem: FolioText {
                text: "+"
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: theme.foreground
                size: 16
            }
            FolioToolTip { visible: plus.hovered; text: "Nova aba (Ctrl+T)" }
        }
    }
}
