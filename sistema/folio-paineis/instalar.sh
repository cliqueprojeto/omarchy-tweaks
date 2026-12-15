#!/bin/bash
# Omarchy Tweaks — interface local do Folio (Files) e do seletor do portal.
# Instala só na conta do usuário; nada em /usr. Faz backup e gera RESTAURAR.sh.
# Uso: instalar.sh [--sem-backup | --somente-ui]
set -euo pipefail

P="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
LIBDIR="$HOME/.local/lib/gcp-folio"
BINDIR="$CONFIG_HOME/omarchy/gcp-folio/bin"
DBUSDIR="$DATA_HOME/dbus-1/services"
LUA="$CONFIG_HOME/hypr/gcp-folio.lua"
HYPRLAND="$CONFIG_HOME/hypr/hyprland.lua"
REQUIRE='require("hypr.gcp-folio")'

qml=(GcpTagMenu.qml GcpTagResults.qml GcpListHeader.qml GcpFolderTabs.qml GcpColorDialog.qml GcpPermissionsDialog.qml GcpIconDialog.qml)
assinatura() {
  (cd "$P" && sha256sum -- gcp-folio-ui.cpp gcp-folio-ui.map gcp-folio-tags.h gcp-folio-files.h gcp-folio-recursos.h gerar-ui.py folio instalar.sh "${qml[@]}") \
    | sha256sum | cut -d ' ' -f 1
}
if [[ ${1:-} == --assinatura ]]; then
  assinatura
  exit
fi

tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

# Prepare toda a interface antes de escrever na instalação em uso.
install -m644 "$P/gerar-ui.py" "${qml[@]/#/$P/}" "$tmp/"
assinatura >"$tmp/assinatura"
XDG_CACHE_HOME="$tmp/cache" python3 -I "$tmp/gerar-ui.py" >/dev/null
qt_libexec="$(pkg-config --variable=libexecdir Qt6Core)"
"$qt_libexec/moc" "$P/gcp-folio-tags.h" -o "$tmp/moc_gcp-folio-tags.cpp"
"$qt_libexec/moc" "$P/gcp-folio-files.h" -o "$tmp/moc_gcp-folio-files.cpp"
"$qt_libexec/moc" "$P/gcp-folio-recursos.h" -o "$tmp/moc_gcp-folio-recursos.cpp"
g++ -O2 -shared -fPIC -Wl,--version-script="$P/gcp-folio-ui.map" \
  -o "$tmp/libgcp-folio-ui.so" "$P/gcp-folio-ui.cpp" "$tmp/moc_gcp-folio-tags.cpp" "$tmp/moc_gcp-folio-files.cpp" "$tmp/moc_gcp-folio-recursos.cpp" \
  $(pkg-config --cflags --libs Qt6Qml Qt6Gui) -ldl
alvos=(
  "$LIBDIR/libgcp-folio-ui.so"
  "$LIBDIR/gerar-ui.py"
  "$LIBDIR/assinatura"
  "${qml[@]/#/$LIBDIR/}"
)
if [[ ${1:-} != --somente-ui ]]; then
  alvos+=(
  "$BINDIR/folio"
  "$LUA"
  "$DBUSDIR/org.freedesktop.FileManager1.service"
  "$DBUSDIR/org.freedesktop.impl.portal.desktop.folio.service"
  "$HYPRLAND"
  "$DATA_HOME/applications/folio.desktop"
  "$DATA_HOME/applications/folio-chooser.desktop"
  )
elif [[ ! -x "$BINDIR/folio" || ! -f "$LIBDIR/libgcp-folio-ui.so" ]]; then
  echo "O lançador do Folio ainda não está instalado." >&2
  exit 1
fi

mkdir -p "$STATE_HOME/omarchy-tweaks"
# Trava na pasta de estado do próprio usuário, conferida antes de abrir.
trava="$STATE_HOME/omarchy-tweaks/instalar-folio.lock"
[[ -O $STATE_HOME/omarchy-tweaks && ! -L $STATE_HOME/omarchy-tweaks ]] || { echo "A pasta de estado precisa ser sua." >&2; exit 1; }
if [[ -L $trava || ( -e $trava && ! -f $trava ) ]]; then rm -f -- "$trava"; fi
exec {folio_lock}>>"$trava"
flock -w 300 "$folio_lock" || { echo "Outra instalação do Files está em andamento." >&2; exit 1; }

if [[ ${1:-} != --sem-backup ]]; then
  B="$STATE_HOME/omarchy-tweaks/backups/$(date +%Y%m%d-%H%M%S)-folio-paineis"
  mkdir -p "$B"
  : >"$B/ausentes.txt"
  for f in "${alvos[@]}"; do
    if [[ -e $f ]]; then
      install -Dm644 "$f" "$B/arquivos$f"
    else
      echo "$f" >>"$B/ausentes.txt"
    fi
  done
  cat >"$B/RESTAURAR.sh" <<'EOF'
