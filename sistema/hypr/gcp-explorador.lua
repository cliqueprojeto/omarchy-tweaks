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
--   janelas-livres          flutuantes como no Windows: encaixe pelas bordas
--                           e pelo seletor de layouts; área flutuante não
--                           vira lado a lado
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

-- 10) Foco por clique: um clique em qualquer parte de uma janela, em qualquer
-- monitor, dá o foco a ela e a traz para a frente. Passar o mouse por cima não
-- muda o foco, mas a janela sob o ponteiro recebe o ponteiro (rolagem, cursor
-- e realces funcionam nela), como no Windows, no GNOME e no KDE: é o modo
-- follow_mouse = 2 do Hyprland. Com follow_mouse = 0, uma janela sem foco não
-- recebia nada do ponteiro e parecia travada até ser clicada.
--
-- O clique é lido direto do botão esquerdo (sem consumir o clique, que segue
-- para o programa). Se o Hyprland não entregar o foco à janela clicada (o que
-- acontecia sobretudo com vários monitores), o módulo dá o foco a ela.
-- A troca de foco por outros meios (Alt+Tab, dock, atalhos) também ergue a
-- janela, menos quando o foco veio só do mouse passando (recurso 10b).
--
-- 10b) Foco ao passar o mouse: a janela sob o ponteiro recebe o foco, sem vir
-- para a frente; para isso, um clique.

