import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "CorMath.js" as M

// Omarchy Tweaks — Estúdio de cores. Bruno Albertini, MIT.
// Seletor (saturação/brilho, matiz, transparência), captura da tela com
// hyprpicker, formatos com cópia, contraste WCAG, paletas que combinam
// (em OKLCH), cores salvas com nome e cores recentes. O histórico fica em
// $XDG_STATE_HOME/omarchy-tweaks/cores.json.
Item {
  id: root

  property var strings: null
  property string stateDir: ""
  // Pede ao painel para fechar enquanto o hyprpicker captura, e reabrir.
  signal pickStarted()
  signal pickFinished()

  function t(key) { return strings ? strings.t(key) : key }

  // Cor atual em HSV + alfa (o seletor trabalha nesse espaço).
  property real hue: 217
  property real sat: 0.76
  property real val: 0.96
  property real alpha: 1
  readonly property var rgb: M.fromHsv(hue, sat, val, alpha)
  readonly property string hexText: M.hex(rgb, true)
  readonly property color qcolor: Qt.rgba(rgb.r / 255, rgb.g / 255, rgb.b / 255, alpha)
  readonly property var formatList: M.formats(rgb)
  readonly property real onWhite: M.contrast(rgb, { r: 255, g: 255, b: 255 })
  readonly property real onBlack: M.contrast(rgb, { r: 0, g: 0, b: 0 })
  property string harmonyKind: "complementar"
  readonly property var palette: M.harmony(rgb, harmonyKind)
  property string flash: ""

  // Histórico: { salvas: [{nome, hex, quando}], paletas: [{nome, cores, quando}], recentes: [hex] }
  property var store: ({ salvas: [], paletas: [], recentes: [] })
  // O que acabou de ser copiado: o ícone de copiar vira ✓ por um instante.
  property string lastCopied: ""
  Timer { id: copiedTimer; interval: 1400; onTriggered: root.lastCopied = "" }
  // "#rrggbbaa" (CSS) para cor do Qt, que leria "#aarrggbb".
  function qt(hex) {
    const c = M.parse(hex)
    return c ? Qt.rgba(c.r / 255, c.g / 255, c.b / 255, c.a) : "transparent"
  }
  function justCopied(text) { return root.lastCopied !== "" && root.lastCopied === String(text) }
  // Paleta sendo renomeada (índice) e o nome novo.
  property int renamingPalette: -1
  property bool storeLoaded: false

  function setColor(c, keepHue) {
    if (!c) return false
    const hsv = M.toHsv(c)
    if (!keepHue && hsv.s > 0.001 && hsv.v > 0.001) hue = hsv.h
    sat = hsv.s
    val = hsv.v
    alpha = c.a === undefined ? 1 : c.a
    return true
  }
  function setHex(text) { return setColor(M.parse(text)) }

  function save() {
    if (!storeLoaded) return
    storeFile.setText(JSON.stringify(store, null, 2) + "\n")
  }
  function remember(hex) {
    const list = (store.recentes || []).filter(h => h !== hex)
    list.unshift(hex)
    store = Object.assign({}, store, { recentes: list.slice(0, 18) })
    save()
  }
  function saveNamed(name) {
    const hex = M.hex(rgb, true)
    const nome = String(name || "").trim().slice(0, 40) || hex
    const list = (store.salvas || []).filter(s => !(s.nome === nome && s.hex === hex))
    list.unshift({ nome: nome, hex: hex, quando: new Date().toISOString() })
    store = Object.assign({}, store, { salvas: list.slice(0, 120) })
    remember(hex)
    showFlash(t("colors.saved").arg(nome))
  }
  function removeSaved(index) {
    const list = (store.salvas || []).slice()
    list.splice(index, 1)
    store = Object.assign({}, store, { salvas: list })
    save()
  }
  function savePalette(name) {
    const cores = root.palette.slice(0, 8)
    const nome = String(name || "").trim().slice(0, 40) || t("colors.harmony." + harmonyKind)
    const list = (store.paletas || []).slice()
    list.unshift({ nome: nome, cores: cores, quando: new Date().toISOString() })
    store = Object.assign({}, store, { paletas: list.slice(0, 60) })
    save()
    showFlash(t("colors.saved").arg(nome))
  }
  function renamePalette(index, name) {
    const nome = String(name || "").trim().slice(0, 40)
    renamingPalette = -1
    if (!nome) return
    const list = (store.paletas || []).slice()
    if (!list[index]) return
    list[index] = Object.assign({}, list[index], { nome: nome })
    store = Object.assign({}, store, { paletas: list })
    save()
  }
  function removePalette(index) {
    const list = (store.paletas || []).slice()
    list.splice(index, 1)
    store = Object.assign({}, store, { paletas: list })
    save()
  }
  function copy(text, label) {
    Quickshell.execDetached(["wl-copy", "--", String(text)])
    lastCopied = String(text)
    copiedTimer.restart()
    remember(M.hex(rgb, true))
    showFlash(t("colors.copied").arg(label || text))
  }
  function showFlash(text) { flash = text; flashTimer.restart() }
  Timer { id: flashTimer; interval: 1800; onTriggered: root.flash = "" }

  FileView {
    id: storeFile
    path: root.stateDir ? root.stateDir + "/cores.json" : ""
    atomicWrites: true
    printErrors: false
    onLoaded: {
      try {
        const data = JSON.parse(text())
        root.store = {
          salvas: Array.isArray(data.salvas) ? data.salvas.filter(s => s && typeof s.hex === "string" && M.parse(s.hex))
            .map(s => ({ nome: String(s.nome || s.hex).slice(0, 40), hex: s.hex, quando: String(s.quando || "") })).slice(0, 120) : [],
          paletas: Array.isArray(data.paletas) ? data.paletas.filter(p => p && Array.isArray(p.cores))
            .map(p => ({ nome: String(p.nome || "").slice(0, 40),
                         cores: p.cores.filter(h => typeof h === "string" && M.parse(h)).slice(0, 8),
                         quando: String(p.quando || "") }))
            .filter(p => p.cores.length > 0).slice(0, 60) : [],
          recentes: Array.isArray(data.recentes) ? data.recentes.filter(h => typeof h === "string" && M.parse(h)).slice(0, 18) : []
        }
      } catch (e) { root.store = { salvas: [], paletas: [], recentes: [] } }
      root.storeLoaded = true
    }
    onLoadFailed: { root.store = { salvas: [], paletas: [], recentes: [] }; root.storeLoaded = true }
  }

  Process {
    id: picker
    command: ["hyprpicker", "-f", "hex"]
    stdout: StdioCollector {
      onStreamFinished: {
        const value = text.trim().split(/\s+/).pop()
        if (root.setHex(value)) root.remember(M.hex(root.rgb, true))
        root.pickFinished()
      }
    }
    onExited: (code) => { if (code !== 0) root.pickFinished() }
  }
  function pickScreen() { pickStarted(); pickDelay.restart() }
  // Espera o painel sumir antes de o hyprpicker congelar a tela.
  Timer { id: pickDelay; interval: 260; onTriggered: picker.running = true }

  implicitHeight: content.implicitHeight

  component Label: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    color: Commons.Color.popups.text
  }
  component Caption: Label {
    font.pixelSize: Style.font.caption
    color: Commons.Color.muted
  }
  // Xadrez atrás de cores transparentes.
  component Checker: Item {
    clip: true
    Grid {
      columns: Math.ceil(parent.width / 6) + 1
      Repeater {
        model: (Math.ceil(parent.parent.width / 6) + 1) * (Math.ceil(parent.parent.height / 6) + 1)
        Rectangle {
          required property int index
          width: 6; height: 6
          readonly property int cols: Math.ceil(parent.parent.width / 6) + 1
          color: ((index % cols) + Math.floor(index / cols)) % 2 ? "#c8c8c8" : "#f4f4f4"
        }
      }
    }
  }
  component Swatch: Rectangle {
    id: sw
    property string hexValue: "#000000"
    property bool selectable: true
    signal picked()
    radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, 6) : 0
    color: root.qt(hexValue)
    border.width: swArea.containsMouse ? 2 : 1
    border.color: swArea.containsMouse ? Commons.Color.accent : Qt.alpha(Commons.Color.foreground, 0.18)
    MouseArea {
      id: swArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: mouse => {
        if (mouse.button === Qt.RightButton) root.copy(sw.hexValue)
        else { root.setHex(sw.hexValue); sw.picked() }
      }
    }
    PanelToolTip { visible: swArea.containsMouse; text: sw.hexValue + " · " + root.t("colors.swatch.tip") }
  }

  Column {
    id: content
    width: root.width
    spacing: Style.space(12)

    // Cabeçalho: amostra grande, código editável e ações.
    Row {
      width: parent.width
      spacing: Style.space(12)
      Item {
        width: Style.space(76); height: width
        Checker { anchors.fill: parent }
        Rectangle {
          anchors.fill: parent
          color: root.qcolor
          radius: 0
          border.width: 1
          border.color: Qt.alpha(Commons.Color.foreground, 0.2)
        }
      }
      Column {
        width: parent.width - Style.space(88)
        spacing: Style.space(8)
        Row {
          width: parent.width
          spacing: Style.space(8)
          TextField {
            id: hexField
            width: parent.width - pickButton.width - parent.spacing
            text: root.hexText
            placeholderText: "#3b82f6 · rgb(…) · hsl(…)"
            onAccepted: { if (!root.setHex(text)) text = root.hexText }
            onActiveFocusChanged: if (!activeFocus) text = Qt.binding(() => root.hexText)
          }
          Button {
            id: pickButton
            iconText: "󰈊"
            text: root.t("colors.pick")
            tooltipText: root.t("colors.pick.tip")
            bordered: true
            onClicked: root.pickScreen()
          }
        }
        Row {
          width: parent.width
          spacing: Style.space(8)
          TextField {
            id: nameField
            width: parent.width - saveButton.width - parent.spacing
            placeholderText: root.t("colors.name.placeholder")
            maximumLength: 40
            onAccepted: { root.saveNamed(text); text = "" }
          }
          Button {
            id: saveButton
            iconText: "󰆓"
            text: root.t("colors.save")
            bordered: true
            onClicked: { root.saveNamed(nameField.text); nameField.text = "" }
          }
        }
      }
    }

    // Seletor: saturação × brilho, matiz e transparência.
    Rectangle {
      id: svBox
      width: parent.width
      height: Style.space(150)
      radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, 8) : 0
      clip: true
      color: Qt.hsva(root.hue / 360, 1, 1, 1)
      Rectangle {
        anchors.fill: parent
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: "#ffffffff" }
          GradientStop { position: 1; color: "#00ffffff" }
        }
      }
      Rectangle {
        anchors.fill: parent
        gradient: Gradient {
          GradientStop { position: 0; color: "#00000000" }
          GradientStop { position: 1; color: "#ff000000" }
        }
      }
      Rectangle {
        width: Style.space(16); height: width; radius: width / 2
        x: root.sat * svBox.width - width / 2
        y: (1 - root.val) * svBox.height - height / 2
        color: Qt.rgba(root.rgb.r / 255, root.rgb.g / 255, root.rgb.b / 255, 1)
        border.width: 2
        border.color: "white"
        Rectangle { anchors.fill: parent; anchors.margins: -1; radius: width / 2; color: "transparent"; border.color: "#66000000" }
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.CrossCursor
        function apply(mouse) {
          root.sat = Math.max(0, Math.min(1, mouse.x / width))
          root.val = Math.max(0, Math.min(1, 1 - mouse.y / height))
        }
        onPressed: mouse => apply(mouse)
        onPositionChanged: mouse => { if (pressed) apply(mouse) }
        onReleased: root.remember(root.hexText)
      }
    }

    component Track: Item {
      id: track
      property real value: 0
      signal moved(real value)
      signal done()
      width: content.width
      height: Style.space(16)
      default property alias fill: bed.data
      Rectangle {
        id: bed
        anchors.fill: parent
        radius: height / 2
        clip: true
        border.width: 1
        border.color: Qt.alpha(Commons.Color.foreground, 0.15)
      }
      Rectangle {
        width: Style.space(8); height: parent.height + Style.space(6)
        anchors.verticalCenter: parent.verticalCenter
        x: track.value * (track.width - width)
        radius: width / 2
        color: "white"
        border.width: 1
        border.color: "#66000000"
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        function apply(mouse) { track.moved(Math.max(0, Math.min(1, mouse.x / width))) }
        onPressed: mouse => apply(mouse)
        onPositionChanged: mouse => { if (pressed) apply(mouse) }
        onReleased: track.done()
        onWheel: wheel => track.moved(Math.max(0, Math.min(1, track.value + (wheel.angleDelta.y > 0 ? 0.01 : -0.01))))
      }
    }

    Track {
      value: root.hue / 360
      onMoved: v => root.hue = v * 360
      onDone: root.remember(root.hexText)
      Rectangle {
        anchors.fill: parent
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.000; color: "#ff0000" }
          GradientStop { position: 0.167; color: "#ffff00" }
          GradientStop { position: 0.333; color: "#00ff00" }
          GradientStop { position: 0.500; color: "#00ffff" }
          GradientStop { position: 0.667; color: "#0000ff" }
          GradientStop { position: 0.833; color: "#ff00ff" }
          GradientStop { position: 1.000; color: "#ff0000" }
        }
      }
    }
    Track {
      value: root.alpha
      onMoved: v => root.alpha = Math.round(v * 100) / 100
      onDone: root.remember(root.hexText)
      Checker { anchors.fill: parent }
      Rectangle {
        anchors.fill: parent
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: Qt.rgba(root.rgb.r / 255, root.rgb.g / 255, root.rgb.b / 255, 0) }
          GradientStop { position: 1; color: Qt.rgba(root.rgb.r / 255, root.rgb.g / 255, root.rgb.b / 255, 1) }
        }
      }
    }

    // Contraste do texto sobre a cor (WCAG).
    Row {
      spacing: Style.space(8)
      Repeater {
        model: [
          { fg: "#ffffff", ratio: root.onWhite, key: "colors.contrast.white" },
          { fg: "#000000", ratio: root.onBlack, key: "colors.contrast.black" }
        ]
        Rectangle {
          required property var modelData
          width: contrastText.implicitWidth + Style.space(20)
          height: contrastText.implicitHeight + Style.space(10)
          radius: height / 2
          color: root.qcolor
          border.width: 1
          border.color: Qt.alpha(Commons.Color.foreground, 0.2)
          Text {
            id: contrastText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
            color: parent.modelData.fg
            text: "Aa  " + root.t(parent.modelData.key) + "  " + Commons.I18n.formatNumber(parent.modelData.ratio, 1)
              + ":1  " + M.grade(parent.modelData.ratio)
          }
        }
      }
    }

    PanelSectionHeader { text: "󰗊  " + root.t("colors.formats") }
    Grid {
      id: formatsGrid
      width: parent.width
      columns: 2
      columnSpacing: Style.space(8)
      rowSpacing: Style.space(6)
      Repeater {
        model: root.formatList
        Rectangle {
          required property var modelData
          width: (formatsGrid.width - formatsGrid.columnSpacing) / 2
          height: Style.space(34)
          radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, 6) : 0
          color: fmtArea.containsMouse ? Qt.alpha(Commons.Color.accent, 0.12) : Qt.alpha(Commons.Color.foreground, 0.05)
          border.width: 1
          border.color: fmtArea.containsMouse ? Qt.alpha(Commons.Color.accent, 0.5) : Qt.alpha(Commons.Color.foreground, 0.1)
          Caption {
            id: fmtKey
            anchors.left: parent.left
            anchors.leftMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(46)
            text: parent.modelData.key
            font.bold: true
          }
          Label {
            anchors.left: fmtKey.right
            anchors.right: copyGlyph.left
            anchors.rightMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            text: parent.modelData.value
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
          Label {
            id: copyGlyph
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            readonly property bool done: root.justCopied(parent.modelData.value)
            text: done ? "󰄬" : "󰆏"
            color: done || fmtArea.containsMouse ? Commons.Color.accent : Commons.Color.muted
            font.bold: done
          }
          MouseArea {
            id: fmtArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.copy(parent.modelData.value, parent.modelData.key)
          }
        }
      }
    }

    PanelSectionHeader { text: "󰸌  " + root.t("colors.palettes") }
    Flow {
      width: parent.width
      spacing: Style.space(6)
      Repeater {
        model: ["complementar", "analogas", "triade", "tetrade", "dividida", "monocromatica", "tons", "interface"]
        Rectangle {
          required property string modelData
          readonly property bool current: root.harmonyKind === modelData
          width: chipText.implicitWidth + Style.space(18)
          height: chipText.implicitHeight + Style.space(10)
          radius: height / 2
          color: current ? Qt.alpha(Commons.Color.accent, 0.2) : (chipArea.containsMouse ? Qt.alpha(Commons.Color.foreground, 0.08) : "transparent")
          border.width: 1
          border.color: current ? Commons.Color.accent : Qt.alpha(Commons.Color.foreground, 0.15)
          Caption {
            id: chipText
            anchors.centerIn: parent
            text: root.t("colors.harmony." + parent.modelData)
            color: parent.current ? Commons.Color.accent : Commons.Color.popups.text
          }
          MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.harmonyKind = parent.modelData }
        }
      }
    }
    Row {
      id: paletteRow
      width: parent.width
      spacing: Style.space(6)
      Repeater {
        model: root.palette
        Column {
          required property string modelData
          width: (paletteRow.width - paletteRow.spacing * 4) / 5
          spacing: Style.space(4)
          Swatch { width: parent.width; height: Style.space(46); hexValue: parent.modelData }
          Caption {
            readonly property string hexValue: parent.modelData
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.justCopied(hexValue) ? "󰄬 " + hexValue : hexValue
            color: root.justCopied(hexValue) ? Commons.Color.accent : Commons.Color.muted
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.copy(parent.hexValue) }
          }
        }
      }
    }
    Row {
      spacing: Style.space(8)
      Button {
        iconText: root.justCopied(root.palette.join(", ")) ? "󰄬" : "󰆏"
        text: root.justCopied(root.palette.join(", ")) ? root.t("colors.copiedShort") : root.t("colors.palette.copy")
        bordered: true
        onClicked: root.copy(root.palette.join(", "), root.t("colors.palette"))
      }
    }
    Row {
      width: parent.width
      spacing: Style.space(8)
      TextField {
        id: paletteName
        width: parent.width - savePaletteButton.width - parent.spacing
        placeholderText: root.t("colors.palette.name.placeholder")
        maximumLength: 40
        onAccepted: { root.savePalette(text); text = "" }
      }
      Button {
        id: savePaletteButton
        iconText: "󰆓"
        text: root.t("colors.palette.save")
        bordered: true
        onClicked: { root.savePalette(paletteName.text); paletteName.text = "" }
      }
    }

    PanelSectionHeader {
      visible: (root.store.paletas || []).length > 0
      text: "󰏘  " + root.t("colors.savedPalettes") + "  " + Commons.I18n.formatNumber((root.store.paletas || []).length)
    }
    Column {
      width: parent.width
      spacing: Style.space(6)
      visible: (root.store.paletas || []).length > 0
      Repeater {
        model: root.store.paletas || []
        Rectangle {
          id: palRow
          required property var modelData
          required property int index
          readonly property bool renaming: root.renamingPalette === index
          readonly property string joined: modelData.cores.join(", ")
          width: parent.width
          height: Style.space(40)
          radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, 6) : 0
          color: Qt.alpha(Commons.Color.foreground, 0.05)
          border.width: 1
          border.color: Qt.alpha(Commons.Color.foreground, 0.1)

          Item {
            id: palName
            anchors.left: parent.left
            anchors.leftMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(Style.space(170), parent.width * 0.34)
            height: parent.height - Style.space(8)
            Label {
              visible: !palRow.renaming
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width
              text: palRow.modelData.nome
              font.pixelSize: Style.font.caption
              font.bold: true
              elide: Text.ElideRight
              MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onDoubleClicked: root.renamingPalette = palRow.index }
            }
            TextField {
              visible: palRow.renaming
              anchors.fill: parent
              text: palRow.modelData.nome
              maximumLength: 40
              onVisibleChanged: if (visible) { forceActiveFocus(); selectAll() }
              onAccepted: root.renamePalette(palRow.index, text)
              onActiveFocusChanged: if (!activeFocus && palRow.renaming) root.renamePalette(palRow.index, text)
              Keys.onEscapePressed: root.renamingPalette = -1
            }
          }
          Row {
            id: palSwatches
            anchors.left: palName.right
            anchors.leftMargin: Style.space(10)
            anchors.right: palActions.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(3)
            Repeater {
              model: palRow.modelData.cores
              Swatch {
                required property string modelData
                width: Math.max(Style.space(14), (palSwatches.width - palSwatches.spacing * (palRow.modelData.cores.length - 1)) / palRow.modelData.cores.length)
                height: Style.space(24)
                hexValue: modelData
              }
            }
          }
          Row {
            id: palActions
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(10)
            Label {
              text: "󰏫"
              color: renArea.containsMouse ? Commons.Color.accent : Commons.Color.muted
              MouseArea { id: renArea; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.renamingPalette = palRow.index }
              PanelToolTip { visible: renArea.containsMouse; text: root.t("colors.palette.rename") }
            }
            Label {
              readonly property bool done: root.justCopied(palRow.joined)
              text: done ? "󰄬" : "󰆏"
              font.bold: done
              color: done || cpArea.containsMouse ? Commons.Color.accent : Commons.Color.muted
              MouseArea { id: cpArea; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.copy(palRow.joined, palRow.modelData.nome) }
            }
            Label {
              text: "󰅖"
              color: palDel.containsMouse ? Commons.Color.urgent : Commons.Color.muted
              MouseArea { id: palDel; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.removePalette(palRow.index) }
            }
          }
        }
      }
    }

    PanelSectionHeader {
      text: "󰆓  " + root.t("colors.savedList") + ((root.store.salvas || []).length ? "  " + Commons.I18n.formatNumber(root.store.salvas.length) : "")
    }
    Caption {
      visible: !(root.store.salvas || []).length
      width: parent.width
      wrapMode: Text.WordWrap
      text: root.t("colors.savedEmpty")
    }
    Flow {
      width: parent.width
      spacing: Style.space(6)
      Repeater {
        model: root.store.salvas || []
        Rectangle {
          id: savedChip
          required property var modelData
          required property int index
          width: Math.min(content.width, savedRow.implicitWidth + Style.space(14))
          height: Style.space(32)
          radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, 6) : 0
          color: savedArea.containsMouse ? Qt.alpha(Commons.Color.accent, 0.12) : Qt.alpha(Commons.Color.foreground, 0.05)
          border.width: 1
          border.color: savedArea.containsMouse ? Qt.alpha(Commons.Color.accent, 0.5) : Qt.alpha(Commons.Color.foreground, 0.1)
          MouseArea {
            id: savedArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => {
              if (mouse.button === Qt.RightButton) root.copy(savedChip.modelData.hex, savedChip.modelData.nome)
              else root.setHex(savedChip.modelData.hex)
            }
          }
          Row {
            id: savedRow
            anchors.left: parent.left
            anchors.leftMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(8)
            Rectangle {
              width: Style.space(20); height: width
              anchors.verticalCenter: parent.verticalCenter
              radius: 4
              color: root.qt(savedChip.modelData.hex)
              border.width: 1
              border.color: Qt.alpha(Commons.Color.foreground, 0.2)
            }
            Label {
              anchors.verticalCenter: parent.verticalCenter
              text: savedChip.modelData.nome
              font.pixelSize: Style.font.caption
              width: Math.min(implicitWidth, Style.space(150))
              elide: Text.ElideRight
            }
            Caption {
              anchors.verticalCenter: parent.verticalCenter
              text: root.justCopied(savedChip.modelData.hex) ? "󰄬 " + savedChip.modelData.hex : savedChip.modelData.hex
              color: root.justCopied(savedChip.modelData.hex) ? Commons.Color.accent : Commons.Color.muted
            }
            Label {
              anchors.verticalCenter: parent.verticalCenter
              text: "󰅖"
              color: delArea.containsMouse ? Commons.Color.urgent : Commons.Color.muted
              MouseArea {
                id: delArea
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.removeSaved(savedChip.index)
              }
            }
          }
          PanelToolTip { visible: savedArea.containsMouse && !delArea.containsMouse; text: root.t("colors.saved.tip") }
        }
      }
    }

    PanelSectionHeader { text: "󰋚  " + root.t("colors.recent"); visible: (root.store.recentes || []).length > 0 }
    Flow {
      width: parent.width
      spacing: Style.space(6)
      visible: (root.store.recentes || []).length > 0
      Repeater {
        model: root.store.recentes || []
        Swatch { required property string modelData; width: Style.space(28); height: width; hexValue: modelData }
      }
    }

    Caption {
      width: parent.width
      height: implicitHeight
      text: root.flash || root.t("colors.hint")
      color: root.flash ? Commons.Color.accent : Commons.Color.muted
      wrapMode: Text.WordWrap
    }
  }
}
