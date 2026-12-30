import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/algorithm/dra_calculator.dart';
import 'package:alimentaperu_app/data/algorithm/proyeccion_dra.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';

enum EventoAlerta { disparo, escalamiento, actualizacion, resolucion }

class DecisionAlerta {
  final AlertaModel alerta;
  final EventoAlerta evento;
  const DecisionAlerta(this.alerta, this.evento);

  /// Disparo y escalamiento avisan a la usuaria; el resto solo se guarda.
  bool get notificar =>
      evento == EventoAlerta.disparo || evento == EventoAlerta.escalamiento;
}

/// Ciclo de vida de una alerta: activa → (reconocida) → resuelta.
///
/// Histéresis: una alerta crítica no baja a media hasta que las horas
/// restantes superan el umbral por [histeresisHoras], y no se resuelve hasta
/// superar los 7 días por ese mismo margen. Así un insumo que oscila
/// alrededor del umbral no genera una alerta nueva en cada evaluación.
class MaquinaAlertas {
  static const histeresisHoras = 24.0;

  /// Cambio mínimo en las horas restantes para volver a guardar la alerta
  /// (evita escribir en la nube en cada evaluación).
  static const cambioMinimoHoras = 6.0;

  static String idPara(String producto, String unidad, DateTime dia) =>
      '${producto}_${unidad}_${DateFormat('yyyyMMdd').format(dia)}'.replaceAll(
        '/',
        '-',
      );

  static DecisionAlerta? evaluar(
    AlertaModel? abierta,
    ProyeccionDra p,
    DateTime ahora,
  ) {
    final nivel = p.nivel;
    final h = p.horasRestantes;

    if (abierta == null || !abierta.abierta) {
      if (nivel == NivelRiesgo.optimo) return null;
      final critica = nivel == NivelRiesgo.critico;
      return DecisionAlerta(
        AlertaModel(
          id: idPara(p.producto, p.unidad, ahora),
          producto: p.producto,
          unidad: p.unidad,
          stockActual: p.stockActual,
          consumoDiario: p.consumoDiario,
          dra: p.draEfectivo,
          nivel: nivel.name,
          estado: EstadoAlerta.activa,
          fecha: ahora,
          horasRestantes: h,
          fechaAgotamiento: p.fechaAgotamiento,
          criticaDesde: critica ? ahora : null,
          horasAlDispararCritica: critica ? h : null,
          umbralHoras: p.umbralHoras,
          metodo: p.metodo,
          actualizadaEn: ahora,
        ),
        EventoAlerta.disparo,
      );
    }

    AlertaModel actualizar({String? nivelNuevo, String? estado}) =>
        abierta.copyWith(
          stockActual: p.stockActual,
          consumoDiario: p.consumoDiario,
          dra: () => p.draEfectivo,
          horasRestantes: () => h,
          fechaAgotamiento: () => p.fechaAgotamiento,
          umbralHoras: p.umbralHoras,
          metodo: p.metodo,
          nivel: nivelNuevo,
          estado: estado,
          actualizadaEn: ahora,
        );

    final limiteResolucion =
        IndicadorDra.umbralMedioDias * 24 + histeresisHoras;
    if (nivel == NivelRiesgo.optimo && (h == null || h > limiteResolucion)) {
      return DecisionAlerta(
        abierta.copyWith(
          estado: EstadoAlerta.resuelta,
          resueltaEn: ahora,
          stockActual: p.stockActual,
          horasRestantes: () => h,
          dra: () => p.draEfectivo,
          actualizadaEn: ahora,
        ),
        EventoAlerta.resolucion,
      );
    }

    if (!abierta.esCritica && nivel == NivelRiesgo.critico) {
      // Escalamiento: vuelve a "activa" aunque la media ya se hubiera visto.
      return DecisionAlerta(
        actualizar(
          nivelNuevo: NivelRiesgo.critico.name,
          estado: EstadoAlerta.activa,
        ).copyWith(criticaDesde: ahora, horasAlDispararCritica: h),
        EventoAlerta.escalamiento,
      );
    }

    if (abierta.esCritica &&
        nivel != NivelRiesgo.critico &&
        h != null &&
        h > p.umbralHoras + histeresisHoras) {
      return DecisionAlerta(
        actualizar(nivelNuevo: NivelRiesgo.medio.name),
        EventoAlerta.actualizacion,
      );
    }

    final antes = abierta.horasRestantes;
    final cambio =
        (antes == null) != (h == null) ||
        (antes != null && h != null && (antes - h).abs() >= cambioMinimoHoras);
    if (!cambio) return null;
    return DecisionAlerta(actualizar(), EventoAlerta.actualizacion);
  }
}