-- Painéis, menus e seletores do shell que recebem cliques: com algum deles
-- aberto, o foco que o Hyprland devolve às janelas (inclusive à que está sob
-- o ponteiro) não é um clique do usuário, e erguer a janela faria o painel
-- fechar no mesmo instante.
local overlays = {
  ["omarchy-keyboard-panel"] = true, ["omarchy-keyboard-panel-dismiss"] = true,
  ["omarchy-menu"] = true, ["omarchy-clipboard"] = true, ["omarchy-emojis"] = true,
  ["omarchy-image-selector"] = true, ["omarchy-dock-apps"] = true, ["omarchy-dock-preview"] = true,
  ["omarchy-polkit"] = true, ["omarchy-reminders"] = true, ["omarchy-network-qr"] = true,
  ["omarchy-tweaks-layouts"] = true,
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

-- Barra de título das janelas flutuantes (omarchy-hyprland-titlebars): fica
-- acima da área da janela e também conta como parte dela para o clique.
local TITLEBAR = 30
local function titlebar_height(window)
  if not window or not window.floating then return 0 end
  if not (hl.plugin and hl.plugin.hyprbars) then return 0 end
  return TITLEBAR
end

local function contains(window, px, py, top)
  local x, y = vec(window.at)
  local w, h = vec(window.size)
  top = top or 0
  return x and w and px >= x and px < x + w and py >= y - top and py < y + h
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

-- Janela maximizada (ou em tela cheia) que recebe o foco: como no Windows, ela
-- passa à frente das flutuantes da mesma área. O Hyprland deixa por cima da
-- maximizada toda flutuante que já subiu uma vez, e só tira essa permissão
-- quando ela desce na pilha; sem isso, o foco mudava e a janela ficava atrás.
-- Os diálogos do próprio aplicativo continuam à frente.
local function maximized_front(window)
  if not alive(window) or (window.fullscreen or 0) == 0 then return false end
  local workspace = window.workspace
  if not workspace or workspace.special ~= false then return false end
  return true
end

local function lower_over(window)
  safe(function()
    local workspace = window.workspace
    local selector = workspace.addressable_name or workspace.id
    for _, other in ipairs(selector and hl.get_workspace_windows(tostring(selector)) or {}) do
      if other.address ~= window.address and other.floating and not other.pinned and other.mapped
        and not other.hidden and not (window.pid and other.pid == window.pid and is_dialog(other)) then
        hl.dispatch(hl.dsp.window.alter_zorder({ window = other, mode = "bottom" }))
      end
    end
  end)
end

local function can_front(window) return raisable(window) or maximized_front(window) end

local function bring_front(window)
  if raisable(window) then raise(window)
  elseif maximized_front(window) then lower_over(window) end
end

-- As janelas que aparecem num monitor: a área especial aberta nele (com as
-- fixadas), senão a área de trabalho ativa.
local function monitor_windows(monitor)
  local workspace = monitor and (monitor.active_special_workspace or monitor.active_workspace)
  local selector = workspace and (workspace.addressable_name or workspace.id)
  local list = {}
  for _, window in ipairs(selector and safe(hl.get_workspace_windows, tostring(selector)) or {}) do
    if alive(window) and window.accepts_input ~= false then list[#list + 1] = window end
  end
  return list, workspace
end

local function monitor_at(px, py)
  return safe(hl.get_monitor_at, { x = math.floor(px), y = math.floor(py) }) or safe(hl.get_monitor_at_cursor)
end

-- A janela sob o ponteiro, para quando o Hyprland não entregou o foco a ela.
-- Sem a ordem de empilhamento, vale a regra de desenho do Hyprland: fixadas,
-- depois flutuantes (a usada por último fica em cima), depois lado a lado.
local function window_at(px, py)
  local monitor = monitor_at(px, py)
  if not monitor then return nil end
  local windows = monitor_windows(monitor)
  local best, best_rank
  for _, window in ipairs(windows) do
    if (window.fullscreen or 0) == 2 then return nil end
    if contains(window, px, py, titlebar_height(window)) then
      local recent = window.focus_history_id or 0
      if recent < 0 then recent = 9999 end
      local rank = (window.pinned and 0 or window.floating and 1 or 2) * 100000 + recent
      if not best_rank or rank < best_rank then best, best_rank = window, rank end
    end
  end
  return best
end

M.hover = M.on("foco-passar")
if M.hover then
  hl.config({
    input = {
      follow_mouse = 1,
      -- Sensibilidade reduzida, sem perder janelas pequenas: alguns pixels
      -- de movimento depois de uma pausa bastam. (36 px exigia um gesto
      -- longo e deixava janelas sem foco.)
      follow_mouse_threshold = 6,
      mouse_refocus = true,
      float_switch_override_focus = 0,
    },
  })
end

if M.on("foco-clique") and not M.hover then
  -- Foco só pelo clique; o ponteiro continua chegando a todas as janelas.
  -- O primeiro clique numa janela sem foco também segue para o programa.
  hl.config({
    input = {
      follow_mouse = 2,
      mouse_refocus = false,
      float_switch_override_focus = 0,
    },
    misc = { mouse_move_focuses_monitor = false },
  })
end

-- Estado do botão esquerdo, compartilhado pelo foco por clique, pelo encaixe
-- nas bordas (recurso 15) e pelo modo flutuante (recurso 16).
local sequence
local press = { id = 0 }
local snap_drag -- preenchido pelo recurso 15
local on_press, on_release = {}, {}

local function free_floating() return M.on("janelas-livres") end

if M.on("foco-clique") or M.on("alt-tab") or free_floating() then
  -- O Hyprland resolve o clique (decorações e camadas do shell inclusive);
  -- no próximo ciclo, o módulo confere o resultado. Um ponteiro que andou
  -- alguns pixels (mãos, mouses sensíveis) não invalida o clique.
  local TOLERANCE = 8
  hl.bind("mouse:272", function()
    sequence = nil
    press.id = press.id + 1
    local px, py = vec(safe(hl.get_cursor_pos))
    press.x, press.y = px, py
    press.layer = px and over_layer(px, py) or false
    local id = press.id
    if not px or press.layer or overlay_open() then return end
    hl.timer(function()
      if id ~= press.id or overlay_open() then return end
      local x, y = vec(safe(hl.get_cursor_pos))
      if not x or math.abs(x - px) > TOLERANCE or math.abs(y - py) > TOLERANCE then return end
      local window = safe(hl.get_active_window)
      if snap_drag then snap_drag(window, px, py) end
      for _, fn in ipairs(on_press) do safe(fn, window) end
      if not M.on("foco-clique") or M.hover then return end
      if not (window and contains(window, px, py, titlebar_height(window))) then
        -- O clique não deu o foco à janela sob o ponteiro: dá aqui.
        -- Só quando a janela ativa não é a clicada e está em outro monitor
        -- ou não existe, para não roubar o clique de um menu do programa.
        local target = window_at(px, py)
        local monitor = monitor_at(px, py)
        local elsewhere = not window or not window.monitor or not monitor or window.monitor.id ~= monitor.id
        if target and elsewhere then
          safe(function() hl.dispatch(hl.dsp.focus({ window = target })) end)
          window = safe(hl.get_active_window)
        end
      end
      if window and can_front(window) and contains(window, px, py, titlebar_height(window)) then bring_front(window) end
    end, { timeout = 1, type = "oneshot" })
  end, { non_consuming = true, ignore_mods = true })

  -- Soltar o botão: fim de um arraste (encaixe nas bordas).
  hl.bind("mouse:272", function()
    local id = press.id
    hl.timer(function()
      for _, fn in ipairs(on_release) do safe(fn, id) end
    end, { timeout = 1, type = "oneshot" })
  end, { release = true, non_consuming = true, ignore_mods = true, transparent = true })
end

-- Motivos de foco do Hyprland (FOCUS_REASON_*): 1 = o mouse passou por cima.
local FOCUS_REASON_FFM = 1

if M.on("foco-clique") or M.on("alt-tab") then
  -- Troca de foco por teclado, dock ou atalho. Só quando a janela ativa
  -- muda de fato: um painel da barra que toma e devolve o foco do teclado
  -- reativa a mesma janela, e reerguê-la nesse momento fecharia o painel.
  local last_active = nil
  hl.on("window.active", function(window, reason)
    local address = window and window.address
    if sequence and address ~= sequence.target then sequence = nil end
    if not M.on("foco-clique") or not address or address == "" or address == last_active then return end
    last_active = address
    if overlay_open() or not can_front(window) then return end
    if M.hover then
      -- Com foco ao passar o mouse, quem só passou por cima não sobe.
      if reason == FOCUS_REASON_FFM then return end
      if reason == nil then
        local px, py = vec(safe(hl.get_cursor_pos))
        if px and contains(window, px, py) then return end
      end
    end
    bring_front(window)
  end)
end

-- 11) Alt+Tab nas áreas de trabalho visíveis, como no Windows: com Alt (ou
-- Super) seguro, cada Tab avança na ordem de uso recente; ao soltar, a
-- escolha vale e o próximo Alt+Tab volta à janela anterior. O próprio
-- Hyprland fornece a ordem global de foco. Uma sequência guarda endereços,
-- pois suas janelas podem fechar, minimizar ou mudar de área entre dois toques.
local SEQUENCE_MS = 1200
local HOLD_POLL_MS = 120

-- O monitor onde está o mouse (ou, sem essa leitura, o da janela ativa).
local function pointer_monitor()
  local px, py = vec(safe(hl.get_cursor_pos))
  local monitor = px and monitor_at(px, py)
  if monitor then return monitor end
  local active = safe(hl.get_active_window)
  return active and active.monitor
end

-- As janelas do monitor da sequência, na ordem em que aparecem.
local function visible_windows(monitor)
  local by_address, ordered = {}, {}
  for _, window in ipairs((monitor_windows(monitor))) do
    local address = window.address
    if address and not by_address[address] then
      by_address[address] = window
      ordered[#ordered + 1] = window
    end
  end
  return by_address, ordered
end

local function cycle_default(reverse)
  hl.dispatch(hl.dsp.window.cycle_next({ next = not reverse }))
  hl.dispatch(hl.dsp.window.bring_to_top())
end

local HOLD_KEYS = { "Alt_L", "Alt_R", "Super_L", "Super_R" }
local function modifier_held()
  for _, key in ipairs(HOLD_KEYS) do
    local ok, down = pcall(hl.is_key_down, key)
    if ok and down then return true end
  end
  return false
end
local can_poll = pcall(hl.is_key_down, "Alt_L")

-- A sequência termina quando Alt/Super é solto (ou, sem essa leitura, depois
-- de um intervalo sem toques).
local function watch_sequence(step)
  if not can_poll then
    hl.timer(function() if sequence == step then sequence = nil end end,
      { type = "oneshot", timeout = SEQUENCE_MS })
    return
  end
  local function check()
    if sequence ~= step then return end
    if modifier_held() then
      hl.timer(check, { type = "oneshot", timeout = HOLD_POLL_MS })
    else
      sequence = nil
    end
  end
  hl.timer(check, { type = "oneshot", timeout = HOLD_POLL_MS })
end

local function by_recent_use(a, b)
  local rank_a, rank_b = a.focus_history_id or -1, b.focus_history_id or -1
  if rank_a < 0 then rank_a = math.huge end
  if rank_b < 0 then rank_b = math.huge end
  if rank_a == rank_b then return a.address < b.address end
  return rank_a < rank_b
end

local function cycle(reverse)
  local current = safe(hl.get_active_window)
  local address = current and current.address
  local continuing = sequence and sequence.target == address
  -- Só as janelas do monitor onde está o mouse; durante a sequência, o mesmo
  -- monitor, mesmo que o mouse saia dele.
  local monitor = continuing and sequence.monitor or pointer_monitor()
  local windows, ordered = visible_windows(monitor)
  if #ordered == 0 then return end
  -- A janela ativa em outro monitor não conta: o primeiro toque vai à
  -- janela usada por último neste.
  if not windows[address] then address = nil end

  if not continuing then
    table.sort(ordered, by_recent_use)
    local addresses = {}
    local index = reverse and 1 or #ordered
    for i, window in ipairs(ordered) do
      addresses[i] = window.address
      if window.address == address then index = i end
    end
    -- Sem janela ativa (área vazia), o primeiro toque vai à mais recente.
    if not address then index = reverse and 1 or #ordered end
    sequence = { addresses = addresses, index = index, monitor = monitor }
  end

  local selected = sequence
  local addresses = selected.addresses
  for _ = 1, #addresses do
    selected.index = (selected.index - 1 + (reverse and -1 or 1)) % #addresses + 1
    local target = addresses[selected.index]
    local window = windows[target]
    if window and target ~= address then
      selected.target = target
      safe(function() hl.dispatch(hl.dsp.focus({ window = window })) end)
      local focused = safe(hl.get_active_window)
      if focused and focused.address == target then
        if can_front(focused) and not overlay_open() then bring_front(focused) end
        -- O objeto da sequência identifica este toque, mesmo quando outro
        -- toque selecionar o mesmo endereço depois de completar a volta.
        sequence = { addresses = addresses, index = selected.index, target = target, monitor = monitor }
        watch_sequence(sequence)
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

-- 15) Janelas flutuantes livres, como no Windows e em outros Linux: arrastar
-- uma janela flutuante só a move. Encaixe só por arraste até a borda da tela:
-- esquerda ou direita = metade da tela; topo = maximizada; cantos = um quarto.
-- Arrastar uma janela encaixada para longe da borda devolve o tamanho de antes.
local EDGE = 6
local MOVED = 8
local snapped = {}

local function number(value)
  if type(value) == "number" then return value end
  if type(value) == "table" then return value.top or value[1] end
end

local function usable_area(monitor)
  local scale = monitor.scale or 1
  local width = math.floor((monitor.width or 0) / scale)
  local height = math.floor((monitor.height or 0) / scale)
  if (monitor.transform or 0) % 2 == 1 then width, height = height, width end
  local reserved = monitor.reserved or {}
  local left, top = reserved.left or reserved[1] or 0, reserved.top or reserved[2] or 0
  local right, bottom = reserved.right or reserved[3] or 0, reserved.bottom or reserved[4] or 0
  return {
    x = (monitor.x or 0) + left, y = (monitor.y or 0) + top,
    width = width - left - right, height = height - top - bottom,
    full = { x = monitor.x or 0, y = monitor.y or 0, width = width, height = height },
  }
end

local function place(window, x, y, w, h)
  local selector = "address:" .. window.address
  local top = titlebar_height(window)
  hl.dispatch(hl.dsp.window.resize({ x = math.floor(w), y = math.floor(h - top), relative = false, window = selector }))
  hl.dispatch(hl.dsp.window.move({ x = math.floor(x), y = math.floor(y + top), relative = false, window = selector }))
end

-- Onde o ponteiro soltou a janela: "left", "right", "top", um canto, ou nada.
local function edge_zone(full, px, py)
  local left, right = px <= full.x + EDGE, px >= full.x + full.width - 1 - EDGE
  local top, bottom = py <= full.y + EDGE, py >= full.y + full.height - 1 - EDGE
  local corner = math.max(EDGE, math.floor(full.height / 6))
  local near_top, near_bottom = py <= full.y + corner, py >= full.y + full.height - corner
  if left and near_top then return "top-left" end
  if right and near_top then return "top-right" end
  if left and near_bottom then return "bottom-left" end
  if right and near_bottom then return "bottom-right" end
  if left then return "left" end
  if right then return "right" end
  if top then return "top" end
  if bottom then return nil end
end

local function snap(window, zone, area)
  if zone == "top" then
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = "address:" .. window.address }))
    return
  end
  local gap = number(safe(hl.get_config, "general.gaps_out")) or 0
  gap = math.max(0, math.min(gap, 24))
  local x, y, w, h = area.x + gap, area.y + gap, area.width - gap * 2, area.height - gap * 2
  local half_w, half_h = math.floor((w - gap) / 2), math.floor((h - gap) / 2)
  if zone == "left" then place(window, x, y, half_w, h)
  elseif zone == "right" then place(window, x + w - half_w, y, half_w, h)
  elseif zone == "top-left" then place(window, x, y, half_w, half_h)
  elseif zone == "top-right" then place(window, x + w - half_w, y, half_w, half_h)
  elseif zone == "bottom-left" then place(window, x, y + h - half_h, half_w, half_h)
  elseif zone == "bottom-right" then place(window, x + w - half_w, y + h - half_h, half_w, half_h)
  end
