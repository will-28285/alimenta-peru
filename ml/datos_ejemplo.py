"""Carga un mes de DATOS DE EJEMPLO de un comedor en Firestore.

Simula día a día el funcionamiento del comedor para que todo sea coherente:
compras con fecha de vencimiento (abarrotes cada 15 días, verduras cada
semana, carnes dos veces por semana), un menú de lunes a sábado que descuenta
los lotes por FEFO y mermas por caducidad de lo que vence sin usarse. El
stock que queda al final es el que resulta de esos movimientos.

Todo documento lleva `demo: true` y un id que empieza con `demo_`, así se
puede borrar entero con un comando. Mientras esté cargado, la app lo usa como
cualquier dato (stock, alertas, predicción e indicadores). Un modelo
entrenado con estos datos debe presentarse como entrenado con datos de
ejemplo, no reales.

    python datos_ejemplo.py revisar
    python datos_ejemplo.py cargar --dias 30               # muestra el plan
    python datos_ejemplo.py cargar --dias 30 --confirmar   # lo escribe
    python datos_ejemplo.py borrar --confirmar

Requiere ml/clave.json (cuenta de servicio).
"""

from __future__ import annotations

import argparse
import random
import sys
from collections import defaultdict
from datetime import date, datetime, time, timedelta, timezone

LIMA = timezone(timedelta(hours=-5))
COLECCIONES = ["Productos", "Menues", "Salidas"]

# Insumo -> (categoría del catálogo, unidad)
INSUMOS = {
    "Arroz": ("Abarrotes", "kg"), "Fideos": ("Abarrotes", "kg"), "Aceite": ("Abarrotes", "lt"),
    "Lenteja": ("Menestras", "kg"), "Frijol": ("Menestras", "kg"),
    "Papa": ("Verduras", "kg"), "Cebolla": ("Verduras", "kg"), "Tomate": ("Verduras", "kg"),
    "Zanahoria": ("Verduras", "kg"), "Ajo": ("Verduras", "kg"),
    "Pollo": ("Carnes", "kg"), "Carne de res": ("Carnes", "kg"),
}

# Plato del día (lunes = 1 … sábado = 6) con cantidades para 100 raciones.
MENUS = {
    1: ("Lentejas", {"Lenteja": 5, "Arroz": 10, "Cebolla": 2, "Ajo": 0.3, "Aceite": 1}),
    2: ("Arroz con pollo", {"Arroz": 12, "Pollo": 6, "Cebolla": 2, "Ajo": 0.3, "Aceite": 1}),
    3: ("Estofado", {"Pollo": 6, "Papa": 9, "Zanahoria": 3, "Tomate": 2, "Cebolla": 2, "Arroz": 10}),
    4: ("Frejoles con arroz", {"Frijol": 5, "Arroz": 10, "Cebolla": 2, "Ajo": 0.3, "Aceite": 1}),
    5: ("Tallarines rojos", {"Fideos": 8, "Tomate": 4, "Cebolla": 2, "Ajo": 0.3, "Aceite": 1}),
    6: ("Sopa de Mote", {"Carne de res": 5, "Papa": 8, "Zanahoria": 3, "Cebolla": 2}),
}
COCINERAS = ["Rosa (ejemplo)", "Carmen (ejemplo)", "Juana (ejemplo)"]

# Compras: (cada cuántos días, días que dura antes de vencer, días de consumo que cubre)
ABARROTES = (15, 240, 22)
VERDURAS = (7, 10, 8)
CARNES = (3, 5, 4)


def politica(insumo: str) -> tuple[int, int, int]:
    cat = INSUMOS[insumo][0]
    if cat == "Carnes":
        return CARNES
    if cat == "Verduras":
        return (15, 45, 22) if insumo == "Ajo" else VERDURAS
    return ABARROTES


def consumo_promedio() -> dict[str, float]:
    total = defaultdict(float)
    for _, receta in MENUS.values():
        for i, c in receta.items():
            total[i] += c
    # 6 días de cocina por semana; ~110 raciones al día en promedio.
    return {i: c / 7 * 1.1 for i, c in total.items()}


