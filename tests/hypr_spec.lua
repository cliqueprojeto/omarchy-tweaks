-- Testes do módulo Hyprland (sistema/hypr/gcp-explorador.lua) com um `hl`
-- simulado: monitores, janelas, cliques, teclas e temporizadores.
-- Uso: lua5.4 tests/hypr_spec.lua (da raiz do repositório)
local root = arg and arg[0]:match("^(.*)/tests/") or "."
local failures, passed = 0, 0

local function check(name, cond, detail)
  if cond then passed = passed + 1 else failures = failures + 1; print("FALHOU: " .. name .. (detail and (" — " .. detail) or "")) end
end

local function new_world(flags, opts)
  opts = opts or {}
  local W = { dispatched = {}, binds = {}, events = {}, timers = {}, config = {}, keys = {}, cursor = { x = 0, y = 0 } }
  local monitors = {
    { id = 0, name = "DP-1", x = 0, y = 0, width = 1920, height = 1080, scale = 1, transform = 0, reserved = { top = 30, left = 0, right = 0, bottom = 0 } },
    { id = 1, name = "HDMI-A-1", x = 1920, y = 0, width = 2560, height = 1440, scale = 1, transform = 0, reserved = { top = 30, left = 0, right = 0, bottom = 0 } },
  }
  local workspaces = {
    { id = 1, addressable_name = "1", special = false, monitor = monitors[1] },
    { id = 2, addressable_name = "2", special = false, monitor = monitors[2] },
  }
  monitors[1].active_workspace, monitors[2].active_workspace = workspaces[1], workspaces[2]
  W.monitors, W.workspaces = monitors, workspaces
  W.windows, W.stack = {}, {}
  function W.add(address, ws, at, size, opts)
    local w = { address = address, mapped = true, hidden = false, floating = true, pinned = false, fullscreen = 0,
      workspace = workspaces[ws], monitor = workspaces[ws].monitor, at = { x = at[1], y = at[2] },
      size = { x = size[1], y = size[2] }, focus_history_id = #W.windows, pid = 100 + #W.windows, tags = {} }
    for k, v in pairs(opts or {}) do w[k] = v end
    W.windows[#W.windows + 1] = w
    W.stack[#W.stack + 1] = w
    return w
  end
  local function find(sel)
    if type(sel) == "table" then return sel end
    local addr = tostring(sel):match("^address:(.*)$") or sel
    for _, w in ipairs(W.windows) do if w.address == addr then return w end end
  end
  W.find = find
  local function set_active(w, reason)
    if W.active == w then return end
    W.active = w
    -- Histórico de foco: a ativa vira 0, as outras andam uma posição.
    for _, o in ipairs(W.windows) do if o ~= w then o.focus_history_id = o.focus_history_id + 1 end end
    if w then w.focus_history_id = 0 end
    for _, fn in ipairs(W.events["window.active"] or {}) do fn(w, reason) end
  end
  W.set_active = set_active

  local dsp = { window = {} }
  local function mk(name) return function(args) return { name = name, args = args or {} } end end
  dsp.focus = mk("focus")
  for _, n in ipairs({ "alter_zorder", "cycle_next", "bring_to_top", "tag", "center", "float", "resize", "move", "fullscreen" }) do
    dsp.window[n] = mk("window." .. n)
  end
  W.buttons, W.execs = {}, {}
  local hl = { dsp = dsp, plugin = {} }
  local function make_bars()
    return { add_button = function(spec) W.buttons[#W.buttons + 1] = spec end }
  end
  if not opts.titlebars_late then hl.plugin.hyprbars = make_bars() end
  function hl.plugin.load() hl.plugin.hyprbars = hl.plugin.hyprbars or make_bars() end
  function hl.exec_cmd(cmd) W.execs[#W.execs + 1] = cmd end
  -- Como no Hyprland com o foco seguindo o mouse: reordenar janelas reavalia
  -- o ponteiro (a de cima sob ele ganha o foco) e o foco por atalho leva o
  -- ponteiro ao centro da janela.
  local function restack(w, top)
    for i, o in ipairs(W.stack) do if o == w then table.remove(W.stack, i) break end end
    if top then W.stack[#W.stack + 1] = w else table.insert(W.stack, 1, w) end
  end
  function W.under_cursor()
    for i = #W.stack, 1, -1 do
      local w = W.stack[i]
      if w.mapped and not w.hidden and W.cursor.x >= w.at.x and W.cursor.x < w.at.x + w.size.x
        and W.cursor.y >= w.at.y and W.cursor.y < w.at.y + w.size.y then return w end
    end
  end
  function hl.dispatch(d)
    W.dispatched[#W.dispatched + 1] = d
    if W.fail_dispatch then error(W.fail_dispatch) end
    if d.name == "focus" and d.args.window then
      local w = find(d.args.window)
      set_active(w, 4)
      if opts.ffm and w then W.cursor = { x = w.at.x + w.size.x // 2, y = w.at.y + w.size.y // 2 } end
    end
    if d.name == "window.alter_zorder" then
      local w = find(d.args.window or W.active)
      if w then restack(w, d.args.mode == "top") end
      if opts.ffm then local u = W.under_cursor(); if u and u ~= W.active then set_active(u, 1) end end
    end
    if d.name == "window.float" then local w = find(d.args.window); if w then w.floating = d.args.action ~= "off" end end
    if d.name == "window.resize" then local w = find(d.args.window); if w then w.size = { x = d.args.x, y = d.args.y } end end
    if d.name == "window.move" then
      local w = find(d.args.window)
      if w and d.args.workspace then
        for _, ws in ipairs(workspaces) do
          if tostring(ws.addressable_name) == tostring(d.args.workspace) then w.workspace, w.monitor = ws, ws.monitor end
        end
      elseif w then w.at = { x = d.args.x, y = d.args.y } end
    end
    if d.name == "window.fullscreen" then local w = find(d.args.window); if w then w.fullscreen = d.args.mode == "maximized" and 1 or 2 end end
  end
  function hl.config(t) for k, v in pairs(t) do W.config[k] = v end end
  function hl.bind(key, fn, opts) W.binds[#W.binds + 1] = { key = key, fn = fn, opts = opts or {} } end
  function hl.on(ev, fn) W.events[ev] = W.events[ev] or {}; table.insert(W.events[ev], fn) end
  function hl.timer(fn, opts) W.timers[#W.timers + 1] = { fn = fn, timeout = opts.timeout } end
  function hl.get_layers() return {} end
  function hl.get_cursor_pos() return { x = W.cursor.x, y = W.cursor.y } end
  function hl.get_active_window() return W.active end
  function hl.get_window(sel) return find(sel) end
  function hl.get_monitors() return monitors end
  function hl.get_windows() return W.windows end
  function hl.get_monitor_at(p)
    for _, m in ipairs(monitors) do
      if p.x >= m.x and p.x < m.x + m.width and p.y >= m.y and p.y < m.y + m.height then return m end
    end
  end
  function hl.get_monitor_at_cursor() return hl.get_monitor_at(W.cursor) end
  function hl.get_workspace_windows(sel)
    local out = {}
    -- Como no Hyprland: na ordem de empilhamento (a de cima por último).
    for _, w in ipairs(W.stack) do if tostring(w.workspace.addressable_name) == tostring(sel) then out[#out + 1] = w end end
    return out
  end
  function hl.get_config(k) if k == "general.gaps_out" then return { top = 10, left = 10, right = 10, bottom = 10 } end end
  function hl.is_key_down(k) return W.keys[k] == true end
  W.hl = hl

  local o = { rebinds = {} }
  function o.rebind(keys, desc, fn) o.rebinds[keys] = fn end
  W.o = o

  -- Executa os temporizadores pendentes (até `ms`, em ordem).
  function W.run_timers(ms)
    for _ = 1, 200 do
      local due
      for i, t in ipairs(W.timers) do if t.timeout <= (ms or 1) then due = i break end end
      if not due then return end
      local t = table.remove(W.timers, due)
      t.fn()
    end
  end
  function W.press(x, y)
    W.cursor = { x = x, y = y }
    for _, b in ipairs(W.binds) do if b.key == "mouse:272" and not b.opts.release then b.fn() end end
  end
  function W.release(x, y)
    W.cursor = { x = x or W.cursor.x, y = y or W.cursor.y }
    for _, b in ipairs(W.binds) do if b.key == "mouse:272" and b.opts.release then b.fn() end end
  end
  function W.count(name, pred)
    local n = 0
    for _, d in ipairs(W.dispatched) do if d.name == name and (not pred or pred(d.args)) then n = n + 1 end end
    return n
  end

  -- Carrega o módulo com as chaves pedidas.
  local flags_src = "return {"
  for k, v in pairs(flags) do flags_src = flags_src .. string.format('["%s"]=%s,', k, tostring(v)) end
  flags_src = flags_src .. "}"
  local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir .. "/hypr")
  W.state_dir = opts.state_dir
  if not W.state_dir then
    W.state_dir = os.tmpname(); os.remove(W.state_dir); os.execute("mkdir -p " .. W.state_dir .. "/omarchy-tweaks")
  end
  function W.read_log()
    local f = io.open(W.state_dir .. "/omarchy-tweaks/hypr.log"); if not f then return "" end
    local t = f:read("a"); f:close(); return t
  end
  local f = assert(io.open(dir .. "/hypr/gcp-explorador-recursos.lua", "w")); f:write(flags_src); f:close()
  local env = setmetatable({ hl = hl, o = o, os = setmetatable({ getenv = function(k)
    if k == "XDG_CONFIG_HOME" then return dir end
    if k == "XDG_STATE_HOME" then return W.state_dir end
    return os.getenv(k) end }, { __index = os }) }, { __index = _G })
  local chunk = assert(loadfile(root .. "/sistema/hypr/gcp-explorador.lua", "t", env))
  W.module = chunk()
  os.execute("rm -rf " .. dir)
  return W
end

-- 1) Modo clique: follow_mouse = 2 (o ponteiro chega às janelas sem foco).
do
  local W = new_world({ ["foco-clique"] = true, ["alt-tab"] = true })
  check("click mode uses follow_mouse=2", W.config.input and W.config.input.follow_mouse == 2)
  check("click mode keeps monitor focus on click", W.config.misc and W.config.misc.mouse_move_focuses_monitor == false)
end

-- 2) Modo passar o mouse: limiar pequeno.
do
  local W = new_world({ ["foco-passar"] = true, ["foco-clique"] = true })
  check("hover uses follow_mouse=1", W.config.input.follow_mouse == 1)
  check("hover threshold is small", W.config.input.follow_mouse_threshold <= 8)
end

-- 3) Clique em outra tela não entregue pelo Hyprland: o módulo dá o foco.
do
  local W = new_world({ ["foco-clique"] = true })
  local a = W.add("a", 1, { 100, 100 }, { 800, 600 })
  local b = W.add("b", 2, { 2100, 200 }, { 900, 700 })
  W.set_active(a)
  W.dispatched = {}
  W.press(2300, 400)
  W.run_timers(1)
  check("cross-monitor click focuses window under cursor", W.active == b, "ativa: " .. tostring(W.active and W.active.address))
  check("cross-monitor click raises it", W.count("window.alter_zorder", function(x) return x.window == b end) >= 1)
end

-- 3b) Pequeno movimento do ponteiro não anula o clique.
do
  local W = new_world({ ["foco-clique"] = true })
  local a = W.add("a", 1, { 100, 100 }, { 800, 600 })
  W.set_active(a)
  W.dispatched = {}
  W.press(300, 300)
  W.cursor = { x = 304, y = 302 }
  W.run_timers(1)
  check("jittery click still raises", W.count("window.alter_zorder") >= 1)
end

-- 3c) Clique fora da janela ativa no mesmo monitor (menu do programa): nada roubado.
do
  local W = new_world({ ["foco-clique"] = true })
  local a = W.add("a", 1, { 100, 100 }, { 400, 300 })
  W.add("b", 1, { 700, 500 }, { 400, 300 })
  W.set_active(a)
  W.dispatched = {}
  W.press(800, 600)
  W.run_timers(1)
  check("same-monitor click outside active window does not force focus", W.count("focus") == 0)
end

-- 4) Foco ao passar o mouse não ergue; foco por teclado ergue.
do
  local W = new_world({ ["foco-clique"] = true, ["foco-passar"] = true })
  local a = W.add("a", 1, { 100, 100 }, { 400, 300 })
  local b = W.add("b", 1, { 300, 200 }, { 400, 300 })
  W.set_active(a, 2)
  W.dispatched = {}
  W.set_active(b, 1)
  check("hover focus does not raise", W.count("window.alter_zorder") == 0)
  W.set_active(a, 2)
  check("keyboard focus raises", W.count("window.alter_zorder") >= 1)
end

-- 5) Alt+Tab, como no Windows com tela estendida: as janelas de todos os
-- monitores, pela ordem de uso; com Alt seguro, percorre; ao soltar, volta.
do
  local W = new_world({ ["alt-tab"] = true, ["foco-clique"] = true })
  local a = W.add("a", 1, { 0, 40 }, { 400, 300 })
  local b = W.add("b", 2, { 2000, 40 }, { 400, 300 }) -- outro monitor
  local d = W.add("d", 1, { 900, 40 }, { 400, 300 })
  local c = W.add("c", 1, { 500, 40 }, { 400, 300 })
  W.set_active(a); W.set_active(d); W.set_active(b); W.set_active(c) -- recente: c, b, d, a
  W.cursor = { x = 700, y = 500 }
  W.keys.Alt_L = true
  W.o.rebinds["ALT + TAB"]()
  check("first Alt+Tab goes to the previous window, even on the other monitor", W.active == b, W.active and W.active.address)
  W.run_timers(200) -- Alt ainda seguro: a sequência continua
  W.o.rebinds["ALT + TAB"]()
  check("second Tab while holding Alt goes further back", W.active == d, W.active and W.active.address)
  W.keys.Alt_L = false
  W.run_timers(200)
  W.keys.Alt_L = true
  W.o.rebinds["ALT + TAB"]()
  check("after releasing Alt, Alt+Tab returns to the last window", W.active == b, W.active and W.active.address)
  W.keys.Alt_L = false
  W.run_timers(200)
  W.o.rebinds["ALT + SHIFT + TAB"]()
  check("Alt+Shift+Tab goes the other way", W.active ~= nil)
end

-- 5a) Janelas atrás de uma maximizada (accepts_input = false) entram no
-- Alt+Tab e vêm para a frente.
do
  local W = new_world({ ["alt-tab"] = true, ["foco-clique"] = true })
  local back = W.add("back", 1, { 100, 100 }, { 600, 400 }, { accepts_input = false })
  local max = W.add("max", 1, { 0, 30 }, { 1920, 1050 }, { fullscreen = 1 })
  W.set_active(back); W.set_active(max)
  W.o.rebinds["ALT + TAB"]()
  check("window behind a maximized one is reachable", W.active == back, W.active and W.active.address)
  check("and comes to the front", W.stack[#W.stack] == back, W.stack[#W.stack].address)
end

-- 5b) Alt+Tab ignora janelas minimizadas/ocultas e de áreas não visíveis.
do
  local W = new_world({ ["alt-tab"] = true })
  local a = W.add("a", 1, { 0, 40 }, { 400, 300 })
  local hidden = W.add("h", 1, { 0, 40 }, { 400, 300 }, { hidden = true })
  W.set_active(hidden); W.set_active(a)
  W.o.rebinds["ALT + TAB"]()
  check("Alt+Tab skips hidden windows", W.active == a)
end

-- 6) Encaixe nas bordas.
do
  local W = new_world({ ["foco-clique"] = true, ["janelas-livres"] = true })
  local a = W.add("a", 1, { 400, 300 }, { 800, 500 })
  W.set_active(a)
  W.press(600, 310)        -- barra de título / topo da janela
  W.run_timers(1)
  a.at = { x = 50, y = 250 } -- o arraste moveu a janela
  W.dispatched = {}
  W.release(2, 500)        -- solta na borda esquerda
  W.run_timers(1)
  check("drop on left edge resizes to half width", W.count("window.resize", function(x) return x.x < 960 and x.x > 900 end) == 1)
  check("drop on left edge moves to the left", W.count("window.move", function(x) return x.x == 10 end) == 1)

  -- Desencaixar: arrastar de novo para o meio devolve o tamanho.
  W.press(200, 300); W.run_timers(1)
  a.at = { x = a.at.x + 300, y = a.at.y + 100 }
  W.dispatched = {}
  W.release(700, 600); W.run_timers(1)
  check("dragging away restores size", W.count("window.resize", function(x) return x.x == 800 end) == 1)

  -- Topo = maximizar.
  W.press(500, 400); W.run_timers(1)
  a.at = { x = a.at.x + 50, y = 40 }
  W.dispatched = {}
  W.release(900, 1); W.run_timers(1)
  check("drop on top edge maximizes", W.count("window.fullscreen", function(x) return x.mode == "maximized" end) == 1)
end

-- 6b) Redimensionar pela borda não encaixa.
do
  local W = new_world({ ["foco-clique"] = true, ["janelas-livres"] = true })
  local a = W.add("a", 1, { 400, 300 }, { 800, 500 })
  W.set_active(a)
  W.press(600, 310); W.run_timers(1)
  a.at = { x = 5, y = 300 }; a.size = { x = 1195, y = 500 }
  W.dispatched = {}
  W.release(2, 500); W.run_timers(1)
  check("resize ending at edge does not snap", W.count("window.resize") == 0 and W.count("window.fullscreen") == 0)
end

-- 6c) Sem a chave, nada de encaixe.
do
  local W = new_world({ ["foco-clique"] = true })
  local a = W.add("a", 1, { 400, 300 }, { 800, 500 })
  W.set_active(a)
  W.press(600, 310); W.run_timers(1)
  a.at = { x = 50, y = 250 }
  W.dispatched = {}
  W.release(2, 500); W.run_timers(1)
  check("no snapping when feature is off", W.count("window.resize") == 0)
end

-- 7) Área flutuante não vira lado a lado.
do
  local W = new_world({ ["foco-clique"] = true, ["janelas-livres"] = true })
  local a = W.add("a", 1, { 400, 300 }, { 800, 500 }, { tags = { "omarchy-floating-workspace" } })
  W.set_active(a)
  a.floating = false
  W.dispatched = {}
  for _, fn in ipairs(W.events["window.update_state"]) do fn(a, { float = false }) end
  check("tiling on floating workspace is undone", W.count("window.float", function(x) return x.action == "on" end) == 1)
  check("window goes back to its place", W.count("window.move", function(x) return x.x == 400 and x.y == 300 end) == 1)

  -- Omarchy tirou a marca (a área passou a Mosaico/Rolagem): respeitado.
  local b = W.add("b", 1, { 0, 40 }, { 300, 300 })
  b.floating = false
  W.dispatched = {}
  for _, fn in ipairs(W.events["window.update_state"]) do fn(b, { float = false }) end
  check("tiling by Omarchy's workspace mode is respected", W.count("window.float") == 0)

  -- Super+T numa área flutuante: abre os layouts.
  a.floating = true
  W.set_active(a)
  W.execs = {}
  W.dispatched = {}
  W.o.rebinds["SUPER + T"]()
  check("Super+T on floating workspace opens snap layouts", W.execs[1] == "gcp-explorador encaixe-menu a", tostring(W.execs[1]))
  check("Super+T on floating workspace does not tile", W.count("window.float") == 0)
  -- Em área lado a lado: alterna como sempre.
  W.set_active(b)
  W.dispatched = {}
  W.o.rebinds["SUPER + T"]()
  check("Super+T elsewhere toggles floating", W.count("window.float", function(x) return x.action == "toggle" end) == 1)