end

if free_floating() then
  local drag
  -- No clique: a janela ativa e onde ela estava.
  snap_drag = function(window, px, py)
    drag = nil
    if not (window and window.floating and (window.fullscreen or 0) == 0 and alive(window)) then return end
    if not contains(window, px, py, titlebar_height(window)) then return end
    local x, y = vec(window.at)
    local w, h = vec(window.size)
    if x and w then drag = { id = press.id, address = window.address, x = x, y = y, w = w, h = h } end
  end
  on_release[#on_release + 1] = function(id)
    local started = drag
    drag = nil
    if not started or started.id ~= id then return end
    local window = safe(hl.get_window, "address:" .. started.address)
    if not (window and alive(window) and window.floating and (window.fullscreen or 0) == 0) then return end
    local x, y = vec(window.at)
    local w, h = vec(window.size)
    if not x or not w then return end
    -- Só um arraste que moveu a janela sem mudar o tamanho (não um
    -- redimensionamento pela borda nem um clique).
    if math.abs(x - started.x) + math.abs(y - started.y) < MOVED then return end
    if math.abs(w - started.w) > 2 or math.abs(h - started.h) > 2 then return end
    local px, py = vec(safe(hl.get_cursor_pos))
    local monitor = px and monitor_at(px, py)
    if not monitor or not monitor.width then return end
    local area = usable_area(monitor)
    local zone = edge_zone(area.full, px, py)
    if zone then
      snapped[window.address] = snapped[window.address] or { w = started.w, h = started.h }
      snap(window, zone, area)
    elseif snapped[window.address] then
      -- Desencaixar: volta ao tamanho de antes, com o ponteiro no mesmo
      -- ponto relativo da largura da janela.
      local saved = snapped[window.address]
      snapped[window.address] = nil
      local top = titlebar_height(window)
      local ratio = w > 0 and math.max(0, math.min(1, (px - x) / w)) or 0.5
      place(window, px - saved.w * ratio, y - top, saved.w, saved.h + top)
    end
  end
  hl.on("window.destroy", function(window)
    if window and window.address then snapped[window.address] = nil end
  end)
end

-- 16) Área de trabalho no modo flutuante do Omarchy: as janelas continuam
-- flutuantes (nada de Mosaico nem Rolagem nelas), como no Windows. Só a troca
-- do modo da própria área passa as janelas a lado a lado: o modo do Omarchy
-- tira a marca da área flutuante antes. Uma janela que ficou lado a lado com
-- a marca ainda posta volta a flutuar onde estava.
--
-- No lugar do botão de lado a lado (◫) da barra de título, e no Super+T
-- dessas áreas, fica o seletor de layouts de encaixe (como o do Windows 11):
-- metades, terços, quartos... A janela vai para a zona escolhida com a
-- animação do Hyprland e continua flutuante.
local FLOATING_WORKSPACE_TAG = "omarchy-floating-workspace"
local LAYOUTS_ACTION = "gcp-explorador encaixe-menu %WINDOW%"

