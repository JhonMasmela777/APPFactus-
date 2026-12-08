import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/producto.dart';

class SalesService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _productos =>
      _db.collection('productos');

  CollectionReference<Map<String, dynamic>> get _seriales =>
      _db.collection('seriales');

  Future<void> registrarVenta({
    required String cliente,
    required String cedulaCliente,
    required String telefonoCliente,
    required String direccionCliente,
    required String metodoPago,
    required List<Producto> productos,
    double abonoInicial = 0,
    Map<String, int> cantidades = const {},
    Map<String, List<String>> serialesSeleccionados = const {},
    Map<String, String> caracteristicasAdicionales = const {},
  }) async {
    if (productos.isEmpty) {
      throw Exception('Debes seleccionar al menos un producto.');
    }

    if (cliente.trim().isEmpty) {
      throw Exception('Debes ingresar el nombre del cliente.');
    }

    if (cedulaCliente.trim().isEmpty) {
      throw Exception('Debes ingresar la cédula del cliente.');
    }

    if (telefonoCliente.trim().isEmpty) {
      throw Exception('Debes ingresar el teléfono del cliente.');
    }

    if (direccionCliente.trim().isEmpty) {
      throw Exception('Debes ingresar la dirección del cliente.');
    }

    final ids = productos.map((p) => p.id).toSet();

    if (ids.length != productos.length) {
      throw Exception('Hay productos duplicados en la venta.');
    }

    final ventaRef = _db.collection('ventas').doc();
    final cuentaRef = _db.collection('cuentas_por_cobrar').doc(ventaRef.id);

    await _db.runTransaction((transaction) async {
      final referencias = productos.map((p) => _productos.doc(p.id)).toList();

      final documentos = <DocumentSnapshot<Map<String, dynamic>>>[];

      for (final referencia in referencias) {
        documentos.add(await transaction.get(referencia));
      }

      final cantidadesVenta = <int>[];
      final serialesVenta = <List<String>>[];
      final serialesRestantes = <List<String>>[];
      final serialesRefs = <DocumentReference<Map<String, dynamic>>>[];

      double total = 0;

      for (int i = 0; i < productos.length; i++) {
        final producto = productos[i];
        final documento = documentos[i];

        if (!documento.exists) {
          throw Exception('Uno de los productos ya no existe.');
        }

        final data = documento.data()!;

        final cantidadDisponible = (data['cantidad'] as num?)?.toInt() ?? 1;

        if (data['estado'] != 'disponible' || cantidadDisponible <= 0) {
          throw Exception(
            'Uno de los productos no tiene existencias disponibles.',
          );
        }

        final cantidadSolicitada = cantidades[producto.id] ?? 1;

        if (cantidadSolicitada <= 0) {
          throw Exception('La cantidad debe ser mayor que cero.');
        }

        if (cantidadSolicitada > cantidadDisponible) {
          throw Exception(
            'No hay suficientes unidades de '
            '${producto.marca} ${producto.modelo}.',
          );
        }

        final serialesDisponibles =
            (data['seriales'] is List)
                ? (data['seriales'] as List)
                    .map((s) => s.toString().trim().toUpperCase())
                    .where((s) => s.isNotEmpty)
                    .toList()
                : <String>[];

        final serialActual = data['serial']?.toString().trim() ?? '';

        if (serialesDisponibles.isEmpty && serialActual.isNotEmpty) {
          serialesDisponibles.add(serialActual.toUpperCase());
        }

        final seleccionados =
            (serialesSeleccionados[producto.id] ??
                    (serialesDisponibles.isNotEmpty && cantidadSolicitada == 1
                        ? [serialesDisponibles.first]
                        : <String>[]))
                .map((s) => s.trim().toUpperCase())
                .where((s) => s.isNotEmpty)
                .toList();

        if (serialesDisponibles.isNotEmpty) {
          if (seleccionados.length != cantidadSolicitada) {
            throw Exception(
              'Debes seleccionar exactamente $cantidadSolicitada '
              'seriales para ${producto.marca} ${producto.modelo}.',
            );
          }

          if (seleccionados.toSet().length != seleccionados.length) {
            throw Exception('Hay seriales repetidos en la selección.');
          }

          for (final serial in seleccionados) {
            if (!serialesDisponibles.contains(serial)) {
              throw Exception('El serial $serial ya no está disponible.');
            }
          }
        } else if (seleccionados.isNotEmpty) {
          throw Exception('Este producto no necesita seriales individuales.');
        }

        final restantes = List<String>.from(serialesDisponibles)
          ..removeWhere(seleccionados.contains);

        if (serialesDisponibles.isNotEmpty &&
            restantes.length != cantidadDisponible - cantidadSolicitada) {
          throw Exception(
            'La cantidad de seriales no coincide con las existencias.',
          );
        }

        cantidadesVenta.add(cantidadSolicitada);
        serialesVenta.add(seleccionados);
        serialesRestantes.add(restantes);

        total += cantidadSolicitada * producto.precioVenta;

        for (final serial in seleccionados) {
          serialesRefs.add(_seriales.doc(_serialKey(serial)));
        }
      }

      if (serialesRefs.toSet().length != serialesRefs.length) {
        throw Exception('Un serial está repetido en la venta.');
      }

      final serialDocumentos = <DocumentSnapshot<Map<String, dynamic>>>[];

      for (final referencia in serialesRefs) {
        serialDocumentos.add(await transaction.get(referencia));
      }

      for (final documento in serialDocumentos) {
        if (!documento.exists || documento.data()?['estado'] == 'vendido') {
          throw Exception(
            'Uno de los seriales seleccionados ya fue vendido '
            'o no está registrado.',
          );
        }
      }

      final esCredito = metodoPago == 'Crédito';

      if (esCredito && (abonoInicial < 0 || abonoInicial > total)) {
        throw Exception('El abono no puede superar el total de la venta.');
      }

      if (!esCredito && abonoInicial != 0) {
        throw Exception('El abono inicial solo aplica para ventas a crédito.');
      }

      final totalAbonado = esCredito ? abonoInicial : total;
      final saldoPendiente = total - totalAbonado;

      final detalle = <Map<String, dynamic>>[];

      for (int i = 0; i < productos.length; i++) {
        final producto = productos[i];
        final cantidad = cantidadesVenta[i];
        final precioUnitario = producto.precioVenta;
        final subtotal = cantidad * precioUnitario;
        final seriales = serialesVenta[i];

        detalle.add({
          'productoId': producto.id,
          'categoria': producto.categoria,
          'marca': producto.marca,
          'modelo': producto.modelo,
          'serial': seriales.length == 1 ? seriales.first : '',
          'seriales': seriales,
          'cantidad': cantidad,
          'precio': precioUnitario,
          'precioUnitario': precioUnitario,
          'subtotal': subtotal,
          'caracteristicasAdicionales':
              caracteristicasAdicionales[producto.id]?.trim() ?? '',
        });
      }

      int indiceSerial = 0;

      for (int i = 0; i < productos.length; i++) {
        final documento = documentos[i];

        final cantidadDisponible =
            (documento.data()?['cantidad'] as num?)?.toInt() ?? 1;

        final nuevaCantidad = cantidadDisponible - cantidadesVenta[i];

        final restantes = serialesRestantes[i];

        transaction.update(referencias[i], {
          'cantidad': nuevaCantidad,
          'seriales': restantes,
          'serial': restantes.isNotEmpty ? restantes.first : '',
          'estado': nuevaCantidad > 0 ? 'disponible' : 'agotado',
          'fechaUltimaVenta': FieldValue.serverTimestamp(),
        });

        for (int j = 0; j < serialesVenta[i].length; j++) {
          final serialRef = serialesRefs[indiceSerial];

          transaction.update(serialRef, {
            'estado': 'vendido',
            'ventaId': ventaRef.id,
            'fechaVenta': FieldValue.serverTimestamp(),
          });

          indiceSerial++;
        }
      }

      transaction.set(ventaRef, {
        'cliente': cliente.trim(),
        'cedulaCliente': cedulaCliente.trim(),
        'telefonoCliente': telefonoCliente.trim(),
        'direccionCliente': direccionCliente.trim(),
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
          'cedulaCliente': cedulaCliente.trim(),
          'telefonoCliente': telefonoCliente.trim(),
          'direccionCliente': direccionCliente.trim(),
          'totalVenta': total,
          'totalAbonado': abonoInicial,
          'saldoPendiente': saldoPendiente,
          'estado': saldoPendiente <= 0 ? 'pagada' : 'pendiente',
          'fechaCreacion': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  String _serialKey(String serial) {
    final normalizado = serial.trim().toUpperCase();

    return base64Url.encode(utf8.encode(normalizado)).replaceAll('=', '');
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerVentas() {
    return _db
        .collection('ventas')
        .orderBy('fecha', descending: true)
        .snapshots();
  }
}
