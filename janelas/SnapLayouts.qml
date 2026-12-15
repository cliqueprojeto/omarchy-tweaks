import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons as Commons

// Omarchy Tweaks: seletor de layouts de encaixe, como o do Windows 11.
// Aberto pelo botão ⊞ da barra de título das janelas flutuantes (ou Super+T
// numa área flutuante) com `gcp-explorador encaixe-menu`. Cada zona leva a
// janela para aquela parte da tela; ela continua flutuante e o Hyprland anima
// o movimento. Esc ou um clique fora fecha.
Scope {
  id: root

  property string cli: ""
  property bool enabled: true

  property string address: ""
  property string monitorName: ""
  property int pointerX: 0
  property int pointerY: 0
  property bool shown: false

  // Zonas em frações da área útil do monitor: [x, y, largura, altura].
  readonly property var layouts: [
    [[0, 0, 0.5, 1], [0.5, 0, 0.5, 1]],
    [[0, 0, 2 / 3, 1], [2 / 3, 0, 1 / 3, 1]],
    [[0, 0, 1 / 3, 1], [1 / 3, 0, 1 / 3, 1], [2 / 3, 0, 1 / 3, 1]],
    [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]],
    [[0, 0, 0.5, 0.5], [0.5, 0, 0.5, 0.5], [0, 0.5, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]],
    [[0, 0, 0.25, 1], [0.25, 0, 0.5, 1], [0.75, 0, 0.25, 1]]
  ]

  function open(addr, mon, x, y) {
    if (!enabled || !cli || !/^0x[0-9a-fA-F]{1,16}$/.test(addr)) return
    address = addr
    monitorName = mon
    pointerX = x
    pointerY = y
    shown = true
  }
  function close() { shown = false }
  function snap(zone) {
    const f = zone.map(v => (Math.round(v * 10000) / 10000).toString())
    Quickshell.execDetached([cli, "encaixar", address, f[0], f[1], f[2], f[3]])
    close()
  }

  Commons.ShellIpc {
    target: "omarchy-tweaks-encaixe"
    function abrir(address: string, monitor: string, x: int, y: int): void { root.open(address, monitor, x, y) }
    function fechar(): void { root.close() }
  }

  readonly property var targetScreen: {
    const screens = Quickshell.screens
    for (let i = 0; i < screens.length; i++)
      if (screens[i].name === monitorName) return screens[i]
    return screens.length ? screens[0] : null
  }

  LazyLoader {
    active: root.shown && !!root.targetScreen

    PanelWindow {
      id: overlay
      screen: root.targetScreen
      color: "transparent"
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "omarchy-tweaks-layouts"
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

      // Clique fora do cartão fecha.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.close()
      }

      Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.close()
      }

      Rectangle {
        id: card
        readonly property int tileW: Commons.Style.space(84)
        readonly property int tileH: Commons.Style.space(54)
        readonly property int pad: Commons.Style.space(10)
        width: grid.implicitWidth + pad * 2
        height: grid.implicitHeight + pad * 2
        x: Math.max(8, Math.min(overlay.width - width - 8, root.pointerX - width / 2))
        y: Math.max(8, Math.min(overlay.height - height - 8, root.pointerY + 18))
        radius: Commons.Style.cornerRadius
        color: Commons.Color.popups.background
        border.width: Commons.Style.normalBorderWidth
        border.color: Commons.Color.popups.border

        // Abre com um leve crescimento, como o do Windows.
        scale: 0.94
        opacity: 0
        Component.onCompleted: { scale = 1; opacity = 1 }
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 120 } }

        // O cartão consome os cliques (não fecha ao clicar entre as zonas).
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        Grid {
          id: grid
          x: card.pad
          y: card.pad
          columns: 3
          spacing: card.pad

          Repeater {
            model: root.layouts

            Rectangle {
              id: tile
              required property var modelData
              width: card.tileW
              height: card.tileH
              radius: Math.min(6, Commons.Style.cornerRadius)
              color: Qt.alpha(Commons.Color.foreground, 0.04)

              Repeater {
                model: tile.modelData

                Rectangle {
                  id: zone
                  required property var modelData
                  readonly property int gap: 2
                  x: Math.round(modelData[0] * tile.width) + gap
                  y: Math.round(modelData[1] * tile.height) + gap
                  width: Math.round(modelData[2] * tile.width) - gap * 2
                  height: Math.round(modelData[3] * tile.height) - gap * 2
                  radius: 3
                  color: area.containsMouse ? Commons.Color.accent : Qt.alpha(Commons.Color.foreground, 0.16)
                  border.width: 1
                  border.color: area.containsMouse ? Commons.Color.accent : Qt.alpha(Commons.Color.foreground, 0.28)
                  Behavior on color { ColorAnimation { duration: 90 } }

                  MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.snap(zone.modelData)
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
