// Pruebas de firestore.rules contra el emulador (nunca contra producción).
// Ejecutar con el emulador encendido:  cd test_rules && npm test
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  addDoc,
  collection,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

let env;

const manana = () => Timestamp.fromMillis(Date.now() + 86400000);
const ayer = () => Timestamp.fromMillis(Date.now() - 3 * 86400000);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-alimentaperu',
    firestore: {
      rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'usuarios/admin1'), { rol: 'admin' });
    await setDoc(doc(db, 'usuarios/cocina1'), { rol: 'cocina' });
    await setDoc(doc(db, 'usuarios/com1'), { rol: 'comensal', dni: '11111111' });
    await setDoc(doc(db, 'usuarios/com2'), { rol: 'comensal', dni: '22222222' });
    await setDoc(doc(db, 'Productos/lote1'), { nombre: 'Arroz', cantidad: 10 });
    await setDoc(doc(db, 'Menues/m1'), { plato: 'Arroz con pollo', raciones: 1 });
    await setDoc(doc(db, 'Donaciones/d1'), { donanteID: 'com1', estado: 'Pendiente', cantidad: 2 });
    await setDoc(doc(db, 'Donaciones/d2'), { donanteID: 'com2', estado: 'Pendiente', cantidad: 3 });
  });
});

const como = (uid) => env.authenticatedContext(uid).firestore();
const anonimo = () => env.unauthenticatedContext().firestore();

describe('Sin sesión', () => {
  test('no puede leer nada', async () => {
    await assertFails(getDoc(doc(anonimo(), 'Menues/m1')));
    await assertFails(getDoc(doc(anonimo(), 'usuarios/com1')));
  });
});

describe('Padrón (usuarios)', () => {
  test('el comensal lee su propio documento', async () => {
    await assertSucceeds(getDoc(doc(como('com1'), 'usuarios/com1')));
  });

  test('el comensal NO puede leer el padrón ni a otro usuario', async () => {
    const db = como('com1');
    await assertFails(getDocs(query(collection(db, 'usuarios'), where('rol', '==', 'comensal'))));
    await assertFails(getDoc(doc(db, 'usuarios/com2')));
  });

  test('cocina NO puede leer el padrón', async () => {
    await assertFails(getDocs(collection(como('cocina1'), 'usuarios')));
  });

  test('el admin lista el padrón', async () => {
    await assertSucceeds(getDocs(query(collection(como('admin1'), 'usuarios'), where('rol', '==', 'comensal'))));
  });

  test('el comensal no puede cambiarse el rol ni agregar campos', async () => {
    const db = como('com1');
    await assertFails(updateDoc(doc(db, 'usuarios/com1'), { rol: 'admin' }));
    await assertFails(updateDoc(doc(db, 'usuarios/com1'), { saldo: 999 }));
  });

  test('autorregistro solo como comensal y con los datos del formulario', async () => {
    const db = como('nuevo');
    const datos = { nombre: 'Ana', apellido: 'Quispe', dni: '12345678', email: 'a@b.pe' };
    await assertFails(setDoc(doc(db, 'usuarios/nuevo'), { ...datos, rol: 'admin' }));
    const acepta = { consentimiento_datos: true, consentimiento_fecha: serverTimestamp() };
    await assertFails(setDoc(doc(db, 'usuarios/nuevo'), { ...datos, ...acepta, rol: 'comensal', saldo: 50 }));
    await assertSucceeds(setDoc(doc(db, 'usuarios/nuevo'), { ...datos, ...acepta, rol: 'comensal' }));
  });

  test('autorregistro exige aceptar el uso de datos, con fecha del servidor', async () => {
    const db = como('nuevo2');
    const datos = { nombre: 'Ana', apellido: 'Quispe', dni: '12345678', email: 'a@b.pe', rol: 'comensal' };
    await assertFails(setDoc(doc(db, 'usuarios/nuevo2'), datos));
    await assertFails(setDoc(doc(db, 'usuarios/nuevo2'), { ...datos, consentimiento_datos: false, consentimiento_fecha: serverTimestamp() }));
    await assertFails(setDoc(doc(db, 'usuarios/nuevo2'), { ...datos, consentimiento_datos: true, consentimiento_fecha: ayer() }));
    await assertSucceeds(setDoc(doc(db, 'usuarios/nuevo2'), { ...datos, consentimiento_datos: true, consentimiento_fecha: serverTimestamp() }));
  });
});

