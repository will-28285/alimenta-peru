import 'dart:async';
import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/services/correccion_nombres_service.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';

import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/donacion_service.dart';
import 'package:alimentaperu_app/data/services/cocinera_service.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/services/alerta_service.dart';
import 'package:alimentaperu_app/data/services/reserva_service.dart';
import 'package:alimentaperu_app/data/services/beneficiario_service.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/repositories/sugerencia_menu_repository.dart';
import 'package:alimentaperu_app/data/services/gemini_menu_service.dart';
import 'package:alimentaperu_app/data/services/actividad_service.dart';
import 'package:alimentaperu_app/data/services/encuesta_tam_service.dart';
import 'package:alimentaperu_app/data/services/notificacion_service.dart';
import 'package:alimentaperu_app/data/services/servicios_offline.dart';
import 'package:alimentaperu_app/data/repositories/indicadores_repository.dart';
import 'package:alimentaperu_app/background/tarea_segundo_plano.dart';
import 'package:alimentaperu_app/data/diagnostico.dart';
import 'package:alimentaperu_app/views/tema.dart';
import 'package:alimentaperu_app/viewmodels/estado_sync_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/conteo_fisico_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/encuesta_tam_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/indicadores_viewmodel.dart';
import 'package:alimentaperu_app/views/admin/inventario/conteo_fisico_view.dart';
import 'package:alimentaperu_app/views/admin/indicadores/indicadores_view.dart';
import 'package:alimentaperu_app/views/admin/sync/estado_sync_view.dart';
import 'package:alimentaperu_app/views/encuesta/encuesta_tam_view.dart';

import 'package:alimentaperu_app/viewmodels/login_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/registro_usuario_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/forgot_password_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/menu_diario_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/donacion_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/registro_menu_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/registro_cocinera_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/padron_beneficiarios_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/gestion_donaciones_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/inventario_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/prediccion_dra_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/conexion_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/sugerencia_menu_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/reportes_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/servicio_reservas_viewmodel.dart';
import 'package:alimentaperu_app/data/services/procesador_reservas.dart';

