#!/usr/bin/env bash
# Testes de bin/files-padrao num sistema simulado (PCManFM padrão para pastas,
# Nautilus com o próprio serviço "Mostrar na pasta").
# Uso: bash tests/files_padrao_test.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" XDG_STATE_HOME="$T/home/.local/state"
export XDG_DATA_DIRS="$T/usr/share"
mkdir -p "$T/usr/share/applications" "$T/usr/share/dbus-1/services" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME/applications" "$T/stub"
export PATH="$T/stub:$PATH"

# systemctl e busctl simulados: nada toca a sessão real. O "dono" do serviço
# FileManager1 vem de $T/dono (vazio = ninguém).
: >"$T/dono"
cat >"$T/stub/systemctl" <<EOF
#!/bin/sh
echo "\$*" >>"$T/systemctl.log"
case "\$*" in *is-enabled*) tail -n 50 "$T/systemctl.log" | grep -E -- '^--user (enable|disable) ' | tail -1 | grep -q enable && echo enabled ;; esac
exit 0
EOF
cat >"$T/stub/busctl" <<EOF
#!/bin/sh
case "\$*" in *status*) [ -s "$T/dono" ] && cat "$T/dono" ;; esac
exit 0
EOF
chmod +x "$T/stub/systemctl" "$T/stub/busctl"
UNI="$XDG_CONFIG_HOME/systemd/user/omarchy-tweaks-files.service"

FP="$RAIZ/bin/files-padrao"
A="$XDG_DATA_HOME/applications"
SVC="$XDG_DATA_HOME/dbus-1/services/org.freedesktop.FileManager1.service"
falhas=0
ok() { if eval "$2"; then echo "ok    $1"; else echo "FALHA $1"; falhas=$((falhas + 1)); fi; }

ent() { # ent <arquivo> <categorias> <mime>
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s %%U\nCategories=%s\nMimeType=%s\n' "${1%.desktop}" "${1%.desktop}" "$2" "$3" >"$T/usr/share/applications/$1"
}
ent pcmanfm.desktop "System;FileTools;FileManager;" "inode/directory;"
ent org.gnome.Nautilus.desktop "GNOME;GTK;Utility;Core;FileManager;" "inode/directory;application/x-7z-compressed;"
ent folio.desktop "System;FileManager;" "inode/directory;"
ent code.desktop "Development;IDE;" "text/plain;inode/directory;"
ent org.kde.ark.desktop "Utility;Archiving;" "application/zip;"
printf '[D-BUS Service]\nName=org.freedesktop.FileManager1\nExec=/usr/bin/nautilus --gapplication-service\n' >"$T/usr/share/dbus-1/services/org.freedesktop.FileManager1.service"
# Uma cópia do serviço do Nautilus na conta, como a versão anterior do plugin fazia.
mkdir -p "${SVC%/*}"; cp "$T/usr/share/dbus-1/services/org.freedesktop.FileManager1.service" "$SVC"
# Atalho próprio do usuário para o Nautilus: não pode ser sobrescrito.
printf '[Desktop Entry]\nType=Application\nName=Meu Nautilus\nExec=nautilus\n' >"$A/org.gnome.Nautilus.desktop"
cat >"$XDG_CONFIG_HOME/mimeapps.list" <<'EOF'
[Default Applications]
text/html=chromium.desktop
inode/directory=pcmanfm.desktop

[Added Associations]
inode/directory=pcmanfm.desktop;code.desktop;
EOF
cp "$XDG_CONFIG_HOME/mimeapps.list" "$T/mime.antes"
printf '[Default Applications]\nx-scheme-handler/https=omarchy-browser.desktop\ninode/directory=pcmanfm.desktop\n' >"$XDG_CONFIG_HOME/hyprland-mimeapps.list"
cp "$XDG_CONFIG_HOME/hyprland-mimeapps.list" "$T/hypr.antes"
printf '#!/bin/sh\necho folio-original\n' >"$T/folio"; chmod +x "$T/folio"
mkdir -p "$XDG_CONFIG_HOME/omarchy/gcp-folio/bin" "$HOME/.local/lib/gcp-folio"
cp "$T/folio" "$XDG_CONFIG_HOME/omarchy/gcp-folio/bin/folio"
: >"$HOME/.local/lib/gcp-folio/libgcp-folio-ui.so"
LANC="$XDG_CONFIG_HOME/omarchy/gcp-folio/bin/folio"

