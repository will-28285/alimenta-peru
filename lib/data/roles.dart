/// Roles guardados en `usuarios/{uid}.rol` y qué rutas puede abrir cada uno.
/// Las Security Rules de Firestore (firestore.rules) aplican la misma matriz.
class Roles {
  static const admin = 'admin';
  static const cocina = 'cocina';
  static const comensal = 'comensal';

  /// Normaliza el valor guardado; cualquier valor desconocido se trata como
  /// comensal, que es el rol con menos permisos.
  static String normalizar(String? rol) {
    final r = (rol ?? '').trim().toLowerCase();
    return r == admin || r == cocina ? r : comensal;
  }

  /// Personal del comedor: maneja inventario y alertas.
  static bool esPersonal(String? rol) {
    final r = normalizar(rol);
    return r == admin || r == cocina;
  }

  static String panelDe(String rol) {
    switch (normalizar(rol)) {
      case admin:
        return '/dashboard';
      case cocina:
        return '/panel_cocina';
      default:
        return '/comensal_dashboard';
    }
  }

  static const rutasPublicas = {
    '/splash',
    '/login',
    '/registro',
    '/forgot_password',
  };

  static const _rutasCocina = {
    '/panel_cocina',
    '/registro_menu',
    '/inventario',
    '/registro_ingreso',
    '/registro_salida',
    '/salida_extraordinaria',
    '/reporte_stock',
    '/prediccion_dra',
    '/mostrador',
    '/conteo_fisico',
    '/estado_sync',
    '/encuesta_tam',
  };

  static const _rutasSoloAdmin = {
    '/dashboard',
    '/beneficiarias',
    '/padron_lista',
    '/registro_cocinera',
    '/gestion_donaciones',
    '/reportes',
    '/indicadores',
    '/monitor_reservas',
    '/raciones_servidas',
  };

  static const _rutasComensal = {
    '/comensal_dashboard',
    '/menu_diario',
    '/donacion',
    '/encuesta_tam',
  };

  static bool puedeAcceder(String rol, String ruta) {
    if (rutasPublicas.contains(ruta)) return true;
    switch (normalizar(rol)) {
      case admin:
        return _rutasSoloAdmin.contains(ruta) ||
            (_rutasCocina.contains(ruta) && ruta != '/panel_cocina');
      case cocina:
        return _rutasCocina.contains(ruta);
      default:
        return _rutasComensal.contains(ruta);
    }
  }
}
