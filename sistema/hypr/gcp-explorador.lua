-- Omarchy Tweaks: recursos de janelas do plugin "Omarchy Tweaks"
-- (albertini.omarchy-tweaks), de Bruno Albertini.
--
-- Cada recurso obedece a ~/.config/hypr/gcp-explorador-recursos.lua, gerado
-- pelo comando `gcp-explorador sincronizar` (plugin desabilitado ou removido =
-- tudo desligado). Sem esse arquivo, nada aqui muda o comportamento.
--
--   foco-clique             a janela flutuante clicada vem para a frente na hora
--   foco-passar             o foco segue o mouse (sensibilidade reduzida)
--   alt-tab                 Alt+Tab na ordem de uso recente (vai e volta)
--   alt-tab-mac             Super+Tab (⌘+Tab) faz o mesmo, como no macOS
--   dialogos-proporcionais  avisos (Salvar alterações?) com o próprio tamanho
--
-- Carregado no fim de bindings.lua, depois das regras do próprio usuário.
local M = {}

local config = (os.getenv("XDG_CONFIG_HOME") or ((os.getenv("HOME") or "") .. "/.config"))
local flags_path = config .. "/hypr/gcp-explorador-recursos.lua"

local function read_flags()
  local file = io.open(flags_path, "r")
  if not file then return {} end
  local source = file:read(8192) or ""
  file:close()
  local chunk = load(source, "@" .. flags_path, "t", {})
  if not chunk then return {} end
  local ok, value = pcall(chunk)
  return ok and type(value) == "table" and value or {}
end

M.flags = read_flags()

function M.on(key)
  return M.flags[key] == true
end

local function safe(fn, ...)
  local ok, result = pcall(fn, ...)
  if ok then return result end
end

local function tagged(window, name)
  for _, tag in ipairs(window.tags or {}) do
    if tag == name or tag == name .. "*" then return true end
  end
  return false
end

local function alive(window)
  return safe(function() return window and window.mapped and not window.hidden and window.workspace ~= nil end)
end

local dialogs = package.loaded["hypr.dialog-focus"]

local function is_dialog(window)
  if dialogs and dialogs.is_dialog then return dialogs.is_dialog(window) end
  return tagged(window, "gcp-dialog") or tagged(window, "gcp-file-dialog")
end

-- 10) Foco por clique: a janela flutuante clicada sobe para o topo da pilha
-- na hora, seja qual for o tamanho dela e o ponto clicado (barra de título,
-- meio, borda). Diálogos do mesmo programa continuam acima dela. Maximizadas
-- e em tela cheia seguem com o focus-coordinator, que já desce as janelas que
-- as cobrem.
--
-- O clique é lido direto do botão esquerdo (sem consumir o clique, que segue
-- para o programa), então vale também quando a janela já tinha o foco e
-- estava parcialmente coberta. A troca de foco por outros meios (Alt+Tab,
-- dock, atalhos) também ergue a janela, menos quando o foco veio só do mouse
-- passando por cima (recurso 10b).
--
-- 10b) Foco ao passar o mouse: a janela sob o ponteiro recebe o foco, com
-- sensibilidade reduzida (o ponteiro precisa andar um pouco dentro da janela
-- antes de o foco mudar), sem vir para a frente; para isso, um clique.

-- Painéis, menus e seletores do shell que recebem cliques: com algum deles
-- aberto, o foco que o Hyprland devolve às janelas (inclusive à que está sob
-- o ponteiro) não é um clique do usuário, e erguer a janela faria o painel
-- fechar no mesmo instante.
local overlays = {
  ["omarchy-keyboard-panel"] = true, ["omarchy-keyboard-panel-dismiss"] = true,
  ["omarchy-menu"] = true, ["omarchy-clipboard"] = true, ["omarchy-emojis"] = true,
  ["omarchy-image-selector"] = true, ["omarchy-dock-apps"] = true, ["omarchy-dock-preview"] = true,
  ["omarchy-polkit"] = true, ["omarchy-reminders"] = true, ["omarchy-network-qr"] = true,
}

local function layers()
  local ok, list = pcall(hl.get_layers)
  return ok and type(list) == "table" and list or {}
end

local function overlay_open()
  for _, layer in ipairs(layers()) do
    local name = layer and layer.namespace
    if name and overlays[name] and layer.mapped ~= false then return true end
  end
  return false
end

local function vec(value)
  if type(value) ~= "table" then return nil end
  local x, y = value.x or value[1], value.y or value[2]
  if x and y then return x, y end
end

-- O ponteiro está sobre uma camada do shell (barra, dock, painel)?
local function over_layer(px, py)
  for _, layer in ipairs(layers()) do
    if layer.mapped ~= false and (layer.layer or 0) >= 2 and layer.w and layer.h
      and px >= layer.x and px < layer.x + layer.w and py >= layer.y and py < layer.y + layer.h then
      local name = layer.namespace or ""
      if name ~= "omarchy-background" and name ~= "desktop" and not name:find("edge%-glow") then return true end
    end
  end
  return false
end

