@echo off
rem Punto unico para entrenar el modelo de consumo con los datos reales.
rem   entrenar_modelo.bat          exporta, revisa y entrena (no publica)
rem   entrenar_modelo.bat subir    ademas publica el modelo en Firestore
rem   entrenar_modelo.bat piloto [subir]  prueba piloto: simula en memoria los dias sin menu
chcp 65001 >nul
setlocal
cd /d "%~dp0"

if not exist clave.json (
  echo Falta ml\clave.json, la cuenta de servicio del proyecto.
  echo   Consola de Firebase - Configuracion del proyecto - Cuentas de servicio
  echo   - Generar nueva clave privada. Guarda el archivo como ml\clave.json.
  echo   Ese archivo no se sube a git.
  exit /b 1
)

where python >nul 2>&1
if errorlevel 1 (
  echo No se encontro Python en el PATH. Instala Python 3.12 o superior.
  exit /b 1
)

if not exist .venv\Scripts\python.exe (
  echo Creando el entorno de Python...
  python -m venv .venv
  if errorlevel 1 exit /b 1
)
set PY=.venv\Scripts\python.exe

echo Instalando dependencias...
%PY% -m pip install -q -r requirements.txt
if errorlevel 1 exit /b 1

echo.
echo [1/3] Exportando los menus registrados desde Firestore...
%PY% exportar_datos.py --credenciales clave.json --salida consumo.csv
if errorlevel 1 exit /b 1

echo.
if /i "%~1"=="piloto" goto piloto

echo [2/3] Revisando si los datos alcanzan...
%PY% revisar_datos.py consumo.csv
if errorlevel 1 (
  echo Para una prueba piloto con datos simulados:  entrenar_modelo.bat piloto
  exit /b 1
)

echo.
set EXTRA=
if /i "%~1"=="subir" set EXTRA=--subir --credenciales clave.json
echo [3/3] Entrenando con datos reales...
%PY% entrenar.py --datos consumo.csv --buscar --salida modelo_consumo.json %EXTRA%
if errorlevel 1 exit /b 1
goto fin

:piloto
rem Los dias sin menu se simulan EN MEMORIA (simulacion.py); Firestore no cambia.
set EXTRA=
if /i "%~2"=="subir" set EXTRA=--subir --credenciales clave.json
echo [2/3] PRUEBA PILOTO: se completan con datos simulados los ultimos 42 dias.
echo [3/3] Entrenando...
%PY% entrenar.py --datos consumo.csv --simular-dias 42 --buscar --salida modelo_consumo.json %EXTRA%
if errorlevel 1 exit /b 1
echo.
echo ATENCION: metricas con datos simulados. En la tesis van como prueba piloto.

:fin
echo.
if defined EXTRA (
  echo Modelo publicado. La app lo descarga al abrirse con conexion.
) else (
  echo Revisa el RMSE y el R2 frente a la linea base EWMA. Para publicar agrega "subir".
)
exit /b 0
