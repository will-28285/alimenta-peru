<img src="assets/images/alimenta_peru_icon.png" width="96" alt="Icono de Alimenta Perú">

# Alimenta Perú

Aplicación móvil para comedores populares de Villa El Salvador, en Lima. Ayuda a controlar los alimentos, avisa antes de que un insumo se agote y organiza las reservas de raciones.

Proyecto académico de Ingeniería de Sistemas.

## Qué resuelve

| Problema del comedor | Qué hace la app |
|---|---|
| Los insumos se acaban sin aviso | Proyecta el consumo y alerta con al menos 48 horas de anticipación |
| Los alimentos vencen en el almacén | Usa primero los lotes que vencen antes (FEFO) y muestra un semáforo |
| La señal de internet falla | El inventario y los menús funcionan sin conexión y se sincronizan después |
| No se sabe cuántas raciones preparar | Permite reservar raciones y controla el cupo disponible |
| Los registros están en papel | Genera reportes en PDF e indicadores de gestión |

Tiene tres roles: administrador, cocina y comensal.

## Pantallas

| Panel principal | Trabajo sin conexión | Vencimientos | Reportes en PDF |
|---|---|---|---|
| <img src="docs/img/panel.png" width="200" alt="Panel del administrador con los módulos disponibles"> | <img src="docs/img/sin_conexion.png" width="200" alt="Inventario con aviso de trabajo sin conexión"> | <img src="docs/img/vencimientos.png" width="200" alt="Lista de insumos por fecha de vencimiento"> | <img src="docs/img/reportes_pdf.png" width="200" alt="Opciones para exportar reportes en PDF"> |

## Tecnologías

- **App:** Flutter y Dart, con arquitectura MVVM
- **Datos:** Cloud Firestore en la nube y SQLite en el teléfono
- **Acceso:** Firebase Authentication y reglas de seguridad por rol
- **Predicción:** Random Forest entrenado en Python y ejecutado dentro de la app
- **Menús:** sugerencias con Gemini y un motor de reglas de respaldo

## Predicción de consumo

![Comparación del error y el R² entre el promedio exponencial y Random Forest](docs/img/modelo.png)

En la prueba piloto, Random Forest tuvo un RMSE de 1.95, frente a 3.14 del promedio exponencial. El R² pasó de 0.08 a 0.65.

> **Alcance del resultado:** 25 de los 27 días usados son datos de ejemplo simulados. La prueba demuestra que el proceso funciona, pero todavía no mide su precisión en un comedor real.

## Pruebas

En la última ejecución registrada, de octubre de 2026, pasaron las 272 pruebas de la app y las 51 pruebas de las reglas de seguridad de Firestore.

```bash
flutter test
```

## Cómo ejecutarla

Este repositorio no incluye credenciales. Necesitas Flutter y un proyecto propio de Firebase:

```bash
flutter pub get
flutterfire configure
flutter run
```

`flutterfire configure` crea tu `google-services.json` y reemplaza la plantilla `lib/firebase_options.dart`. No subas esos archivos ni ninguna cuenta de servicio.

## Privacidad

El registro pide el consentimiento para usar datos personales, según la Ley N.° 29733. Los documentos y nombres que aparecen en las pruebas son inventados.

## Más información

La arquitectura, las reglas de sincronización, el modelo y los indicadores están en la [documentación técnica](docs/DOCUMENTACION.md).

## Autor

William Yaranga Paquiyauri
