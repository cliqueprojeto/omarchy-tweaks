-- Omarchy Tweaks: o comando `folio` deste diretório abre o Files com as
-- divisórias arrastáveis; fica à frente de /usr/bin no PATH da sessão.
local path = assert(os.getenv("PATH"))
local folioBin = assert(os.getenv("HOME")) .. "/.config/omarchy/gcp-folio/bin"
local entries = { folioBin }
for entry in path:gmatch("[^:]+") do
  if entry ~= folioBin then
    table.insert(entries, entry)
  end
end
hl.env("PATH", table.concat(entries, ":"))
