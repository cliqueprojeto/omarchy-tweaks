#!/usr/bin/env python3
"""Aplica as alterações de gerar-ui.py aos QML do código-fonte do Folio.

Uso: python3 -I tests/folio_patches.py <pasta src do Folio>
Confere que cada âncora encaixa (o que, no binário instalado, faria o Files
abrir com os ajustes) e que os QML resultantes ainda passam no qmlformat.
"""
import importlib.util
import os
import subprocess
import sys
import tempfile

raiz = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = sys.argv[1]
spec = importlib.util.spec_from_file_location("gerar_ui", os.path.join(raiz, "sistema/folio-paineis/gerar-ui.py"))
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)


class Falha(Exception):
    pass


def falhar(msg):
    raise Falha(msg)


g.falhar = falhar

pares = {
    "Main.qml": g.patch_main, "FolderColumns.qml": lambda t: g.barras(g.patch_colunas(t)),
    "FolderList.qml": lambda t: g.barras(g.patch_lista(t)), "FolderGrid.qml": lambda t: g.barras(g.patch_grade(t)),
    "FolderPane.qml": lambda t: g.barras(g.patch_pane(t)), "Sidebar.qml": g.patch_sidebar,
    "PathBar.qml": g.patch_pathbar, "FileRow.qml": g.patch_row, "FileTile.qml": g.patch_tile,
    "FileMenu.qml": lambda t: g.patch_acoes_icones(g.patch_file_menu(t)),
    "FolioScrollBar.qml": g.patch_barra, "FileListView.qml": g.patch_lista_base, "PlaceMenu.qml": g.patch_place_menu, "ChooserBar.qml": g.patch_chooser,
    "Selecting.qml": g.patch_selecting, "Band.qml": g.patch_band, "ViewButtons.qml": g.patch_view_buttons,
}
qmlformat = "/usr/lib/qt6/bin/qmlformat"
falhas = 0
for nome, fn in pares.items():
    caminho = os.path.join(src, nome)
    if not os.path.exists(caminho):
        print(f"AUSENTE  {nome}")
        falhas += 1
        continue
    try:
        saida = g.localizar(fn(open(caminho, encoding="utf-8").read()))
    except Falha as e:
        print(f"FALHOU   {nome}: {e}")
        falhas += 1
        continue
    if os.path.exists(qmlformat):
        with tempfile.NamedTemporaryFile("w", suffix=".qml", delete=False) as f:
            f.write(saida)
        r = subprocess.run([qmlformat, f.name], capture_output=True, text=True)
        os.unlink(f.name)
        if r.returncode != 0:
            print(f"SINTAXE  {nome}: {r.stderr.strip()[:300]}")
            falhas += 1
            continue
    print(f"ok       {nome}")
print(f"{len(pares) - falhas}/{len(pares)} encaixam")
sys.exit(1 if falhas else 0)
