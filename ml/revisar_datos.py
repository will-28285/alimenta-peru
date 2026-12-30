"""Revisa si el CSV exportado alcanza para entrenar el modelo de consumo.

Cuenta los días con menús registrados y avisa cuántos faltan. Se considera
suficiente un historial de 6 semanas (42 días) desde el primer menú, con al
menos 30 días en los que sí se registró un menú.

    python revisar_datos.py consumo.csv

Devuelve 0 si alcanza y 1 si todavía no.
"""

from __future__ import annotations

import csv
import sys
from collections import defaultdict
from datetime import date

DIAS_MINIMOS = 42
DIAS_CON_MENU_MINIMOS = 30


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 1
    dias: set[date] = set()
    por_serie: dict[tuple[str, str], set[date]] = defaultdict(set)
    with open(sys.argv[1], encoding="utf-8") as f:
        for fila in csv.DictReader(f):
            if float(fila["cantidad"]) <= 0:
                continue
            d = date.fromisoformat(fila["fecha"])
            dias.add(d)
            por_serie[(fila["producto"], fila["unidad"])].add(d)

    if not dias:
        print("El archivo no tiene menus registrados. Todavia no se puede entrenar.")
        return 1

    primero, ultimo = min(dias), max(dias)
    historial = (ultimo - primero).days + 1
    print(f"Primer menu: {primero}   Ultimo menu: {ultimo}")
    print(f"Historial: {historial} dias   Dias con menu: {len(dias)}   Insumos: {len(por_serie)}")
    with open(sys.argv[1], encoding="utf-8") as f:
        demo = {fila["fecha"] for fila in csv.DictReader(f) if fila.get("demo") == "1"}
    if demo:
        print(f"  ATENCION: {len(demo)} dias son datos de ejemplo (datos_ejemplo.py).")
    for (producto, unidad), d in sorted(por_serie.items()):
        print(f"  {producto} ({unidad}): {len(d)} dias con consumo")

    faltan_historial = max(0, DIAS_MINIMOS - historial)
    faltan_menus = max(0, DIAS_CON_MENU_MINIMOS - len(dias))
    if faltan_historial or faltan_menus:
        print()
        print("TODAVIA NO ALCANZA para entrenar con datos reales:")
        if faltan_historial:
            print(f"  - faltan {faltan_historial} dias de historial (se necesitan {DIAS_MINIMOS})")
        if faltan_menus:
            print(f"  - faltan {faltan_menus} dias con menu registrado (se necesitan {DIAS_CON_MENU_MINIMOS})")
        print("Mientras tanto la app usa el promedio exponencial (EWMA) como respaldo.")
        return 1

    print()
    print("Datos suficientes: se puede entrenar.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
