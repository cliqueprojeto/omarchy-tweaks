#!/bin/bash
# Testa bin/acoes-rapidas numa pasta pessoal descartável: uma ação de cada
# formato, ícones de um tema falso, geração do plugin do Folio e execução.
set -uo pipefail
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME="$T/home" XDG_DATA_HOME="$T/home/.local/share" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_DIRS="$T/usr/share"
mkdir -p "$XDG_DATA_HOME/kio/servicemenus" "$XDG_DATA_HOME/nemo/actions" "$XDG_DATA_HOME/file-manager/actions" \
  "$XDG_CONFIG_HOME/Thunar" "$XDG_DATA_HOME/nautilus/scripts" "$XDG_CONFIG_HOME/gtk-3.0" \
  "$T/usr/share/icons/Teste/scalable/apps" "$T/usr/share/icons/hicolor/48x48/apps" "$T/usr/share/mime" "$T/saida"
falhas=0
ok() { if eval "$2"; then echo "ok    $1"; else echo "FALHOU $1"; falhas=$((falhas + 1)); fi; }

printf '[Settings]\ngtk-icon-theme-name=Teste\n' >"$XDG_CONFIG_HOME/gtk-3.0/settings.ini"
echo '<svg xmlns="http://www.w3.org/2000/svg"/>' >"$T/usr/share/icons/Teste/scalable/apps/drive-upload.svg"
echo 'png' >"$T/usr/share/icons/hicolor/48x48/apps/pdf-tool.png"
printf '50:application/pdf:*.pdf\n50:image/png:*.png\n' >"$T/usr/share/mime/globs2"

cat >"$XDG_DATA_HOME/kio/servicemenus/drive.desktop" <<EOF
[Desktop Entry]
Type=Service
MimeType=all/allfiles;
Actions=enviar;
X-KDE-Submenu=Drive

[Desktop Action enviar]
Name=Send to Drive
Name[pt_BR]=Enviar para o Drive
Icon=drive-upload
Exec=$T/registrar drive %F
EOF
cat >"$XDG_DATA_HOME/nemo/actions/pdf.nemo_action" <<EOF
[Nemo Action]
Active=true
Name=Compress PDF
Icon-Name=pdf-tool
Exec=<pdf.sh %F>
Selection=notnone
Extensions=pdf;
EOF
cat >"$XDG_DATA_HOME/nemo/actions/pdf.sh" <<EOF
#!/bin/sh
"$T/registrar" pdf "\$@"
EOF
chmod +x "$XDG_DATA_HOME/nemo/actions/pdf.sh"
cat >"$XDG_DATA_HOME/file-manager/actions/um.desktop" <<EOF
[Desktop Entry]
Type=Action
Name=Open one
Icon=/nao/existe.png
Profiles=p;

