"""Entrena el Random Forest de consumo diario y lo exporta para la app.

Entrada: CSV con columnas fecha (AAAA-MM-DD, hora de Lima), producto, unidad
y cantidad (ver exportar_datos.py). Cada serie (producto + unidad) se
completa con 0 los días sin menú, desde su primer consumo hasta la última
fecha del archivo.

Validación temporal: en cada serie, el primer 80 % de los días entrena y el
último 20 % prueba (nunca se entrena con el futuro). Se reportan RMSE, MAE y
R² del modelo y de la línea base (promedio exponencial, el respaldo de la
app) en el conjunto de prueba.

    python entrenar.py --datos consumo.csv --salida modelo_consumo.json
    python entrenar.py --datos consumo.csv --subir --credenciales clave.json
    python entrenar.py --datos consumo.csv --simular-dias 42   # prueba piloto

`--simular-dias N` completa EN MEMORIA los días sin menú real de los últimos
N días con consumo simulado (simulacion.py). No escribe nada en Firestore; el
modelo queda marcado con `fraccion_simulada` y sus métricas deben presentarse
como resultados con datos simulados.

`--subir` publica el modelo en Firestore (Configuracion/modelo_consumo); la
app lo descarga y lo guarda en el teléfono para usarlo sin conexión.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from collections import defaultdict
from datetime import date, datetime, timedelta, timezone

import numpy as np
from sklearn.ensemble import RandomForestRegressor
from sklearn.metrics import mean_absolute_error, mean_squared_error, r2_score
from sklearn.model_selection import TimeSeriesSplit

import features

# Firestore admite documentos de hasta 1 MiB; se deja margen.
TAMANO_MAXIMO = 900_000


def leer_filas(ruta: str) -> list[dict]:
    import csv

    with open(ruta, encoding="utf-8") as f:
        return list(csv.DictReader(f))


def series_de(filas: list[dict], desde: date | None = None) -> dict[tuple[str, str], tuple[list[date], list[float]]]:
    """Serie diaria por producto y unidad; con `desde`, ignora lo anterior."""
    por_dia: dict[tuple[str, str], dict[date, float]] = defaultdict(lambda: defaultdict(float))
    ultima = None
    for fila in filas:
        d = date.fromisoformat(fila["fecha"])
        if desde is not None and d < desde:
            continue
        c = float(fila["cantidad"])
        por_dia[(fila["producto"], fila["unidad"])][d] += c
        ultima = d if ultima is None or d > ultima else ultima
    series = {}
    for clave, dias in por_dia.items():
        con = [d for d, v in dias.items() if v > 0]
        if not con:
            continue
        d, fechas, valores = min(con), [], []
        while d <= ultima:
            fechas.append(d)
            valores.append(dias.get(d, 0.0))
            d += timedelta(days=1)
        series[clave] = (fechas, valores)
    return series


def ewma_un_paso(historia: list[float], alfa: float = 0.3) -> float:
    """Igual que PredictorEwma en la app (lib/data/ml/predictor_consumo.dart)."""
    if not historia:
        return 0.0
    s = historia[0]
    for v in historia[1:]:
        s = alfa * v + (1 - alfa) * s
    if len(historia) < features.HISTORIA_MINIMA:
        s = max(s, sum(historia) / len(historia))
    return s


def preparar(series, fraccion_prueba: float):
    xtr, ytr, xte, yte, base, grupos = [], [], [], [], [], []
    for (producto, unidad), (fechas, valores) in series.items():
        x, y = features.dataset(valores, fechas)
        if len(y) < 5:
            continue
        corte = int(round(len(y) * (1 - fraccion_prueba)))
        xtr += x[:corte]
        ytr += y[:corte]
        xte += x[corte:]
        yte += y[corte:]
        for t in range(corte, len(y)):
            dia = t + features.HISTORIA_MINIMA
            base.append(ewma_un_paso(valores[:dia]))
            grupos.append(f"{producto}|{unidad}")
    return (np.array(xtr, dtype=np.float32), np.array(ytr), np.array(xte, dtype=np.float32),
            np.array(yte), np.array(base), grupos)


def metricas(y, p) -> dict[str, float]:
    return {
        "rmse": float(math.sqrt(mean_squared_error(y, p))),
        "mae": float(mean_absolute_error(y, p)),
        "r2": float(r2_score(y, p)) if len(set(y)) > 1 else float("nan"),
    }


def buscar_hiperparametros(x, y) -> dict:
    """Validación cruzada temporal sobre el conjunto de entrenamiento."""
    mejor, mejor_rmse = None, float("inf")
    for n in (40, 60):
        for prof in (6, 8, 10):
            for hoja in (3, 5):
                errores = []
                for itr, ival in TimeSeriesSplit(n_splits=3).split(x):
                    m = RandomForestRegressor(
                        n_estimators=n, max_depth=prof, min_samples_leaf=hoja,
                        random_state=42, n_jobs=-1,
                    ).fit(x[itr], y[itr])
                    errores.append(math.sqrt(mean_squared_error(y[ival], m.predict(x[ival]))))
                rmse = float(np.mean(errores))
                if rmse < mejor_rmse:
                    mejor, mejor_rmse = dict(n_estimators=n, max_depth=prof, min_samples_leaf=hoja), rmse
    print(f"Mejores hiperparámetros (CV temporal): {mejor} · RMSE {mejor_rmse:.3f}")
    return mejor


def _g(v: float) -> float:
    return float(f"{v:.7g}")


def exportar(modelo: RandomForestRegressor, info: dict) -> str:
    arboles = []
    for est in modelo.estimators_:
        t = est.tree_
        hoja = t.children_left == -1
        arboles.append({
            "f": [0 if h else int(f) for f, h in zip(t.feature, hoja)],
            # Umbrales exactos: scikit-learn compara X en float32 contra el
            # umbral en float64; redondearlo cambia el camino en casos límite.
            "t": [0 if h else float(v) for v, h in zip(t.threshold, hoja)],
            "l": [int(v) for v in t.children_left],
            "r": [int(v) for v in t.children_right],
            "v": [_g(v) if h else 0 for v, h in zip(t.value[:, 0, 0], hoja)],
        })
    return json.dumps({
        "tipo": "random_forest_regresor",
        "features": features.NOMBRES,
        "arboles": arboles,
        **info,
    }, separators=(",", ":"), allow_nan=False)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--datos", required=True)
    ap.add_argument("--salida", default="modelo_consumo.json")
    ap.add_argument("--prueba", type=float, default=0.2, help="fracción final de cada serie para prueba")
    ap.add_argument("--buscar", action="store_true", help="búsqueda de hiperparámetros con CV temporal")
    ap.add_argument("--simular-dias", type=int, default=0,
                    help="completa en memoria los días sin menú de los últimos N días (prueba piloto)")
    ap.add_argument("--desde", help="AAAA-MM-DD: ignora los menús anteriores (p. ej. meses sin registro)")
    ap.add_argument("--vectores", help="exporta vectores de paridad Python-Dart a este JSON")
    ap.add_argument("--subir", action="store_true", help="publica en Firestore Configuracion/modelo_consumo")
    ap.add_argument("--credenciales", help="cuenta de servicio (con --subir)")
    args = ap.parse_args()

    filas = leer_filas(args.datos)
    if args.desde:
        filas = [f for f in filas if f["fecha"] >= args.desde]
    # Filas de datos_ejemplo.py (columna demo = 1): cuentan como simuladas.
    demo = {date.fromisoformat(f["fecha"]) for f in filas if f.get("demo") == "1"}
    reales = {date.fromisoformat(f["fecha"]) for f in filas
              if float(f["cantidad"]) > 0 and f.get("demo") != "1"}
    con_menu = reales | demo
    origen = {"fraccion_simulada": len(demo - reales) / max(1, len(con_menu))}
    if demo:
        origen |= {"dias_ejemplo": len(demo - reales), "dias_reales": len(reales)}
        print(f"Datos de ejemplo: {len(demo - reales)} de {len(con_menu)} días "
              f"({origen['fraccion_simulada']:.0%}). El modelo queda marcado como simulado.")
    desde = None
    if args.simular_dias > 0:
        import simulacion

        hoy = datetime.now(timezone(timedelta(hours=-5))).date()
        desde = hoy - timedelta(days=args.simular_dias)
        simuladas = simulacion.generar(args.simular_dias, hoy, con_menu)
        dias_sim = {f["fecha"] for f in simuladas}
        dias_reales = {d for d in con_menu if desde <= d < hoy}
        filas = filas + simuladas
        origen = {
            "fraccion_simulada": len(dias_sim) / max(1, len(dias_sim) + len(dias_reales)),
            "dias_simulados": len(dias_sim),
            "dias_reales": len(dias_reales),
        }
        print(f"PRUEBA PILOTO: {len(dias_sim)} días simulados + {len(dias_reales)} días reales "
              f"({origen['fraccion_simulada']:.0%} simulado). Nada se escribe en Firestore.")
    series = series_de(filas, desde)
    xtr, ytr, xte, yte, base, grupos = preparar(series, args.prueba)
    if len(ytr) < 30 or len(yte) < 5:
        sys.exit(f"Muy pocos datos: {len(ytr)} de entrenamiento y {len(yte)} de prueba. "
                 "Se necesitan al menos ~6 semanas de menús registrados.")
    print(f"{len(series)} series · {len(ytr)} ejemplos de entrenamiento · {len(yte)} de prueba")

    hp = buscar_hiperparametros(xtr, ytr) if args.buscar else dict(
        n_estimators=60, max_depth=8, min_samples_leaf=5)

    while True:
        modelo = RandomForestRegressor(random_state=42, n_jobs=-1, **hp).fit(xtr, ytr)
        pred = modelo.predict(xte)
        m_rf, m_base = metricas(yte, pred), metricas(yte, base)
        info = {
            "version": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "hiperparametros": hp,
            "metricas": {
                **m_rf,
                "rmse_base": m_base["rmse"],
                "mae_base": m_base["mae"],
                "r2_base": m_base["r2"],
                "n_entrenamiento": len(ytr),
                "n_prueba": len(yte),
                "series": len(series),
                **origen,
            },
            "importancia": dict(zip(features.NOMBRES, map(float, modelo.feature_importances_))),
        }
        info["metricas"] = {k: (None if isinstance(v, float) and math.isnan(v) else v)
                            for k, v in info["metricas"].items()}
        texto = exportar(modelo, info)
        if len(texto.encode()) <= TAMANO_MAXIMO or hp["n_estimators"] <= 10:
            break
        hp["n_estimators"] = int(hp["n_estimators"] * 0.8)
        print(f"Modelo de {len(texto) // 1024} KB: se reduce a {hp['n_estimators']} árboles")

    print(f"Random Forest  RMSE {m_rf['rmse']:.3f} · MAE {m_rf['mae']:.3f} · R² {m_rf['r2']:.3f}")
    print(f"Línea base EWMA RMSE {m_base['rmse']:.3f} · MAE {m_base['mae']:.3f} · R² {m_base['r2']:.3f}")
    por_serie = defaultdict(lambda: ([], []))
    for g, y, p in zip(grupos, yte, pred):
        por_serie[g][0].append(y)
        por_serie[g][1].append(p)
    for g, (y, p) in sorted(por_serie.items()):
        print(f"  {g:24s} RMSE {math.sqrt(mean_squared_error(y, p)):.3f}  (n={len(y)})")

    with open(args.salida, "w", encoding="utf-8") as f:
        f.write(texto)
    print(f"Modelo -> {args.salida} ({len(texto) // 1024} KB)")

    if args.vectores:
        idx = np.linspace(0, len(xte) - 1, num=min(50, len(xte)), dtype=int)
        with open(args.vectores, "w", encoding="utf-8") as f:
            json.dump({
                "x": [[float(v) for v in xte[i]] for i in idx],
                "y": [float(v) for v in modelo.predict(xte[idx])],
            }, f)
        print(f"Vectores de paridad -> {args.vectores}")

    if args.subir:
        if not args.credenciales:
            sys.exit("--subir necesita --credenciales")
        import firebase_admin
        from firebase_admin import credentials, firestore

        firebase_admin.initialize_app(credentials.Certificate(args.credenciales))
        firestore.client().collection("Configuracion").document("modelo_consumo").set({
            "modelo_json": texto,
            "version": info["version"],
            "metricas": info["metricas"],
            "datos_simulados": origen["fraccion_simulada"] > 0,
            "actualizado": firestore.SERVER_TIMESTAMP,
        })
        print("Publicado en Configuracion/modelo_consumo")


if __name__ == "__main__":
    main()
