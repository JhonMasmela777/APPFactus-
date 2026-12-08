import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../services/receipts_service.dart';

class ReceiptsPage extends StatefulWidget {
  const ReceiptsPage({super.key});

  @override
  State<ReceiptsPage> createState() => _ReceiptsPageState();
}

class _ReceiptsPageState extends State<ReceiptsPage> {
  final ReceiptsService servicio = ReceiptsService();

  final TextEditingController buscarController = TextEditingController();
  final TextEditingController observacionesController = TextEditingController();

  static const Color verde = Color(0xFF00A67D);

  static const String empresa = 'CompuGamer JS';
  static const String propietario = 'Juan Camilo';
  static const String telefonoEmpresa = '+57 318 222 43 90';
  static const String direccionEmpresa = 'Calle 24 # 42 - 20';

  bool _procesandoPdf = false;

  @override
  void dispose() {
    buscarController.dispose();
    observacionesController.dispose();
    super.dispose();
  }

  // =====================================================
  // FORMATO DE VALORES
  // =====================================================

  String dinero(num valor) {
    final entero = valor.round().toString();
    final buffer = StringBuffer();

    for (int i = 0; i < entero.length; i++) {
      if (i > 0 && (entero.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(entero[i]);
    }

    return '\$${buffer.toString()}';
  }

  double _numero(dynamic valor) {
    return valor is num ? valor.toDouble() : 0.0;
  }

  String _texto(dynamic valor, {String defecto = 'No registrado'}) {
    if (valor == null || valor.toString().trim().isEmpty) {
      return defecto;
    }
    return valor.toString().trim();
  }

  String _fechaTexto(dynamic fechaRaw) {
    DateTime? fecha;

    if (fechaRaw is Timestamp) {
      fecha = fechaRaw.toDate();
    } else if (fechaRaw is DateTime) {
      fecha = fechaRaw;
    }

    if (fecha == null) return 'Pendiente';

    final local = fecha.toLocal();

    String dosDigitos(int numero) => numero.toString().padLeft(2, '0');

    return '${dosDigitos(local.day)}/${dosDigitos(local.month)}/${local.year} '
        '${dosDigitos(local.hour)}:${dosDigitos(local.minute)}';
  }

  // =====================================================
  // INFORMACIÓN DE LA VENTA
  // =====================================================

  List<Map<String, dynamic>> _productosDe(Map<String, dynamic> venta) {
    final datos = venta['productos'];

    if (datos is! List) return [];

    return datos
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Map<String, dynamic> _resumenFinanciero(Map<String, dynamic> venta) {
    final total = _numero(venta['total']);

    final metodoPago = (venta['metodoPago'] ?? '').toString().toLowerCase();

    final esCredito =
        metodoPago.contains('crédito') || metodoPago.contains('credito');

    final totalAbonado =
        venta['totalAbonado'] is num
            ? _numero(venta['totalAbonado'])
            : (esCredito ? 0.0 : total);

    final saldoPendiente =
        venta['saldoPendiente'] is num
            ? _numero(venta['saldoPendiente'])
            : (total - totalAbonado).clamp(0.0, double.infinity).toDouble();

    return {
      'total': total,
      'totalAbonado': totalAbonado,
      'saldoPendiente': saldoPendiente,
      'estado': saldoPendiente <= 0 ? 'Pagada' : 'Pendiente',
    };
  }

  String _nombreArchivo(String id) {
    final referencia = id.length > 8 ? id.substring(0, 8) : id;
    return 'TecniCamilo_Comprobante_${referencia.toUpperCase()}';
  }

  // =====================================================
  // INFORMACIÓN DETALLADA DE LOS PRODUCTOS
  // =====================================================

  String _nombreProducto(Map<String, dynamic> producto) {
    final marca = _texto(producto['marca'], defecto: '');
    final modelo = _texto(producto['modelo'], defecto: '');
    final nombre = '$marca $modelo'.trim();

    if (nombre.isNotEmpty) return nombre;

    return _texto(producto['categoria'], defecto: 'Producto');
  }

  int _cantidadProducto(Map<String, dynamic> producto) {
    final cantidad = producto['cantidad'];

    if (cantidad is num && cantidad > 0) {
      return cantidad.toInt();
    }

    final seriales = producto['seriales'];
    if (seriales is List && seriales.isNotEmpty) {
      return seriales.length;
    }

    return 1;
  }

  double _precioUnitario(Map<String, dynamic> producto) {
    if (producto['precioUnitario'] is num) {
      return _numero(producto['precioUnitario']);
    }

    return _numero(producto['precio']);
  }

  double _subtotalProducto(Map<String, dynamic> producto) {
    if (producto['subtotal'] is num) {
      return _numero(producto['subtotal']);
    }

    return _precioUnitario(producto) * _cantidadProducto(producto);
  }

  List<String> _serialesProducto(Map<String, dynamic> producto) {
    final resultado = <String>[];

    final seriales = producto['seriales'];

    if (seriales is List) {
      for (final serial in seriales) {
        if (serial != null && serial.toString().trim().isNotEmpty) {
          resultado.add(serial.toString().trim());
        }
      }
    }

    final serialIndividual = producto['serial'];

    if (resultado.isEmpty &&
        serialIndividual != null &&
        serialIndividual.toString().trim().isNotEmpty) {
      resultado.add(serialIndividual.toString().trim());
    }

    return resultado;
  }

  String _detalleSeriales(Map<String, dynamic> producto) {
    final seriales = _serialesProducto(producto);

    if (seriales.isEmpty) return 'No aplica';

    return seriales.join(', ');
  }

  String _detalleCaracteristicas(Map<String, dynamic> producto) {
    return _texto(producto['caracteristicasAdicionales'], defecto: '');
  }

  // =====================================================
  // ENCABEZADO DEL COMPROBANTE PDF
  // =====================================================

  pw.Widget _encabezadoPdf() {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          empresa,
          style: pw.TextStyle(
            fontSize: 27,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.teal,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Propietario: $propietario',
          style: const pw.TextStyle(fontSize: 10),
        ),
        pw.Text(
          'Teléfono: $telefonoEmpresa',
          style: const pw.TextStyle(fontSize: 10),
        ),
        pw.Text(
          'Dirección: $direccionEmpresa',
          style: const pw.TextStyle(fontSize: 10),
        ),
        pw.SizedBox(height: 12),
        pw.Text(
          'COMPROBANTE DE VENTA',
          style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
        ),
        pw.Divider(),
      ],
    );
  }

  // =====================================================
  // GENERAR PDF
  // =====================================================

  Future<Uint8List> _generarPdf(
    String id,
    Map<String, dynamic> venta, {
    String observaciones = '',
  }) async {
    final documento = pw.Document();

    final productos = _productosDe(venta);
    final resumen = _resumenFinanciero(venta);

    final cliente = _texto(venta['cliente']);

    final cedula = _texto(venta['cedulaCliente']);
    final telefono = _texto(venta['telefonoCliente']);
    final direccion = _texto(venta['direccionCliente']);

    final metodoPago = _texto(venta['metodoPago']);

    final total = resumen['total'] as double;
    final totalAbonado = resumen['totalAbonado'] as double;
    final saldoPendiente = resumen['saldoPendiente'] as double;
    final estado = resumen['estado'] as String;

    documento.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build:
            (context) => [
              _encabezadoPdf(),

              pw.SizedBox(height: 12),

              pw.Text(
                'DATOS DEL CLIENTE',
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 12,
                ),
              ),

              pw.SizedBox(height: 7),

              pw.Text('Nombre completo: $cliente'),
              pw.Text('Cédula: $cedula'),
              pw.Text('Teléfono: $telefono'),
              pw.Text('Dirección: $direccion'),
              pw.Text('Fecha: ${_fechaTexto(venta['fecha'])}'),
              pw.Text('Forma de pago: $metodoPago'),

              pw.SizedBox(height: 20),

              pw.Text(
                'DETALLE DE PRODUCTOS VENDIDOS',
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 12,
                ),
              ),

              pw.SizedBox(height: 8),

              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.grey400),
                columnWidths: {
                  0: const pw.FlexColumnWidth(4),
                  1: const pw.FlexColumnWidth(1),
                  2: const pw.FlexColumnWidth(2),
                  3: const pw.FlexColumnWidth(2),
                },
                children: [
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(
                      color: PdfColors.grey300,
                    ),
                    children: [
                      _celdaPdf('Producto', negrita: true),
                      _celdaPdf('Cant.', negrita: true),
                      _celdaPdf('Precio unit.', negrita: true),
                      _celdaPdf('Subtotal', negrita: true),
                    ],
                  ),