import 'package:alimentaperu_app/data/roles.dart';
import 'package:alimentaperu_app/views/widgets/ruta_protegida.dart';
import 'package:alimentaperu_app/views/auth/splash_screen.dart';
import 'package:alimentaperu_app/views/auth/login_view.dart';
import 'package:alimentaperu_app/views/auth/registro_usuario_view.dart';
import 'package:alimentaperu_app/views/auth/forgot_password_view.dart';
import 'package:alimentaperu_app/views/admin/admin_dashboard.dart';
import 'package:alimentaperu_app/views/admin/registro_menu/registro_menu_view.dart';
import 'package:alimentaperu_app/views/admin/reportes_view.dart';
import 'package:alimentaperu_app/views/admin/prediccion/prediccion_dra_view.dart';
import 'package:alimentaperu_app/views/admin/inventario/inventario_view.dart';
import 'package:alimentaperu_app/views/admin/inventario/registro_ingreso_view.dart';
import 'package:alimentaperu_app/views/admin/inventario/registro_salida_view.dart';
import 'package:alimentaperu_app/views/admin/inventario/reporte_stock_view.dart';
import 'package:alimentaperu_app/views/admin/inventario/salida_extraordinaria_view.dart';
import 'package:alimentaperu_app/views/comensal/comensal_dashboard_view.dart';
import 'package:alimentaperu_app/views/comensal/menu_diario_view.dart';
import 'package:alimentaperu_app/views/comensal/donacion_view.dart';
import 'package:alimentaperu_app/views/admin/beneficiarias/beneficiarias_view.dart';
import 'package:alimentaperu_app/views/admin/beneficiarias/padron_beneficiarios_view.dart';
import 'package:alimentaperu_app/views/admin/beneficiarias/gestion_donaciones_view.dart';
import 'package:alimentaperu_app/views/admin/beneficiarias/registro_cocinera_view.dart';
import 'package:alimentaperu_app/views/reservas/monitor_reservas_view.dart';
import 'package:alimentaperu_app/views/reservas/mostrador_view.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'es_PE';
  await initializeDateFormatting('es_PE');
  // Pruebas manuales sin tocar producción:
  // flutter run --dart-define=USE_EMULATOR=true [--dart-define=EMULATOR_HOST=<ip>]
  const usarEmulador = bool.fromEnvironment('USE_EMULATOR');
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Modo offline: caché local y cola de escrituras nativas de Firestore.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );
  if (usarEmulador) {
    // 10.0.2.2 es el PC visto desde el emulador de Android.
    const host = String.fromEnvironment(
      'EMULATOR_HOST',
      defaultValue: '10.0.2.2',
    );
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  } else {
    // Firebase AI Logic exige App Check. En desarrollo se usa el token de
    // depuración registrado en la consola; en la versión final, Play Integrity.
    // Un APK instalado fuera de Play no pasa Play Integrity: para probarlo,
    // compilar con --dart-define=APPCHECK_DEBUG=true y registrar su token.
    const appCheckDepuracion = bool.fromEnvironment('APPCHECK_DEBUG');
    // Token de depuración fijo (--dart-define=APPCHECK_TOKEN=...): se
    // registra una sola vez en la consola y sirve aunque se reinstale la app.
    // Sin él, cada instalación genera uno nuevo que hay que volver a
    // registrar. No se guarda en el repositorio.
    const tokenDepuracion = String.fromEnvironment('APPCHECK_TOKEN');
    // App Check solo lo usa Gemini: si tarda o falla, la app abre igual y
    // las sugerencias usan el motor de reglas.
    await _sinBloquear(
      'App Check',
      () => FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode || appCheckDepuracion
            ? AndroidDebugProvider(
                debugToken: tokenDepuracion.isEmpty ? null : tokenDepuracion,
              )
            : const AndroidPlayIntegrityProvider(),
      ),
    );
  }
  // Base local del teléfono (offline-first), sincronización y alertas.
  final notificaciones = NotificacionService();
  await _sinBloquear(
    'Notificaciones',
    () => notificaciones.iniciar(
      alTocar: (_) => navegador.currentState?.pushNamed('/prediccion_dra'),
    ),
  );
  // Servidor de los datos: si cambia, la copia del teléfono se rehace.
  final origenDatos =
      '${usarEmulador ? 'emulador' : 'produccion'}:'
      '${Firebase.app().options.projectId}';
  final servicios = await _abrirServicios(notificaciones, origenDatos);
  // Registro de diagnóstico (Sincronización → Diagnóstico): errores, tiempos
  // y congelamientos, para revisar sin conectar el celular por USB.
  await Diagnostico.iniciar(servicios.almacen);
  final errorFlutter = FlutterError.onError;
  FlutterError.onError = (d) {
    Diagnostico.agregar(
      'ERROR ${d.exceptionAsString()} · ${Diagnostico.pantalla}',
    );
    errorFlutter?.call(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    Diagnostico.agregar('ERROR $e · ${Diagnostico.pantalla}');
    return true;
  };
  // En primer plano la app sincroniza sola; en segundo plano lo hace la
  // tarea periódica (ver TareaSegundoPlano).
  _ciclo = AppLifecycleListener(
    onResume: () {
      Diagnostico.reiniciarLatido();
      unawaited(servicios.marcarActiva());
    },
    onPause: () => unawaited(servicios.marcarInactiva()),
  );
  runApp(
    MyApp(
      servicios: servicios,
      notificaciones: notificaciones,
      usarIA: !usarEmulador,
    ),
  );
}

// ignore: unused_element
AppLifecycleListener? _ciclo;

/// Ejecuta un paso del arranque con un tiempo máximo: si falla o tarda, se
/// registra y la app sigue abriendo.
Future<void> _sinBloquear(String que, Future<void> Function() paso) async {
  try {
    await paso().timeout(const Duration(seconds: 6));
  } catch (e) {
    debugPrint('Arranque: $que no respondió ($e)');
  }
}