def simular(dias: int, hoy: date, semilla: int = 11):
    """Devuelve (lotes, menus, salidas) como dicts listos para Firestore."""
    rnd = random.Random(semilla)
    inicio = hoy - timedelta(days=dias)
    diario = consumo_promedio()
    lotes, menus, salidas = [], [], []

    def comprar(insumo: str, d: date, dias_cubre: float, vida: int, origen: str):
        cant = round(diario[insumo] * dias_cubre * rnd.uniform(0.95, 1.1), 1)
        lotes.append({
            "id": f"demo_lote_{len(lotes):03d}", "nombre": insumo, "cantidad": cant,
            "inicial": cant, "unidad": INSUMOS[insumo][1], "categoria": INSUMOS[insumo][0],
            "vence": d + timedelta(days=vida), "ingreso": d, "procedencia": origen,
        })

    for k in range(dias):
        d = inicio + timedelta(days=k)
        # 1) Compras del día
        for insumo in INSUMOS:
            cada, vida, cubre = politica(insumo)
            if k % cada == 0:
                # Aceite: la última compra fue corta, así el ejemplo muestra
                # una alerta de desabastecimiento al final del mes.
                if insumo == "Aceite" and k >= cada:
                    cubre = 10
                origen = "Donación (ejemplo)" if rnd.random() < 0.3 else "Compra (ejemplo)"
                comprar(insumo, d, cubre, vida, origen)
        # 2) Lo que venció ayer con stock se registra como merma por caducidad
        for l in lotes:
            if l["cantidad"] > 0 and l["vence"] < d:
                salidas.append({
                    "id": f"demo_merma_{len(salidas):03d}", "producto": l["nombre"],
                    "cantidad_utilizada": round(l["cantidad"], 2), "unidad": l["unidad"],
                    "tipo": "MERMA", "causa": "VENCIMIENTO",
                    "motivo": "Producto vencido (ejemplo)",
                    "fecha": datetime.combine(d, time(8, 0), tzinfo=LIMA),
                })
                l["cantidad"] = 0.0
        # 3) Menú del día (no se cocina los domingos)
        if d.isoweekday() == 7:
            continue
        plato, receta = MENUS[d.isoweekday()]
        raciones = rnd.randint(90, 130)
        usados, faltantes = [], []
        for insumo, base in receta.items():
            pedido = round(max(0.1, rnd.gauss(base * raciones / 100, base * 0.06)), 2)
            pendiente = pedido
            for l in sorted((x for x in lotes if x["nombre"] == insumo and x["cantidad"] > 0
                             and x["vence"] >= d), key=lambda x: x["vence"]):
                tomar = min(l["cantidad"], pendiente)
                l["cantidad"] = round(l["cantidad"] - tomar, 3)
                pendiente = round(pendiente - tomar, 3)
                if pendiente <= 0:
                    break
            usado = round(pedido - pendiente, 2)
            if usado > 0:
                usados.append({"producto": insumo, "cantidad": usado, "unidad": INSUMOS[insumo][1]})
            if pendiente > 0:
                faltantes.append({"producto": insumo, "cantidad": pendiente, "unidad": INSUMOS[insumo][1]})
        menus.append({
            "id": f"demo_menu_{d.isoformat()}", "plato": plato, "cocinera": rnd.choice(COCINERAS),
            "raciones": raciones, "fecha": datetime.combine(d, time(12, 0), tzinfo=LIMA),
            "insumos": usados, "faltantes": faltantes,
        })
    return lotes, menus, salidas


def a_firestore(lotes, menus, salidas, sello):
    docs = []
    for l in lotes:
        docs.append(("Productos", l["id"], {
            "nombre": l["nombre"], "nombre_busqueda": l["nombre"].upper(),
            "categoria": l["categoria"], "cantidad": round(l["cantidad"], 2),
            "unidad": l["unidad"], "procedencia": l["procedencia"],
            "estado": "Disponible" if l["cantidad"] > 0 else "Agotado",
            "fecha_vencimiento": datetime.combine(l["vence"], time(0, 0), tzinfo=LIMA),
            "fecha_ingreso": datetime.combine(l["ingreso"], time(7, 0), tzinfo=LIMA),
            "demo": True, "_sync_ts": sello,
        }))
    for m in menus:
        docs.append(("Menues", m["id"], {k: v for k, v in m.items() if k != "id"}
                     | {"demo": True, "_sync_ts": sello}))
    for s in salidas:
        docs.append(("Salidas", s["id"], {k: v for k, v in s.items() if k != "id"}
                     | {"usuario_id": "datos_ejemplo", "demo": True, "_sync_ts": sello}))
    return docs


