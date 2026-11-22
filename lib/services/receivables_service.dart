import 'package:cloud_firestore/cloud_firestore.dart';

class ReceivablesService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _cuentas =>
      _db.collection('cuentas_por_cobrar');

  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerCuentas() {
    return _cuentas.orderBy('fechaCreacion', descending: true).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerAbonos(String cuentaId) {
    return _cuentas
        .doc(cuentaId)
        .collection('abonos')
        .orderBy('fecha', descending: true)
        .snapshots();
  }

  Future<void> registrarAbono({
    required String cuentaId,
    required double valor,
    required String metodoPago,
  }) async {
    if (!valor.isFinite || valor <= 0) {
      throw Exception('El abono debe ser mayor que cero.');
    }

    final cuentaRef = _cuentas.doc(cuentaId);
    final abonoRef = cuentaRef.collection('abonos').doc();

    await _db.runTransaction((transaction) async {
      // 1. Consultar la cuenta.
      final cuentaSnapshot = await transaction.get(cuentaRef);

      if (!cuentaSnapshot.exists) {
        throw Exception('La cuenta por cobrar no existe.');
      }

      final cuenta = cuentaSnapshot.data()!;

      final saldoActual = (cuenta['saldoPendiente'] as num?)?.toDouble() ?? 0;

      final totalAbonadoActual =
          (cuenta['totalAbonado'] as num?)?.toDouble() ?? 0;

      if (cuenta['estado'] == 'pagada' ||
          cuenta['estado'] == 'pagado' ||
          saldoActual <= 0) {
        throw Exception('Esta cuenta ya está pagada.');
      }

      if (valor > saldoActual) {
        throw Exception('El abono supera el saldo pendiente.');
      }

      // 2. Consultar la venta relacionada.
      // En las ventas actuales, el ID de la cuenta y de la venta coinciden.
      final ventaId = cuenta['ventaId']?.toString();

      final ventaRef = _db
          .collection('ventas')
          .doc(ventaId != null && ventaId.isNotEmpty ? ventaId : cuentaId);

      final ventaSnapshot = await transaction.get(ventaRef);

      if (!ventaSnapshot.exists) {
        throw Exception('No se encontró la venta relacionada con esta cuenta.');
      }

      final venta = ventaSnapshot.data()!;

      final detalle =
          (venta['productos'] as List<dynamic>? ?? [])
              .map((item) => Map<String, dynamic>.from(item as Map))
              .toList();

      if (detalle.isEmpty) {
        throw Exception('La venta no contiene productos relacionados.');
      }

      // 3. Obtener los documentos de los productos.
      final referencias = <DocumentReference<Map<String, dynamic>>>[];

      for (final item in detalle) {
        final productoId = item['productoId']?.toString() ?? '';

        if (productoId.isEmpty) {
          throw Exception(
            'Uno de los productos no tiene un identificador válido.',
          );
        }

        referencias.add(_db.collection('productos').doc(productoId));
      }

      // Todas las lecturas se realizan antes de las escrituras.
      final productosSnapshot = <DocumentSnapshot<Map<String, dynamic>>>[];

      for (final referencia in referencias) {
        final snapshot = await transaction.get(referencia);

        if (!snapshot.exists) {
          throw Exception('No se encontró uno de los productos de esta venta.');
        }

        productosSnapshot.add(snapshot);
      }

      // 4. Calcular los nuevos valores de la cuenta.
      final nuevoSaldo =
          (saldoActual - valor).clamp(0.0, double.infinity).toDouble();

      final nuevoTotalAbonado = totalAbonadoActual + valor;

      final nuevoEstado = nuevoSaldo <= 0 ? 'pagada' : 'pendiente';

      // 5. Calcular cuánto del abono corresponde a cada producto.
      final saldosProductos = <double>[];
      final abonosProductos = <double>[];

      for (final snapshot in productosSnapshot) {
        final producto = snapshot.data()!;

        final abonoActual = (producto['abonoInicial'] as num?)?.toDouble() ?? 0;

        final precio = (producto['precioVenta'] as num?)?.toDouble() ?? 0;

        final saldoProducto =
            (producto['saldoPendiente'] as num?)?.toDouble() ??
            (precio - abonoActual);

        if (saldoProducto < 0) {
          throw Exception('Se encontró un saldo de producto inválido.');
        }

        saldosProductos.add(saldoProducto);
        abonosProductos.add(abonoActual);
      }

      final saldoTotalProductos = saldosProductos.fold<double>(
        0,
        (suma, saldo) => suma + saldo,
      );

      if (saldoTotalProductos + 0.01 < valor) {
        throw Exception(
          'Los saldos de los productos no coinciden con la cuenta. '
          'No se realizó ningún cambio.',
        );
      }

      double abonoDistribuido = 0;

      for (int i = 0; i < productosSnapshot.length; i++) {
        final referencia = referencias[i];

        final saldoProducto = saldosProductos[i];
        final abonoActual = abonosProductos[i];

        double abonoProducto;

        if (i == productosSnapshot.length - 1) {
          abonoProducto = valor - abonoDistribuido;
        } else {
          abonoProducto =
              saldoTotalProductos <= 0
                  ? 0
                  : valor * (saldoProducto / saldoTotalProductos);

          abonoDistribuido += abonoProducto;
        }

        abonoProducto = abonoProducto.clamp(0.0, saldoProducto).toDouble();

        final nuevoAbonoProducto = abonoActual + abonoProducto;

        final nuevoSaldoProducto =
            (saldoProducto - abonoProducto)
                .clamp(0.0, double.infinity)
                .toDouble();

        transaction.update(referencia, {
          // Este campo representa el abono acumulado del producto.
          'abonoInicial': nuevoAbonoProducto,
          'saldoPendiente': nuevoSaldoProducto,
          'fechaUltimoAbono': FieldValue.serverTimestamp(),
        });
      }

      // 6. Actualizar la cuenta por cobrar.
      transaction.update(cuentaRef, {
        'saldoPendiente': nuevoSaldo,
        'totalAbonado': nuevoTotalAbonado,
        'estado': nuevoEstado,
        'fechaUltimoAbono': FieldValue.serverTimestamp(),
      });

      // 7. Actualizar también la venta.
      transaction.update(ventaRef, {
        'totalAbonado': nuevoTotalAbonado,
        'saldoPendiente': nuevoSaldo,
        'fechaUltimoAbono': FieldValue.serverTimestamp(),
      });

      // 8. Registrar el movimiento en el historial.
      transaction.set(abonoRef, {
        'valor': valor,
        'metodoPago': metodoPago,
        'fecha': FieldValue.serverTimestamp(),
      });
    });
  }
}