describe('Inventario (Productos)', () => {
  test('el comensal NO puede leer ni modificar existencias', async () => {
    const db = como('com1');
    await assertFails(getDoc(doc(db, 'Productos/lote1')));
    await assertFails(updateDoc(doc(db, 'Productos/lote1'), { cantidad: 0 }));
  });

  test('cocina y admin sí pueden', async () => {
    await assertSucceeds(updateDoc(doc(como('cocina1'), 'Productos/lote1'), { cantidad: 8 }));
    await assertSucceeds(getDoc(doc(como('admin1'), 'Productos/lote1')));
  });
});

describe('Stock nunca negativo (RF-03)', () => {
  test('no se crea un lote con cantidad cero o negativa', async () => {
    const db = como('cocina1');
    await assertFails(addDoc(collection(db, 'Productos'), { nombre: 'Arroz', cantidad: -5 }));
    await assertFails(addDoc(collection(db, 'Productos'), { nombre: 'Arroz', cantidad: 0 }));
    await assertSucceeds(addDoc(collection(db, 'Productos'), { nombre: 'Arroz', cantidad: 5 }));
  });

  test('un lote no puede quedar negativo', async () => {
    const db = como('cocina1');
    await assertFails(updateDoc(doc(db, 'Productos/lote1'), { cantidad: -1 }));
    await assertSucceeds(updateDoc(doc(db, 'Productos/lote1'), { cantidad: 0, estado: 'Agotado' }));
  });

  test('salida extraordinaria exige tipo válido y motivo', async () => {
    const db = como('cocina1');
    const base = { producto: 'Arroz', cantidad_utilizada: 2, unidad: 'kg' };
    await assertFails(addDoc(collection(db, 'Salidas'), { ...base, tipo: 'ROBO', motivo: 'x' }));
    await assertFails(addDoc(collection(db, 'Salidas'), { ...base, tipo: 'MERMA', motivo: '' }));
    await assertSucceeds(addDoc(collection(db, 'Salidas'), { ...base, tipo: 'MERMA', motivo: 'Gorgojo' }));
    await assertFails(addDoc(collection(como('com1'), 'Salidas'), { ...base, tipo: 'MERMA', motivo: 'x' }));
  });
});

describe('Padrón de beneficiarios (RF-06)', () => {
  const ana = { dni: '12345678', nombres: 'Ana', apellidos: 'Quispe', categoria: 'Adulto mayor', consentimiento_datos: true };

  test('solo el admin registra; DNI de 8 dígitos y categoría válida', async () => {
    await assertSucceeds(setDoc(doc(como('admin1'), 'beneficiarios/12345678'), ana));
    await assertFails(setDoc(doc(como('admin1'), 'beneficiarios/1234'), { ...ana, dni: '1234' }));
    await assertFails(setDoc(doc(como('admin1'), 'beneficiarios/87654321'), { ...ana, dni: '87654321', categoria: 'Otra' }));
    await assertFails(setDoc(doc(como('admin1'), 'beneficiarios/11112222'), { ...ana, dni: '99998888' }));
    await assertFails(setDoc(doc(como('cocina1'), 'beneficiarios/22223333'), { ...ana, dni: '22223333' }));
  });

  test('un registro nuevo exige el consentimiento, salvo los importados', async () => {
    const { consentimiento_datos, ...sinConsentimiento } = ana;
    const db = como('admin1');
    await assertFails(setDoc(doc(db, 'beneficiarios/12345678'), sinConsentimiento));
    await assertFails(setDoc(doc(db, 'beneficiarios/12345678'), { ...sinConsentimiento, consentimiento_datos: false }));
    await assertSucceeds(setDoc(doc(db, 'beneficiarios/12345678'), { ...sinConsentimiento, importado_de: 'com1' }));
    await assertSucceeds(setDoc(doc(db, 'beneficiarios/87654321'), { ...ana, dni: '87654321' }));
  });

  test('el comensal no puede leer el padrón; cocina sí', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'beneficiarios/12345678'), ana);
    });
    await assertFails(getDoc(doc(como('com1'), 'beneficiarios/12345678')));
    await assertFails(getDocs(collection(como('com1'), 'beneficiarios')));
    await assertSucceeds(getDocs(collection(como('cocina1'), 'beneficiarios')));
  });

  test('cocina registra raciones de hoy, pero no edita datos personales', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'beneficiarios/12345678'), ana);
    });
    const db = como('cocina1');
    await assertSucceeds(updateDoc(doc(db, 'beneficiarios/12345678'), { diaEntrega: diaLima(), racionesEntregadas: 2 }));
    await assertFails(updateDoc(doc(db, 'beneficiarios/12345678'), { diaEntrega: diaLima(), racionesEntregadas: -1 }));
    await assertFails(updateDoc(doc(db, 'beneficiarios/12345678'), { diaEntrega: 20200101, racionesEntregadas: 1 }));
    await assertFails(updateDoc(doc(db, 'beneficiarios/12345678'), { nombres: 'Otra' }));
  });
});

