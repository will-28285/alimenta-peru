"""Genera un CSV de consumo SINTÉTICO para probar el pipeline de entrenamiento.

ATENCIÓN: estos datos son inventados. Sirven solo para verificar que
entrenar.py y la app funcionan de punta a punta (y para la prueba de
paridad Python-Dart). Los resultados de la investigación (RMSE, R²) deben
calcularse con los datos reales exportados con exportar_datos.py.

    python generar_datos_sinteticos.py --salida sintetico.csv --dias 120
"""

from __future__ import annotations

import argparse
import csv
import random
from datetime import date, timedelta

# (producto, unidad, kg por día hábil aproximados)
INSUMOS = [
    ("Arroz", "kg", 12.0),
    ("Aceite", "lt", 1.5),
    ("Lenteja", "kg", 4.0),
    ("Papa", "kg", 9.0),
    ("Pollo", "kg", 6.0),
    ("Cebolla", "kg", 2.5),
]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--salida", default="sintetico.csv")
    ap.add_argument("--dias", type=int, default=120)
    ap.add_argument("--semilla", type=int, default=7)
    args = ap.parse_args()

    rnd = random.Random(args.semilla)
    inicio = date(2026, 1, 5)
    with open(args.salida, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["fecha", "producto", "unidad", "cantidad"])
        for d in range(args.dias):
            dia = inicio + timedelta(days=d)
            if dia.isoweekday() == 7:  # domingo no se cocina
                continue
            # Más raciones a fin de mes y los lunes (patrón inventado).
            factor = 1.0 + (0.15 if dia.day > 24 else 0) + (0.1 if dia.isoweekday() == 1 else 0)
            for producto, unidad, base in INSUMOS:
                if producto == "Lenteja" and dia.isoweekday() not in (1, 3, 5):
                    continue
                c = max(0.0, rnd.gauss(base * factor, base * 0.12))
                w.writerow([dia.isoformat(), producto, unidad, round(c, 2)])
    print(f"Datos sintéticos -> {args.salida}")


if __name__ == "__main__":
    main()
