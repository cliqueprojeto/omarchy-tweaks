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

# Uma instalação por vez: a mesma trava do `gcp-explorador instalar` (botão
# Instalar do painel, carregamento do plugin), na pasta de estado do próprio
# usuário. Ela vale da troca da pasta do plugin até as partes de sistema
# ficarem prontas (ou a versão anterior voltar); o descritor aberto passa ao
# `gcp-explorador instalar` chamado aqui, que o reconhece e não espera por si
# mesmo.
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-tweaks"
TRAVA=""
travar() {
  local arquivo="$STATE/.instalar.lock"
  [[ -d $STATE ]] || mkdir -p -m 700 "$STATE" || falha "não foi possível criar $STATE."
  [[ -d $STATE && ! -L $STATE && -O $STATE ]] || falha "$STATE precisa ser uma pasta sua."
  if [[ -L $arquivo || ( -e $arquivo && ! -f $arquivo ) ]] || { [[ -e $arquivo ]] && [[ ! -O $arquivo ]]; }; then
    rm -f -- "$arquivo" || falha "não foi possível usar $arquivo."
  fi
  exec {TRAVA}>>"$arquivo" || falha "não foi possível abrir $arquivo."
  if ! flock -n "$TRAVA"; then
    msg "Outra instalação do Omarchy Tweaks está em andamento; aguardando…"
    flock -w 300 "$TRAVA" || falha "outra instalação do Omarchy Tweaks continua em andamento. Tente de novo depois."
  fi
  export OMARCHY_TWEAKS_TRAVA_INSTALAR=$TRAVA
}
destravar() {
  [[ -n $TRAVA ]] || return 0
  flock -u "$TRAVA" 2>/dev/null || true
  exec {TRAVA}>&-
  TRAVA=""
  unset OMARCHY_TWEAKS_TRAVA_INSTALAR
}

if [[ ${1:-} == --remover ]]; then
  msg "Removendo o Omarchy Tweaks…"
  travar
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

# 1) Plugin: uma cópia limpa (sem links) em ~/.config/omarchy/plugins. Ao
#    atualizar, a cópia nova toma o lugar da antiga de uma vez, sem remover o
#    plugin do Omarchy: ele continua habilitado e no mesmo lugar da barra. A
#    versão anterior fica guardada fora da pasta de plugins, numa pasta só
#    desta tentativa, até a nova se instalar no sistema; se algo falhar, ela
#    volta ao lugar. Se nem isso der certo, a mensagem diz onde ela ficou.
GUARDA="$STATE/instalacao"
tentativa="" anterior=""
restaurar() { # restaurar <motivo>
  local motivo=$1 falhou
  if [[ -n $anterior && -d $anterior ]]; then
    falhou="$tentativa/versao-que-falhou"
    if [[ -e $DEST ]] && ! mv "$DEST" "$falhou"; then
      falha "$motivo A versão anterior não pôde voltar ($DEST ocupado); ela está guardada em $anterior."
    fi
    if ! mv "$anterior" "$DEST"; then
      falha "$motivo A versão anterior não pôde voltar a $DEST; ela está guardada em $anterior e a versão $VERSAO em $falhou."
    fi
    # A versão anterior reinstala as próprias partes de sistema com a trava
    # dela (versões antigas não conhecem o descritor passado por aqui).
    destravar
    "$DEST/bin/gcp-explorador" instalar >/dev/null 2>&1 || true
    falha "$motivo A versão anterior foi restaurada em $DEST; a cópia da versão $VERSAO ficou em $falhou."
  fi
  falha "$motivo Rode de novo ./instalar.sh; a cópia está em $DEST."
}
travar
if [[ $(readlink -f "$DEST" 2>/dev/null) != "$SRC" ]]; then
  [[ -d $DEST ]] && msg "Atualizando a versão instalada…"
  mkdir -p "$GUARDA" && chmod 700 "$GUARDA"
  [[ -L $GUARDA ]] && falha "$GUARDA não pode ser um link."
  tentativa=$(mktemp -d "$GUARDA/tentativa.XXXXXXXX") || falha "não foi possível criar a pasta de recuperação."
  novo="$tentativa/nova"
  mkdir "$novo"
  (cd "$SRC" && tar --exclude=.git -cf - .) | (cd "$novo" && tar -xf -) || { rm -rf "$tentativa"; falha "não foi possível copiar o plugin."; }
  find "$novo" -type l -delete
  mkdir -p "$(dirname "$DEST")"
  if [[ -e $DEST ]]; then
    anterior="$tentativa/versao-anterior"
    mv "$DEST" "$anterior" || falha "não foi possível guardar a versão instalada."
  fi
  mv "$novo" "$DEST" || restaurar "Não foi possível pôr a versão $VERSAO no lugar."
fi

# 2) Partes de sistema (Hyprland, Files, atalhos, unidades) e o estado.
msg "Instalando as partes de sistema…"
"$DEST/bin/gcp-explorador" instalar || restaurar "A instalação das partes de sistema da versão $VERSAO falhou."
# Deu certo: a pasta desta tentativa (com a versão anterior) pode sair.
[[ -n $tentativa ]] && rm -rf "$tentativa"
destravar

# 3) Habilita e põe o ícone à direita da barra. Numa instalação nova o shell
#    só conhece o plugin depois de procurar de novo, o que leva um instante.
omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
for _ in $(seq 20); do
  omarchy plugin enable "$ID" >/dev/null 2>&1 && break
  sleep 0.5
done
omarchy bar put "$ID" --section right >/dev/null 2>&1 || true
fim=$(jq '(.bar.layout.right // []) | length' "$CONFIG_HOME/omarchy/shell.json" 2>/dev/null || echo 0)
(( fim > 0 )) && omarchy bar move "$ID" --section right --index $((fim - 1)) >/dev/null 2>&1 || true
"$DEST/bin/gcp-explorador" sincronizar --quieto || true

# 4) Recarrega o shell para carregar a versão nova de uma vez só.
[[ -n ${OMARCHY_TWEAKS_SEM_REINICIO:-} ]] || omarchy restart shell >/dev/null 2>&1 || true
estado=$("$DEST/bin/gcp-explorador" sincronizar 2>/dev/null || true)
[[ -n $estado ]] && echo "$estado"

msg "Pronto!"
cat <<'TXT'
  • Barra: ícone 󱧼 à direita (clique esquerdo abre, direito abre Janelas abertas)
  • Aplicativos: "Omarchy Tweaks"  •  Configurar: Setup › Omarchy Tweaks
  • Ligar, desligar ou remover: Setup › Plugins, ou ./instalar.sh --remover
  • Files: feche todas as janelas do Files e abra de novo para carregar os ajustes
TXT
