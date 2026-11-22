import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/producto.dart';

class SalesService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<void> registrarVenta({
    required String cliente,
    required String metodoPago,
    required List<Producto> productos,
    double abonoInicial = 0,
  }) async {
    if (productos.isEmpty) {
      throw Exception('Debes seleccionar al menos un producto.');
    }

    if (cliente.trim().isEmpty) {
      throw Exception('Debes ingresar el nombre del cliente.');
    }

    final ventaRef = _db.collection('ventas').doc();
    final cuentaRef = _db.collection('cuentas_por_cobrar').doc(ventaRef.id);

    await _db.runTransaction((transaction) async {
      final referencias =
          productos
              .map((producto) => _db.collection('productos').doc(producto.id))
              .toList();

      final documentos = <DocumentSnapshot<Map<String, dynamic>>>[];

      for (final referencia in referencias) {
        documentos.add(await transaction.get(referencia));
      }

      for (final documento in documentos) {
        if (!documento.exists) {
          throw Exception('Uno de los productos ya no existe.');
        }

        if (documento.data()?['estado'] != 'disponible') {
          throw Exception(
            'Uno de los equipos ya fue vendido. Actualiza el inventario.',
          );
        }
      }

      final total = productos.fold<double>(
        0,
        (suma, producto) => suma + producto.precioVenta,
      );

      final esCredito = metodoPago == 'Crédito';

      if (esCredito && (abonoInicial < 0 || abonoInicial > total)) {
        throw Exception('El abono no puede superar el total de la venta.');
      }

      final totalAbonado = esCredito ? abonoInicial : total;
      final saldoPendiente = total - totalAbonado;

      final detalle =
          productos.map((producto) {
            return {
              'productoId': producto.id,
              'marca': producto.marca,
              'modelo': producto.modelo,
              'serial': producto.serial,
              'precio': producto.precioVenta,
            };
          }).toList();

      double abonoDistribuido = 0;

      for (int i = 0; i < productos.length; i++) {
        final producto = productos[i];
        final referencia = referencias[i];

        double abonoProducto = 0;

        if (esCredito) {
          if (i == productos.length - 1) {
            abonoProducto = abonoInicial - abonoDistribuido;
          } else {
            abonoProducto =
                total == 0 ? 0 : abonoInicial * (producto.precioVenta / total);
            abonoDistribuido += abonoProducto;
          }
        } else {
          abonoProducto = producto.precioVenta;
        }

        final deudaProducto = producto.precioVenta - abonoProducto;

        transaction.update(referencia, {
          'estado': 'vendido',
          'fechaVenta': FieldValue.serverTimestamp(),
          'metodoPago': metodoPago,
          'abonoInicial': abonoProducto,
          'saldoPendiente': deudaProducto,
        });
      }

      transaction.set(ventaRef, {
        'cliente': cliente.trim(),
        'metodoPago': metodoPago,
        'productos': detalle,
        'total': total,
        'abonoInicial': totalAbonado,
        'totalAbonado': totalAbonado,
        'saldoPendiente': saldoPendiente,
        'fecha': FieldValue.serverTimestamp(),
      });

      if (esCredito) {
        transaction.set(cuentaRef, {
          'ventaId': ventaRef.id,
          'cliente': cliente.trim(),
          'totalVenta': total,
          'totalAbonado': abonoInicial,
          'saldoPendiente': saldoPendiente,
          'estado': saldoPendiente <= 0 ? 'pagada' : 'pendiente',
          'fechaCreacion': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerVentas() {
    return _db
        .collection('ventas')
        .orderBy('fecha', descending: true)
        .snapshots();
  }
}
