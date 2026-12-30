# Alimenta Perú: documentación técnica

Aplicación móvil (Flutter) para la administración de recursos y la reserva de
raciones en comedores populares de Villa El Salvador (Lima, Perú).

- **Arquitectura:** MVVM con Provider (Vista → ViewModel → Repositorio/Servicio).
  Las vistas y los ViewModels no usan tipos de Firestore; reciben modelos de
  `lib/data/models`.
- **Backend:** Firebase Authentication, Cloud Firestore y Firebase AI Logic
  (Gemini). Plan Spark: no hay Cloud Functions.
- **Sin conexión (offline-first):** el inventario, los menús, las salidas,
  las alertas, los quiebres y los conteos viven en una base SQLite del
  teléfono (`lib/data/local`). Cada escritura deja una operación en una cola
  (outbox) y el motor de sincronización (`lib/data/sync`) la envía a
  Firestore al volver la señal, con resolución de conflictos por timestamp
  (ver *Arquitectura offline-first*). Donaciones, padrón y reservas siguen
  con la caché nativa de Firestore; la reserva necesita conexión porque
  reparte un cupo compartido.
- **Plan Spark (sin Cloud Functions):** el cálculo del DRA, las alertas y la
  aplicación de la cola corren en el teléfono, también en segundo plano
  (`lib/background`), y `firestore.rules` valida lo que el servidor no
  calcula.

## Requerimientos y dónde están

| RF | Implementación |
|---|---|
| RF-01 Roles (admin, cocina, comensal) | `lib/data/roles.dart`, `lib/viewmodels/login_viewmodel.dart`, `lib/views/widgets/ruta_protegida.dart` |
| RF-02 Donaciones e ingresos por lote | `lib/data/algorithm/validacion_lote.dart`, `donacion_viewmodel.dart`, `inventario_viewmodel.dart` |
| RF-03 FEFO, salidas extraordinarias, semáforo | `fifo_algorithm.dart`, `inventario_service.dart` (`_descontarFefo`), `semaforo_vencimiento.dart` |
| RF-04 Alertas DRA | `proyeccion_dra.dart` (DRA efectivo y umbral de 48 h), `maquina_alertas.dart`, `detector_quiebres.dart`, `motor_alertas.dart`, `notificacion_service.dart`, `lib/data/ml` (Random Forest) |
| Offline-first | `lib/data/local/almacen_local.dart`, `lib/data/sync` (HLC, outbox, `SyncEngine`, `SyncRemoto`), `lib/background/tarea_segundo_plano.dart` |
| Indicadores de la investigación | `indicadores_investigacion.dart`, `indicadores_repository.dart`, `indicadores_view.dart`, conteo físico, encuesta TAM, `actividad_service.dart` |
| RF-05 Menús con Gemini y respaldo local | `gemini_menu_service.dart`, `sugerencia_menu_repository.dart`, `motor_reglas_menu.dart` |
| RF-06 Padrón y raciones servidas | `beneficiario_service.dart`, `padron_beneficiarios_viewmodel.dart` |
| RF-07 Reportes PDF | `lib/data/reportes/reporte_pdf.dart`, `reportes_viewmodel.dart` |
| RF-08 Reserva de raciones | `reserva_service.dart` (transacción), `menu_diario_viewmodel.dart` |

### Decisiones del proyecto

- Datos personales (Ley N.° 29733): el registro de usuario y el alta de un
  beneficiario exigen marcar la aceptación del uso de datos. Se guarda
  `consentimiento_datos` y `consentimiento_fecha`, y `firestore.rules` rechaza
  el registro sin ellos. Los importados del padrón anterior conservan
  `importado_de` en lugar del consentimiento.
- La reserva **no cobra saldo**: solo aparta la ración (máximo 2 por día).
- Semáforo: rojo < 15 días (incluye vencidos), amarillo 15–30, verde > 30.
- DRA: ver *Alertas de desabastecimiento con 48 h de anticipación*. El
  consumo es lo usado en los menús (mermas y transferencias no cuentan) y el
  stock solo incluye lotes disponibles y no vencidos.