// HLC = milisegundos * 1000 + contador (lib/data/sync/hlc.dart).
const hlc = (deltaMs = 0) => (Date.now() + deltaMs) * 1000;
const alerta = (extra = {}) => ({
  producto: 'Arroz', nivel: 'critico', estado: 'activa', dra: 2.5,
  hlc: hlc(), device_id: 'tel-a', ...extra,
});

describe('Alertas DRA (RF-04)', () => {
  test('el personal guarda alertas válidas; el comensal no las ve', async () => {
    const cocina = como('cocina1');
    await assertSucceeds(setDoc(doc(cocina, 'alertas_prediccion/a1'), alerta()));
    await assertFails(setDoc(doc(cocina, 'alertas_prediccion/a2'), alerta({ nivel: 'inventado' })));
    await assertFails(setDoc(doc(cocina, 'alertas_prediccion/a3'), alerta({ estado: 'otro' })));
    await assertFails(getDoc(doc(como('com1'), 'alertas_prediccion/a1')));
  });

  test('last-write-wins: un cambio más antiguo no pisa al reciente', async () => {
    const cocina = como('cocina1');
    await assertSucceeds(setDoc(doc(cocina, 'alertas_prediccion/a1'), alerta({ hlc: hlc(-1000) })));
    await assertSucceeds(setDoc(doc(cocina, 'alertas_prediccion/a1'), alerta({ hlc: hlc(), estado: 'reconocida' })));
    await assertFails(setDoc(doc(cocina, 'alertas_prediccion/a1'), alerta({ hlc: hlc(-5000), estado: 'activa' })));
  });

  test('no acepta marcas HLC del futuro (hora del teléfono adelantada)', async () => {
    await assertFails(setDoc(doc(como('cocina1'), 'alertas_prediccion/a1'), alerta({ hlc: hlc(3600000) })));
  });
});

