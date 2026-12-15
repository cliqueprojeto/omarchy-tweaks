#!/usr/bin/env bash
# Testes do gcp-explorador com hyprctl, omarchy-shell, curl e afins simulados.
# Uso: bash tests/cli_test.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_STATE_HOME="$T/home/.local/state"
export HYPRLAND_INSTANCE_SIGNATURE=teste
unset XDG_RUNTIME_DIR
mkdir -p "$HOME" "$T/stub" "$T/rede"
export PATH="$T/stub:$PATH" LOG="$T/log"
: >"$LOG"
falhas=0
ok() { if eval "$2"; then echo "ok    $1"; else echo "FALHA $1"; falhas=$((falhas + 1)); fi; }

PLUGIN="$XDG_CONFIG_HOME/omarchy/plugins/albertini.omarchy-tweaks"
mkdir -p "$PLUGIN"
(cd "$RAIZ" && tar --exclude=.git -cf - .) | (cd "$PLUGIN" && tar -xf -)
CLI="$PLUGIN/bin/gcp-explorador"
STATE="$XDG_STATE_HOME/omarchy-tweaks"

# --- simulações -------------------------------------------------------------
cat >"$T/stub/hyprctl" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "clients -j") cat <<'J'
[{"address":"0xabc","monitor":1,"at":[2000,100],"size":[800,600],"floating":false,"fullscreen":1,"tags":["omarchy-titlebar"]},
 {"address":"0xdef","monitor":0,"at":[10,10],"size":[400,300],"floating":true,"fullscreen":0,"tags":[]}]
J
  ;;
  "monitors -j") echo '[{"id":0,"name":"DP-1","x":0,"y":0,"width":1920,"height":1080,"scale":1,"transform":0,"reserved":[0,30,0,0]},
                        {"id":1,"name":"HDMI-A-1","x":1920,"y":0,"width":2560,"height":1440,"scale":1.25,"transform":0,"reserved":[0,0,0,0]}]' ;;
  "cursorpos -j") echo '{"x":2100,"y":300}' ;;
  "getoption general.gaps_out") echo '{"custom":"10 10 10 10"}' ;;
  "plugin list") echo 'Plugin hyprbars by Vaxry' ;;
  dispatch*) echo "dispatch $2" >>"$LOG" ;;
