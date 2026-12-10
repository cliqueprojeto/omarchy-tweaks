#!/bin/bash
# Empacota o plugin Omarchy Tweaks para distribuição:
#   - copia a interface do Folio (../folio-paineis) para sistema/folio-paineis;
#   - valida o manifesto e a sintaxe;
#   - grava um commit no repositório do plugin e o envia ao repositório de
#     distribuição (../../distribuicao/omarchy-tweaks.git), de onde
#     `omarchy plugin add file://…` e `omarchy plugin update` instalam;
#   - gera ../../distribuicao/omarchy-tweaks-<versão>.tar.gz.
# Uso: empacotar.sh ["mensagem do commit"]
set -euo pipefail
P="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
DIST="$(cd "$P/../.." && pwd)/distribuicao"
VERSAO=$(jq -r .version "$P/manifest.json")
cd "$P"

mkdir -p sistema/folio-paineis
for f in ../folio-paineis/*; do
  case "${f##*/}" in __pycache__|*.pyc) continue ;; esac
  install -m"$( [[ -x $f ]] && echo 755 || echo 644 )" "$f" "sistema/folio-paineis/${f##*/}"
done
omarchy plugin validate "$P" >/dev/null
bash -n bin/gcp-explorador instalar.sh
luac -p sistema/hypr/gcp-explorador.lua
python3 -I -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' sistema/folio-paineis/gerar-ui.py
for j in manifest.json catalogo.json i18n/*.json; do jq -e . "$j" >/dev/null; done

[[ -d .git ]] || git init -q -b main
git add -A
if ! git diff --cached --quiet; then
  git commit -q \
    -m "${1:-Omarchy Tweaks $VERSAO}"
fi
mkdir -p "$DIST"
[[ -d $DIST/omarchy-tweaks.git ]] || git init -q --bare -b main "$DIST/omarchy-tweaks.git"
git push -q "$DIST/omarchy-tweaks.git" HEAD:main
git archive --format=tar.gz --prefix=albertini.omarchy-tweaks/ -o "$DIST/omarchy-tweaks-$VERSAO.tar.gz" HEAD
(cd "$DIST" && sha256sum "omarchy-tweaks-$VERSAO.tar.gz" >"omarchy-tweaks-$VERSAO.tar.gz.sha256")
# Instalador de arquivo único: o pacote vai embutido no fim do script.
RUN="$DIST/omarchy-tweaks-$VERSAO-instalador.run"
{
  cat <<'CAB'
#!/bin/bash
# Omarchy Tweaks — instalador de arquivo único. Bruno Albertini · MIT.
# Uso: bash omarchy-tweaks-<versão>-instalador.run [--remover]
set -euo pipefail
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
linha=$(awk '/^__PACOTE__$/ { print NR + 1; exit }' "$0")
tail -n +"$linha" "$0" | base64 -d | tar -xz -C "$tmp"
bash "$tmp/omarchy-tweaks/instalar.sh" "$@"
exit $?
CAB
  echo "__PACOTE__"
  git archive --format=tar.gz --prefix=omarchy-tweaks/ HEAD | base64 -w 76
} >"$RUN"
chmod +x "$RUN"
(cd "$DIST" && sha256sum "${RUN##*/}" >"${RUN##*/}.sha256")

# Código-fonte completo em Downloads: pacote, soma e pasta extraída.
DL=$(xdg-user-dir DOWNLOAD 2>/dev/null); [[ -n $DL && $DL != "$HOME" ]] || DL="$HOME/Downloads"
mkdir -p "$DL"
find "$DL" -maxdepth 1 -name 'omarchy-tweaks-*' ! -name "omarchy-tweaks-$VERSAO*" -delete
cp -f "$DIST/omarchy-tweaks-$VERSAO.tar.gz" "$DIST/omarchy-tweaks-$VERSAO.tar.gz.sha256" "$RUN" "$RUN.sha256" "$DL/"
rm -rf "$DL/omarchy-tweaks"
git archive --format=tar --prefix=omarchy-tweaks/ HEAD | tar -C "$DL" -xf -
echo "Downloads:   $DL/omarchy-tweaks/, $DL/omarchy-tweaks-$VERSAO.tar.gz e $DL/${RUN##*/}"
echo "Repositório: file://$DIST/omarchy-tweaks.git"
echo "Pacote:      $DIST/omarchy-tweaks-$VERSAO.tar.gz"