describe('Sincronización offline-first', () => {
  test('_sync_ts solo puede ser la hora del servidor', async () => {
    const db = como('cocina1');
    await assertFails(setDoc(doc(db, 'Productos/l2'), { nombre: 'Arroz', cantidad: 5, _sync_ts: ayer() }));
    await assertSucceeds(setDoc(doc(db, 'Productos/l2'), { nombre: 'Arroz', cantidad: 5, _sync_ts: serverTimestamp() }));
  });

  test('cocina puede consultar una marca de sync_ops (la usa la sincronización)', async () => {
    await assertSucceeds(getDoc(doc(como('cocina1'), 'sync_ops/op-nueva')));
    await assertFails(getDoc(doc(como('com1'), 'sync_ops/op-nueva')));
    await assertFails(getDocs(collection(como('cocina1'), 'sync_ops')));
  });

  test('la marca de sync_ops la crea el personal y no se modifica', async () => {
    const db = como('cocina1');
    const marca = { uid: 'cocina1', resultado: 'aplicada', sincronizada_en: serverTimestamp() };
    await assertSucceeds(setDoc(doc(db, 'sync_ops/op1'), marca));
    await assertFails(setDoc(doc(db, 'sync_ops/op1'), marca));
    await assertFails(setDoc(doc(como('com1'), 'sync_ops/op2'), marca));
    await assertFails(setDoc(doc(db, 'sync_ops/op3'), { ...marca, resultado: 'inventado' }));
    await assertFails(setDoc(doc(db, 'sync_ops/op4'), { ...marca, sincronizada_en: ayer() }));
    await assertSucceeds(getDoc(doc(db, 'sync_ops/op1')));
    // Una marca rechazada sí se reemplaza al reintentar.
    await assertSucceeds(setDoc(doc(db, 'sync_ops/op5'), { ...marca, resultado: 'rechazada' }));
    await assertSucceeds(setDoc(doc(db, 'sync_ops/op5'), marca));
    await assertFails(setDoc(doc(db, 'sync_ops/op5'), { ...marca, resultado: 'rechazada' }));
    await assertFails(getDoc(doc(como('com1'), 'sync_ops/op1')));
    await assertSucceeds(getDoc(doc(como('admin1'), 'sync_ops/op1')));
  });

  test('conteo físico: cantidad no negativa', async () => {
    const db = como('cocina1');
    const base = { producto: 'Arroz', digital: 10, hlc: hlc(), device_id: 'tel-a' };
    await assertSucceeds(setDoc(doc(db, 'conteos_inventario/c1'), { ...base, fisico: 8 }));
    await assertFails(setDoc(doc(db, 'conteos_inventario/c2'), { ...base, fisico: -1 }));
    await assertFails(setDoc(doc(como('com1'), 'conteos_inventario/c3'), { ...base, fisico: 1 }));
  });

  test('merma con causa válida', async () => {
    const db = como('cocina1');
    const base = { producto: 'Arroz', cantidad_utilizada: 1, tipo: 'MERMA', motivo: 'Vencido' };
    await assertSucceeds(addDoc(collection(db, 'Salidas'), { ...base, causa: 'VENCIMIENTO' }));
    await assertFails(addDoc(collection(db, 'Salidas'), { ...base, causa: 'ROBO' }));
  });
});

describe('Adopción tecnológica', () => {
  test('se puede consultar la encuesta propia aunque aún no exista', async () => {
    const periodo = '2026-10';
    await assertSucceeds(getDoc(doc(como('com1'), `encuestas_tam/com1_${periodo}`)));
    await assertFails(getDoc(doc(como('com1'), `encuestas_tam/com2_${periodo}`)));
  });

  test('cada quien guarda solo su encuesta TAM', async () => {
    const db = como('com1');
    const e = { uid: 'com1', periodo: '2026-10', respuestas: { UP1: 5 } };
    await assertSucceeds(setDoc(doc(db, 'encuestas_tam/com1_2026-10'), e));
    await assertFails(setDoc(doc(db, 'encuestas_tam/com2_2026-10'), { ...e, uid: 'com2' }));
    await assertFails(setDoc(doc(db, 'encuestas_tam/com1_2026-11'), e));
    await assertSucceeds(getDoc(doc(como('admin1'), 'encuestas_tam/com1_2026-10')));
  });

  test('actividad diaria: solo la propia; la lee el admin', async () => {
    const db = como('com1');
    await assertSucceeds(setDoc(doc(db, 'actividad_usuarios/com1_20261002'), { uid: 'com1', dia: 20261002 }));
    await assertFails(setDoc(doc(db, 'actividad_usuarios/com2_20261002'), { uid: 'com2', dia: 20261002 }));
    await assertFails(getDoc(doc(db, 'actividad_usuarios/com1_20261002')));
    await assertSucceeds(getDoc(doc(como('admin1'), 'actividad_usuarios/com1_20261002')));
  });
});

