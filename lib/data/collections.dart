/// Nombres reales de las colecciones en Firestore.
/// Las vistas no deben referenciar estos strings; usar servicios.
class Collections {
  static const usuarios = 'usuarios';
  static const menues = 'Menues';
  static const productos = 'Productos';
  static const donaciones = 'Donaciones';
  static const cocineras = 'cocineras';
  static const salidas = 'Salidas';
  static const movimientos = 'Movimientos';
  static const historialReservas = 'historial_reservas';
  static const reservas = 'reservas';
  static const faltasComensal = 'faltas_comensal';
  static const alertasPrediccion = 'alertas_prediccion';
  static const beneficiarios = 'beneficiarios';
  static const entregas = 'entregas';
  static const configuracion = 'Configuracion';

  // Sincronización e indicadores de la investigación.
  static const syncOps = 'sync_ops';
  static const quiebresStock = 'quiebres_stock';
  static const conteosInventario = 'conteos_inventario';
  static const prediccionesConsumo = 'predicciones_consumo';
  static const encuestasTam = 'encuestas_tam';
  static const actividadUsuarios = 'actividad_usuarios';
}