local function on_floating_workspace(window)
  return window and tagged(window, FLOATING_WORKSPACE_TAG)
end

local function open_layouts(window)
  if not window or not window.address then return end
  hl.exec_cmd("gcp-explorador encaixe-menu " .. window.address)
end
M.open_layouts = open_layouts

-- O botão é registrado pelo Omarchy ao carregar a configuração, depois deste
-- módulo: o carregamento do plugin das barras de título é embrulhado para
-- trocar o botão "tile" pelo de layouts. Sem como embrulhar, nada muda.
local function wrap_titlebar_buttons()
  local plugin = hl.plugin
  if type(plugin) ~= "table" then return false end
  local function wrap_add(bars)
    if type(bars) ~= "table" or type(bars.add_button) ~= "function" or bars.gcp_wrapped then return end
    local add = bars.add_button
    local ok = pcall(function()
      bars.add_button = function(spec, ...)
        if type(spec) == "table" and (spec.shape == "tile" or (spec.action or ""):find("omarchy%-hyprland%-window%-tile")) then
          local copy = {}
          for k, v in pairs(spec) do copy[k] = v end
          -- O desenho nativo "tile" (vetorial, no mesmo traço dos outros
          -- botões) fica; só a ação muda.
          copy.shape, copy.action = "tile", LAYOUTS_ACTION
          return add(copy, ...)
        end
        return add(spec, ...)
      end
      bars.gcp_wrapped = true
    end)
    return ok
  end
  wrap_add(rawget(plugin, "hyprbars") or plugin.hyprbars)
  if type(plugin.load) == "function" and not plugin.gcp_load_wrapped then
    local load_plugin = plugin.load
    pcall(function()
      plugin.load = function(...)
        local result = table.pack(load_plugin(...))
        safe(wrap_add, plugin.hyprbars)
        return table.unpack(result, 1, result.n)
      end
      plugin.gcp_load_wrapped = true
    end)
  end
  return true