describe('Menús', () => {
  test('el comensal ve el menú pero no puede restar raciones fuera de una reserva', async () => {
    const db = como('com1');
    await assertSucceeds(getDoc(doc(db, 'Menues/m1')));
    await assertFails(updateDoc(doc(db, 'Menues/m1'), { raciones: 0 }));
    await assertFails(updateDoc(doc(db, 'Menues/m1'), { raciones: 50 }));
  });

  test('el comensal no puede crear menús', async () => {
    await assertFails(addDoc(collection(como('com1'), 'Menues'), { plato: 'x', raciones: 9 }));
  });
});

// Mismo cálculo que firestore.rules y ReservaService.diaLima.
const diaLima = () => {
  const t = new Date(Date.now() - 5 * 3600 * 1000);
  return t.getUTCFullYear() * 10000 + (t.getUTCMonth() + 1) * 100 + t.getUTCDate();
};

const abierto = {
  corteReserva: 1440, corteLiberacion: 1440, inicioRecojo: 0, tolerancia: 1440,
};
const cerrado = {
  corteReserva: 0, corteLiberacion: 0, inicioRecojo: 0, tolerancia: 1,
};

describe('Reservas (RF-08)', () => {
  const reservar = (uid, menuId, conteo, raciones, dia = diaLima(), extra = {}) => {
    const db = como(uid);
    const b = writeBatch(db);
    b.set(doc(collection(db, `usuarios/${uid}/historial_reservas`)), { menuId, cantidad: 1 });
    b.update(doc(db, `Menues/${menuId}`), { raciones, ...extra });
    b.update(doc(db, `usuarios/${uid}`), {
      conteoReservas: conteo,
      diaReserva: dia,
      ultimoMenuReservado: menuId,
    });
    return b.commit();
  };

  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'Menues/m2'), { plato: 'Guiso', raciones: 10 });
      // Horario abierto todo el día: estas pruebas no dependen de la hora.
      await setDoc(doc(ctx.firestore(), 'Configuracion/horario_reservas'), abierto);
    });
  });

  test('reserva válida: resta 1 ración y suma 1 al conteo, juntos', async () => {
    await assertSucceeds(reservar('com1', 'm2', 1, 9));
    await assertSucceeds(reservar('com1', 'm2', 2, 8));
  });

  test('la reserva suma 1 a "reservadas" con la hora del servidor', async () => {
    await assertSucceeds(reservar('com1', 'm2', 1, 9, diaLima(),
      { reservadas: 1, _sync_ts: serverTimestamp() }));
    await assertFails(reservar('com1', 'm2', 2, 8, diaLima(), { reservadas: 5 }));
    await assertFails(reservar('com1', 'm2', 2, 8, diaLima(), { _sync_ts: ayer() }));
  });

  test('la tercera reserva del día se rechaza', async () => {
    await assertSucceeds(reservar('com1', 'm2', 1, 9));
    await assertSucceeds(reservar('com1', 'm2', 2, 8));
    await assertFails(reservar('com1', 'm2', 3, 7));
  });

  test('no se puede reiniciar el conteo el mismo día', async () => {
    await assertSucceeds(reservar('com1', 'm2', 1, 9));
    await assertSucceeds(reservar('com1', 'm2', 2, 8));
    await assertFails(reservar('com1', 'm2', 1, 7));
  });

  test('no se puede mentir sobre el día', async () => {
    await assertFails(reservar('com1', 'm2', 1, 9, 20990101));
  });

  test('con el contador en cero no se puede reservar', async () => {
    await assertFails(reservar('com1', 'm1', 1, -1)); // m1 tiene 1 ración
    await assertSucceeds(reservar('com1', 'm1', 1, 0));
    await assertFails(reservar('com2', 'm1', 1, -1));
  });

  test('restar 2 raciones de una vez se rechaza', async () => {
    await assertFails(reservar('com1', 'm2', 1, 8));
  });

  test('no se puede inventar una entrada en el historial sin reservar', async () => {
    const db = como('com1');
    await assertFails(addDoc(collection(db, 'usuarios/com1/historial_reservas'), { menuId: 'm2', cantidad: 1 }));
  });

  test('un comensal no puede reservar a nombre de otro', async () => {
    const db = como('com1');
    const b = writeBatch(db);
    b.update(doc(db, 'Menues/m2'), { raciones: 9 });
    b.update(doc(db, 'usuarios/com2'), { conteoReservas: 1, diaReserva: diaLima(), ultimoMenuReservado: 'm2' });
    await assertFails(b.commit());
  });
});