local function contains(window, px, py)
  local x, y = vec(window.at)
  local w, h = vec(window.size)
  return x and w and px >= x and px < x + w and py >= y and py < y + h
end

local function raisable(window)
  if not alive(window) or not window.floating or window.pinned then return false end
  if (window.fullscreen or 0) ~= 0 or window.workspace.special ~= false then return false end
  return true
end

local function raise(window)
  safe(function()
    hl.dispatch(hl.dsp.window.alter_zorder({ window = window, mode = "top" }))
    if is_dialog(window) or not window.pid then return end
    local workspace = window.workspace
    local selector = workspace.addressable_name or workspace.id
    for _, other in ipairs(selector and hl.get_workspace_windows(tostring(selector)) or {}) do
      if other.address ~= window.address and other.pid == window.pid and other.mapped
        and not other.hidden and is_dialog(other) then
        hl.dispatch(hl.dsp.window.alter_zorder({ window = other, mode = "top" }))
      end
    end
  end)
end

M.hover = M.on("foco-passar")
if M.hover then
  hl.config({
    input = {
      follow_mouse = 1,
      -- Sensibilidade reduzida: o ponteiro precisa andar 36 px antes de o
      -- foco mudar, e só ao cruzar a borda de uma janela.
      follow_mouse_threshold = 36,
      mouse_refocus = true,
      float_switch_override_focus = 0,
    },
  })
end

if M.on("foco-clique") and not M.hover then
  -- Foco só pelo clique: passar o mouse não muda nada. O Hyprland dá o foco
  -- à janela clicada (em qualquer monitor); aqui ela só vem para a frente.
  -- Subir na pilha não mexe em posição, tamanho nem estado (maximizada etc.).
  hl.config({
    input = {
      follow_mouse = 0,
      mouse_refocus = false,
      float_switch_override_focus = 0,
    },
    misc = { mouse_move_focuses_monitor = false },
  })
end

local sequence
if M.on("foco-clique") or M.on("alt-tab") then
  -- Deixa o Hyprland resolver o clique, inclusive em decorações e nas
  -- camadas do shell. Uma conferência no próximo ciclo cobre janelas já
  -- ativas, sem aplicar um clique atrasado após outro movimento ou atalho.
  local click_id = 0
  hl.bind("mouse:272", function()
    sequence = nil
    click_id = click_id + 1
    if not M.on("foco-clique") or overlay_open() then return end
    local px, py = vec(safe(hl.get_cursor_pos))
    if not px or over_layer(px, py) then return end
    local id = click_id
    hl.timer(function()
      local x, y = vec(safe(hl.get_cursor_pos))
      if id ~= click_id or x ~= px or y ~= py or overlay_open() or over_layer(px, py) then return end
      local window = safe(hl.get_active_window)
      if window and raisable(window) and contains(window, px, py) then raise(window) end
    end, { timeout = 1, type = "oneshot" })
  end, { non_consuming = true })
end

if M.on("foco-clique") or M.on("alt-tab") then
  -- Troca de foco por teclado, dock ou atalho. Só quando a janela ativa
  -- muda de fato: um painel da barra que toma e devolve o foco do teclado
  -- reativa a mesma janela, e reerguê-la nesse momento fecharia o painel.
  local last_active = nil
  hl.on("window.active", function(window)
    local address = window and window.address
    if sequence and address ~= sequence.target then sequence = nil end
    if not M.on("foco-clique") or not address or address == "" or address == last_active then return end
    last_active = address
    if overlay_open() or not raisable(window) then return end
    if M.hover then
      -- Com foco ao passar o mouse, quem só passou por cima não sobe.
      local px, py = vec(safe(hl.get_cursor_pos))
      if px and contains(window, px, py) then return end
    end
    raise(window)
  end)
end

-- 11) Alt+Tab nas áreas de trabalho visíveis. O próprio Hyprland fornece
-- a ordem global de foco. Uma sequência guarda endereços, pois suas janelas
-- podem fechar, minimizar ou mudar de área entre dois toques.
local SEQUENCE_MS = 1200

