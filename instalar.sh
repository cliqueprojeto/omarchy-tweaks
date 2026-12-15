#!/bin/bash
# Omarchy Tweaks — instalador. Bruno Albertini · MIT.
#
# Uso (na pasta extraída do pacote):
#   ./instalar.sh             instala ou atualiza e habilita o plugin
#   ./instalar.sh --remover   desliga tudo, retira as partes de sistema e remove o plugin
#
# Tudo fica na conta do usuário: ~/.config/omarchy/plugins/albertini.omarchy-tweaks,
# ~/.local/bin/gcp-explorador, ~/.config/hypr/gcp-explorador.lua e unidades de usuário.
# Nada é gravado em /usr.
set -euo pipefail

ID="albertini.omarchy-tweaks"
SRC="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DEST="$CONFIG_HOME/omarchy/plugins/$ID"
VERSAO=$(jq -r .version "$SRC/manifest.json" 2>/dev/null || echo "?")

msg() { printf '\033[1m%s\033[0m\n' "$*"; }
falha() { printf 'Erro: %s\n' "$*" >&2; exit 1; }

if [[ ${1:-} == --remover ]]; then
  msg "Removendo o Omarchy Tweaks…"
  [[ -x $HOME/.local/bin/gcp-explorador ]] && "$HOME/.local/bin/gcp-explorador" desinstalar || true
  omarchy plugin disable "$ID" >/dev/null 2>&1 || true
  omarchy plugin remove "$ID" --yes >/dev/null 2>&1 || true
  rm -rf "$HOME/.local/lib/gcp-explorador" "$HOME/.local/bin/gcp-explorador"
  msg "Pronto. As preferências ficam em ${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-tweaks/."
  exit 0
fi

msg "Omarchy Tweaks $VERSAO — instalação"
[[ -f $SRC/manifest.json && -f $SRC/Panel.qml ]] || falha "rode este script de dentro da pasta do plugin."
command -v omarchy >/dev/null || falha "o Omarchy não foi encontrado (comando omarchy)."
command -v hyprctl >/dev/null || falha "o Hyprland não está em execução."

faltam=()
for c in jq python3 luac; do command -v "$c" >/dev/null || faltam+=("$c"); done
opcionais=()
command -v hyprpicker >/dev/null || opcionais+=("hyprpicker (capturar cor da tela)")
command -v wl-copy >/dev/null || opcionais+=("wl-clipboard (copiar cores)")
if command -v folio >/dev/null || [[ -x /usr/bin/folio ]]; then
  command -v g++ >/dev/null || opcionais+=("gcc (interface do Files)")
  pkg-config --exists Qt6Qml Qt6Gui 2>/dev/null || opcionais+=("qt6-declarative (interface do Files)")
fi
if (( ${#faltam[@]} )); then
  falha "instale antes: ${faltam[*]}  (ex.: sudo pacman -S --needed jq python lua)"
fi
if (( ${#opcionais[@]} )); then
  printf 'Aviso: sem %s. O resto funciona.\n' "$(IFS=,; echo "${opcionais[*]}")"
fi

# 1) Plugin: uma cópia limpa (sem links) em ~/.config/omarchy/plugins.
if [[ -d $DEST && $(readlink -f "$DEST") != "$SRC" ]]; then
  msg "Atualizando a versão instalada…"
  omarchy plugin remove "$ID" --yes >/dev/null 2>&1 || rm -rf "$DEST"
fi
if [[ $(readlink -f "$DEST" 2>/dev/null) != "$SRC" ]]; then
  mkdir -p "$DEST"
  (cd "$SRC" && tar --exclude=.git -cf - .) | (cd "$DEST" && tar -xf -)
fi
find "$DEST" -type l -delete

# 2) Partes de sistema (Hyprland, Files, atalhos, unidades) e o estado.
msg "Instalando as partes de sistema…"
"$DEST/bin/gcp-explorador" instalar

# 3) Habilita e põe o ícone à direita da barra.
omarchy plugin enable "$ID" >/dev/null 2>&1 || true
omarchy bar put "$ID" --section right >/dev/null 2>&1 || true
fim=$(jq '(.bar.layout.right // []) | length' "$CONFIG_HOME/omarchy/shell.json" 2>/dev/null || echo 0)
(( fim > 0 )) && omarchy bar move "$ID" --section right --index $((fim - 1)) >/dev/null 2>&1 || true
"$DEST/bin/gcp-explorador" sincronizar --quieto || true

# 4) Recarrega o shell para carregar a versão nova de uma vez só.
[[ -n ${OMARCHY_TWEAKS_SEM_REINICIO:-} ]] || omarchy restart shell >/dev/null 2>&1 || true

msg "Pronto!"
cat <<'TXT'
  • Barra: ícone 󱧼 à direita (clique esquerdo abre, direito abre Janelas abertas)
  • Aplicativos: "Omarchy Tweaks"  •  Configurar: Setup › Omarchy Tweaks
  • Ligar, desligar ou remover: Setup › Plugins, ou ./instalar.sh --remover
  • Files: feche todas as janelas do Files e abra de novo para carregar os ajustes
TXT