end

if free_floating() then
  local boxes = {}
  local function remember(window)
    if not (window and window.address and window.floating and (window.fullscreen or 0) == 0) then return end
    local x, y = vec(window.at)
    local w, h = vec(window.size)
    if x and w and w > 0 and h > 0 then boxes[window.address] = { x = x, y = y, w = w, h = h } end
  end
  hl.on("window.active", function(window) remember(window) end)
  on_press[#on_press + 1] = remember
  on_release[#on_release + 1] = function()
    remember(safe(hl.get_active_window))
  end
  hl.on("window.destroy", function(window)
    if window and window.address then boxes[window.address] = nil end
  end)

  hl.on("window.update_state", function(window, changes)
    if not window or type(changes) ~= "table" then return end
    if changes.float == true then remember(window) return end
    if changes.float ~= false then return end
    if not on_floating_workspace(window) or not alive(window) or (window.fullscreen or 0) ~= 0 then return end
    local box = boxes[window.address]
    local selector = "address:" .. window.address
    safe(function()
      hl.dispatch(hl.dsp.window.float({ action = "on", window = selector }))
      if box then
        hl.dispatch(hl.dsp.window.resize({ x = math.floor(box.w), y = math.floor(box.h), relative = false, window = selector }))
        hl.dispatch(hl.dsp.window.move({ x = math.floor(box.x), y = math.floor(box.y), relative = false, window = selector }))
      end
    end)
  end)

  safe(wrap_titlebar_buttons)

  -- Super+T: numa área flutuante abre os layouts; nas outras, alterna
  -- flutuante/lado a lado como sempre.
  o.rebind("SUPER + T", "Snap layouts (floating workspace) or toggle floating", function()
    local window = safe(hl.get_active_window)
    if on_floating_workspace(window) and window.floating then
      open_layouts(window)
    else
      hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    end
  end)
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