- Un menú registrado sin conexión que al sincronizar ya no tiene stock (otro
  teléfono lo usó antes) **se aplica igual** y lo que faltó queda en
  `faltantes`: la comida ya se preparó. Cuenta como `aplicada_con_faltante`.
- Tiempo de reposición por defecto: 24 h (editable por insumo desde la
  pantalla de predicción, `Configuracion/alertas_dra`).
- FEFO busca los lotes por nombre y filtra en memoria (agotados, vencidos y de
  otra unidad), porque los lotes antiguos no tienen el campo `estado`.
- Gemini: modelo `gemini-3.5-flash-lite`, tiempo máximo 20 s. Si no hay
  conexión, tarda, falla o no propone nada válido, responde el motor de reglas.

## Colecciones de Firestore

| Colección | Contenido |
|---|---|
| `usuarios/{uid}` | Cuenta y rol. Subcolección `historial_reservas`. |
| `Productos` | Lotes de inventario (`estado`: Disponible / Agotado). |
| `Menues` | Menús del día con raciones e insumos usados. |
| `Salidas` | Salidas extraordinarias: merma, transferencia, ajuste. |
| `Movimientos` | Ingresos por donación aprobada. |
| `Donaciones` | Donaciones de comensales (Pendiente / Completada). |
| `beneficiarios/{dni}` | Padrón; el DNI es el id. Subcolección `entregas/{día}`. |
| `alertas_prediccion` | Alertas DRA, un documento por episodio (activa → reconocida → resuelta). |
| `quiebres_stock` | Quiebres de stock con la anticipación de la alerta previa. |
| `conteos_inventario` | Conteos físicos vs. registro digital. |
| `predicciones_consumo` | Predicción del día siguiente, para medir el error real del modelo. |
| `sync_ops` | Una marca por operación de la cola: idempotencia e indicador de sincronización. |
| `encuestas_tam` | Encuesta TAM (una por persona y mes). |
| `actividad_usuarios` | Días de uso por usuario (usuarios recurrentes). |
| `cocineras`, `Configuracion` | Personal de cocina y configuración (`alertas_dra`, `modelo_consumo`). |

Los documentos que se sincronizan llevan `hlc` (reloj lógico híbrido),
`device_id` y `_sync_ts` (hora del servidor de la última escritura).

## Arquitectura offline-first

```
Vista → ViewModel → InventarioRepository ──► AlmacenLocal (SQLite)
                                               │  docs · outbox · descuentos_pendientes
                                               ▼
                      SyncEngine ── push (cola en orden) ──► SyncRemoto ──► Firestore
                                 ◄─ pull (_sync_ts > último) ─┘
```

1. **Escritura local atómica** (`EscritorLocal`): el documento y su operación
   se guardan en la misma transacción SQLite. Los descuentos FEFO hechos sin
   conexión quedan en `descuentos_pendientes`; el stock que se ve es el último
   conocido de la nube menos esos descuentos.
2. **Envío (push):** la cola se recorre en orden de HLC. Cada operación se
   aplica en una transacción de Firestore que además crea `sync_ops/{opId}`;
   si la operación llega dos veces (reintento tras un corte), la segunda no
   hace nada. Los menús y salidas vuelven a calcular FEFO con el stock real de
   la nube. Error temporal: reintento con espera exponencial (30 s … 30 min) y
   la cola se detiene para no romper el orden. Error permanente (permisos,
   datos inválidos): la operación queda *rechazada* y se ve en
   **Sincronización**.
3. **Descarga (pull):** por colección, los documentos con `_sync_ts` mayor al
   último visto (con 5 min de solapamiento). Una vez al día, descarga completa.
4. **Conflictos — last-write-wins por timestamp:** gana el HLC mayor (y, si
   empatan, el `device_id` mayor, así todos los teléfonos deciden igual). El
   HLC (`milisegundos × 1000 + contador`) avanza con las marcas recibidas, así
   un teléfono con la hora atrasada no escribe "en el pasado"; las reglas
   rechazan marcas más de 5 min en el futuro y una escritura con HLC menor al
   guardado. El stock **no** se resuelve por LWW (se perderían descuentos):
   los movimientos son operaciones que la nube aplica una por una.
