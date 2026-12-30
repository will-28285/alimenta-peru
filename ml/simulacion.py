"""Consumo SIMULADO para la prueba piloto del modelo.

Completa en memoria los días sin menú real (sin domingos) con un menú del
día inventado. Nunca se escribe en Firestore: la app y sus alertas solo ven
los menús reales. El modelo entrenado con estos días queda marcado con
`fraccion_simulada` en sus métricas, y sus RMSE y R² deben presentarse como
resultados con datos simulados.
"""

from __future__ import annotations

import random
from datetime import date, timedelta

# Recetas de la app (lib/data/algorithm/motor_reglas_menu.dart) con
# cantidades aproximadas para un día de comedor. Son valores inventados.
RECETAS = {
    "Arroz con pollo": [("Arroz", 12.0, "kg"), ("Pollo", 6.0, "kg"), ("Cebolla", 2.0, "kg"),
                        ("Ajo", 0.3, "kg"), ("Aceite", 1.0, "lt")],
    "Lentejas": [("Lenteja", 5.0, "kg"), ("Arroz", 10.0, "kg"), ("Cebolla", 2.0, "kg"),
                 ("Ajo", 0.3, "kg"), ("Aceite", 1.0, "lt")],
    "Estofado": [("Pollo", 6.0, "kg"), ("Papa", 9.0, "kg"), ("Zanahoria", 3.0, "kg"),
                 ("Tomate", 2.0, "kg"), ("Cebolla", 2.0, "kg"), ("Arroz", 10.0, "kg")],
    "Sopa de Mote": [("Carne de res", 5.0, "kg"), ("Papa", 8.0, "kg"), ("Zanahoria", 3.0, "kg"),
                     ("Cebolla", 2.0, "kg")],
}
# Lunes a sábado; el domingo no se cocina.
ROTACION = ["Lentejas", "Arroz con pollo", "Estofado", "Lentejas", "Sopa de Mote", "Arroz con pollo"]


def generar(dias: int, hasta: date, ocupados: set[date], semilla: int = 7) -> list[dict]:
    """Filas (fecha, producto, unidad, cantidad) de los `dias` anteriores a
    `hasta`, solo en los días sin menú real y sin domingos."""
    rnd = random.Random(semilla)
    filas = []
    for k in range(dias, 0, -1):
        d = hasta - timedelta(days=k)
        if d.isoweekday() == 7 or d in ocupados:
            continue
        plato = ROTACION[d.isoweekday() - 1]
        # Algo más de raciones a fin de mes y los lunes (patrón inventado).
        factor = 1.0 + (0.15 if d.day > 24 else 0) + (0.1 if d.isoweekday() == 1 else 0)
        for producto, base, unidad in RECETAS[plato]:
            filas.append({
                "fecha": d.isoformat(),
                "producto": producto,
                "unidad": unidad,
                "cantidad": round(max(0.1, rnd.gauss(base * factor, base * 0.12)), 2),
            })
    return filas