def conectar(credenciales: str):
    import firebase_admin
    from firebase_admin import credentials, firestore

    firebase_admin.initialize_app(credentials.Certificate(credenciales))
    return firestore.client(), firestore


def escribir(db, operaciones):
    lote, n = db.batch(), 0
    for op in operaciones:
        op(lote)
        n += 1
        if n % 400 == 0:
            lote.commit()
            lote = db.batch()
    lote.commit()


def existentes(db):
    return {c: [d.id for d in db.collection(c).where("demo", "==", True).stream()] for c in COLECCIONES}


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("accion", choices=["revisar", "cargar", "borrar"])
    ap.add_argument("--dias", type=int, default=30)
    ap.add_argument("--credenciales", default="clave.json")
    ap.add_argument("--confirmar", action="store_true", help="aplica el cambio; sin esto solo muestra")
    args = ap.parse_args()

    hoy = datetime.now(LIMA).date()
    db, firestore = conectar(args.credenciales)
    ya = existentes(db)
    print("Datos de ejemplo ya cargados: " + ", ".join(f"{c} {len(v)}" for c, v in ya.items()))

    if args.accion == "revisar":
        return 0

    if args.accion == "borrar":
        total = sum(len(v) for v in ya.values())
        if not total:
            print("No hay datos de ejemplo.")
            return 0
        if not args.confirmar:
            print(f"Se borrarian {total} documentos. Para hacerlo: python datos_ejemplo.py borrar --confirmar")
            return 0
        escribir(db, [lambda b, c=c, i=i: b.delete(db.collection(c).document(i))
                      for c, ids in ya.items() for i in ids])
        print(f"Borrados {total} documentos de ejemplo.")
        print("Los telefonos los quitan al pulsar 'Sincronizar ahora' o en la descarga diaria.")
        return 0

    lotes, menus, salidas = simular(args.dias, hoy)
    stock = defaultdict(float)
    for l in lotes:
        if l["vence"] >= hoy:
            stock[(l["nombre"], l["unidad"])] += l["cantidad"]
    falt = sum(len(m["faltantes"]) for m in menus)
    print(f"\nPlan ({hoy - timedelta(days=args.dias)} a {hoy - timedelta(days=1)}):")
    print(f"  {len(menus)} menus · {len(lotes)} lotes comprados · {len(salidas)} mermas por vencimiento"
          f" · {falt} insumos con faltante")
    print("  Stock que queda hoy:")
    diario = consumo_promedio()
    for (n, u), c in sorted(stock.items()):
        print(f"    {n:13s} {c:7.1f} {u}  (~{c / diario[n]:.1f} dias de consumo)")
    if not args.confirmar:
        print("\nNo se escribio nada. Para cargarlo: python datos_ejemplo.py cargar "
              f"--dias {args.dias} --confirmar")
        return 0

    sello = firestore.SERVER_TIMESTAMP
    ops = [lambda b, c=c, i=i, d=d: b.set(db.collection(c).document(i), d)
           for c, i, d in a_firestore(lotes, menus, salidas, sello)]
    # Si ya había datos de ejemplo de otra carga, se quitan los que sobran.
    nuevos = {(c, i) for c, i, _ in a_firestore(lotes, menus, salidas, sello)}
    ops += [lambda b, c=c, i=i: b.delete(db.collection(c).document(i))
            for c, ids in ya.items() for i in ids if (c, i) not in nuevos]
    escribir(db, ops)
    print(f"\nCargados {len(nuevos)} documentos de ejemplo (demo = true).")
    print("En la app: Sincronizacion -> Sincronizar ahora, y luego Prediccion DRA.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
