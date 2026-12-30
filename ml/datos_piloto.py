"""Revisa y limpia los menús de Firestore antes de entrenar el modelo.

Por defecto NO cambia nada: muestra lo que haría. Para aplicar el cambio hay
que repetir el comando con --confirmar. Antes de borrar guarda una copia de
los documentos en respaldo_menues_<fecha>.json.

    python datos_piloto.py revisar
    python datos_piloto.py limpiar                 # muestra qué borraría
    python datos_piloto.py limpiar --confirmar
    python datos_piloto.py quitar-simulados --confirmar

`limpiar` borra los menús sospechosos: fecha futura o algún insumo con más
de --umbral (100 por defecto) en un solo menú.

Los datos simulados de la prueba piloto NO van en Firestore (la app los
usaría para las alertas reales): `entrenar.py --simular-dias N` los genera en
memoria. `quitar-simulados` borra los que se hubieran creado antes con
`simulado: true`.

Requiere ml/clave.json (cuenta de servicio), igual que exportar_datos.py.
"""

from __future__ import annotations

import argparse
import json
import sys
from datetime import date, datetime, timedelta, timezone

LIMA = timezone(timedelta(hours=-5))

def dia_lima(fecha) -> date | None:
    if fecha is None or not hasattr(fecha, "astimezone"):
        return None
    return fecha.astimezone(LIMA).date()


def sospechosos(menus: list[dict], hoy: date, umbral: float) -> list[tuple[dict, str]]:
    """Menús con fecha futura o con algún insumo por encima del umbral."""
    fuera = []
    for m in menus:
        if m.get("simulado"):
            continue
        d = dia_lima(m.get("fecha"))
        if d is not None and d > hoy:
            fuera.append((m, f"fecha futura ({d})"))
            continue
        grandes = [i for i in (m.get("insumos") or []) if float(i.get("cantidad") or 0) > umbral]
        if grandes:
            detalle = ", ".join(f"{i.get('cantidad')} {i.get('unidad', 'kg')} de {i.get('producto')}" for i in grandes)
            fuera.append((m, f"cantidad mayor que {umbral:g}: {detalle}"))
    return fuera


def resumen(m: dict) -> str:
    d = dia_lima(m.get("fecha"))
    ins = ", ".join(f"{i.get('producto')} {i.get('cantidad')} {i.get('unidad', 'kg')}" for i in (m.get("insumos") or []))
    return f"{d}  {m.get('plato', 'Menú')}: {ins}"


def conectar(credenciales: str):
    import firebase_admin
    from firebase_admin import credentials, firestore

    firebase_admin.initialize_app(credentials.Certificate(credenciales))
    return firestore.client(), firestore


def leer_menus(db) -> list[dict]:
    menus = []
    for doc in db.collection("Menues").stream():
        d = doc.to_dict() or {}
        d["_id"] = doc.id
        menus.append(d)
    return menus


def respaldar(menus: list[dict]) -> str:
    nombre = f"respaldo_menues_{datetime.now().strftime('%Y%m%d_%H%M%S')}.json"
    with open(nombre, "w", encoding="utf-8") as f:
        json.dump(menus, f, ensure_ascii=False, indent=1, default=str)
    return nombre


def borrar(db, menus: list[dict]) -> None:
    lote, n = db.batch(), 0
    for m in menus:
        lote.delete(db.collection("Menues").document(m["_id"]))
        n += 1
        if n % 400 == 0:
            lote.commit()
            lote = db.batch()
    lote.commit()


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("accion", choices=["revisar", "limpiar", "quitar-simulados"])
    ap.add_argument("--credenciales", default="clave.json")
    ap.add_argument("--umbral", type=float, default=100.0, help="cantidad máxima creíble de un insumo en un menú")
    ap.add_argument("--confirmar", action="store_true", help="aplica el cambio; sin esto solo muestra")
    args = ap.parse_args()

    db, _ = conectar(args.credenciales)
    hoy = datetime.now(LIMA).date()
    menus = leer_menus(db)
    reales = [m for m in menus if not m.get("simulado")]
    simulados = [m for m in menus if m.get("simulado")]
    dias_reales = {dia_lima(m.get("fecha")) for m in reales} - {None}
    print(f"Menues: {len(menus)} documentos · {len(reales)} reales en {len(dias_reales)} dias · {len(simulados)} simulados")

    if args.accion in ("revisar", "limpiar"):
        fuera = sospechosos(menus, hoy, args.umbral)
        if not fuera:
            print("No hay menus sospechosos.")
            return 0
        print(f"\n{len(fuera)} menus sospechosos:")
        for m, motivo in fuera:
            print(f"  [{m['_id']}] {resumen(m)}\n      -> {motivo}")
        if args.accion == "revisar":
            return 0
        if not args.confirmar:
            print("\nNo se borro nada. Para borrarlos: python datos_piloto.py limpiar --confirmar")
            return 0
        copia = respaldar([m for m, _ in fuera])
        borrar(db, [m for m, _ in fuera])
        print(f"\nBorrados {len(fuera)} menus. Copia en {copia}")
        return 0

    # quitar-simulados
    print(f"\nMenus simulados a borrar: {len(simulados)}")
    if not simulados:
        return 0
    if not args.confirmar:
        print("No se borro nada. Para borrarlos: python datos_piloto.py quitar-simulados --confirmar")
        return 0
    copia = respaldar(simulados)
    borrar(db, simulados)
    print(f"Borrados {len(simulados)} menus simulados. Copia en {copia}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
