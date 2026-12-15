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

STATE="$XDG_STATE_HOME/omarchy-tweaks"

# versao <pasta> <versão> <instalar falha?> [segundos]: um plugin mínimo com o
# instalar.sh real; o `instalar` dele demora os segundos pedidos.
versao() {
  mkdir -p "$1/bin"
  cp "$RAIZ/instalar.sh" "$1/"
  jq --arg v "$2" '.version = $v' "$RAIZ/manifest.json" >"$1/manifest.json"
  : >"$1/Panel.qml"
  printf '#!/bin/sh\nif [ "$1" = instalar ] && [ -z "${2:-}" ]; then sleep %s; exit %s; fi\nexit 0\n' "${4:-0}" "$3" >"$1/bin/gcp-explorador"
  chmod +x "$1/bin/gcp-explorador"
}
tentativas() { find "$GUARDA" -maxdepth 1 -name 'tentativa.*' 2>/dev/null | wc -l; }

versao "$T/v1" 1.0.0 0
bash "$T/v1/instalar.sh" >/dev/null 2>&1
ok "instalação nova" "[[ \$(jq -r .version '$DEST/manifest.json') == 1.0.0 ]]"
ok "instalação nova: nenhuma pasta de recuperação sobra" "[[ \$(tentativas) == 0 ]]"

versao "$T/v2" 2.0.0 1
saida=$(bash "$T/v2/instalar.sh" 2>&1); rc=$?
falhou=$(find "$GUARDA" -path '*/tentativa.*/versao-que-falhou' -maxdepth 2 | head -1)
ok "falha na instalação de sistema: sai com erro" "[[ $rc != 0 ]]"
ok "falha: a versão anterior volta ao lugar" "[[ \$(jq -r .version '$DEST/manifest.json') == 1.0.0 ]]"
ok "falha: a cópia nova fica numa pasta só desta tentativa" "[[ -n '$falhou' && \$(jq -r .version '$falhou/manifest.json') == 2.0.0 ]]"
ok "falha: a mensagem diz onde está cada uma" "[[ \$saida == *restaurada* && \$saida == *'$falhou'* ]]"
ok "falha: nada sobra na pasta de plugins" "[[ \$(ls '$XDG_CONFIG_HOME/omarchy/plugins') == albertini.omarchy-tweaks ]]"
ok "falha: a trava fica livre" "flock -n '$STATE/.instalar.lock' true"

versao "$T/v3" 3.0.0 0
antes=$(tentativas)
bash "$T/v3/instalar.sh" >/dev/null 2>&1; rc=$?
ok "atualização que funciona" "[[ $rc == 0 && \$(jq -r .version '$DEST/manifest.json') == 3.0.0 ]]"
ok "sucesso: a pasta desta tentativa sai, a da falha anterior fica" "[[ \$(tentativas) == $antes && -d '$falhou' ]]"
ok "sucesso: nada sobra na pasta de plugins" "[[ \$(ls '$XDG_CONFIG_HOME/omarchy/plugins') == albertini.omarchy-tweaks ]]"

# Outra instalação (o botão do painel) segura a trava: a troca espera.
versao "$T/v4" 4.0.0 0
flock "$STATE/.instalar.lock" sleep 2 &
segura=$!
sleep 0.3
bash "$T/v4/instalar.sh" >"$T/v4.log" 2>&1 &
inst=$!
sleep 1
ok "com a trava ocupada, a pasta do plugin não é trocada" "[[ \$(jq -r .version '$DEST/manifest.json') == 3.0.0 ]]"
wait "$segura"; wait "$inst"; rc=$?
ok "liberada a trava, a instalação segue" "[[ $rc == 0 && \$(jq -r .version '$DEST/manifest.json') == 4.0.0 ]]"
ok "a espera é avisada" "grep -q aguardando '$T/v4.log'"

# Duas instalações ao mesmo tempo: uma de cada vez, sem apagar a cópia da outra.
versao "$T/v5" 5.0.0 0 1
versao "$T/v6" 6.0.0 0 1
antes=$(tentativas)
bash "$T/v5/instalar.sh" >/dev/null 2>&1 & a=$!
bash "$T/v6/instalar.sh" >/dev/null 2>&1 & b=$!
wait "$a"; ra=$?; wait "$b"; rb=$?
v=$(jq -r .version "$DEST/manifest.json")
ok "instalações sobrepostas: as duas terminam bem" "[[ $ra == 0 && $rb == 0 ]]"
ok "instalações sobrepostas: fica uma versão inteira" "[[ ( \$v == 5.0.0 || \$v == 6.0.0 ) && -x '$DEST/bin/gcp-explorador' && -f '$DEST/instalar.sh' ]]"
ok "instalações sobrepostas: nenhuma cópia perdida ou sobrando" "[[ \$(tentativas) == $antes && \$(ls '$XDG_CONFIG_HOME/omarchy/plugins') == albertini.omarchy-tweaks ]]"

# O gcp-explorador reconhece a trava passada pelo instalar.sh (o mesmo
# descritor) e não espera por ela; sem o descritor, a trava continua ocupada.
funcoes=$(sed -n '/^pasta_estado() {/,/^}/p; /^trava() {/,/^}/p' "$RAIZ/bin/gcp-explorador")
herdou=$( (
  exec {fd}>>"$STATE/.instalar.lock"; flock "$fd"
  OMARCHY_TWEAKS_TRAVA_INSTALAR=$fd STATE="$STATE" bash -c "$funcoes"'
    trava instalar 0 && echo herdou || echo esperou'
  STATE="$STATE" bash -c "$funcoes"'
    trava instalar 0 && echo herdou || echo ocupada'
) )
ok "o descritor herdado vale como a mesma trava" "[[ \$(sed -n 1p <<<\"\$herdou\") == herdou ]]"
ok "sem ele, outra instalação encontra a trava ocupada" "[[ \$(sed -n 2p <<<\"\$herdou\") == ocupada ]]"
ok "um número qualquer não passa pela trava" "[[ \$( (exec {fd}>>'$STATE/.instalar.lock'; flock \$fd; exec 9>/dev/null; OMARCHY_TWEAKS_TRAVA_INSTALAR=9 STATE='$STATE' bash -c \"\$funcoes\"'
    trava instalar 0 && echo herdou || echo ocupada') ) == ocupada ]]"
echo "falhas: $falhas"
exit $(( falhas > 0 ))
