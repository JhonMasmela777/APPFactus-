import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/producto.dart';
import '../../services/inventory_service.dart';

const Color colorPrincipal = Color(0xFF00A67D);

class InventarioPage extends StatefulWidget {
  const InventarioPage({super.key});

  @override
  State<InventarioPage> createState() => _InventarioPageState();
}

// Formatea automáticamente los números con puntos de miles.
class FormatoMiles extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final soloNumeros = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');

    if (soloNumeros.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final formateado = soloNumeros.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    return TextEditingValue(
      text: formateado,
      selection: TextSelection.collapsed(offset: formateado.length),
    );
  }
}

class _InventarioPageState extends State<InventarioPage> {
  final InventoryService servicio = InventoryService();
  final TextEditingController buscarController = TextEditingController();

  @override
  void dispose() {
    buscarController.dispose();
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

  void registrarProducto() {
    final formKey = GlobalKey<FormState>();
    final categoria = TextEditingController();
    final marca = TextEditingController();
    final modelo = TextEditingController();
    final serial = TextEditingController();
    final procesador = TextEditingController();
    final ram = TextEditingController();
    final almacenamiento = TextEditingController();
    final costo = TextEditingController();
    final precio = TextEditingController();

    showDialog(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Registrar producto'),
            content: SizedBox(
              width: 450,
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _campo(categoria, 'Categoría'),
                      _campo(marca, 'Marca'),
                      _campo(modelo, 'Modelo'),
                      _campo(serial, 'Número de serie'),
                      _campo(procesador, 'Procesador'),
                      _campo(ram, 'Memoria RAM'),
                      _campo(almacenamiento, 'Almacenamiento'),
                      _campo(costo, 'Costo de compra', numero: true),
                      _campo(precio, 'Precio de venta', numero: true),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;

                  final producto = Producto(
                    id: '',
                    categoria: categoria.text.trim(),
                    marca: marca.text.trim(),
                    modelo: modelo.text.trim(),
                    serial: serial.text.trim(),
                    procesador: procesador.text.trim(),
                    ram: ram.text.trim(),
                    almacenamiento: almacenamiento.text.trim(),

                    // Quitamos los puntos antes de convertir a número.
                    costo: double.parse(costo.text.replaceAll('.', '')),
                    precioVenta: double.parse(precio.text.replaceAll('.', '')),
                  );

                  try {
                    await servicio.registrarProducto(producto);

                    if (!dialogContext.mounted) return;
                    Navigator.pop(dialogContext);

                    if (!mounted) return;

                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Producto registrado correctamente.'),
                      ),
                    );
                  } catch (e) {
                    if (!dialogContext.mounted) return;

                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(
                        content: Text(
                          e.toString().replaceFirst('Exception: ', ''),
                        ),
                      ),
                    );
                  }
                },
                child: const Text('Guardar producto'),
              ),
            ],
          ),
    );
  }

  Future<void> confirmarEliminacion(Producto producto) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Eliminar producto'),
            content: const Text(
              '¿Seguro que quieres eliminar esta información? '
              'Se borrará definitivamente.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Aceptar'),
              ),
            ],
          ),
    );

    if (confirmar != true) return;

    try {
      await servicio.eliminarProducto(producto);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Producto eliminado definitivamente del inventario.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo eliminar el producto: '
            '${e.toString().replaceFirst('Exception: ', '')}',
          ),
        ),
      );
    }
  }

  Widget _campo(
    TextEditingController controller,
    String etiqueta, {
    bool numero = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: numero ? TextInputType.number : null,
        inputFormatters:
            numero
                ? [FilteringTextInputFormatter.digitsOnly, FormatoMiles()]
                : null,
        decoration: InputDecoration(
          labelText: etiqueta,
          border: const OutlineInputBorder(),
        ),
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return 'Campo obligatorio';
          }

          if (numero) {
            final valor = double.tryParse(value.replaceAll('.', '').trim());

            if (valor == null || valor < 0) {
              return 'Ingresa un valor válido';
            }
          }

          return null;
        },
      ),
    );
  }

  String descripcionFinanciera(Producto producto) {
    if (producto.estado == 'vendido' &&
        producto.metodoPago.toLowerCase() == 'crédito') {
      return 'Crédito: ${dinero(producto.precioVenta)}\n'
          'Abono: ${dinero(producto.abonoInicial)}\n'
          'Total de deuda: ${dinero(producto.saldoPendiente)}';
    }

    return 'Venta: ${dinero(producto.precioVenta)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventario'),
        backgroundColor: colorPrincipal,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: registrarProducto,
        backgroundColor: colorPrincipal,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Agregar producto'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: buscarController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Buscar por marca, modelo o serial',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: StreamBuilder<List<Producto>>(
                stream: servicio.obtenerProductos(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Error al cargar inventario: ${snapshot.error}',
                      ),
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final productos = snapshot.data ?? [];
                  final busqueda = buscarController.text.toLowerCase();

                  final filtrados =
                      productos.where((p) {
                        return p.marca.toLowerCase().contains(busqueda) ||
                            p.modelo.toLowerCase().contains(busqueda) ||
                            p.serial.toLowerCase().contains(busqueda);
                      }).toList();

                  return Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.inventory_2, color: colorPrincipal),
                          const SizedBox(width: 8),
                          Text(
                            'Productos registrados: ${productos.length}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'Disponibles: ${productos.where((p) => p.estado == 'disponible').length}',
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child:
                            filtrados.isEmpty
                                ? const Center(
                                  child: Text(
                                    'Todavía no hay productos registrados.',
                                  ),
                                )
                                : ListView.builder(
                                  itemCount: filtrados.length,
                                  itemBuilder: (context, index) {
                                    final producto = filtrados[index];

                                    return Card(
                                      margin: const EdgeInsets.symmetric(
                                        vertical: 7,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            // Estado y botón de eliminación
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 8,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Chip(
                                                  avatar: Icon(
                                                    producto.estado ==
                                                            'disponible'
                                                        ? Icons.check_circle
                                                        : Icons.shopping_bag,
                                                    color:
                                                        producto.estado ==
                                                                'disponible'
                                                            ? colorPrincipal
                                                            : Colors
                                                                .orange
                                                                .shade800,
                                                    size: 18,
                                                  ),
                                                  label: Text(
                                                    producto.estado ==
                                                            'disponible'
                                                        ? 'Disponible'
                                                        : 'Vendido',
                                                  ),
                                                  backgroundColor:
                                                      producto.estado ==
                                                              'disponible'
                                                          ? const Color(
                                                            0xFFDFFFEF,
                                                          )
                                                          : Colors
                                                              .orange
                                                              .shade100,
                                                ),
                                                if (producto.estado ==
                                                    'vendido')
                                                  TextButton.icon(
                                                    onPressed:
                                                        () =>
                                                            confirmarEliminacion(
                                                              producto,
                                                            ),
                                                    icon: const Icon(
                                                      Icons.delete_forever,
                                                      color: Colors.red,
                                                    ),
                                                    label: const Text(
                                                      'Borrar de inventario',
                                                      style: TextStyle(
                                                        color: Colors.red,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),

                                            const SizedBox(height: 12),

                                            // Nombre del producto
                                            Row(
                                              children: [
                                                const CircleAvatar(
                                                  backgroundColor: Color(
                                                    0xFFDFFFEF,
                                                  ),
                                                  child: Icon(
                                                    Icons.devices,
                                                    color: colorPrincipal,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    '${producto.marca} ${producto.modelo}',
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 17,
                                                    ),
                                                    softWrap: true,
                                                  ),
                                                ),
                                              ],
                                            ),

                                            const Divider(height: 24),

                                            // Información completa del producto
                                            Text(
                                              'Serial: ${producto.serial}\n'
                                              'Categoría: ${producto.categoria}\n'
                                              'Procesador: ${producto.procesador}\n'
                                              'RAM: ${producto.ram}\n'
                                              'Almacenamiento: ${producto.almacenamiento}\n'
                                              '${descripcionFinanciera(producto)}',
                                              style: const TextStyle(
                                                fontSize: 14,
                                                height: 1.6,
                                              ),
                                              softWrap: true,
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                      ),
                    ],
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
