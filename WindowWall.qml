import QtQuick
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons as Commons

// Wall de janelas abertas: todos os monitores, todas as áreas de trabalho e as
// minimizadas, com miniatura, × discreto para fechar (arma depois de 250 ms) e
// clique do meio para fechar. Vindo do painel "Janelas abertas"
// (local.window-overview), agora dentro do plugin Omarchy Tweaks.
Item {
  id: root

  property bool opened: false
  property string screenName: ""
  property var strings: null
  property int selectedIndex: -1
  property int revision: 0
  readonly property int count: grid.count

  signal closeRequested()

  function t(key) { return strings ? strings.t(key) : key }

  function workspaceName(window) {
    if (window.workspace && window.workspace.name !== undefined)
      return String(window.workspace.name)
    const ipc = window.lastIpcObject
    return ipc && ipc.workspace ? String(ipc.workspace.name || "") : ""
  }
  function isMinimized(window) { return workspaceName(window) === "special:minimized" }
  function monitorName(window) { return window.monitor && window.monitor.name ? String(window.monitor.name) : "" }

  function isWindowForOverview(window) {
    if (!window || !(window.wayland || window.address))
      return false
    const info = window.lastIpcObject || ({})
    if (info.mapped === false)
      return false
    // Só o que o Hyprland põe numa área de trabalho: janelas auxiliares
    // ocultas (sem área nem monitor) não são janelas de verdade.
    if (!workspaceName(window) || !monitorName(window))
      return false
    // Auxiliar XWayland sem documento (título vazio ou igual ao nome do app).
    const windowClass = String(info.class || info.initialClass || "").toLowerCase()
    const title = String(window.title || info.title || "").trim().toLowerCase()
    return !(info.xwayland === true && windowClass === "desktopeditors"
      && (!title || title.replace(/ /g, "") === windowClass))
  }

  readonly property var windows: {
    revision
    if (!opened)
      return []
    const focusedWs = Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace
      ? String(Hyprland.focusedMonitor.activeWorkspace.name) : ""
    const list = Hyprland.toplevels.values.filter(isWindowForOverview)
    const rank = w => {
      if (isMinimized(w)) return 3
      if (workspaceName(w) === focusedWs) return 0
      if (monitorName(w) === root.screenName) return 1
      return 2
    }
    return list.slice().sort((a, b) => {
      const d = rank(a) - rank(b)
      if (d !== 0) return d
      return workspaceName(a).localeCompare(workspaceName(b), undefined, { numeric: true })
    })
  }

  function addressOf(window) {
    const address = String(window.address || "").replace(/^0x/i, "")
    return /^[0-9a-f]+$/i.test(address) ? "0x" + address : ""
  }
  function shellQuote(value) { return "'" + String(value).replace(/'/g, "'\\''") + "'" }

  function activate(index) {
    const window = windows[index]
    if (!window)
      return
    root.closeRequested()
    const address = addressOf(window)
    if (!address) {
      if (window.wayland) window.wayland.activate()
      return
    }
    if (isMinimized(window)) {
      // Mesmo caminho da dock: traz a janela para a área atual.
      const monitor = Hyprland.focusedMonitor
      const ws = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      if (!(ws >= 1)) return
      const target = 'window = "address:' + address + '"'
      const steps = [
        'hl.dsp.window.set_prop({ prop = "no_anim", value = "1", ' + target + ' })',
        'hl.dsp.window.move({ workspace = "' + ws + '", ' + target + ' })',
        'hl.dsp.focus({ ' + target + ' })',
        'hl.dsp.window.alter_zorder({ mode = "top", ' + target + ' })'
      ]
      const after = 'hl.dsp.window.set_prop({ prop = "no_anim", value = "unset", ' + target + ' })'
      const cmd = steps.map(s => "hyprctl dispatch " + shellQuote(s)).join(" && ")
        + "; sleep 0.4; hyprctl dispatch " + shellQuote(after)
      Quickshell.execDetached(["sh", "-c", cmd])
      return
    }
    Quickshell.execDetached(["hyprctl", "eval",
      'local g = package.loaded["hypr.floating-gestures"]; if g and g.activate then g.activate("address:' + address
      + '") else hl.dispatch(hl.dsp.focus({ window = "address:' + address + '" })) end'])
  }

  function closeWindow(window) {
    if (!window)
      return
    const address = addressOf(window)
    if (address)
      Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.window.close({ window = "address:' + address + '" })'])
    else if (window.wayland)
      window.wayland.close()
    refreshLater.restart()
  }

  function refresh() {
    Hyprland.refreshToplevels()
    revision++
  }

  function move(dx, dy) {
    if (!grid.count)
      return
    selectedIndex = selectedIndex < 0 ? 0
      : Math.max(0, Math.min(grid.count - 1, selectedIndex + dx + dy * grid.columns))
    grid.positionViewAtIndex(selectedIndex, GridView.Contain)
  }

  Timer { id: refreshLater; interval: 350; onTriggered: root.refresh() }

  onOpenedChanged: {
    selectedIndex = -1
    if (opened) refresh()
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!root.opened || !event) return
      const name = String(event.name)
      if (name === "openwindow" || name === "closewindow" || name === "movewindowv2")
        refreshLater.restart()
    }
  }

  implicitHeight: grid.count ? Math.ceil(grid.count / grid.columns) * grid.cellHeight : empty.implicitHeight

  Text {
    id: empty
    visible: !grid.count
    text: root.t("windows.empty")
    textFormat: Text.PlainText
    color: Commons.Color.muted
    font.family: Commons.Style.font.family
    font.pixelSize: Commons.Style.font.body
  }

  GridView {
    id: grid
    anchors.fill: parent
    clip: true
    model: root.windows
    cacheBuffer: 0
    readonly property int columns: Math.max(1, Math.floor(width / Commons.Style.space(185)))
    cellWidth: width / columns
    cellHeight: cellWidth * 0.62 + Commons.Style.space(48)
    boundsBehavior: Flickable.StopAtBounds
    Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }

    delegate: Item {
      id: tile
      required property var modelData
      required property int index
      width: grid.cellWidth
      height: grid.cellHeight
      readonly property var windowInfo: modelData.lastIpcObject || ({})
      readonly property string appId: modelData.wayland ? modelData.wayland.appId : (windowInfo.class || "")
      readonly property bool minimized: root.isMinimized(modelData)
      readonly property bool active: tileArea.containsMouse || closeArea.containsMouse || root.selectedIndex === tile.index
      property bool closeArmed: false

      onActiveChanged: {
        if (active) armTimer.restart()
        else { armTimer.stop(); closeArmed = false }
      }
      Timer { id: armTimer; interval: 250; onTriggered: tile.closeArmed = true }

      Rectangle {
        id: card
        anchors.fill: parent
        anchors.margins: Commons.Style.space(4)
        radius: Commons.Style.cornerRadius
        color: Commons.Color.background
        opacity: tile.minimized && !tile.active ? 0.75 : 1
        border.color: tile.active ? Commons.Color.accent : Commons.Color.muted

        Item {
          id: preview
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: caption.top
          anchors.margins: Commons.Style.space(7)

          IconImage {
            anchors.centerIn: parent
            implicitSize: Commons.Style.space(32)
            source: Quickshell.iconPath(tile.appId.toLowerCase(), "application-x-executable")
            visible: !snapshot.hasContent
          }
          ScreencopyView {
            id: snapshot
            anchors.centerIn: parent
            readonly property real ratio: sourceSize.height > 0 ? sourceSize.width / sourceSize.height : 1
            width: Math.min(preview.width, preview.height * ratio)
            height: width / ratio
            constraintSize: Qt.size(Math.ceil(preview.width), Math.ceil(preview.height))
            captureSource: root.opened ? tile.modelData.wayland : null
            live: false
            paintCursor: false
            visible: hasContent
          }
        }

        Text {
          id: caption
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: place.top
          anchors.leftMargin: Commons.Style.space(8)
          anchors.rightMargin: Commons.Style.space(8)
          text: tile.modelData.title || tile.appId
          textFormat: Text.PlainText
          color: Commons.Color.foreground
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.bodySmall
          elide: Text.ElideRight
        }
        Text {
          id: place
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.margins: Commons.Style.space(8)
          anchors.topMargin: Commons.Style.space(2)
          text: tile.minimized ? root.t("windows.minimized")
            : root.t("windows.location").arg(root.workspaceName(tile.modelData)).arg(root.monitorName(tile.modelData))
          textFormat: Text.PlainText
          color: Commons.Color.muted
          font.family: Commons.Style.font.family
          font.pixelSize: Math.round(Commons.Style.font.bodySmall * 0.9)
          elide: Text.ElideRight
        }
      }

      MouseArea {
        id: tileArea
        anchors.fill: card
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
          if (mouse.button === Qt.MiddleButton) root.closeWindow(tile.modelData)
          else root.activate(tile.index)
        }
      }

      Rectangle {
        id: closeButton
        z: 2
        width: Commons.Style.space(20)
        height: width
        radius: width / 2
        anchors.top: card.top
        anchors.right: card.right
        anchors.margins: Commons.Style.space(5)
        visible: opacity > 0
        opacity: tile.active ? (closeArea.containsMouse ? 1 : 0.55) : 0
        color: closeArea.containsMouse && tile.closeArmed ? Commons.Color.urgent : Commons.Color.background
        border.color: closeArea.containsMouse ? Commons.Color.urgent : Commons.Color.muted
        Behavior on opacity { NumberAnimation { duration: Commons.Style.duration(120); easing.type: Easing.OutCubic } }

        Text {
          anchors.centerIn: parent
          text: "×"
          textFormat: Text.PlainText
          color: closeArea.containsMouse && tile.closeArmed ? Commons.Color.background : Commons.Color.foreground
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.body
          font.bold: true
        }
        MouseArea {
          id: closeArea
          anchors.fill: parent
          anchors.margins: -Commons.Style.space(2)
          hoverEnabled: true
          cursorShape: tile.closeArmed ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: if (tile.closeArmed) root.closeWindow(tile.modelData)
        }
      }
    }
  }
}
