"""Variables del modelo de consumo diario.

DEBEN calcularse igual que en lib/data/ml/features_consumo.dart. La prueba
test/data/ml_paridad_test.dart compara ambas implementaciones con los
vectores que exporta `entrenar.py --vectores`.

`historia` es el consumo de un insumo por día (días sin menú = 0), del más
antiguo al más reciente, y termina el día anterior a `dia_objetivo`.
"""

from __future__ import annotations

import math
from datetime import date

NOMBRES = [
    "dia_semana",
    "lag_1",
    "lag_2",
    "lag_7",
    "media_7",
    "media_14",
    "media_28",
    "desv_7",
    "frac_dias_consumo_7",
]

HISTORIA_MINIMA = 7


def _ultimos(h: list[float], n: int) -> list[float]:
    return h if len(h) <= n else h[-n:]


def _media(v: list[float]) -> float:
    return sum(v) / len(v) if v else 0.0


def _desviacion(v: list[float]) -> float:
    """Desviación estándar poblacional (ddof = 0)."""
    if len(v) < 2:
        return 0.0
    m = _media(v)
    return math.sqrt(sum((x - m) ** 2 for x in v) / len(v))


def calcular(historia: list[float], dia_objetivo: date) -> list[float]:
    def lag(k: int) -> float:
        return historia[-k] if len(historia) >= k else 0.0

    u7 = _ultimos(historia, 7)
    return [
        float(dia_objetivo.isoweekday()),  # lunes = 1 … domingo = 7
        lag(1),
        lag(2),
        lag(7),
        _media(u7),
        _media(_ultimos(historia, 14)),
        _media(_ultimos(historia, 28)),
        _desviacion(u7),
        (sum(1 for v in u7 if v > 0) / len(u7)) if u7 else 0.0,
    ]


def dataset(serie: list[float], fechas: list[date]) -> tuple[list[list[float]], list[float]]:
    """Un ejemplo por día con al menos HISTORIA_MINIMA días previos."""
    x, y = [], []
    for t in range(HISTORIA_MINIMA, len(serie)):
        x.append(calcular(serie[:t], fechas[t]))
        y.append(serie[t])
    return x, y
