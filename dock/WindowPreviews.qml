import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Ui
import qs.Commons as Commons

BorderSurface {
    id: root

    required property var windows
    required property bool vertical
    required property real along
    required property string icon
    property string glyph: ""
    readonly property bool hovered: hover.hovered
    readonly property int cardWidth: Commons.Style.space(156)
    readonly property int cardHeight: Commons.Style.space(114)
    readonly property int limit: Math.max(1, Math.floor((along - padding * 2) / (vertical ? cardHeight : cardWidth)))
    readonly property int slots: Math.min(limit, windows.length)
    signal activated(var entry)
    signal dismissed(var entry)

    width: (vertical ? 1 : slots) * cardWidth + padding * 2
    height: (vertical ? slots : 1) * cardHeight + padding * 2
    padding: Commons.Style.spacing.sm
    radius: Commons.Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Commons.Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Commons.Style.normalBorderWidth)

    HoverHandler {
        id: hover
    }

    GridView {
        id: cards
        x: root.contentLeftInset
        y: root.contentTopInset
        width: root.width - root.contentLeftInset - root.contentRightInset
        height: root.height - root.contentTopInset - root.contentBottomInset
        cellWidth: root.cardWidth
        cellHeight: root.cardHeight
        flow: root.vertical ? GridView.FlowLeftToRight : GridView.FlowTopToBottom
        boundsBehavior: Flickable.StopAtBounds
        model: root.visible ? root.windows : []
        clip: true
        cacheBuffer: 0

        WheelHandler {
            enabled: !root.vertical && root.windows.length > root.slots
            onWheel: event => {
                cards.contentX = Math.max(cards.originX, Math.min(cards.originX + cards.contentWidth - cards.width, cards.contentX - (event.angleDelta.x || event.angleDelta.y)));
                event.accepted = true;
            }
        }

        delegate: Item {
            id: tile
            required property var modelData
            readonly property var toplevel: modelData.toplevel
            readonly property bool highlighted: select.containsMouse || close.containsMouse
            property bool closeArmed: false
            width: cards.cellWidth
            height: cards.cellHeight

            onHighlightedChanged: {
                closeArmed = false;
                if (highlighted)
                    arm.restart();
                else
                    arm.stop();
            }

            Timer {
                id: arm
                interval: 250
                onTriggered: tile.closeArmed = true
            }

            Rectangle {
                id: card
                anchors.fill: parent
                anchors.margins: Commons.Style.space(3)
                color: Commons.Color.background
                radius: Commons.Style.cornerRadius
                border.color: tile.highlighted ? Commons.Color.accent : Commons.Color.muted

                Item {
                    id: imageBox
                    anchors.fill: parent
                    anchors.margins: Commons.Style.space(6)
                    anchors.bottomMargin: caption.height + Commons.Style.space(9)

                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: Commons.Style.space(30)
                        source: root.icon
                    visible: !snapshot.hasContent && !root.glyph
                    }

                Text {
                    anchors.centerIn: parent
                    visible: !snapshot.hasContent && !!root.glyph
                    text: root.glyph
                    textFormat: Text.PlainText
                    font.family: Commons.Style.font.family
                    font.pixelSize: Commons.Style.space(32)
                    color: Commons.Color.accent
                }

                    ScreencopyView {
                        id: snapshot
                        anchors.centerIn: parent
                        readonly property real ratio: sourceSize.height > 0 ? sourceSize.width / sourceSize.height : 1
                        width: Math.min(imageBox.width, imageBox.height * ratio)
                        height: width / ratio
                        constraintSize: Qt.size(Math.ceil(imageBox.width), Math.ceil(imageBox.height))
                        captureSource: root.visible ? tile.toplevel || null : null
                        live: false
                        paintCursor: false
                        visible: hasContent
                    }
                }

                Text {
                    id: caption
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: Commons.Style.space(7)
                    text: tile.toplevel ? tile.toplevel.title : ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Commons.Style.font.bodySmall
                    color: Commons.Color.foreground
                }
            }

            MouseArea {
                id: select
                anchors.fill: card
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.activated(tile.modelData)
            }

            Rectangle {
                anchors.top: card.top
                anchors.right: card.right
                anchors.margins: Commons.Style.space(4)
                width: Commons.Style.space(20)
                height: width
                radius: width / 2
                visible: tile.highlighted
                color: close.containsMouse && tile.closeArmed ? "#b83d3a" : Commons.Color.background
                border.color: Commons.Color.muted

                Text {
                    anchors.centerIn: parent
                    text: "×"
                    textFormat: Text.PlainText
                    font.pixelSize: Commons.Style.font.body
                    color: close.containsMouse && tile.closeArmed ? "#ffffff" : Commons.Color.foreground
                }

                MouseArea {
                    id: close
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: tile.closeArmed ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (tile.closeArmed)
                        root.dismissed(tile.modelData)
                }
            }
        }
    }
}
