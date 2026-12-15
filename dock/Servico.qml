import QtQuick
import Quickshell
import Quickshell.Io

// Omarchy Tweaks: the snap layouts picker of floating windows, and the dock
// with window counters and previews. The dock only runs
// while one of the plugin's dock switches is on; then the plugin's command
// has set Omarchy's dock aside, and gives it back when both are off.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
    + "/omarchy-tweaks/efetivo.json"
  property var state: ({})
  readonly property bool pluginOn: state["plugin-ativo"] !== false
  readonly property bool counters: pluginOn && state["dock-contadores"] === true
  readonly property bool previews: pluginOn && state["dock-previas"] === true
  readonly property bool active: counters || previews
  // Seletor de layouts de encaixe das janelas flutuantes.
  readonly property bool snapLayouts: pluginOn && state["janelas-livres"] !== false

  FileView {
    path: root.stateFile
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { root.state = JSON.parse(text()) || ({}) } catch (e) { root.state = ({}) }
    }
    onLoadFailed: root.state = ({})
  }

  Loader {
    active: root.snapLayouts
    source: "../janelas/SnapLayouts.qml"
    onLoaded: item.cli = decodeURIComponent(Qt.resolvedUrl("../bin/gcp-explorador").toString().replace(/^file:\/\//, ""))
  }

  Loader {
    active: root.active
    source: "Dock.qml"
    onLoaded: {
      item.cli = decodeURIComponent(Qt.resolvedUrl("../bin/gcp-explorador").toString().replace(/^file:\/\//, ""))
      item.shell = Qt.binding(function() { return root.shell })
      item.counters = Qt.binding(function() { return root.counters })
      item.windowPreviews = Qt.binding(function() { return root.previews })
    }
  }
}
