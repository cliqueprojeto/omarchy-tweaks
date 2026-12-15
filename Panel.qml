import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "cores"
import "compartilhado.js" as Shared

// Omarchy Tweaks (albertini.omarchy-tweaks) — Bruno Albertini.
// Um ícone na barra e um painel no estilo do sistema: cada ajuste do Files
// (Folio) e das janelas com ícone, descrição e chave para ligar ou desligar,
// e a aba Janelas abertas com o Wall de janelas.
// O estado é aplicado por bin/gcp-explorador (Folio ao vivo, Hyprland, GTK,
// barra). Desabilitar ou remover o plugin desliga todos os recursos.
Panel {
  id: root

  moduleName: "albertini.omarchy-tweaks"
  ipcTarget: "albertini.omarchy-tweaks"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property string tab: "recursos"
  property int cursor: -1
  property var pending: ({})
  property string mapText: ""
  property bool busy: false
  // Linhas por posição no catálogo, para o cursor do teclado rolar até elas.
  property var rowItems: ({})

  readonly property string pluginDir: decodeURIComponent(Qt.resolvedUrl(".").toString().replace(/^file:\/\//, ""))
  readonly property string cli: pluginDir + "bin/gcp-explorador"
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
    + "/omarchy-tweaks"

  function parse(text, fallback) {
    try { return text ? JSON.parse(text) : fallback } catch (e) { return fallback }
  }
  readonly property var catalog: parse(catalogFile.text, ({ secoes: [], recursos: [] }))
  readonly property var prefs: parse(prefsFile.text, ({}))
  readonly property var effective: parse(effectiveFile.text, ({}))
  readonly property bool pluginActive: effective["plugin-ativo"] !== false
  readonly property var features: catalog.recursos || []
  readonly property bool wallOn: enabledOf("wall-janelas") && pluginActive
  readonly property bool colorsOn: enabledOf("estudio-cores") && pluginActive
  // Aba aberta por último, guardada entre aberturas e reinícios.
  readonly property string savedTab: {
    const a = parse(panelFile.text, ({})).aba
    return a === "janelas" || a === "cores" ? a : "recursos"
  }
  property bool reopenAfterPick: false

  function featureById(id) { return features.find(f => f.id === id) || null }
  function enabledOf(id) {
    if (pending[id] !== undefined) return pending[id]
    if (typeof prefs[id] === "boolean") return prefs[id]
    const f = featureById(id)
    return f ? f.padrao !== false : false
  }
  function available(feature) {
    return pluginActive && (!feature.depende || enabledOf(feature.depende))
  }
  function toggleFeature(id) {
    const value = !enabledOf(id)
    const next = Object.assign({}, pending)
    next[id] = value
    pending = next
    Quickshell.execDetached([cli, "definir", id, value ? "on" : "off"])
  }
  onPrefsChanged: {
    const next = {}
    for (const id in pending)
      if (prefs[id] !== pending[id]) next[id] = pending[id]
    pending = next
  }

  function moveCursor(dy) {
    if (!features.length) return
    cursor = cursor < 0 ? 0 : Math.max(0, Math.min(features.length - 1, cursor + dy))
    const row = rowItems[cursor]
    if (row) list.reveal(row)
  }
  function switchTab(next) {
    cursor = -1
    if (tab === next) return
    tab = next
    if (next !== savedTab) Quickshell.execDetached([cli, "aba", next])
  }
  onSavedTabChanged: if (!opened) tab = savedTab
  function tabOrder() { return ["recursos"].concat(wallOn ? ["janelas"] : []).concat(colorsOn ? ["cores"] : []) }
  function stepTab(dx) {
    const order = tabOrder()
    const i = Math.max(0, order.indexOf(tab))
    switchTab(order[Math.max(0, Math.min(order.length - 1, i + (dx > 0 ? 1 : -1)))])
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property var panelStrings: strings
  Commons.WatchedFile { id: catalogFile; path: root.pluginDir + "catalogo.json" }
  Commons.WatchedFile { id: prefsFile; path: root.stateDir + "/preferencias.json" }
  Commons.WatchedFile { id: effectiveFile; path: root.stateDir + "/efetivo.json" }
  Commons.WatchedFile { id: panelFile; path: root.stateDir + "/painel.json" }
  Commons.WatchedFile { id: installFile; path: root.stateDir + "/instalacao.json" }
  // Integrações do sistema (Hyprland, Files, atalhos) só com a confirmação
  // do usuário: até lá, o painel mostra o pedido.
  readonly property bool needsConsent: parse(installFile.text, ({})).instalado === false
  // Atualizações: o comando grava a versão nova encontrada (verificação
  // diária ou no botão) e o andamento da atualização.
  Commons.WatchedFile { id: updateFile; path: root.stateDir + "/atualizacao.json" }
  readonly property var update: parse(updateFile.text, ({}))
  readonly property bool updateAvailable: !!update.nova && update.nova !== update.atual && update.estado !== "atualizado"
  property bool updating: false
  property string updateMessage: ""
  Process {
    id: updater
    command: [root.cli, "atualizar"]
    stdout: StdioCollector { onStreamFinished: { root.updateMessage = text.trim().split("\n").pop(); root.mapText = root.updateMessage } }
    onExited: (code) => {
      root.updating = false
      if (code !== 0 && !root.updateMessage) root.updateMessage = strings.t("update.failed")
      root.mapText = root.updateMessage
    }
  }
  // O mesmo pedido vale no aviso do topo e no botão do rodapé.
  function startUpdate() {
    if (updating) return
    updateMessage = ""
    mapText = ""
    updating = true
    updater.running = true
  }
  Process {
    id: updateCheck
    command: [root.cli, "atualizacoes", "verificar"]
  }
  // Botão "Verificar atualizações": pedido explícito, procura na hora.
  Process {
    id: manualCheck
    command: [root.cli, "atualizacoes", "verificar", "--forcar"]
    stdout: StdioCollector { onStreamFinished: { root.mapText = text.trim() || strings.t("update.checkFailed"); root.busy = false } }
  }
  Process {
    id: installer
    command: [root.cli, "instalar"]
    stdout: StdioCollector { onStreamFinished: { root.mapText = text.trim(); root.busy = false } }
  }

  // Atualiza as partes de sistema quando o plugin chega ou muda (omarchy
  // plugin add / update); sem instalação anterior, só marca o pedido de
  // confirmação. Um processo do próprio painel, não solto: termina com ele, e
  // o comando não espera se outra instalação já está em andamento.
  Process {
    id: autoInstall
    command: [root.cli, "instalar", "--se-preciso"]
  }
  Component.onCompleted: {
    tab = savedTab
    autoInstall.running = true
  }

  Process {
    id: mapper
    command: [root.cli, "mapear-dialogos"]
    stdout: StdioCollector { onStreamFinished: { root.mapText = text.trim(); root.busy = false } }
  }
  Process {
    id: checker
    command: [root.cli, "verificar", "--reparar"]
    stdout: StdioCollector { onStreamFinished: { root.mapText = text.trim(); root.busy = false } }
  }

  // Com dois monitores há uma cópia do widget em cada barra, e o IPC só
  // chega à primeira. Por isso a aba fica num estado comum e quem abre é o
  // Omarchy (shell summon), na cópia do monitor focado.
  function summonOn(next) {
    Shared.pendingTab = next
    Quickshell.execDetached(["omarchy-shell", "shell", "summon", root.moduleName])
  }
  Commons.ShellIpc {
    target: "omarchy-tweaks"
    function janelas(): void { root.summonOn("janelas") }
    function recursos(): void { root.summonOn("recursos") }
    function cores(): void { root.summonOn("cores") }
  }

  // A aba pedida por IPC vale para a cópia que o Omarchy abrir.
  onOpenedChanged: {
    if (opened && Shared.pendingTab) { switchTab(Shared.pendingTab); Shared.pendingTab = "" }
    if (opened && !updateCheck.running && !updating) updateCheck.running = true
  }




  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󱧼"
    tooltipText: strings.t("tooltip")
    onPressed: mouseButton => {
      if (mouseButton === Qt.RightButton && root.wallOn) root.switchTab("janelas")
      else if (mouseButton !== Qt.LeftButton) return
      // Um estado "aberto" sem painel na tela (por exemplo, depois de uma
      // recarga do plugin no meio da abertura) não pode engolir o clique.
      if (root.opened && !popup.visible) { root.close(); Qt.callLater(root.open); return }
      if (root.opened) { root.close(); return }
      root.open()
    }
  }

  component PlainLabel: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    color: Commons.Color.popups.text
  }

  component FeatureRow: Row {
    id: featureRow
    required property var feature
    required property int index
    readonly property bool on: root.enabledOf(feature.id)
    readonly property bool usable: root.available(feature)
    spacing: Style.spacing.rowPaddingX
    width: list.width
    opacity: usable ? 1 : 0.55
    Component.onCompleted: root.rowItems[index] = featureRow

    Rectangle {
      id: badge
      width: Style.space(38)
      height: width
      anchors.verticalCenter: parent.verticalCenter
      radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, width / 2) : 0
      color: featureRow.on ? Qt.alpha(Commons.Color.accent, 0.16) : Qt.alpha(Commons.Color.foreground, 0.06)
      border.width: 1
      border.color: featureRow.on ? Qt.alpha(Commons.Color.accent, 0.45) : Qt.alpha(Commons.Color.foreground, 0.12)
      Behavior on color { ColorAnimation { duration: Style.duration(120) } }
      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: featureRow.feature.icone
        color: featureRow.on ? Commons.Color.accent : Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.icon
      }
    }

    Toggle {
      width: featureRow.width - badge.width - featureRow.spacing
      label: strings.t("feature." + featureRow.feature.id + ".title")
      description: strings.t("feature." + featureRow.feature.id + ".desc")
        + (featureRow.feature.depende && !root.enabledOf(featureRow.feature.depende)
           ? "\n" + strings.t("depends").arg(strings.t("feature." + featureRow.feature.depende + ".title")) : "")
      checked: featureRow.on
      hasCursor: root.cursor === featureRow.index
      foreground: Commons.Color.popups.text
      onClicked: root.toggleFeature(featureRow.feature.id)
      onHovered: isHovered => { if (isHovered) root.cursor = featureRow.index }
    }
  }

  KeyboardPanel {
    id: popup
    owner: root
    anchorItem: button
    bar: root.bar
    open: root.opened
    focusTarget: loadedContent
    contentWidth: fittedContentWidth(Style.space(640))
    contentHeight: fittedContentHeight(loadedContentHeight, Math.min(Style.space(720), screenH * 0.85))

    content: PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      implicitHeight: header.implicitHeight + tabs.implicitHeight + Style.space(24)
        + (root.tab === "recursos" ? column.implicitHeight + footer.implicitHeight + Style.space(12)
           : root.tab === "cores" ? (root.colorsOn ? studio.implicitHeight : Style.space(80))
           : Math.max(Style.space(220), wall.implicitHeight))

      onCloseRequested: root.close()
      onTabRequested: direction => root.switchPanel(direction)
      onMoveRequested: (dx, dy) => {
        if (dx !== 0 && dy === 0 && root.tab !== "janelas") { root.stepTab(dx); return }
        if (root.tab === "cores") { colorsList.contentY = Math.max(0, Math.min(colorsList.contentHeight - colorsList.height, colorsList.contentY + dy * Style.space(60))); return }
        if (root.tab === "janelas") {
          if (dx !== 0 && ((dx < 0 && wall.selectedIndex <= 0) || (dx > 0 && wall.selectedIndex >= wall.count - 1))) { root.stepTab(dx); return }
          wall.move(dx, dy)
        } else {
          root.moveCursor(dy)
        }
      }
      onActivateRequested: {
        if (root.tab === "janelas") wall.activate(wall.selectedIndex)
        else if (root.cursor >= 0 && root.features[root.cursor]) root.toggleFeature(root.features[root.cursor].id)
      }

      // Cabeçalho: ícone, nome, autor e estado.
      Row {
        id: header
        width: parent.width
        spacing: Style.space(12)
        Rectangle {
          width: Style.space(46)
          height: width
          radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius * 1.5, width / 2) : 0
          color: Qt.alpha(Commons.Color.accent, 0.18)
          border.width: 1
          border.color: Qt.alpha(Commons.Color.accent, 0.5)
          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "󱧼"
            color: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Math.round(Style.font.icon * 1.4)
          }
        }
        Column {
          width: parent.width - Style.space(58) - status.width - parent.spacing
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.spacing.xs
          PlainLabel {
            width: parent.width
            text: strings.t("title")
            font.pixelSize: Style.font.heading
            font.bold: true
            elide: Text.ElideRight
          }
          PlainLabel {
            width: parent.width
            text: strings.t("subtitle")
            color: Commons.Color.muted
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }
        Rectangle {
          id: status
          anchors.verticalCenter: parent.verticalCenter
          width: statusText.implicitWidth + Style.space(18)
          height: statusText.implicitHeight + Style.space(8)
          radius: height / 2
          color: root.pluginActive ? Qt.alpha(Commons.Color.accent, 0.14) : Qt.alpha(Commons.Color.warning, 0.16)
          PlainLabel {
            id: statusText
            anchors.centerIn: parent
            text: (root.pluginActive ? "● " : "○ ") + strings.t(root.pluginActive ? "status.on" : "status.off")
            color: root.pluginActive ? Commons.Color.accent : Commons.Color.warning
            font.pixelSize: Style.font.caption
          }
        }
      }

      ButtonGroup {
        id: tabs
        anchors.top: header.bottom
        anchors.topMargin: Style.space(12)
        options: [
          { value: "recursos", label: strings.t("tab.features"), icon: "󰢻" },
          { value: "janelas", label: strings.t("tab.windows") + (root.wallOn && wall.count ? "  " + Commons.I18n.formatNumber(wall.count) : ""), icon: "󰕮" },
          { value: "cores", label: strings.t("tab.colors"), icon: "󰏘" }
        ]
        value: root.tab
        focusable: false
        onChanged: value => root.switchTab(value)
      }

      // Aba Recursos: os ajustes, por seção.
      Flickable {
        id: list
        visible: root.tab === "recursos"
        anchors.top: tabs.bottom
        anchors.topMargin: Style.space(12)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        anchors.bottomMargin: Style.space(8)
        clip: true
        contentWidth: width
        contentHeight: column.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        function reveal(item) {
          const y = item.mapToItem(column, 0, 0).y
          if (y < contentY) contentY = y
          else if (y + item.height > contentY + height) contentY = y + item.height - height
        }

        Column {
          id: column
          width: list.width
          spacing: Style.space(8)
          Rectangle {
            visible: root.needsConsent
            width: column.width
            height: visible ? consent.implicitHeight + Style.space(24) : 0
            radius: Style.cornerRadius
            color: Qt.alpha(Commons.Color.accent, 0.10)
            border.width: 1
            border.color: Qt.alpha(Commons.Color.accent, 0.40)
            Column {
              id: consent
              anchors.fill: parent
              anchors.margins: Style.space(12)
              spacing: Style.space(8)
              PlainLabel {
                width: parent.width
                text: strings.t("consent.title")
                font.bold: true
                font.pixelSize: Style.font.body
                wrapMode: Text.Wrap
              }
              PlainLabel {
                width: parent.width
                text: strings.t("consent.desc")
                color: Commons.Color.muted
                font.pixelSize: Style.font.bodySmall
                wrapMode: Text.Wrap
              }
              Button {
                iconText: "󰏗"
                text: root.busy ? strings.t("consent.busy") : strings.t("consent.install")
                enabled: !root.busy
                onClicked: { root.busy = true; installer.running = true }
              }
            }
          }
          Rectangle {
            visible: root.updateAvailable || root.updating || root.updateMessage !== ""
            width: column.width
            height: visible ? updateBox.implicitHeight + Style.space(24) : 0
            radius: Style.cornerRadius
            color: Qt.alpha(Commons.Color.accent, 0.10)
            border.width: 1
            border.color: Qt.alpha(Commons.Color.accent, 0.40)
            Column {
              id: updateBox
              anchors.fill: parent
              anchors.margins: Style.space(12)
              spacing: Style.space(8)
              PlainLabel {
                width: parent.width
                text: root.updateAvailable ? strings.t("update.title").replace("%1", root.update.nova) : strings.t("update.done.title")
                font.bold: true
                font.pixelSize: Style.font.body
                wrapMode: Text.Wrap
              }
              PlainLabel {
                width: parent.width
                text: root.updating ? strings.t("update.busy")
                  : root.updateMessage !== "" ? root.updateMessage
                  : strings.t("update.desc").replace("%1", root.update.atual || "?")
                color: Commons.Color.muted
                font.pixelSize: Style.font.bodySmall
                wrapMode: Text.Wrap
              }
              Button {
                visible: root.updateAvailable
                iconText: "󰚰"
                text: root.updating ? strings.t("update.busy") : strings.t("update.install")
                enabled: !root.updating
                onClicked: root.startUpdate()
              }
            }
          }
          Repeater {
            model: root.catalog.secoes || []
            Column {
              id: section
              required property var modelData
              width: column.width
              spacing: Style.space(6)
              PanelSectionHeader {
                text: section.modelData.icone + "  " + strings.t("section." + section.modelData.id)
                topPadding: Style.space(6)
              }
              Repeater {
                model: root.features.filter(f => f.secao === section.modelData.id)
                Item {
                  required property var modelData
                  width: column.width
                  height: row.implicitHeight
                  FeatureRow {
                    id: row
                    feature: parent.modelData
                    index: root.features.indexOf(parent.modelData)
                  }
                }
              }
            }
          }
        }
      }

      Column {
        id: footer
        visible: root.tab === "recursos"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: Style.space(8)
        PanelSeparator { width: parent.width }
        Row {
          spacing: Style.space(8)
          Button {
            iconText: "󰍢"
            text: strings.t("action.map")
            tooltipText: strings.t("action.map.tip")
            bordered: true
            onClicked: { root.busy = true; root.mapText = ""; mapper.running = true }
          }
          Button {
            iconText: "󰗠"
            text: strings.t("action.check")
            tooltipText: strings.t("action.check.tip")
            bordered: true
            onClicked: { root.busy = true; root.mapText = ""; checker.running = true }
          }
          // Com uma versão nova encontrada, o botão passa a instalá-la.
          Button {
            iconText: "󰚰"
            text: root.updating ? strings.t("update.busy")
              : root.updateAvailable ? strings.t("update.installVersion").replace("%1", root.update.nova)
              : strings.t("action.updates")
            tooltipText: root.updateAvailable ? strings.t("update.installVersion.tip") : strings.t("action.updates.tip")
            bordered: !root.updateAvailable
            enabled: !root.updating && !root.busy
            onClicked: {
              if (root.updateAvailable) { root.startUpdate(); return }
              root.busy = true; root.mapText = ""; manualCheck.running = true
            }
          }
        }
        PlainLabel {
          width: parent.width
          visible: text.length > 0
          text: root.busy ? "…" : root.updating ? strings.t("update.busy") : root.mapText
          wrapMode: Text.WordWrap
          color: Commons.Color.muted
          font.pixelSize: Style.font.caption
          maximumLineCount: 8
          elide: Text.ElideRight
        }
      }

      // Aba Janelas abertas: o Wall.
      WindowWall {
        id: wall
        visible: root.tab === "janelas"
        anchors.top: tabs.bottom
        anchors.topMargin: Style.space(12)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        opened: root.opened && root.tab === "janelas" && root.wallOn
        screenName: popup.screen && popup.screen.name ? popup.screen.name : ""
        strings: panelStrings
        onCloseRequested: root.close()
      }
      // Aba Cores: o estúdio de cores.
      Flickable {
        id: colorsList
        visible: root.tab === "cores" && root.colorsOn
        anchors.top: tabs.bottom
        anchors.topMargin: Style.space(12)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        clip: true
        contentWidth: width
        contentHeight: studio.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ColorStudio {
          id: studio
          width: colorsList.width
          strings: panelStrings
          stateDir: root.stateDir
          onPickStarted: { root.reopenAfterPick = true; root.close() }
          onPickFinished: {
            if (!root.reopenAfterPick) return
            root.reopenAfterPick = false
            root.switchTab("cores")
            root.open()
          }
        }
      }
      PlainLabel {
        visible: root.tab === "cores" && !root.colorsOn
        anchors.top: tabs.bottom
        anchors.topMargin: Style.space(16)
        width: parent.width
        wrapMode: Text.WordWrap
        text: strings.t("colors.disabled")
        color: Commons.Color.muted
        font.pixelSize: Style.font.body
      }
      PlainLabel {
        visible: root.tab === "janelas" && !root.wallOn
        anchors.top: tabs.bottom
        anchors.topMargin: Style.space(16)
        width: parent.width
        wrapMode: Text.WordWrap
        text: strings.t("windows.disabled")
        color: Commons.Color.muted
        font.pixelSize: Style.font.body
      }
    }
  }
}