local function visible_windows()
  local by_address, ordered = {}, {}
  for _, monitor in ipairs(hl.get_monitors()) do
    local workspace = monitor.active_special_workspace or monitor.active_workspace
    local selector = workspace and workspace.addressable_name
    for _, window in ipairs(selector and hl.get_workspace_windows(selector) or {}) do
      local address = window.address
      if alive(window) and window.accepts_input ~= false and address and not by_address[address] then
        by_address[address] = window
        ordered[#ordered + 1] = window
      end
    end
  end
  return by_address, ordered
end

local function cycle_default(reverse)
  hl.dispatch(hl.dsp.window.cycle_next({ next = not reverse }))
  hl.dispatch(hl.dsp.window.bring_to_top())
end

local function cycle(reverse)
  local current = hl.get_active_window()
  local address = current and current.address
  local windows, ordered = visible_windows()
  if #ordered == 0 then return end

  if not sequence or sequence.target ~= address then
    table.sort(ordered, function(a, b)
      local rank_a, rank_b = a.focus_history_id or -1, b.focus_history_id or -1
      if rank_a < 0 then rank_a = math.huge end
      if rank_b < 0 then rank_b = math.huge end
      if rank_a == rank_b then return a.address < b.address end
      return rank_a < rank_b
    end)
    local addresses = {}
    local index = reverse and 1 or #ordered
    for i, window in ipairs(ordered) do
      addresses[i] = window.address
      if window.address == address then index = i end
    end
    sequence = { addresses = addresses, index = index }
  end

  local selected = sequence
  local addresses = selected.addresses
  for _ = 1, #addresses do
    selected.index = (selected.index - 1 + (reverse and -1 or 1)) % #addresses + 1
    local target = addresses[selected.index]
    local window = windows[target]
    if window and target ~= address then
      selected.target = target
      hl.dispatch(hl.dsp.focus({ window = window }))
      local focused = hl.get_active_window()
      if focused and focused.address == target then
        if raisable(focused) and not overlay_open() then raise(focused) end
        -- O objeto da sequência identifica este toque, mesmo quando outro
        -- toque selecionar o mesmo endereço depois de completar a volta.
        sequence = { addresses = addresses, index = selected.index, target = target }
        local step = sequence
        hl.timer(function()
          if sequence == step then sequence = nil end
        end, { type = "oneshot", timeout = SEQUENCE_MS })
        return
      end
    end
  end
  sequence = nil
end

if M.on("alt-tab") then
  o.rebind("ALT + TAB", "Focus and raise next window", function() cycle(false) end)
  o.rebind("ALT + SHIFT + TAB", "Focus and raise previous window", function() cycle(true) end)
  if M.on("alt-tab-mac") then
    o.rebind("SUPER + TAB", "Focus and raise next window (macOS)", function() cycle(false) end)
    o.rebind("SUPER + SHIFT + TAB", "Focus and raise previous window (macOS)", function() cycle(true) end)
  end
else
  o.rebind("ALT + TAB", "Focus on next window", function() cycle_default(false) end)
  o.rebind("ALT + SHIFT + TAB", "Focus on previous window", function() cycle_default(true) end)
end

-- 3) Diálogos proporcionais. Alguns apps XWayland abrem todas as janelas
-- auxiliares com a mesma classe do app, e regras de tamanho para seletores
-- de arquivos acabam deixando o aviso "Salvar alterações?" gigante. Aqui,
-- uma janela auxiliar pequena e sem título de seletor é reconhecida como
-- aviso: ganha a marca de diálogo (centralizado, no topo, com foco) e mantém
-- o próprio tamanho.
local APPS_COM_AVISOS = { DesktopEditors = true }
local CHOOSER_TITLE = "[Aa]brir|[Ss]alvar|[Gg]uardar|[Ss]elecionar|[Ee]scolher|[Ii]nserir|[Ee]xportar|[Ii]mportar"
  .. "|[Oo]pen|[Ss]ave|[Ss]elect|[Cc]hoose|[Ii]nsert|[Ee]xport|[Ii]mport|[Pp]asta|[Ff]older"

local function chooser_title(title)
  title = title or ""
  for word in CHOOSER_TITLE:gmatch("[^|]+") do
    if title:find(word) then return true end
  end
  return false
end

-- Chamado por encaixe.lua antes de redimensionar um seletor de arquivos.
-- Devolve true quando a janela é um aviso e não deve ganhar o tamanho do seletor.
function M.dialogo_compacto(window)
  if not M.on("dialogos-proporcionais") or not alive(window) then return false end
  if not APPS_COM_AVISOS[window.class or ""] then return false end
  local size = window.size or { x = 0, y = 0 }
  local small = size.x > 0 and size.y > 0 and size.x < 760 and size.y < 520
  local title = window.title or window.initial_title or ""
  if chooser_title(title) and not small then return false end
  if not small and title ~= "" and title:upper() ~= title then return false end
  safe(function()
    hl.dispatch(hl.dsp.window.tag({ window = window, tag = "-gcp-file-dialog" }))
    hl.dispatch(hl.dsp.window.tag({ window = window, tag = "+gcp-dialog" }))
    hl.dispatch(hl.dsp.window.center({ window = window }))
    hl.dispatch(hl.dsp.window.alter_zorder({ window = window, mode = "top" }))
    hl.dispatch(hl.dsp.focus({ window = window }))
  end)
  return true
end

-- Sem um encaixe.lua próprio (que chame dialogo_compacto antes de
-- redimensionar seletores), o próprio módulo cuida dos avisos ao abrir.
if M.on("dialogos-proporcionais") and not package.loaded["hypr.encaixe"] then
  hl.on("window.open", function(window)
    if not window or not APPS_COM_AVISOS[window.class or ""] then return end
    local selector = "address:" .. window.address
    hl.timer(function()
      local dialog = safe(hl.get_window, selector)
      if dialog and alive(dialog) and window.floating ~= false then M.dialogo_compacto(dialog) end
    end, { timeout = 120, type = "oneshot" })
  end)
end

return M
