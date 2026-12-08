import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/producto.dart';
import '../../services/inventory_service.dart';
import '../../services/sales_service.dart';

class SalesPage extends StatefulWidget {
  const SalesPage({super.key});

  @override
  State<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends State<SalesPage> {
  final InventoryService inventario = InventoryService();
  final SalesService ventas = SalesService();

  final TextEditingController clienteController = TextEditingController();
  final TextEditingController cedulaController = TextEditingController();
  final TextEditingController telefonoController = TextEditingController();
  final TextEditingController direccionController = TextEditingController();
  final TextEditingController abonoController = TextEditingController();

  final Map<String, int> cantidades = {};
  final Map<String, List<String>> serialesSeleccionados = {};
  final Map<String, TextEditingController> caracteristicasControllers = {};

  String metodoPago = 'Efectivo';
  bool guardando = false;

  TextEditingController controladorCaracteristicas(Producto producto) {
    return caracteristicasControllers.putIfAbsent(
      producto.id,
      () => TextEditingController(),
    );
  }

  @override
  void dispose() {
    clienteController.dispose();
    cedulaController.dispose();
    telefonoController.dispose();
    direccionController.dispose();
    abonoController.dispose();

    for (final controller in caracteristicasControllers.values) {
      controller.dispose();
    }

    super.dispose();
  }

  String dinero(double valor) {
    final numero = valor.toStringAsFixed(0);

    final formateado = numero.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    return '\$$formateado';
  }

  double obtenerAbono() {
    return double.tryParse(abonoController.text.replaceAll('.', '')) ?? 0;
  }

  int cantidadSeleccionada(Producto producto) {
    return cantidades[producto.id] ?? 0;
  }

  List<String> obtenerSerialesDisponibles(Producto producto) {
    final lista =
        producto.seriales
            .map((s) => s.trim().toUpperCase())
            .where((s) => s.isNotEmpty)
            .toList();

    if (lista.isEmpty && producto.serial.trim().isNotEmpty) {
      return [producto.serial.trim().toUpperCase()];
    }

    return lista;
  }

  List<String> obtenerSerialesElegidos(Producto producto) {
    return serialesSeleccionados[producto.id] ?? [];
  }

  bool tieneSeriales(Producto producto) {
    return obtenerSerialesDisponibles(producto).isNotEmpty;
  }

  void cambiarCantidad(Producto producto, int nuevaCantidad) {
    final int cantidad = nuevaCantidad.clamp(0, producto.cantidad).toInt();

    setState(() {
      if (cantidad == 0) {
        cantidades.remove(producto.id);
        serialesSeleccionados.remove(producto.id);
        return;
      }

      cantidades[producto.id] = cantidad;

      final elegidos = obtenerSerialesElegidos(producto);

      if (elegidos.length > cantidad) {
        serialesSeleccionados[producto.id] = elegidos.take(cantidad).toList();
      }
    });
  }

  void cambiarSerial(Producto producto, String serial, bool seleccionado) {
    setState(() {
      final elegidos = List<String>.from(obtenerSerialesElegidos(producto));

      if (seleccionado) {
        final cantidad = cantidadSeleccionada(producto);

        if (elegidos.length >= cantidad) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Solo puedes seleccionar $cantidad seriales.'),
            ),
          );
          return;
        }

        elegidos.add(serial);
      } else {
        elegidos.remove(serial);
      }

      serialesSeleccionados[producto.id] = elegidos;
    });
  }

  List<Producto> productosDeVenta(List<Producto> disponibles) {
    return disponibles
        .where((producto) => cantidadSeleccionada(producto) > 0)
        .toList();
  }

  double calcularTotal(List<Producto> productos) {
    return productos.fold<double>(
      0,
      (total, producto) =>
          total + (producto.precioVenta * cantidadSeleccionada(producto)),
    );
  }

  Future<void> confirmarVenta(List<Producto> disponibles) async {
    final cliente = clienteController.text.trim();
    final cedula = cedulaController.text.trim();
    final telefono = telefonoController.text.trim();
    final direccion = direccionController.text.trim();

    if (cliente.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa el nombre del cliente.')),
      );
      return;
    }

    if (cedula.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa la cédula del cliente.')),
      );
      return;
    }

    if (telefono.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa el teléfono del cliente.')),
      );
      return;
    }

    if (direccion.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa la dirección del cliente.')),
      );
      return;
    }

    final productos = productosDeVenta(disponibles);

    if (productos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona al menos un producto.')),
      );
      return;
    }

    for (final producto in productos) {
      if (tieneSeriales(producto) &&
          obtenerSerialesElegidos(producto).length !=
              cantidadSeleccionada(producto)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Selecciona los seriales de ${producto.marca} ${producto.modelo}.',
            ),
          ),
        );
        return;
      }
    }

    final total = calcularTotal(productos);
    final abono = metodoPago == 'Crédito' ? obtenerAbono() : 0.0;

    if (metodoPago == 'Crédito' && (abono < 0 || abono > total)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El abono no puede ser negativo ni superar el total.'),
        ),
      );
      return;
    }

    setState(() {
      guardando = true;
    });

    try {
      await ventas.registrarVenta(
        cliente: cliente,
        cedulaCliente: cedula,
        telefonoCliente: telefono,
        direccionCliente: direccion,
        metodoPago: metodoPago,
        productos: productos,
        abonoInicial: abono,
        cantidades: {
          for (final producto in productos)
            producto.id: cantidadSeleccionada(producto),
        },
        serialesSeleccionados: {
          for (final producto in productos)
            producto.id: obtenerSerialesElegidos(producto),
        },
        caracteristicasAdicionales: {
          for (final producto in productos)
            producto.id:
                caracteristicasControllers[producto.id]?.text.trim() ?? '',
        },
      );

      if (!mounted) return;

      setState(() {
        cantidades.clear();
        serialesSeleccionados.clear();
        clienteController.clear();
        cedulaController.clear();
        telefonoController.clear();
        direccionController.clear();
        abonoController.clear();

        for (final controller in caracteristicasControllers.values) {
          controller.clear();
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('¡Venta registrada correctamente!'),
          backgroundColor: Color(0xFF00A67D),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          guardando = false;
        });
      }
    }
  }

  Widget filaResumen(String titulo, String valor, {bool destacado = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          titulo,
          style: TextStyle(
            fontWeight: destacado ? FontWeight.bold : FontWeight.normal,
            fontSize: destacado ? 16 : 14,
          ),
        ),
        Text(
          valor,
          style: TextStyle(
            fontWeight: destacado ? FontWeight.bold : FontWeight.w500,
            fontSize: destacado ? 17 : 14,
            color: destacado ? const Color(0xFF008B69) : Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget construirDatosCliente() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Datos del cliente',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: clienteController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nombre completo del cliente',
            prefixIcon: Icon(Icons.person_outline),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: cedulaController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Cédula del cliente',
            prefixIcon: Icon(Icons.badge_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: telefonoController,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Número telefónico',
            prefixIcon: Icon(Icons.phone_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: direccionController,
          textCapitalization: TextCapitalization.sentences,
          minLines: 2,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Dirección del cliente',
            hintText: 'Barrio, calle, carrera, número de casa...',
            prefixIcon: Icon(Icons.location_on_outlined),
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
      ],
    );
  }

  Widget construirSelectorSeriales(Producto producto) {
    final disponibles = obtenerSerialesDisponibles(producto);
    final elegidos = obtenerSerialesElegidos(producto);
    final cantidad = cantidadSeleccionada(producto);

    if (disponibles.isEmpty || cantidad == 0) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Selecciona $cantidad serial(es):',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          ...disponibles.map((serial) {
            return CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: const Color(0xFF00A67D),
              title: Text(serial),
              value: elegidos.contains(serial),
              onChanged: (valor) {
                cambiarSerial(producto, serial, valor == true);
              },
            );
          }),
          Text(
            '${elegidos.length} de $cantidad seriales seleccionados',
            style: TextStyle(
              fontSize: 12,
              color:
                  elegidos.length == cantidad
                      ? const Color(0xFF008B69)
                      : Colors.orange.shade800,
            ),
          ),
        ],
      ),
    );
  }

  Widget construirProducto(Producto producto) {
    final cantidad = cantidadSeleccionada(producto);
    final serializado = tieneSeriales(producto);
    final subtotal = cantidad * producto.precioVenta;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${producto.marca} ${producto.modelo}'.trim(),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    if (cantidad > 0)
                      const Icon(Icons.check_circle, color: Color(0xFF00A67D)),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  producto.categoria,
                  style: const TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 8),
                Text('Disponibles: ${producto.cantidad} unidades'),
                Text('Precio unitario: ${dinero(producto.precioVenta)}'),
                if (serializado)
                  const Text(
                    'Este producto maneja serial individual.',
                    style: TextStyle(fontSize: 12),
                  )
                else
                  const Text(
                    'Producto manejado por cantidad, sin serial.',
                    style: TextStyle(fontSize: 12),
                  ),
                const Divider(height: 22),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Cantidad a vender',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      onPressed:
                          cantidad > 0
                              ? () => cambiarCantidad(producto, cantidad - 1)
                              : null,
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text(
                      '$cantidad',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      onPressed:
                          cantidad < producto.cantidad
                              ? () => cambiarCantidad(producto, cantidad + 1)
                              : null,
                      icon: const Icon(Icons.add_circle_outline),
                      color: const Color(0xFF00A67D),
                    ),
                  ],
                ),
                if (cantidad > 0) ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Subtotal: ${dinero(subtotal)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF008B69),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Características adicionales del producto',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: controladorCaracteristicas(producto),
                    minLines: 2,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText:
                          'Escribe aquí los detalles adicionales del producto...',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                      prefixIcon: Icon(Icons.description_outlined),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (serializado) construirSelectorSeriales(producto),
        ],
      ),
    );
  }

  Widget construirFormulario(List<Producto> disponibles) {
    final productos = productosDeVenta(disponibles);
    final total = calcularTotal(productos);
    final abono = obtenerAbono();
    final saldo = (total - abono).clamp(0.0, double.infinity);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Datos de la venta',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),

        construirDatosCliente(),

        const SizedBox(height: 18),
        DropdownButtonFormField<String>(
          value: metodoPago,
          decoration: const InputDecoration(
            labelText: 'Método de pago',
            prefixIcon: Icon(Icons.payment),
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'Efectivo', child: Text('Efectivo')),
            DropdownMenuItem(
              value: 'Transferencia',
              child: Text('Transferencia'),
            ),
            DropdownMenuItem(value: 'Tarjeta', child: Text('Tarjeta')),
            DropdownMenuItem(value: 'Crédito', child: Text('Crédito')),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() {
                metodoPago = value;
                if (value != 'Crédito') {
                  abonoController.clear();
                }
              });
            }
          },
        ),
        if (metodoPago == 'Crédito') ...[
          const SizedBox(height: 16),
          TextField(
            controller: abonoController,
            keyboardType: TextInputType.number,
            inputFormatters: [MilesInputFormatter()],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Abono inicial',
              hintText: 'Ejemplo: 150.000',
              prefixIcon: Icon(Icons.payments_outlined),
              prefixText: '\$ ',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: const Color(0xFFF1F8F5),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  filaResumen('Total de la venta', dinero(total)),
                  const SizedBox(height: 10),
                  filaResumen('Abono inicial', dinero(abono)),
                  const Divider(height: 22),
                  filaResumen(
                    'Saldo pendiente',
                    dinero(saldo),
                    destacado: true,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 22),
        const Text(
          'Productos disponibles',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (disponibles.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No hay productos disponibles para vender.'),
          )
        else
          ...disponibles.map(construirProducto),
        const SizedBox(height: 18),
        Card(
          color: const Color(0xFFDFFFEF),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'TOTAL DE LA VENTA',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  dinero(total),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF008B69),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed:
                guardando || productos.isEmpty
                    ? null
                    : () => confirmarVenta(disponibles),
            icon:
                guardando
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                    : const Icon(Icons.check_circle_outline),
            label: Text(guardando ? 'Registrando...' : 'Confirmar venta'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00A67D),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.all(16),
            ),
          ),
        ),
      ],
    );
  }

  Widget construirHistorial() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: ventas.obtenerVentas(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Error al consultar las ventas.'));
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final documentos = snapshot.data!.docs;

        if (documentos.isEmpty) {
          return const Center(
            child: Text('Todavía no hay ventas registradas.'),
          );
        }

        return ListView.builder(
          itemCount: documentos.length,
          itemBuilder: (context, index) {
            final venta = documentos[index].data();

            final productos =
                (venta['productos'] as List? ?? [])
                    .map((item) => Map<String, dynamic>.from(item as Map))
                    .toList();

            final fecha = (venta['fecha'] as Timestamp?)?.toDate();
            final metodo = venta['metodoPago'] ?? '';
            final total = (venta['total'] as num?)?.toDouble() ?? 0;
            final abonado = (venta['totalAbonado'] as num?)?.toDouble() ?? 0;
            final saldo =
                (venta['saldoPendiente'] as num?)?.toDouble() ??
                (metodo == 'Crédito' ? total : 0);

            final nombre = venta['cliente']?.toString() ?? 'Cliente';
            final cedula =
                venta['cedulaCliente']?.toString() ?? 'No registrado';
            final telefono =
                venta['telefonoCliente']?.toString() ?? 'No registrado';
            final direccion =
                venta['direccionCliente']?.toString() ?? 'No registrada';

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: ExpansionTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDFFFEF),
                  child: Icon(Icons.receipt_long, color: Color(0xFF00A67D)),
                ),
                title: Text(
                  nombre,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${fecha?.toLocal().toString().substring(0, 16) ?? 'Fecha pendiente'}\n$metodo',
                ),
                trailing: Text(
                  dinero(total),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Card(
                      color: const Color(0xFFF1F8F5),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Datos del cliente',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: Color(0xFF008B69),
                              ),
                            ),
                            const SizedBox(height: 10),
                            filaResumen('Nombre', nombre),
                            const SizedBox(height: 6),
                            filaResumen('Cédula', cedula),
                            const SizedBox(height: 6),
                            filaResumen('Teléfono', telefono),
                            const SizedBox(height: 6),
                            const Text(
                              'Dirección:',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(direccion),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (metodo == 'Crédito')
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Card(
                        color: const Color(0xFFF1F8F5),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              filaResumen('Total', dinero(total)),
                              filaResumen('Abonado', dinero(abonado)),
                              const Divider(),
                              filaResumen(
                                'Deuda pendiente',
                                dinero(saldo),
                                destacado: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ...productos.map((producto) {
                    final cantidad =
                        (producto['cantidad'] as num?)?.toInt() ?? 1;
                    final precio =
                        (producto['precioUnitario'] as num?)?.toDouble() ??
                        (producto['precio'] as num?)?.toDouble() ??
                        0;
                    final subtotal =
                        (producto['subtotal'] as num?)?.toDouble() ??
                        precio * cantidad;

                    final seriales =
                        (producto['seriales'] as List? ?? [])
                            .map((s) => s.toString())
                            .where((s) => s.isNotEmpty)
                            .toList();

                    final serialAntiguo = producto['serial']?.toString() ?? '';

                    final caracteristicas =
                        producto['caracteristicasAdicionales']
                            ?.toString()
                            .trim() ??
                        '';

                    return ListTile(
                      dense: true,
                      title: Text(
                        '${producto['marca'] ?? ''} ${producto['modelo'] ?? ''}',
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Cantidad: $cantidad'),
                          Text(
                            'Seriales: ${seriales.isNotEmpty
                                ? seriales.join(', ')
                                : serialAntiguo.isNotEmpty
                                ? serialAntiguo
                                : 'No requiere serial'}',
                          ),
                          Text('Precio unitario: ${dinero(precio)}'),
                          if (caracteristicas.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            const Text(
                              'Características adicionales:',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF008B69),
                              ),
                            ),
                            Text(caracteristicas),
                          ],
                        ],
                      ),
                      trailing: Text(
                        dinero(subtotal),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    );
                  }),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ventas'),
        backgroundColor: const Color(0xFF00A67D),
        foregroundColor: Colors.white,
      ),
      body: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            const TabBar(
              labelColor: Color(0xFF00A67D),
              tabs: [
                Tab(icon: Icon(Icons.add_shopping_cart), text: 'Nueva venta'),
                Tab(icon: Icon(Icons.history), text: 'Historial'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  StreamBuilder<List<Producto>>(
                    stream: inventario.obtenerProductos(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text('Error al cargar los productos.'),
                        );
                      }

                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final disponibles =
                          snapshot.data!
                              .where(
                                (p) =>
                                    p.estado == 'disponible' && p.cantidad > 0,
                              )
                              .toList();

                      return SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: construirFormulario(disponibles),
                      );
                    },
                  ),
                  construirHistorial(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MilesInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitos = newValue.text.replaceAll(RegExp(r'\D'), '');

    if (digitos.isEmpty) {
      return const TextEditingValue();
    }

    final formateado = digitos.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    return TextEditingValue(
      text: formateado,
      selection: TextSelection.collapsed(offset: formateado.length),
    );
  }
}