5. **Disparadores:** al recuperar la red, cada 5 min con la app abierta, justo
   después de cada escritura y cada 15 min en segundo plano (Android
   WorkManager).

## Alertas de desabastecimiento con 48 h de anticipación

- **DRA efectivo** (`MotorProyeccionDra`): se simulan los próximos 60 días;
  cada día se descartan los lotes que vencieron y se consume por FEFO el
  consumo proyectado. Lo que vencerá antes de usarse no cuenta como reserva.
- **Consumo proyectado:** Random Forest (si hay un modelo publicado) o
  promedio exponencial (α = 0,3). Si el menú de hoy aún no se registró, hoy no
  entra a la historia (sería un 0 que atrasaría la alerta).
- **Umbral de disparo:**
  `48 h + reposición (24 h) + detección (1 h) + z·σ·√n/μ·24 h` (z = 1,65).
  Si las horas hasta el agotamiento son ≤ umbral, la alerta es **crítica** y
  se notifica. Medio: ≤ 7 días.
- **Ciclo de vida** (`MaquinaAlertas`): activa → reconocida ("ya lo estoy
  gestionando") → resuelta, con histéresis de 24 h para no reabrir alertas
  cuando el stock oscila cerca del umbral. Escalar de medio a crítico vuelve
  a avisar.
- **Notificación:** local, en cada teléfono del personal, también sin
  conexión y con la app cerrada (tarea cada 15 min; Android puede demorarla
  en ahorro de batería). Sin servidor no hay push entre teléfonos.
- **Verificación:** `test/data/proyeccion_dra_test.dart` simula el comedor
  hora por hora y comprueba que la alerta crítica llega con ≥ 48 h + reposición
  antes del desabastecimiento real; `motor_alertas_test.dart` lo comprueba de
  punta a punta con quiebres.

## Modelo de consumo (Random Forest)

En `ml/` (Python 3.12+):

```bash
cd ml
python -m venv .venv && .venv/Scripts/activate   # Windows
pip install -r requirements.txt
python exportar_datos.py --credenciales clave.json --salida consumo.csv
python entrenar.py --datos consumo.csv --buscar --subir --credenciales clave.json
```

- Variables (`features.py` = `lib/data/ml/features_consumo.dart`): día de la
  semana, consumo de 1, 2 y 7 días antes, medias de 7, 14 y 28 días,
  desviación de 7 días y fracción de días con consumo.
- Validación temporal: el último 20 % de cada serie es de prueba. Se reportan
  RMSE, MAE y R² del modelo y de la línea base (promedio exponencial).
- `--subir` publica el modelo en `Configuracion/modelo_consumo`; la app lo
  descarga y lo guarda para usarlo sin conexión.
- `entrenar_modelo.bat` hace todo el flujo (exportar, revisar, entrenar;
  `subir` publica). Con menos de 30 días con menú, `revisar_datos.py` lo
  detiene.
- **Prueba piloto:** `entrenar_modelo.bat piloto [subir]` completa los días
  sin menú de los últimos 42 días con consumo simulado (`simulacion.py`)
  **solo en memoria**: nada simulado se escribe en Firestore, así las alertas
  reales no lo ven. El modelo queda con `fraccion_simulada` y la app y el PDF
  de indicadores lo muestran como "prueba piloto con datos simulados".
- `datos_piloto.py revisar | limpiar | quitar-simulados` revisa y limpia
  `Menues` (fecha futura, cantidades no creíbles) con respaldo previo.
- `generar_datos_sinteticos.py` produce datos **inventados** solo para probar
  el pipeline y la paridad Python–Dart (`test/fixtures`). Los resultados de la
  tesis deben calcularse con datos reales.
- La cuenta de servicio (`clave.json`) no se sube a git.

## Indicadores de la investigación

Pantalla **Indicadores** (admin): elige el periodo de preprueba y el de
posprueba, y exporta el PDF.

| Indicador | Definición operacional |
|---|---|
| Módulo offline funcional | Sí: base local, cola y sincronización. |
| % transacciones sincronizadas | `sync_ops` aplicadas o resueltas por LWW ÷ total del periodo (y latencia media). |
| RMSE y R² | De prueba (entrenamiento) y de producción: predicción del día siguiente vs. consumo real. |
| % alertas con ≥ 48 h | Alertas críticas cuyo agotamiento proyectado, al dispararse, estaba a ≥ 48 h; y quiebres precedidos por una alerta crítica con ≥ 48 h. |
| Error de inventario | Promedio de \|físico − digital\| ÷ físico de los conteos físicos. |
| Quiebres por trimestre | Insumo con consumo en los últimos 30 días sin stock utilizable; también cuántos duraron > 48 h. |
| Merma por caducidad | kg de mermas con causa *vencimiento* por mes, y kg que vencieron en el almacén sin registrarse. |
| TAM | Promedio Likert 1–5 por constructo (utilidad, facilidad, actitud, intención). |
| Usuarios activos recurrentes | Activos en 2 o más semanas del periodo ÷ activos en el periodo. |

Las reglas de acceso están en `firestore.rules`.

## Ejecutar

```bash
flutter pub get
flutter run
```

Probar a mano sin tocar producción (Firebase Local Emulator Suite; requiere
Firebase CLI y Java, por ejemplo el que trae Android Studio):

```bash
firebase emulators:start --project demo-alimentaperu
flutter run --dart-define=USE_EMULATOR=true
# Dispositivo físico: agregar --dart-define=EMULATOR_HOST=<ip-del-pc>
```

Con el emulador la sugerencia con Gemini queda desactivada y responde el motor
de reglas local.

### Antes de usar Gemini en el proyecto real (consola de Firebase)

1. **AI Services → AI Logic:** elegir *Gemini Developer API*.
2. **App Check:** registrar la app Android con Play Integrity (huella SHA-256).
3. En desarrollo, registrar el token de depuración de App Check que aparece en
   el logcat al ejecutar sin `USE_EMULATOR`.

La clave de Gemini queda en los servidores de Firebase; nunca va en el código.

Un APK instalado a mano (fuera de Google Play) no pasa Play Integrity. Para
probar Gemini con él:

```bash
flutter build apk --release --dart-define=APPCHECK_DEBUG=true
```

y registrar en **App Check → Administrar tokens de depuración** el token que
aparece en el logcat (`adb logcat | grep DebugAppCheckProvider`).

### Ingreso y registro con Google

1. **Authentication → Método de acceso:** habilitar *Google*.
2. **Configuración del proyecto → app Android:** agregar las huellas SHA-1 y
   SHA-256 de la clave con la que se firma el APK (hoy, la de depuración:
   `keytool -list -v -keystore ~/.android/debug.keystore -storepass android`).
3. Descargar de nuevo `google-services.json` y reemplazar
   `android/app/google-services.json` (debe traer `oauth_client`).

El registro con Google pide los mismos datos personales del formulario; el
correo sale de la cuenta de Google. El ingreso con Google solo funciona para
cuentas ya registradas.

### Firmar la versión de lanzamiento

1. Crear la clave (una sola vez, fuera del repositorio):
   `keytool -genkey -v -keystore ~/alimentaperu-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias alimentaperu`
2. Crear `android/key.properties` (está en `.gitignore`, no se sube):

   ```properties
   storePassword=<contraseña del almacén>
   keyPassword=<contraseña de la clave>
   keyAlias=alimentaperu
   storeFile=<ruta absoluta al archivo .jks>
   ```
3. `flutter build apk --release`. Sin `key.properties` la compilación sigue
   firmándose con la clave de depuración, como antes.
4. Registrar las huellas SHA-1 y SHA-256 de la clave nueva en Firebase
   (ingreso con Google y App Check).

El identificador sigue siendo `com.example.alimentaperu_app`. Para cambiarlo
hay que registrar antes la app Android nueva en la consola de Firebase y
reemplazar `android/app/google-services.json`; si solo se cambia en Gradle, la
compilación falla porque el archivo no trae un cliente para el paquete nuevo.

## Pruebas

```bash
flutter analyze
flutter test                      # unitarias, de sincronización (SQLite en memoria) y de widgets
flutter test --coverage           # cobertura en coverage/lcov.info

# Reglas de Firestore (con el emulador encendido)
cd test_rules && npm install && npm test
```