                  ...productos.map((producto) {
                    final nombre = _nombreProducto(producto);
                    final categoria = _texto(
                      producto['categoria'],
                      defecto: '',
                    );

                    final seriales = _detalleSeriales(producto);
                    final caracteristicas = _detalleCaracteristicas(producto);

                    final cantidad = _cantidadProducto(producto);
                    final precio = _precioUnitario(producto);
                    final subtotal = _subtotalProducto(producto);

                    final detalle = <String>[
                      if (categoria.isNotEmpty) 'Categoría: $categoria',
                      'Serial(es): $seriales',
                      if (caracteristicas.isNotEmpty)
                        'Características: $caracteristicas',
                    ].join('\n');

                    return pw.TableRow(
                      children: [
                        _celdaPdf('$nombre\n$detalle'),
                        _celdaPdf('$cantidad'),
                        _celdaPdf(dinero(precio)),
                        _celdaPdf(dinero(subtotal)),
                      ],
                    );
                  }),
                ],
              ),

              pw.SizedBox(height: 20),

              pw.Text(
                'RESUMEN FINANCIERO',
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 12,
                ),
              ),

              pw.SizedBox(height: 8),

              _filaFinancieraPdf('Total de la venta', dinero(total)),

              _filaFinancieraPdf('Total abonado', dinero(totalAbonado)),

              _filaFinancieraPdf('Saldo pendiente', dinero(saldoPendiente)),

              pw.SizedBox(height: 10),

              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color:
                      estado == 'Pagada'
                          ? PdfColors.green100
                          : PdfColors.orange100,
                  borderRadius: pw.BorderRadius.circular(5),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'ESTADO DE LA VENTA',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                    ),
                    pw.Text(
                      estado.toUpperCase(),
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                    ),
                  ],
                ),
              ),

              if (observaciones.trim().isNotEmpty) ...[
                pw.SizedBox(height: 20),
                pw.Text(
                  'OBSERVACIONES',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400),
                    borderRadius: pw.BorderRadius.circular(5),
                  ),
                  child: pw.Text(observaciones.trim()),
                ),
              ],

              pw.SizedBox(height: 30),

              pw.Center(
                child: pw.Text(
                  'Gracias por tu compra.',
                  style: pw.TextStyle(
                    fontStyle: pw.FontStyle.italic,
                    color: PdfColors.grey700,
                  ),
                ),
              ),

              pw.SizedBox(height: 10),

              pw.Center(
                child: pw.Text(
                  'Comprobante comercial generado por $empresa.',
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey600,
                  ),
                ),
              ),
            ],
      ),
    );

    return await documento.save();
  }

  // =====================================================
  // FILA FINANCIERA PDF
  // =====================================================

  pw.Widget _filaFinancieraPdf(String concepto, String valor) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(concepto),
          pw.Text(valor, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }

  // =====================================================
  // CELDAS DE LA TABLA PDF
  // =====================================================

  pw.Widget _celdaPdf(String texto, {bool negrita = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        texto,
        style: pw.TextStyle(
          fontSize: 8,
          fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  // =====================================================
  // GUARDAR PDF
  // =====================================================

  Future<void> _guardarPdf(
    String id,
    Map<String, dynamic> venta, {
    String observaciones = '',
  }) async {
    if (_procesandoPdf) return;

    setState(() {
      _procesandoPdf = true;
    });

    try {
      final Uint8List bytes = await _generarPdf(
        id,
        venta,
        observaciones: observaciones,
      );

      await Printing.layoutPdf(
        name: '${_nombreArchivo(id)}.pdf',
        onLayout: (PdfPageFormat formato) async => bytes,
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No fue posible generar el PDF: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _procesandoPdf = false;
        });
      }
    }
  }

  // =====================================================
  // COMPARTIR PDF
  // =====================================================

  Future<void> _compartirPdf(
    String id,
    Map<String, dynamic> venta, {
    String observaciones = '',
  }) async {
    if (_procesandoPdf) return;

    setState(() {
      _procesandoPdf = true;
    });

    try {
      final Uint8List bytes = await _generarPdf(
        id,
        venta,
        observaciones: observaciones,
      );

      await Printing.sharePdf(
        bytes: bytes,
        filename: '${_nombreArchivo(id)}.pdf',
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No fue posible compartir el PDF: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _procesandoPdf = false;
        });
      }
    }
  }

  // =====================================================
  // ENCABEZADO DE LA VISTA PREVIA
  // =====================================================

  Widget _encabezadoVistaPrevia() {
    return Column(
      children: [
        Text(
          empresa,
          style: const TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: verde,
          ),
        ),
        Text('Propietario: $propietario', style: const TextStyle(fontSize: 12)),
        Text(
          'Teléfono: $telefonoEmpresa',
          style: const TextStyle(fontSize: 12),
        ),
        Text(
          'Dirección: $direccionEmpresa',
          style: const TextStyle(fontSize: 12),
        ),
        const Divider(height: 24),
      ],
    );
  }

  // =====================================================
  // MOSTRAR COMPROBANTE
  // =====================================================

  void mostrarComprobante(
    BuildContext context,
    String id,
    Map<String, dynamic> venta,
  ) {
    observacionesController.clear();

    final productos = _productosDe(venta);
    final resumen = _resumenFinanciero(venta);

    final total = resumen['total'] as double;
    final totalAbonado = resumen['totalAbonado'] as double;
    final saldoPendiente = resumen['saldoPendiente'] as double;
    final estado = resumen['estado'] as String;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.receipt_long, color: verde),
              SizedBox(width: 8),
              Text('Comprobante de venta'),
            ],
          ),
          content: SizedBox(
            width: 450,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _encabezadoVistaPrevia(),

                  const Center(
                    child: Text(
                      'DATOS DEL CLIENTE',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  Text('Nombre: ${_texto(venta['cliente'])}'),
                  Text('Cédula: ${_texto(venta['cedulaCliente'])}'),
                  Text('Teléfono: ${_texto(venta['telefonoCliente'])}'),
                  Text('Dirección: ${_texto(venta['direccionCliente'])}'),
                  Text('Fecha: ${_fechaTexto(venta['fecha'])}'),
                  Text('Forma de pago: ${_texto(venta['metodoPago'])}'),

                  const Divider(height: 25),

                  const Text(
                    'PRODUCTOS VENDIDOS',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),

                  ...productos.map((producto) {
                    final nombre = _nombreProducto(producto);
                    final categoria = _texto(
                      producto['categoria'],
                      defecto: '',
                    );
                    final seriales = _detalleSeriales(producto);
                    final caracteristicas = _detalleCaracteristicas(producto);

                    final cantidad = _cantidadProducto(producto);
                    final precio = _precioUnitario(producto);
                    final subtotal = _subtotalProducto(producto);

                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.symmetric(vertical: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F5F5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nombre,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),

                          if (categoria.isNotEmpty)
                            Text('Categoría: $categoria'),

                          Text('Cantidad: $cantidad'),

                          Text('Serial(es): $seriales'),

                          if (caracteristicas.isNotEmpty)
                            Text('Características: $caracteristicas'),

                          const Divider(),

                          _filaFinanciera('Precio unitario', dinero(precio)),

                          _filaFinanciera('Subtotal', dinero(subtotal)),
                        ],
                      ),
                    );
                  }),

                  const Divider(height: 25),

                  const Text(
                    'RESUMEN FINANCIERO',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),

                  const SizedBox(height: 10),

                  _filaFinanciera('Total de la venta', dinero(total)),

                  _filaFinanciera('Total abonado', dinero(totalAbonado)),

                  _filaFinanciera('Saldo pendiente', dinero(saldoPendiente)),

                  const SizedBox(height: 12),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color:
                          estado == 'Pagada'
                              ? Colors.green.shade100
                              : Colors.orange.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'ESTADO DE LA VENTA',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          estado.toUpperCase(),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color:
                                estado == 'Pagada'
                                    ? Colors.green.shade800
                                    : Colors.deepOrange.shade800,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    'OBSERVACIONES',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 8),

                  TextField(
                    controller: observacionesController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Ej. Garantía de tres meses...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      prefixIcon: const Icon(Icons.edit_note),
                    ),
                  ),

                  const SizedBox(height: 20),

                  const Center(
                    child: Text(
                      'Gracias por tu compra.',
                      style: TextStyle(fontStyle: FontStyle.italic),
                    ),
                  ),
                ],
              ),
            ),
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('Cerrar'),
            ),

            OutlinedButton.icon(
              onPressed:
                  _procesandoPdf
                      ? null
                      : () {
                        final observaciones =
                            observacionesController.text.trim();

                        Navigator.pop(dialogContext);

                        _guardarPdf(id, venta, observaciones: observaciones);
                      },
              icon: const Icon(Icons.download),
              label: const Text('Guardar PDF'),
            ),

            ElevatedButton.icon(
              onPressed:
                  _procesandoPdf
                      ? null
                      : () {
                        final observaciones =
                            observacionesController.text.trim();

                        Navigator.pop(dialogContext);

                        _compartirPdf(id, venta, observaciones: observaciones);
                      },
              icon: const Icon(Icons.share),
              label: const Text('Compartir'),
              style: ElevatedButton.styleFrom(
                backgroundColor: verde,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        );
      },
    );
  }

  // =====================================================
  // FILA FINANCIERA DE LA VISTA PREVIA
  // =====================================================

  Widget _filaFinanciera(String concepto, String valor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(concepto)),
          const SizedBox(width: 10),
          Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  // =====================================================
  // INTERFAZ PRINCIPAL
  // =====================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Comprobantes'),
        backgroundColor: verde,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: buscarController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Buscar por cliente o comprobante',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),

            const SizedBox(height: 16),

            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: servicio.obtenerComprobantes(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Error al consultar comprobantes: ${snapshot.error}',
                      ),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final documentos = snapshot.data!.docs;
                  final busqueda = buscarController.text.toLowerCase();

                  final filtrados =
                      documentos.where((documento) {
                        final venta = documento.data();

                        final cliente =
                            (venta['cliente'] ?? '').toString().toLowerCase();

                        return cliente.contains(busqueda) ||
                            documento.id.toLowerCase().contains(busqueda);
                      }).toList();

                  if (filtrados.isEmpty) {
                    return const Center(
                      child: Text('No hay comprobantes para mostrar.'),
                    );
                  }

                  return ListView.builder(
                    itemCount: filtrados.length,
                    itemBuilder: (context, index) {
                      final documento = filtrados[index];
                      final venta = documento.data();

                      final total = _numero(venta['total']);
                      final productos = _productosDe(venta);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFDFFFEF),
                            child: Icon(Icons.receipt_long, color: verde),
                          ),

                          title: Text(
                            _texto(venta['cliente'], defecto: 'Cliente'),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),

                          subtitle: Text(
                            '${_fechaTexto(venta['fecha'])}\n'
                            '${productos.length} producto(s) · '
                            '${_texto(venta['metodoPago'], defecto: '')}',
                          ),

                          isThreeLine: true,

                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                dinero(total),
                                style: const TextStyle(
                                  color: verde,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Icon(Icons.visibility_outlined),
                            ],
                          ),

                          onTap: () {
                            mostrarComprobante(context, documento.id, venta);
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