/// Abre la base local. Si la tarea en segundo plano la tiene ocupada, se
/// reintenta unas veces en lugar de quedar esperando para siempre.
Future<ServiciosOffline> _abrirServicios(
  NotificacionService n,
  String origenDatos,
) async {
  Object? ultimo;
  for (var intento = 0; intento < 3; intento++) {
    try {
      return await ServiciosOffline.crear(
        uid: () => FirebaseAuth.instance.currentUser?.uid,
        notificador: n,
        origen: origenDatos,
      ).timeout(const Duration(seconds: 10));
    } catch (e) {
      ultimo = e;
      debugPrint('Arranque: base local, intento ${intento + 1}: $e');
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }
  throw StateError('No se pudo abrir la base local: $ultimo');
}

/// Para abrir la pantalla de alertas al tocar una notificación.
final navegador = GlobalKey<NavigatorState>();

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    required this.servicios,
    required this.notificaciones,
    this.usarIA = true,
  });

  final ServiciosOffline servicios;
  final NotificacionService notificaciones;

  /// Con el emulador la IA queda apagada: Gemini no se emula y no se quiere
  /// tocar el proyecto real durante las pruebas.
  final bool usarIA;

  Future<void> _alIniciarSesion(String uid, String rol) async {
    await servicios.alIniciarSesion(rol);
    unawaited(ActividadService().registrar(uid, rol));
    if (Roles.esPersonal(rol)) {
      await notificaciones.pedirPermiso();
      await TareaSegundoPlano.registrar();
    }
  }

  Future<void> _alCerrarSesion() async {
    await servicios.alCerrarSesion();
    await TareaSegundoPlano.cancelar();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider(create: (_) => AuthService()),
        Provider(create: (_) => DonacionService()),
        Provider(create: (_) => CocineraService()),
        Provider(create: (_) => ConnectivityService()),
        Provider.value(value: servicios),
        Provider.value(value: servicios.alertas),
        Provider.value(value: servicios.inventario),
        Provider.value(value: servicios.motor),
        Provider(create: (_) => EncuestaTamService()),
        Provider(
          create: (c) => IndicadoresRepository(
            inventario: servicios.inventario,
            alertas: servicios.alertas,
            almacen: servicios.almacen,
            encuestas: c.read<EncuestaTamService>(),
            actividad: ActividadService(),
            configuracion: servicios.configuracion,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => EstadoSyncViewModel(servicios.sync, servicios.almacen),
        ),
        ChangeNotifierProvider(
          create: (_) => ConteoFisicoViewModel(servicios.inventario),
        ),
        ChangeNotifierProvider(
          create: (c) => IndicadoresViewModel(c.read<IndicadoresRepository>()),
        ),
        Provider(create: (_) => ReservaService()),
        // Liberación por tolerancia desde el panel del personal (sin Cloud
        // Functions): se activa mientras el panel está abierto.
        Provider(
          create: (c) => ProcesadorReservas(
            c.read<ReservaService>(),
            uid: () => c.read<AuthService>().currentUid,
          ),
          dispose: (_, p) => p.detener(),
        ),
        Provider(create: (_) => BeneficiarioService()),
        ChangeNotifierProvider(
          create: (c) => ConexionViewModel(c.read<ConnectivityService>()),
        ),
        Provider(
          create: (c) => SugerenciaMenuRepository(
            inventario: c.read<InventarioRepository>(),
            connectivity: c.read<ConnectivityService>(),
            ia: usarIA ? GeminiMenuService() : null,
          ),
        ),
        ChangeNotifierProvider(
          create: (c) =>
              SugerenciaMenuViewModel(c.read<SugerenciaMenuRepository>()),
        ),
        ChangeNotifierProvider(
          create: (c) => ReportesViewModel(
            c.read<InventarioRepository>(),
            c.read<DonacionService>(),
            c.read<AlertaService>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => LoginViewModel(
            c.read<AuthService>(),
            alIniciarSesion: (uid, rol) =>
                unawaited(_alIniciarSesion(uid, rol)),
            alCerrarSesion: _alCerrarSesion,
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => RegistroUsuarioViewModel(c.read<AuthService>()),
        ),
        ChangeNotifierProvider(
          create: (c) => ForgotPasswordViewModel(c.read<AuthService>()),
        ),
        ChangeNotifierProvider(
          create: (c) => MenuDiarioViewModel(
            c.read<ReservaService>(),
            c.read<AuthService>(),
            c.read<ConnectivityService>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => DonacionViewModel(
            c.read<DonacionService>(),
            c.read<AuthService>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => RegistroMenuViewModel(
            c.read<InventarioRepository>(),
            c.read<CocineraService>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => RegistroCocineraViewModel(c.read<CocineraService>()),
        ),
        ChangeNotifierProvider(
          create: (c) =>
              PadronBeneficiariosViewModel(c.read<BeneficiarioService>()),
        ),
        ChangeNotifierProvider(
          create: (c) => GestionDonacionesViewModel(c.read<DonacionService>()),
        ),
        ChangeNotifierProvider(
          create: (c) => InventarioViewModel(
            c.read<InventarioRepository>(),
            c.read<AuthService>(),
            correccion: CorreccionNombresService(),
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => ServicioReservasViewModel(
            c.read<ReservaService>(),
            c.read<AuthService>(),
            c.read<ConnectivityService>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => PrediccionDraViewModel(
            servicios.motor,
            configuracion: servicios.configuracion,
            uid: () => c.read<AuthService>().currentUid,
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => EncuestaTamViewModel(
            c.read<EncuestaTamService>(),
            c.read<AuthService>(),
            rol: () => c.read<LoginViewModel>().rol,
          ),
        ),
      ],
      child: MaterialApp(
        navigatorKey: navegador,
        // Todo en español: calendarios, botones del sistema, copiar/pegar.
        locale: const Locale('es', 'PE'),
        supportedLocales: const [Locale('es', 'PE'), Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        navigatorObservers: [Diagnostico.observador],
        debugShowCheckedModeBanner: false,
        title: 'Alimenta Perú',
        theme: TemaApp.claro,
        initialRoute: '/splash',
        // Toda ruta no pública pasa por la guarda de rol.
        routes: _protegerRutas({
          '/splash': (context) => const SplashScreen(),
          '/login': (context) => const LoginView(),
          '/registro': (context) => const RegistroUsuarioView(),
          '/forgot_password': (context) => const ForgotPasswordView(),
          '/dashboard': (context) => const AdminDashboard(),
          '/panel_cocina': (context) => const AdminDashboard(),
          '/registro_menu': (context) => const RegistroMenuView(),
          '/beneficiarias': (context) => const GestionBeneficiariasView(),
          '/reportes': (context) => const ReportesDashboardView(),
          '/prediccion_dra': (context) => const PrediccionDraView(),
          '/inventario': (context) => const InventarioView(),
          '/registro_ingreso': (context) => const RegistroIngresoView(),
          '/registro_salida': (context) => const RegistroSalidaView(),
          '/reporte_stock': (context) => const ReporteStockView(),
          '/salida_extraordinaria': (context) =>
              const SalidaExtraordinariaView(),
          '/comensal_dashboard': (context) => const ComensalDashboardView(),
          '/donacion': (context) => const DonacionView(),
          '/menu_diario': (context) => const MenuDiarioView(),
          '/padron_lista': (context) => const PadronBeneficiariosView(),
          '/registro_cocinera': (context) => const RegistroCocineraView(),
          '/gestion_donaciones': (context) => const GestionDonacionesView(),
          '/raciones_servidas': (context) => const MonitorReservasView(),
          '/monitor_reservas': (context) => const MonitorReservasView(),
          '/mostrador': (context) => const MostradorView(),
          '/conteo_fisico': (context) => const ConteoFisicoView(),
          '/estado_sync': (context) => const EstadoSyncView(),
          '/indicadores': (context) => const IndicadoresView(),
          '/encuesta_tam': (context) => const EncuestaTamView(),
        }),
      ),
    );
  }

  static Map<String, WidgetBuilder> _protegerRutas(
    Map<String, WidgetBuilder> rutas,
  ) {
    return rutas.map((ruta, builder) {
      if (Roles.rutasPublicas.contains(ruta)) return MapEntry(ruta, builder);
      return MapEntry(
        ruta,
        (context) => RutaProtegida(ruta: ruta, child: builder(context)),
      );
    });
  }
}