[X-Action-Profile p]
Exec=$T/registrar um %f
MimeTypes=image/*;
SelectionCount=1
EOF
cat >"$XDG_CONFIG_HOME/Thunar/uca.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<actions><action><icon>drive-upload</icon><name>Thunar copy</name><unique-id>1</unique-id>
<command>$T/registrar thunar %F</command><patterns>*.png</patterns><image-files/></action></actions>
EOF
cat >"$XDG_DATA_HOME/nautilus/scripts/Meu_script.sh" <<EOF
#!/bin/sh
printf '%s' "\$NAUTILUS_SCRIPT_SELECTED_FILE_PATHS" >"$T/saida/script-env"
"$T/registrar" script "\$@"
EOF
chmod +x "$XDG_DATA_HOME/nautilus/scripts/Meu_script.sh"
cat >"$T/registrar" <<EOF
#!/bin/sh
nome=\$1; shift
for a in "\$@"; do printf '%s\n' "\$a"; done >"$T/saida/\$nome"
EOF
chmod +x "$T/registrar"

"$RAIZ/bin/acoes-rapidas" gerar
P="$XDG_DATA_HOME/folio/plugins/omarchy-tweaks-acoes"
M="$P/manifest.json"
ok "plugin created" "[[ -f $M && -x $P/executar ]]"
ok "five actions" "[[ \$(jq '.actions | length' $M) == 5 ]]"
ok "manifest is folio v1" "[[ \$(jq '.folio' $M) == 1 ]]"
ok "kde action files-only, no submenu" "jq -e '.actions[] | select(.label == \"Send to Drive\") | .files == true and (has(\"targets\") | not)' $M >/dev/null"
ok "nemo extension mapped to mime" "jq -e '.actions[] | select(.label == \"Compress PDF\") | .types == [\"application/pdf\"]' $M >/dev/null"
ok "fma single" "jq -e '.actions[] | select(.label == \"Open one\") | .single == true and .types == [\"image/*\"]' $M >/dev/null"
ok "thunar image types" "jq -e '.actions[] | select(.label == \"Thunar copy\") | (.types | index(\"image/*\")) != null' $M >/dev/null"
ok "script label" "jq -e '.actions[] | select(.label == \"Meu script\")' $M >/dev/null"
ok "pt-BR translation" "[[ \$(jq -r '.[\"Send to Drive\"]' $P/i18n/pt-BR.json) == 'Enviar para o Drive' ]]"
ok "theme icon found" "jq -e 'to_entries | map(.value) | any(endswith(\"Teste/scalable/apps/drive-upload.svg\"))' $P/icones.json >/dev/null"
ok "hicolor icon found" "jq -e 'to_entries | map(.value) | any(endswith(\"pdf-tool.png\"))' $P/icones.json >/dev/null"
ok "missing icon left out" "[[ \$(jq 'length' $P/icones.json) == 3 ]]"
ok "no group/other write (Folio trust)" "[[ -z \$(find $P -perm /022) ]]"

id() { jq -r --arg l "$1" '.actions[] | select(.label == $l) | .id' "$M"; }
f1="$T/arq um.pdf"; f2="$T/arq \"dois\".pdf"; : >"$f1"; : >"$f2"
(cd "$P" && FOLIO_PLUGIN_DIR="$P" ./executar "$(id 'Send to Drive')" "$f1" "$f2")
(cd "$P" && FOLIO_PLUGIN_DIR="$P" ./executar "$(id 'Compress PDF')" "$f1")
(cd "$P" && FOLIO_PLUGIN_DIR="$P" ./executar "$(id 'Thunar copy')" "$f2" "$f1")
(cd "$P" && FOLIO_PLUGIN_DIR="$P" ./executar "$(id 'Meu script')" "$f1")
sleep 1
printf '%s\n%s\n' "$f1" "$f2" >"$T/esperado-12"; printf '%s\n%s\n' "$f2" "$f1" >"$T/esperado-21"
ok "kde exec %F keeps spaces and quotes" "cmp -s '$T/saida/drive' '$T/esperado-12'"
ok "nemo <script> relative to action dir" "[[ \$(cat '$T/saida/pdf') == \"$f1\" ]]"
ok "thunar shell quoting" "cmp -s '$T/saida/thunar' '$T/esperado-21'"
ok "nautilus script args and env" "[[ \$(cat '$T/saida/script') == \"$f1\" && \$(cat '$T/saida/script-env') == \"$f1\" ]]"
out=$(cd "$P" && ./executar nao-existe "$f1"); ok "unknown id reports error" "[[ \$out == *error* ]]"

# Sem mudanças, não refaz; com uma ação nova, refaz.
antes=$(stat -c %Y "$M"); sleep 1
"$RAIZ/bin/acoes-rapidas" gerar --quieto
ok "unchanged sources: not rebuilt" "[[ \$(stat -c %Y $M) == $antes ]]"
rm "$XDG_DATA_HOME/nautilus/scripts/Meu_script.sh"
"$RAIZ/bin/acoes-rapidas" gerar --quieto
ok "removed script: rebuilt" "[[ \$(jq '.actions | length' $M) == 4 ]]"
"$RAIZ/bin/acoes-rapidas" remover
ok "remover deletes plugin" "[[ ! -e $P ]]"
# Ações do mesmo aplicativo: um submenu com o nome e o ícone do programa, sem
# o nome dele no rótulo e sem as repetidas (Dolphin + Nemo + script solto).
rm -rf "$XDG_DATA_HOME/kio/servicemenus"/* "$XDG_DATA_HOME/nemo/actions"/* "$XDG_DATA_HOME/file-manager/actions"/* \
  "$XDG_CONFIG_HOME/Thunar/uca.xml" "$XDG_DATA_HOME/nautilus/scripts"/*
mkdir -p "$T/usr/share/applications" "$T/bin"
printf '#!/bin/sh\n"%s/registrar" pdftool "$@"\n' "$T" >"$T/bin/pdf-tool"; chmod +x "$T/bin/pdf-tool"
printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=PDF Tool' 'Name[pt_BR]=Ferramenta PDF' 'Icon=pdf-tool' \
  "Exec=$T/bin/pdf-tool %F" >"$T/usr/share/applications/com.exemplo.PdfTool.desktop"
printf '%s\n' '[Desktop Entry]' 'Type=Service' 'MimeType=application/pdf;' 'Actions=combinar;converter;' 'X-KDE-Submenu=PDF Tool' '' \
  '[Desktop Action combinar]' 'Name=PDF Tool — Combinar em um PDF' "Exec=$T/bin/pdf-tool --combinar %F" '' \
  '[Desktop Action converter]' 'Name=Converter para PDF' "Exec=$T/bin/pdf-tool --converter %F" \
  >"$XDG_DATA_HOME/kio/servicemenus/pdftool.desktop"
printf '%s\n' '[Nemo Action]' 'Active=true' 'Name=PDF Tool — Combinar em um PDF' "Exec=$T/bin/pdf-tool --combinar %F" \
  'Selection=notnone' 'Extensions=pdf;' >"$XDG_DATA_HOME/nemo/actions/pdftool-combinar.nemo_action"
printf '#!/bin/sh\nexec "%s/bin/pdf-tool" --combinar "$@"\n' "$T" >"$XDG_DATA_HOME/nautilus/scripts/Combinar em um PDF"
printf '#!/bin/sh\ntrue\n' >"$XDG_DATA_HOME/nautilus/scripts/Sozinho.sh"
chmod +x "$XDG_DATA_HOME/nautilus/scripts/Combinar em um PDF" "$XDG_DATA_HOME/nautilus/scripts/Sozinho.sh"
LANG=pt_BR.UTF-8 "$RAIZ/bin/acoes-rapidas" gerar --quieto
G="$P/grupos.json"
ok "duplicates removed" "[[ \$(jq '.actions | length' $M) == 3 ]]"
ok "app prefix stripped" "jq -e '[.actions[].label] | (index(\"Combinar em um PDF\") != null) and (map(test(\"PDF Tool\")) | any | not)' $M >/dev/null"
ok "grouped under localized app name" "[[ \$(jq '[.[] | select(. == \"Ferramenta PDF\")] | length' $G) == 2 ]]"
ok "single action stays top-level" "[[ \$(jq --arg i \"\$(id Sozinho)\" 'has(\$i)' $G) == false ]]"
ok "group icon from app" "jq -e '.[\"grupo:Ferramenta PDF\"] | endswith(\"pdf-tool.png\")' $P/icones.json >/dev/null"
(cd "$P" && FOLIO_PLUGIN_DIR="$P" ./executar "$(id 'Combinar em um PDF')" "$f1"); sleep 1
ok "grouped action still runs" "[[ \$(head -1 '$T/saida/pdftool' 2>/dev/null) == --combinar ]]"
"$RAIZ/bin/acoes-rapidas" remover
echo "falhas: $falhas"
exit $(( falhas > 0 ))