end

-- 7b) O botão de lado a lado da barra de título vira o de layouts.
do
  local W = new_world({ ["janelas-livres"] = true, ["foco-clique"] = true }, { titlebars_late = true })
  -- O Omarchy carrega o plugin e registra os botões depois do módulo.
  W.hl.plugin.load("/usr/lib/omarchy-hyprland-titlebars/titlebars.so")
  W.hl.plugin.hyprbars.add_button({ icon = "×", shape = "close", action = "close" })
  W.hl.plugin.hyprbars.add_button({ icon = "◫", shape = "tile", action = "omarchy-hyprland-window-tile %WINDOW%" })
  local tile = W.buttons[2]
  check("close button untouched", W.buttons[1].shape == "close")
  check("tile button opens layouts, keeping the native vector icon", tile and tile.shape == "tile" and tile.action == "gcp-explorador encaixe-menu %WINDOW%",
    tile and (tile.shape .. " " .. tile.action))
end

-- 7c) Sem a chave, o botão de lado a lado fica.
do
  local W = new_world({ ["foco-clique"] = true }, { titlebars_late = true })
  W.hl.plugin.load("x")
  W.hl.plugin.hyprbars.add_button({ icon = "◫", shape = "tile", action = "omarchy-hyprland-window-tile %WINDOW%" })
  check("feature off keeps tile button", W.buttons[1].shape == "tile")