#!/bin/bash
# Restaura a instalação anterior da interface local do Folio.
set -e
B="$(dirname "$(readlink -f "$0")")"
while read -r f; do [[ -n $f ]] && rm -f "$f"; done <"$B/ausentes.txt"
if [[ -d $B/arquivos ]]; then
  (cd "$B/arquivos" && find . -type f) | while read -r rel; do
    dst="/${rel#./}"; install -Dm644 "$B/arquivos/${rel#./}" "$dst"
    [[ $dst == */bin/folio ]] && chmod +x "$dst"
  done
fi
if [[ -d $B/arquivos && -n $(find "$B/arquivos" -name hyprland.lua -print -quit) ]]; then
  command -v hyprctl >/dev/null && hyprctl reload >/dev/null 2>&1 || true
fi
echo "Restaurado. Feche e abra o Files (Folio) para carregar a versão anterior."
EOF
  chmod +x "$B/RESTAURAR.sh"
  echo "Backup: $B"
fi

# 1) Biblioteca que troca os arquivos QML ajustados e os componentes locais.
install -d "$LIBDIR"
for f in "${qml[@]}" libgcp-folio-ui.so assinatura gerar-ui.py; do
  install -m644 "$tmp/$f" "$LIBDIR/$f.novo"
  mv -f "$LIBDIR/$f.novo" "$LIBDIR/$f"
done
if [[ ${1:-} == --somente-ui ]]; then
  # O lançador também é do plugin: acompanha a versão.
  install -Dm755 "$P/folio" "$BINDIR/folio.novo" && mv -f "$BINDIR/folio.novo" "$BINDIR/folio"
  echo "Interface do Folio atualizada."
  exit
fi

# 2) Comando `folio` à frente de /usr/bin no PATH da sessão.
install -Dm755 "$P/folio" "$BINDIR/folio"
install -Dm644 "$P/gcp-folio.lua" "$LUA"
grep -qxF "$REQUIRE" "$HYPRLAND" || printf '\n-- Omarchy Tweaks: Files (Folio) com divisórias arrastáveis.\n%s\n' "$REQUIRE" >>"$HYPRLAND"

# 3) Serviços D-Bus do Folio (gerenciador de arquivos e seletor do portal).
install -d "$DBUSDIR"
# "Mostrar na pasta" (org.freedesktop.FileManager1): gerado, nunca copiado. O
# Folio 0.8.7 instala o dele como org.omarchy.folio.FileManager1.service, e o
# nome antigo pertence a outros gerenciadores (Nautilus, Thunar), que abririam
# no lugar do Folio. Se "Files em todo o sistema" já criou o seu, ele fica.
if ! grep -qs '^# Omarchy Tweaks: files-padrao' "$DBUSDIR/org.freedesktop.FileManager1.service"; then
  printf '[D-BUS Service]\nName=org.freedesktop.FileManager1\nExec=%s --file-manager-service\n' "$BINDIR/folio" \
    >"$DBUSDIR/org.freedesktop.FileManager1.service"
fi
svc=org.freedesktop.impl.portal.desktop.folio.service
if [[ -f /usr/share/dbus-1/services/$svc ]]; then
  sed "s|^Exec=/usr/bin/folio|Exec=$BINDIR/folio|; s|^Exec=folio|Exec=$BINDIR/folio|" "/usr/share/dbus-1/services/$svc" >"$DBUSDIR/$svc"
fi

# 4) Lançador de aplicativos, dock e gtk-launch: atalhos com o caminho completo,
#    para valer também em processos abertos antes da mudança no PATH.
install -d "$DATA_HOME/applications"
for desk in folio.desktop folio-chooser.desktop; do
  src="/usr/share/applications/$desk"
  [[ -f $src ]] || continue
  { echo "# Omarchy Tweaks: cópia de $src chamando o lançador com divisórias arrastáveis."
    sed -E "s|^(Try)?Exec=folio( \|$)|\1Exec=$BINDIR/folio\2|" "$src"; } >"$DATA_HOME/applications/$desk"
done
update-desktop-database "$DATA_HOME/applications" >/dev/null 2>&1 || true
# O dbus-broker só vê serviços novos ou trocados quando relê a configuração.
busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus ReloadConfig >/dev/null 2>&1 || true

# Sessão atual: PATH novo para os próximos programas abertos.
if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
  hyprctl reload >/dev/null
  novo="$BINDIR:$(systemctl --user show-environment | sed -n 's/^PATH=//p' | tr ':' '\n' | grep -vxF "$BINDIR" | paste -sd:)"
  systemctl --user set-environment "PATH=$novo"
  dbus-update-activation-environment "PATH=$novo" >/dev/null 2>&1 || true
fi
echo "Instalado. Feche todas as janelas do Files (Folio) e abra de novo para usar."