esac
EOF
cat >"$T/stub/omarchy-shell" <<'EOF'
#!/usr/bin/env bash
[[ $1 == shell && $2 == listPlugins ]] && { echo '[{"id":"albertini.omarchy-tweaks","enabled":true}]'; exit; }
echo "omarchy-shell $*" >>"$LOG"
EOF
cat >"$T/stub/notify-send" <<'EOF'
#!/usr/bin/env bash
echo "notify $*" >>"$LOG"
EOF
cat >"$T/stub/systemd-run" <<'EOF'
#!/usr/bin/env bash
echo "systemd-run $*" >>"$LOG"
EOF
cat >"$T/stub/omarchy" <<'EOF'
#!/usr/bin/env bash
echo "omarchy $*" >>"$LOG"
EOF
cat >"$T/stub/systemctl" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
# curl: lê da pasta $T/rede pelo último pedaço da URL; -o grava no arquivo.
cat >"$T/stub/curl" <<'EOF'
#!/usr/bin/env bash
out="" url=""
while (($#)); do case "$1" in -o) out=$2; shift 2 ;; -H|--max-time) shift 2 ;; -*) shift ;; *) url=$1; shift ;; esac; done
echo "curl $url" >>"$LOG"
nome=${url##*/}
[[ $url == */releases/latest ]] && nome=latest.json
[[ $url == */releases/tags/* ]] && nome="release-$nome.json"
[[ $url == */commits/* ]] && nome="commit-$nome.json"
[[ -f $REDE/$nome ]] || exit 22
if [[ -n $out ]]; then cp "$REDE/$nome" "$out"; else cat "$REDE/$nome"; fi
EOF
# git: um clone de https://github.com/... vem do repositório local $REDE/repo.git.
GIT_REAL=$(command -v git)
cat >"$T/stub/git" <<EOF
#!/usr/bin/env bash
args=()
for a in "\$@"; do [[ \$a == https://github.com/* ]] && { echo "git clone \$a" >>"$LOG"; a="\$REDE/repo.git"; }; args+=("\$a"); done
exec "$GIT_REAL" "\${args[@]}"
EOF
chmod +x "$T"/stub/*
export REDE="$T/rede"

# --- plugin ligado: a regra do Omarchy, lida do shell.json -----------------
CFG="$XDG_CONFIG_HOME/omarchy/shell.json"
echo '{"bar":{"layout":{"right":["omarchy.clock",{"id":"albertini.omarchy-tweaks"}]}}}' >"$CFG"
ok "ativo: na barra (sem depender do shell no ar)" "[[ \$(PATH=/usr/bin:/bin:$T/stub \"$CLI\" estado --json | jq .ativo) == true ]]"
echo '{"bar":{"layout":{"right":["omarchy.clock"]}}}' >"$CFG"
ok "inativo: fora da barra" "[[ \$(\"$CLI\" estado --json | jq .ativo) == false ]]"
echo '{"bar":{"layout":{"right":["albertini.omarchy-tweaks"]}},"disabledPlugins":["albertini.omarchy-tweaks"]}' >"$CFG"
ok "inativo: desabilitado" "[[ \$(\"$CLI\" estado --json | jq .ativo) == false ]]"
echo '{"bar":{"layout":{"right":["albertini.omarchy-tweaks"]}}}' >"$CFG"

# --- encaixe ---------------------------------------------------------------
"$CLI" encaixar 0xabc 0 0 0.5 1; ok "encaixar: sai com sucesso" "[[ $? == 0 ]]"
# HDMI 2560x1440 @1.25 → 2048x1152; área: x=1930 y=10 w=2028 h=1132; metade esquerda
# com meio vão à direita (5) e barra de 30: x=1930 y=40 w=1009 h=1102.
ok "encaixar: tira o maximizado" "grep -q 'fullscreen({ mode = \"maximized\", action = \"unset\", window = \"address:0xabc\" })' '$LOG'"
ok "encaixar: deixa flutuante" "grep -q 'float({ action = \"on\", window = \"address:0xabc\" })' '$LOG'"
ok "encaixar: tamanho" "grep -q 'resize({ x = 1009, y = 1102, relative = false' '$LOG'"
ok "encaixar: posição" "grep -q 'move({ x = 1930, y = 40, relative = false' '$LOG'"
: >"$LOG"
"$CLI" encaixar 0xdef 0.5 0.5 0.5 0.5
# DP-1 1920x1080, reservado em cima 30: área x=10 y=40 w=1900 h=1030; quarto inferior direito.
ok "encaixar: quarto, monitor com barra" "grep -q 'resize({ x = 945, y = 510,' '$LOG' && grep -q 'move({ x = 965, y = 560,' '$LOG'"
ok "encaixar: janela já flutuante não refaz o float" "! grep -q 'float(' '$LOG'"
"$CLI" encaixar '0xabc"; rm' 0 0 1 1 2>/dev/null; ok "encaixar: endereço inválido recusado" "[[ $? == 2 ]]"
"$CLI" encaixar 0xabc 0 0 2 1 2>/dev/null; ok "encaixar: fração inválida recusada" "[[ $? == 2 ]]"
: >"$LOG"
"$CLI" encaixe-menu 0xabc
ok "encaixe-menu: abre o seletor no monitor e no cursor" "grep -q 'omarchy-shell omarchy-tweaks-encaixe abrir 0xabc HDMI-A-1 180 300' '$LOG'"
"$CLI" encaixe-menu 'x' 2>/dev/null; ok "encaixe-menu: endereço inválido" "[[ $? == 2 ]]"

# --- travas (revisão de segurança) ----------------------------------------
mkdir -p -m 700 "$STATE"
ln -s /dev/null "$STATE/.preferencias.lock"
timeout 20 "$CLI" definir foco-passar on >/dev/null 2>&1
ok "trava: link simbólico é trocado por arquivo" "[[ -f '$STATE/.preferencias.lock' && ! -L '$STATE/.preferencias.lock' ]]"
ok "trava: preferência gravada" "jq -e '.[\"foco-passar\"] == true' '$STATE/preferencias.json' >/dev/null"
ok "trava: nada em /tmp" "! ls /tmp/gcp-explorador-*.lock >/dev/null 2>&1"
exec 9>>"$STATE/.instalar.lock"; flock 9
inicio=$SECONDS
timeout 10 "$CLI" instalar --se-preciso >/dev/null 2>&1; rc=$?
ok "trava: --se-preciso não espera instalação em andamento" "[[ $rc == 0 && $((SECONDS - inicio)) -lt 3 ]]"
exec 9>&-
mv "$STATE" "$STATE.real"; ln -s "$STATE.real" "$STATE"
timeout 10 "$CLI" definir foco-passar off >/dev/null 2>&1; rc=$?
ok "trava: pasta de estado que é link é recusada" "[[ $rc != 0 ]]"
rm "$STATE"; mv "$STATE.real" "$STATE"

# --- atualizações -----------------------------------------------------------
atual=$(jq -r .version "$RAIZ/manifest.json")
echo '{"tag_name":"v9.9.9"}' >"$REDE/latest.json"
echo '{"atualizacoes": false}' >"$STATE/efetivo.json"
: >"$LOG"
"$CLI" atualizacoes verificar --notificar >/dev/null
ok "verificar: desligado não usa a rede" "! grep -q curl '$LOG'"
echo '{"atualizacoes": true}' >"$STATE/efetivo.json"
"$CLI" atualizacoes verificar --notificar >/dev/null
ok "verificar: encontra a versão nova" "jq -e '.nova == \"9.9.9\" and .estado == \"disponivel\" and .atual == \"$atual\"' '$STATE/atualizacao.json' >/dev/null"
ok "verificar: notifica" "[[ \$(grep -c '^notify' '$LOG') == 1 ]]"
"$CLI" atualizacoes verificar --notificar --forcar >/dev/null
ok "verificar: notifica uma vez por versão" "[[ \$(grep -c '^notify' '$LOG') == 1 ]]"
: >"$LOG"
"$CLI" atualizacoes verificar --notificar >/dev/null
ok "verificar: respeita o intervalo diário" "! grep -q curl '$LOG'"
echo '{"tag_name":"v0.0.1"}' >"$REDE/latest.json"
"$CLI" atualizacoes verificar --forcar >/dev/null
ok "verificar: versão antiga não é oferecida" "jq -e '.nova == null and .estado == \"em-dia\"' '$STATE/atualizacao.json' >/dev/null"
echo '{"tag_name":"v1.2.3; rm -rf x"}' >"$REDE/latest.json"
"$CLI" atualizacoes verificar --forcar >/dev/null
ok "verificar: rótulo inválido ignorado" "jq -e '.nova == null' '$STATE/atualizacao.json' >/dev/null"

# Versão falsa 9.9.9 num repositório com a etiqueta v9.9.9: instalar.sh só
# registra a chamada e grava o manifesto.
echo '{"tag_name":"v9.9.9"}' >"$REDE/latest.json"
FONTE="$T/fonte"
mkdir -p "$FONTE"
jq '.version = "9.9.9"' "$RAIZ/manifest.json" >"$FONTE/manifest.json"
cat >"$FONTE/instalar.sh" <<EOF
#!/usr/bin/env bash
echo "instalar.sh SEM_REINICIO=\${OMARCHY_TWEAKS_SEM_REINICIO:-}" >>"$LOG"
cp "\$(dirname "\$0")/manifest.json" "$PLUGIN/manifest.json"
EOF
"$GIT_REAL" -C "$FONTE" init -q && "$GIT_REAL" -C "$FONTE" add -A &&
  "$GIT_REAL" -C "$FONTE" -c user.name=t -c user.email=t@t commit -qm v9.9.9 && "$GIT_REAL" -C "$FONTE" tag v9.9.9
"$GIT_REAL" clone -q --bare "$FONTE" "$REDE/repo.git"
COMMIT=$("$GIT_REAL" -C "$FONTE" rev-parse HEAD)
versao() { # versao <imutável> <sha informado>
  printf '{"tag_name":"v9.9.9","immutable":%s,"draft":false,"prerelease":false}\n' "$1" >"$REDE/release-v9.9.9.json"
  printf '{"sha":"%s"}\n' "$2" >"$REDE/commit-v9.9.9.json"
}

# Versão mutável: nada é baixado nem instalado.
versao false "$COMMIT"
: >"$LOG"
"$CLI" atualizar >/dev/null; rc=$?
ok "atualizar: versão mutável é recusada" "[[ $rc != 0 ]] && ! grep -q 'git clone' '$LOG' && ! grep -q instalar.sh '$LOG'"
ok "atualizar: estado de erro" "jq -e '.estado == \"erro\"' '$STATE/atualizacao.json' >/dev/null"
# Commit diferente do que o GitHub informa para a etiqueta: recusa.
versao true "$(printf '%040d' 0)"
: >"$LOG"
"$CLI" atualizar >/dev/null; rc=$?
ok "atualizar: commit diferente do da etiqueta recusa" "[[ $rc != 0 ]] && ! grep -q instalar.sh '$LOG'"
ok "atualizar: não deixa temporários" "! ls -d '$STATE'/.atualizacao.* >/dev/null 2>&1"
ok "atualizar: não usa pacote nem .sha256" "! grep -q 'tar.gz' '$LOG'"
# Imutável e com o commit certo: instala exatamente esse commit.
versao true "$COMMIT"
: >"$LOG"
"$CLI" atualizar >/dev/null; rc=$?
ok "atualizar: instala o commit da etiqueta, sem desinstalar" "[[ $rc == 0 ]] && grep -q 'git clone https://github.com/cliqueprojeto/omarchy-tweaks.git' '$LOG' && grep -q 'instalar.sh SEM_REINICIO=1' '$LOG'"
ok "atualizar: versão nova no manifesto" "[[ \$(jq -r .version '$PLUGIN/manifest.json') == 9.9.9 ]]"
ok "atualizar: estado atualizado" "jq -e '.estado == \"atualizado\" and .atual == \"9.9.9\" and .nova == null' '$STATE/atualizacao.json' >/dev/null"
ok "atualizar: recarrega o shell depois" "grep -q 'systemd-run .*omarchy restart shell' '$LOG'"
: >"$LOG"
"$CLI" atualizar >/dev/null
ok "atualizar: já em dia não baixa de novo" "! grep -q 'git clone' '$LOG'"

# Instalação pelo Omarchy (clone git): usa omarchy plugin update.
git -C "$PLUGIN" init -q
: >"$LOG"
"$CLI" atualizar >/dev/null
ok "atualizar (git): usa omarchy plugin update" "grep -q 'omarchy plugin update albertini.omarchy-tweaks --yes' '$LOG'"

# Unidades do temporário diário.
"$CLI" instalar --sem-folio >/dev/null 2>&1
ok "instalar: cria o temporizador diário" "grep -q 'OnUnitActiveSec=1d' '$XDG_CONFIG_HOME/systemd/user/gcp-explorador-atualizacoes.timer'"
ok "instalar: serviço chama a verificação" "grep -q 'atualizacoes verificar --notificar' '$XDG_CONFIG_HOME/systemd/user/gcp-explorador-atualizacoes.service'"
"$CLI" desinstalar >/dev/null 2>&1
ok "desinstalar: remove o temporizador" "[[ ! -e '$XDG_CONFIG_HOME/systemd/user/gcp-explorador-atualizacoes.timer' ]]"

echo "falhas: $falhas"
((falhas == 0))