end

-- 8) Nenhuma chave: nada de binds de mouse, Alt+Tab padrão.
do
  local W = new_world({})
  check("no flags: no mouse binds", #W.binds == 0)
  check("no flags: default Alt+Tab", W.o.rebinds["ALT + TAB"] ~= nil)
end

-- 5b) Janela maximizada: Alt+Tab e clique a trazem à frente das flutuantes.
do
  local W = new_world({ ["alt-tab"] = true, ["foco-clique"] = true })
  local chrome = W.add("chrome", 1, { 0, 30 }, { 1920, 1050 }, { fullscreen = 1 })
  local term = W.add("term", 1, { 300, 200 }, { 600, 400 })
  local dialog = W.add("dlg", 1, { 700, 300 }, { 300, 200 }, { pid = chrome.pid, tags = { "gcp-dialog" } })
  W.set_active(chrome); W.set_active(term) -- o terminal subiu por cima do Chrome
  W.dispatched = {}
  W.keys.Alt_L = true
  W.o.rebinds["ALT + TAB"]()
  check("Alt+Tab to maximized window focuses it", W.active == chrome, W.active and W.active.address)
  check("floating window over it goes down", W.count("window.alter_zorder", function(a) return a.window == term and a.mode == "bottom" end) >= 1)
  check("maximized app's own dialog stays above", W.count("window.alter_zorder", function(a) return a.window == dialog and a.mode == "bottom" end) == 0)
  W.keys.Alt_L = false
  W.run_timers(200)
  W.dispatched = {}
  W.keys.Alt_L = true
  W.o.rebinds["ALT + TAB"]()
  check("Alt+Tab back to the floating window raises it", W.active == term
    and W.count("window.alter_zorder", function(a) return a.window == term and a.mode == "top" end) >= 1)