"$FP" ligar >/dev/null; ok "ligar: sai com sucesso" "[[ $? == 0 ]]"
ok "serviço: Mostrar na pasta inicia o Folio com os ajustes" "grep -qx 'Exec=$LANC --file-manager-service' '$SVC'"
ok "serviço: cópia do Nautilus substituída" "! grep -q nautilus '$SVC'"
ok "mime: pastas abrem no Folio" "grep -qx 'inode/directory=folio.desktop' '$XDG_CONFIG_HOME/mimeapps.list'"
ok "mime: outras chaves intactas" "grep -qx 'text/html=chromium.desktop' '$XDG_CONFIG_HOME/mimeapps.list' && grep -qx 'inode/directory=pcmanfm.desktop;code.desktop;' '$XDG_CONFIG_HOME/mimeapps.list'"
ok "mime: uma linha só de padrão" "[[ \$(grep -c '^inode/directory=folio.desktop' '$XDG_CONFIG_HOME/mimeapps.list') == 1 ]]"
ok "lista do Hyprland (lida antes): pastas no Folio" "grep -qx 'inode/directory=folio.desktop' '$XDG_CONFIG_HOME/hyprland-mimeapps.list' && grep -qx 'x-scheme-handler/https=omarchy-browser.desktop' '$XDG_CONFIG_HOME/hyprland-mimeapps.list'"
ok "ocultar: PCManFM oculto" "grep -qx 'Hidden=true' '$A/pcmanfm.desktop'"
ok "ocultar: atalho próprio do usuário preservado" "grep -q 'Meu Nautilus' '$A/org.gnome.Nautilus.desktop'"
ok "ocultar: editor que abre pastas não é tocado" "[[ ! -e '$A/code.desktop' ]]"
ok "ocultar: Folio não é tocado" "[[ ! -e '$A/folio.desktop' ]]"
ok "ocultar: outros apps não são tocados" "[[ ! -e '$A/org.kde.ark.desktop' ]]"
ok "unidade: inicia o Folio na sessão" "grep -qx 'ExecStart=$LANC --file-manager-service' '$UNI' && grep -qx 'WantedBy=graphical-session.target' '$UNI'"
ok "unidade: habilitada e iniciada (ninguém atendia)" "grep -q 'enable omarchy-tweaks-files.service' '$T/systemctl.log' && grep -q 'start omarchy-tweaks-files.service' '$T/systemctl.log'"
: >"$T/systemctl.log"; echo "--user enable omarchy-tweaks-files.service" >"$T/systemctl.log"
printf 'PID=42\nCommandLine=/usr/bin/pcmanfm-qt --desktop\n' >"$T/dono"
saida=$("$FP" ligar 2>"$T/aviso")
ok "ligar de novo: nada muda" "[[ -z '$saida' ]]"
ok "outro programa com o nome: avisa e não inicia" "grep -q 'próximo login' '$T/aviso' && ! grep -q 'start' '$T/systemctl.log'"
: >"$T/dono"
"$FP" diagnostico >"$T/diag"
ok "diagnóstico: mostra o padrão e o serviço" "grep -q 'Pastas abrem com' '$T/diag' && grep -q 'file-manager-service' '$T/diag'"

"$FP" desligar >/dev/null
ok "desligar: padrão anterior de pastas volta" "cmp -s '$T/mime.antes' '$XDG_CONFIG_HOME/mimeapps.list'"
ok "desligar: lista do Hyprland volta como estava" "cmp -s '$T/hypr.antes' '$XDG_CONFIG_HOME/hyprland-mimeapps.list'"
ok "desligar: PCManFM volta a aparecer" "[[ ! -e '$A/pcmanfm.desktop' ]]"
ok "desligar: atalho do usuário continua" "grep -q 'Meu Nautilus' '$A/org.gnome.Nautilus.desktop'"
ok "desligar: unidade removida e desabilitada" "[[ ! -e '$UNI' ]] && grep -q 'disable omarchy-tweaks-files.service' '$T/systemctl.log'"
ok "desligar: Mostrar na pasta continua no Folio das integrações" "grep -qx 'Exec=$LANC --file-manager-service' '$SVC' && ! grep -q 'files-padrao' '$SVC'"

# Sem mimeapps.list nem integrações: cria a seção e, ao desligar, retira a linha.
rm -f "$XDG_CONFIG_HOME/mimeapps.list" "$XDG_CONFIG_HOME/hyprland-mimeapps.list" "$SVC" "$HOME/.local/lib/gcp-folio/libgcp-folio-ui.so"
"$FP" ligar >/dev/null
ok "sem mimeapps.list: cria a seção" "grep -qx '\[Default Applications\]' '$XDG_CONFIG_HOME/mimeapps.list' && grep -qx 'inode/directory=folio.desktop' '$XDG_CONFIG_HOME/mimeapps.list'"
"$FP" desligar >/dev/null
ok "sem padrão anterior: linha retirada" "! grep -q 'inode/directory' '$XDG_CONFIG_HOME/mimeapps.list'"
ok "sem integrações: serviço do sistema volta a valer" "[[ ! -e '$SVC' ]]"

echo "falhas: $falhas"
((falhas == 0))
