import 'package:cloud_firestore/cloud_firestore.dart';

class ReceivablesService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _cuentas =>
      _db.collection('cuentas_por_cobrar');

  CollectionReference<Map<String, dynamic>> get _ventas =>
      _db.collection('ventas');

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

    if (metodoPago.trim().isEmpty) {
      throw Exception('Debes seleccionar un método de pago.');
    }

    final cuentaRef = _cuentas.doc(cuentaId);
    final abonoRef = cuentaRef.collection('abonos').doc();

    await _db.runTransaction((transaction) async {
      // 1. Consultar la cuenta por cobrar.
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
      final ventaId = cuenta['ventaId']?.toString();

      final idVenta =
          ventaId != null && ventaId.isNotEmpty ? ventaId : cuentaId;

      final ventaRef = _ventas.doc(idVenta);

      final ventaSnapshot = await transaction.get(ventaRef);

      if (!ventaSnapshot.exists) {
        throw Exception('No se encontró la venta relacionada con esta cuenta.');
      }

      // 3. Calcular los nuevos valores financieros.
      final nuevoSaldo =
          (saldoActual - valor).clamp(0.0, double.infinity).toDouble();

      final nuevoTotalAbonado = totalAbonadoActual + valor;

      final nuevoEstado = nuevoSaldo <= 0 ? 'pagada' : 'pendiente';

      // 4. Actualizar la cuenta por cobrar.
      transaction.update(cuentaRef, {
        'saldoPendiente': nuevoSaldo,
        'totalAbonado': nuevoTotalAbonado,
        'estado': nuevoEstado,
        'fechaUltimoAbono': FieldValue.serverTimestamp(),
      });

      // 5. Actualizar los valores financieros de la venta.
      transaction.update(ventaRef, {
        'totalAbonado': nuevoTotalAbonado,
        'saldoPendiente': nuevoSaldo,
        'fechaUltimoAbono': FieldValue.serverTimestamp(),
      });

      // 6. Registrar el abono en el historial.
      transaction.set(abonoRef, {
        'valor': valor,
        'metodoPago': metodoPago.trim(),
        'fecha': FieldValue.serverTimestamp(),
      });
    });
  }
}
