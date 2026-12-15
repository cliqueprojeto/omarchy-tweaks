#!/bin/bash
# Testa a troca de versão do instalar.sh numa pasta pessoal descartável: a
# versão anterior só sai depois que a nova se instala no sistema; se a
# instalação falhar, ela volta ao lugar e a cópia nova fica guardada.
set -uo pipefail
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_STATE_HOME="$T/home/.local/state" OMARCHY_TWEAKS_SEM_REINICIO=1
mkdir -p "$T/stub" "$XDG_CONFIG_HOME/omarchy"
falhas=0
ok() { if eval "$2"; then echo "ok    $1"; else echo "FALHOU $1"; falhas=$((falhas + 1)); fi; }

for c in omarchy omarchy-shell hyprctl; do printf '#!/bin/sh\nexit 0\n' >"$T/stub/$c"; done
chmod +x "$T"/stub/*
export PATH="$T/stub:$PATH"
DEST="$XDG_CONFIG_HOME/omarchy/plugins/albertini.omarchy-tweaks"
GUARDA="$XDG_STATE_HOME/omarchy-tweaks/instalacao"

# versao <pasta> <versão> <instalar falha?>: um plugin mínimo com o instalar.sh real.
versao() {
  mkdir -p "$1/bin"
  cp "$RAIZ/instalar.sh" "$1/"
  jq --arg v "$2" '.version = $v' "$RAIZ/manifest.json" >"$1/manifest.json"
  : >"$1/Panel.qml"
  printf '#!/bin/sh\n[ "$1" = instalar ] && [ -z "${2:-}" ] && exit %s\nexit 0\n' "$3" >"$1/bin/gcp-explorador"
  chmod +x "$1/bin/gcp-explorador"
}

versao "$T/v1" 1.0.0 0
bash "$T/v1/instalar.sh" >/dev/null 2>&1
ok "instalação nova" "[[ \$(jq -r .version '$DEST/manifest.json') == 1.0.0 ]]"

versao "$T/v2" 2.0.0 1
saida=$(bash "$T/v2/instalar.sh" 2>&1); rc=$?
ok "falha na instalação de sistema: sai com erro" "[[ $rc != 0 ]]"
ok "falha: a versão anterior volta ao lugar" "[[ \$(jq -r .version '$DEST/manifest.json') == 1.0.0 ]]"
ok "falha: a cópia nova fica guardada" "[[ \$(jq -r .version '$GUARDA/versao-que-falhou/manifest.json') == 2.0.0 ]]"
ok "falha: a mensagem diz onde está cada uma" "[[ \$saida == *restaurada* && \$saida == *versao-que-falhou* ]]"
ok "falha: nada sobra na pasta de plugins" "[[ \$(ls '$XDG_CONFIG_HOME/omarchy/plugins') == albertini.omarchy-tweaks ]]"

versao "$T/v3" 3.0.0 0
bash "$T/v3/instalar.sh" >/dev/null 2>&1; rc=$?
ok "atualização que funciona" "[[ $rc == 0 && \$(jq -r .version '$DEST/manifest.json') == 3.0.0 ]]"
ok "sucesso: a versão anterior guardada sai" "[[ ! -e '$GUARDA/versao-anterior' ]]"
ok "sucesso: nada sobra na pasta de plugins" "[[ \$(ls '$XDG_CONFIG_HOME/omarchy/plugins') == albertini.omarchy-tweaks ]]"
echo "falhas: $falhas"
exit $(( falhas > 0 ))
