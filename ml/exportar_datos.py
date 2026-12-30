"""Exporta el consumo diario por insumo desde Firestore a CSV.

Lee la colección `Menues` (insumos usados en cada menú) y suma por día de
Lima, producto y unidad. Las mermas y transferencias no son consumo.

Requiere una cuenta de servicio del proyecto (Consola de Firebase →
Configuración -> Cuentas de servicio -> Generar clave). No la subas a git.

    python exportar_datos.py --credenciales clave.json --salida consumo.csv
"""

from __future__ import annotations

import argparse
import csv
from collections import defaultdict
from datetime import timedelta, timezone

LIMA = timezone(timedelta(hours=-5))

ALIAS = {"Aceite vegetal": "Aceite", "Frejol": "Frijol", "Res": "Carne de res"}


def normalizar(nombre: str) -> str:
    n = (nombre or "").strip()
    return ALIAS.get(n, n)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--credenciales", required=True)
    ap.add_argument("--salida", default="consumo.csv")
    args = ap.parse_args()

    import firebase_admin
    from firebase_admin import credentials, firestore

    firebase_admin.initialize_app(credentials.Certificate(args.credenciales))
    db = firestore.client()

    total: dict[tuple[str, str, str], float] = defaultdict(float)
    # Días con menús de ejemplo (datos_ejemplo.py): entrenar.py los cuenta
    # como datos simulados.
    ejemplo: set[tuple[str, str, str]] = set()
    for doc in db.collection("Menues").stream():
        d = doc.to_dict() or {}
        fecha = d.get("fecha")
        if fecha is None or not hasattr(fecha, "astimezone"):
            continue
        dia = fecha.astimezone(LIMA).date().isoformat()
        for i in d.get("insumos") or []:
            producto = normalizar(str(i.get("producto", "")))
            unidad = str(i.get("unidad", "kg"))
            cantidad = float(i.get("cantidad") or 0)
            if producto and cantidad > 0:
                total[(dia, producto, unidad)] += cantidad
                if d.get("demo"):
                    ejemplo.add((dia, producto, unidad))

    with open(args.salida, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["fecha", "producto", "unidad", "cantidad", "demo"])
        for (dia, producto, unidad), c in sorted(total.items()):
            demo = 1 if (dia, producto, unidad) in ejemplo else 0
            w.writerow([dia, producto, unidad, round(c, 4), demo])
    print(f"{len(total)} filas -> {args.salida}")


if __name__ == "__main__":
    main()