describe('Donaciones', () => {
  test('el comensal solo ve las suyas', async () => {
    const db = como('com1');
    await assertSucceeds(getDocs(query(collection(db, 'Donaciones'), where('donanteID', '==', 'com1'))));
    await assertFails(getDoc(doc(db, 'Donaciones/d2')));
  });

  test('RF-02: rechaza cantidad no positiva y vencimiento pasado', async () => {
    const db = como('com1');
    const base = { donanteID: 'com1', estado: 'Pendiente', producto: 'Arroz' };
    await assertFails(addDoc(collection(db, 'Donaciones'), { ...base, cantidad: -1, fecha_vencimiento: manana() }));
    await assertFails(addDoc(collection(db, 'Donaciones'), { ...base, cantidad: 2, fecha_vencimiento: ayer() }));
    await assertSucceeds(addDoc(collection(db, 'Donaciones'), { ...base, cantidad: 2, fecha_vencimiento: manana() }));
  });

  test('el comensal no puede aprobar su donación', async () => {
    await assertFails(updateDoc(doc(como('com1'), 'Donaciones/d1'), { estado: 'Completada' }));
    await assertSucceeds(updateDoc(doc(como('admin1'), 'Donaciones/d1'), { estado: 'Completada' }));
  });
});

describe('Ciclo de vida de reservas', () => {
  // Reserva completa como la hace la app: menú −1, conteo +1 y el
  // documento de la reserva, en una sola escritura.
  const reservar = (uid, id, { raciones = 9, conteo = 1, datos = {} } = {}) => {
    const db = como(uid);
    const b = writeBatch(db);
    b.update(doc(db, 'Menues/m2'), {
      raciones, reservadas: 10 - raciones, _sync_ts: serverTimestamp(),
    });
    b.update(doc(db, `usuarios/${uid}`), {
      conteoReservas: conteo, diaReserva: diaLima(), ultimoMenuReservado: 'm2',
    });
    b.set(doc(db, `reservas/${id}`), {
      uid, nombre: 'Comensal', dni: uid === 'com1' ? '11111111' : '22222222',
      menuId: 'm2', plato: 'Guiso', dia: diaLima(), estado: 'RESERVADA',
      creada: serverTimestamp(), actualizada: serverTimestamp(), ...datos,
    });
    return b.commit();
  };

  // Liberación voluntaria: la reserva pasa a liberada y el menú +1.
  const liberar = (uid, id, { raciones = 10, liberadas = 1, reservadas = 0 } = {}) => {
    const db = como(uid);
    const b = writeBatch(db);
    b.update(doc(db, `reservas/${id}`), {
      estado: 'LIBERADA_VOLUNTARIA', liberada: 'voluntaria',
      actualizada: serverTimestamp(),
    });
    b.update(doc(db, 'Menues/m2'), {
      raciones, reservadas, liberadas, ultimaLiberacion: id,
      _sync_ts: serverTimestamp(),
    });
    return b.commit();
  };

  const horario = (h) => env.withSecurityRulesDisabled((ctx) =>
    setDoc(doc(ctx.firestore(), 'Configuracion/horario_reservas'), h));

  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'Menues/m2'), { plato: 'Guiso', raciones: 10, reservadas: 0 });
    });
    await horario(abierto);
  });

  test('el comensal crea su reserva junto con la resta de la ración', async () => {
    await assertSucceeds(reservar('com1', 'r1'));
    await assertSucceeds(getDoc(doc(como('com1'), 'reservas/r1')));
  });

  test('no puede crear una reserva sola, a nombre de otro ni con otro DNI', async () => {
    await assertFails(setDoc(doc(como('com1'), 'reservas/r1'), {
      uid: 'com1', nombre: 'X', dni: '11111111', menuId: 'm2', plato: 'Guiso',
      dia: diaLima(), estado: 'RESERVADA', creada: serverTimestamp(),
      actualizada: serverTimestamp(),
    }));
    await assertFails(reservar('com1', 'r1', { datos: { uid: 'com2' } }));
    await assertFails(reservar('com1', 'r1', { datos: { dni: '99999999' } }));
    await assertFails(reservar('com1', 'r1', { datos: { estado: 'ENTREGADA' } }));
  });

  test('después del corte de reservas se rechaza', async () => {
    await horario(cerrado);
    await assertFails(reservar('com1', 'r1'));
  });

  test('un comensal bloqueado por faltas no puede reservar', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(
      doc(ctx.firestore(), 'faltas_comensal/com1'),
      { uid: 'com1', faltas: [diaLima()], bloqueadoHasta: 20991231 }));
    await assertFails(reservar('com1', 'r1'));
  });

  test('el comensal solo ve sus reservas; el personal ve todas', async () => {
    await assertSucceeds(reservar('com1', 'r1'));
    await assertFails(getDoc(doc(como('com2'), 'reservas/r1')));
    await assertSucceeds(getDocs(query(collection(como('com1'), 'reservas'), where('uid', '==', 'com1'))));
    await assertFails(getDocs(collection(como('com1'), 'reservas')));
    await assertSucceeds(getDocs(collection(como('cocina1'), 'reservas')));
  });

  test('liberar devuelve exactamente una ración, una sola vez', async () => {
    await assertSucceeds(reservar('com1', 'r1'));
    await assertFails(liberar('com1', 'r1', { raciones: 11 })); // +2
    await assertSucceeds(liberar('com1', 'r1'));
    await assertFails(liberar('com1', 'r1', { raciones: 11, liberadas: 2 }));
  });

  test('no se libera la reserva de otra persona ni después del corte', async () => {
    await assertSucceeds(reservar('com1', 'r1'));
    await assertFails(liberar('com2', 'r1'));
    await horario(cerrado);
    await assertFails(liberar('com1', 'r1'));
  });

  test('el comensal no puede marcarse como entregado ni cambiar el plato', async () => {
    await assertSucceeds(reservar('com1', 'r1'));
    await assertFails(updateDoc(doc(como('com1'), 'reservas/r1'), { estado: 'ENTREGADA' }));
    await assertFails(updateDoc(doc(como('com1'), 'reservas/r1'), { plato: 'Pollo' }));
  });

  test('cocina valida, entrega y registra faltas; el comensal no', async () => {
    await assertSucceeds(reservar('com1', 'r1'));
    const cocina = como('cocina1');
    await assertSucceeds(updateDoc(doc(cocina, 'reservas/r1'), { estado: 'VALIDADA' }));
    await assertSucceeds(updateDoc(doc(cocina, 'reservas/r1'), { estado: 'ENTREGADA' }));
    // Las faltas van aparte: la cocina las registra sin leer los datos
    // personales del comensal.
    await assertSucceeds(setDoc(doc(cocina, 'faltas_comensal/com1'), {
      uid: 'com1', faltas: [diaLima()], bloqueadoHasta: 20991231,
    }));
    await assertSucceeds(getDoc(doc(cocina, 'faltas_comensal/com1')));
    await assertFails(getDoc(doc(cocina, 'usuarios/com1')));
    await assertSucceeds(getDoc(doc(como('com1'), 'faltas_comensal/com1')));
    await assertFails(getDoc(doc(como('com2'), 'faltas_comensal/com1')));
    await assertFails(setDoc(doc(como('com1'), 'faltas_comensal/com1'), { uid: 'com1', faltas: [] }));
    await assertFails(updateDoc(doc(cocina, 'usuarios/com1'), { rol: 'admin' }));
  });
});