end

-- 5c) Foco seguindo o mouse: reordenar as janelas faz o Hyprland reavaliar o
-- ponteiro. O Alt+Tab não pode perder a janela escolhida nem a sequência.
for _, mode in ipairs({ { ["foco-passar"] = true }, { ["foco-clique"] = true } }) do
  local flags = { ["alt-tab"] = true }
  for k, v in pairs(mode) do flags[k] = v end
  local label = next(mode)
  local W = new_world(flags, { ffm = true })
  local a = W.add("a", 1, { 100, 100 }, { 800, 600 })
  local b = W.add("b", 1, { 150, 120 }, { 800, 600 })
  local c = W.add("c", 1, { 200, 140 }, { 800, 600 })
  W.set_active(a); W.set_active(b); W.set_active(c) -- c por cima, depois b, depois a
  W.cursor = { x = 600, y = 400 } -- sobre as três
  W.keys.Alt_L = true
  W.o.rebinds["ALT + TAB"]()
  check(label .. ": Alt+Tab keeps the chosen window focused", W.active == b, W.active and W.active.address)
  check(label .. ": chosen window ends on top", W.stack[#W.stack] == b, W.stack[#W.stack].address)
  W.run_timers(200)
  W.o.rebinds["ALT + TAB"]()
  check(label .. ": holding Alt continues the sequence", W.active == a, W.active and W.active.address)
  check(label .. ": that window ends on top", W.stack[#W.stack] == a)
  W.keys.Alt_L = false
  W.run_timers(200)
  W.keys.Alt_L = true
  W.o.rebinds["ALT + TAB"]()
  check(label .. ": next Alt+Tab returns to the previous window", W.active == b, W.active and W.active.address)
end

-- 5c') Maximizada atrás de duas flutuantes, com o foco seguindo o mouse:
-- baixar uma flutuante deixava a outra sob o ponteiro tomar o foco.
do
  local W = new_world({ ["alt-tab"] = true, ["foco-passar"] = true }, { ffm = true })
  local chrome = W.add("chrome", 1, { 0, 30 }, { 1920, 1050 }, { fullscreen = 1 })
  local t1 = W.add("t1", 1, { 600, 300 }, { 700, 500 })
  local t2 = W.add("t2", 1, { 650, 350 }, { 700, 500 })
  W.set_active(chrome); W.set_active(t1); W.set_active(t2)
  W.cursor = { x = 960, y = 560 }
  W.keys.Alt_L = true
  W.o.rebinds["ALT + TAB"]()
  W.run_timers(200)
  W.o.rebinds["ALT + TAB"]()
  check("maximized window reached through floating ones keeps focus", W.active == chrome, W.active and W.active.address)
  check("floating windows went below it", W.stack[#W.stack] == chrome, W.stack[#W.stack].address)
end

-- 5d) Clique em outro monitor sem o foco entregue: vai para a janela de
-- cima da pilha sob o ponteiro, não para a usada por último.
do
  local W = new_world({ ["foco-clique"] = true })
  local front = W.add("front", 2, { 2000, 100 }, { 800, 600 })
  local behind = W.add("behind", 2, { 2000, 100 }, { 1000, 700 })
  local here = W.add("here", 1, { 100, 100 }, { 400, 300 })
  W.set_active(front); W.set_active(behind); W.set_active(here) -- behind usada mais recentemente
  W.stack = { behind, front, here } -- mas front desenhada por cima dela
  W.press(2300, 300)
  W.run_timers(1)
  check("cross-monitor click picks the topmost window", W.active == front, W.active and W.active.address)
end

-- 5f) "Salvar como" do navegador (seletor do portal, outro processo): sobe
-- junto com o navegador, mesmo maximizado, e não com outra janela.
do
  local function emit(W, ev, ...) for _, fn in ipairs(W.events[ev] or {}) do fn(...) end end
  local W = new_world({ ["foco-clique"] = true, ["alt-tab"] = true })
  local browser = W.add("browser", 1, { 0, 30 }, { 1920, 1050 })
  local other = W.add("other", 1, { 200, 200 }, { 600, 400 })
  W.set_active(other); W.set_active(browser)
  local chooser = W.add("chooser", 1, { 400, 200 }, { 900, 600 }, { class = "folio-chooser", tags = { "gcp-dialog" } })
  emit(W, "window.open", chooser); W.set_active(chooser)
  W.set_active(other)
  W.set_active(browser)
  check("browser click keeps its Save dialog on top", W.stack[#W.stack] == chooser, W.stack[#W.stack].address)
  W.set_active(other)
  check("another app comes over the dialog", W.stack[#W.stack] == other, W.stack[#W.stack].address)
  browser.fullscreen = 1
  W.set_active(browser)
  check("maximized browser keeps its dialog above", W.stack[#W.stack] == chooser and W.count("window.alter_zorder", function(a) return a.window == chooser and a.mode == "bottom" end) == 0)
end

-- 5e) Falha inesperada: o atalho cai no Alt+Tab do Omarchy e fica registrado.
do
  local W = new_world({ ["alt-tab"] = true })
  W.add("a", 1, { 0, 40 }, { 400, 300 })
  W.cursor = { x = 700, y = 500 }
  W.monitors[1].active_workspace = setmetatable({}, { __index = function() error("objeto inválido") end })
  W.o.rebinds["ALT + TAB"]()
  check("error falls back to the default cycle", W.count("window.cycle_next") == 1)
  check("error is logged", W.read_log():find("alt-tab", 1, true) ~= nil, W.read_log())
end

-- 25) Duas maximizadas na mesma área: a desalojada fica do tamanho da tela e
-- volta a ser maximizada ao receber o foco.
do
  local function emit(W, ev, ...) for _, fn in ipairs(W.events[ev] or {}) do fn(...) end end
  local W = new_world({ ["janelas-livres"] = true, ["foco-clique"] = true })
  local a = W.add("a", 1, { 300, 200 }, { 700, 500 }, { class = "pwa" })
  local b = W.add("b", 1, { 500, 300 }, { 600, 400 }, { class = "app" })
  a.fullscreen, a.at, a.size = 1, { x = 10, y = 40 }, { x = 1900, y = 1030 }
  emit(W, "window.fullscreen", a); W.run_timers(50)
  -- O Hyprland maximiza b e devolve a ao tamanho de antes.
  b.fullscreen, b.at, b.size = 1, { x = 10, y = 40 }, { x = 1900, y = 1030 }
  a.fullscreen, a.at, a.size = 0, { x = 300, y = 200 }, { x = 700, y = 500 }
  W.dispatched = {}
  emit(W, "window.fullscreen", a); emit(W, "window.fullscreen", b); W.run_timers(50)
  check("displaced maximized window keeps filling the screen", a.size.x == 1900 and a.at.y == 40, a.size.x .. "@" .. a.at.y)
  W.dispatched = {}
  W.set_active(a)
  check("focused again: maximized for real", a.fullscreen == 1)
  check("restore size kept for the restore button",
    W.count("window.resize", function(x) return x.x == 700 and x.y == 500 end) == 1)
  -- O usuário restaura a de verdade: nada de reserva.
  W.set_active(b); W.run_timers(50)
  a.fullscreen, a.at, a.size = 0, { x = 300, y = 200 }, { x = 700, y = 500 }
  b.fullscreen = 0
  W.dispatched = {}
  emit(W, "window.fullscreen", a); W.run_timers(50)
  check("restored by the user: stays restored", W.count("window.resize") == 0)
end

-- 24) Janelas reabrem com o último tamanho e lugar.
do
  local function emit(W, ev, ...) for _, fn in ipairs(W.events[ev] or {}) do fn(...) end end
  local W = new_world({ ["lembrar-tamanho"] = true })
  local a = W.add("a", 1, { 300, 200 }, { 900, 600 }, { class = "editor", title = "Documento" })
  emit(W, "window.open", a); W.set_active(a)
  a.at, a.size = { x = 120, y = 90 }, { x = 1000, y = 700 } -- o usuário mudou
  W.release(500, 500); W.run_timers(1)
  emit(W, "window.close", a); a.mapped = false
  local log = io.open(W.state_dir .. "/omarchy-tweaks/janelas.tsv"):read("a")
  check("size is saved on close, with its monitor", log:find("editor\tDP-1\t120\t90\t1000\t700\t0", 1, true) ~= nil, log)

  local b = W.add("b", 1, { 460, 240 }, { 800, 500 }, { class = "editor" })
  W.dispatched = {}
  emit(W, "window.open", b)
  check("reopens with the saved size", b.size.x == 1000 and b.size.y == 700, b.size.x .. "x" .. b.size.y)
  check("reopens in the saved place", b.at.x == 120 and b.at.y == 90, b.at.x .. "," .. b.at.y)

  local c = W.add("c", 1, { 460, 240 }, { 800, 500 }, { class = "editor" })
  W.dispatched = {}
  emit(W, "window.open", c)
  check("an extra window of an open app opens as usual", W.count("window.resize") == 0)

  local dlg = W.add("d", 1, { 700, 400 }, { 400, 200 }, { class = "dlgapp", tags = { "gcp-dialog" } })
  emit(W, "window.open", dlg); W.set_active(dlg); emit(W, "window.close", dlg)
  local saved = io.open(W.state_dir .. "/omarchy-tweaks/janelas.tsv"):read("a")
  check("dialogs are not remembered", not saved:find("dlgapp", 1, true))

  -- Maximizada ao fechar: reabre maximizada. Novo carregamento lê o arquivo.
  b.fullscreen = 1; emit(W, "window.update_state", b, { fullscreen = true })
  c.mapped = false; emit(W, "window.close", c)
  emit(W, "window.close", b); b.mapped = false
  local W2 = new_world({ ["lembrar-tamanho"] = true }, { state_dir = W.state_dir })
  local e = W2.add("e", 1, { 0, 40 }, { 640, 480 }, { class = "editor" })
  emit(W2, "window.open", e)
  check("closed maximized: reopens maximized", e.fullscreen == 1)
  check("saved size survives a restart", W2.count("window.resize", function(x) return x.x == 1000 and x.y == 700 end) == 1)

  -- Lugar guardado fora do monitor onde abriu: centraliza nele.
  local W3 = new_world({ ["lembrar-tamanho"] = true })
  local f = W3.add("f", 1, { 0, 40 }, { 640, 480 }, { class = "viewer" })
  emit(W3, "window.open", f); W3.set_active(f)
  f.at = { x = 2100, y = 100 }; f.size = { x = 3000, y = 900 }
  emit(W3, "window.close", f); f.mapped = false
  local g = W3.add("g", 1, { 0, 40 }, { 640, 480 }, { class = "viewer" })
  emit(W3, "window.open", g)
  check("saved place on another monitor: fits and centers on this one",
    g.size.x == 1920 and g.at.x == 0 and g.at.y >= 30, g.size.x .. "@" .. g.at.x .. "," .. g.at.y)

  -- Fechada no outro monitor (tela estendida): reabre nele, mesmo com o
  -- foco neste, no mesmo lugar relativo.
  local W5 = new_world({ ["lembrar-tamanho"] = true })
  local h = W5.add("h", 2, { 2000, 40 }, { 640, 480 }, { class = "mail" })
  emit(W5, "window.open", h); W5.set_active(h)
  h.at, h.size = { x = 2300, y = 200 }, { x = 900, y = 600 }
  emit(W5, "window.close", h); h.mapped = false
  local i = W5.add("i", 1, { 600, 300 }, { 640, 480 }, { class = "mail" })
  emit(W5, "window.open", i)
  check("reopens on the monitor where it was closed", i.monitor == W5.monitors[2], tostring(i.monitor and i.monitor.id))
  check("same place on that monitor", i.at.x == 2300 and i.at.y == 200 and i.size.x == 900, i.at.x .. "," .. i.at.y)
  W5.run_timers(300)
  check("checks after opening keep it there", i.at.x == 2300 and i.at.y == 200, i.at.x .. "," .. i.at.y)

  -- Arquivo antigo (coordenadas absolutas): convertido para monitor + relativo.
  local dir6 = os.tmpname(); os.remove(dir6); os.execute("mkdir -p " .. dir6 .. "/omarchy-tweaks")
  local old = io.open(dir6 .. "/omarchy-tweaks/janelas.tsv", "w"); old:write("notes\t2100\t300\t700\t500\t0\n"); old:close()
  local W6 = new_world({ ["lembrar-tamanho"] = true }, { state_dir = dir6 })
  local j = W6.add("j", 1, { 0, 40 }, { 640, 480 }, { class = "notes" })
  emit(W6, "window.open", j)
  check("old store format: reopens on its monitor", j.monitor == W6.monitors[2] and j.at.x == 2100 and j.at.y == 300,
    tostring(j.monitor and j.monitor.id) .. "@" .. j.at.x .. "," .. j.at.y)

  local W4 = new_world({})
  check("feature off: no window.open handler", W4.events["window.open"] == nil)
end

print(string.format("%d testes, %d falhas", passed + failures, failures))
os.exit(failures == 0 and 0 or 1)
