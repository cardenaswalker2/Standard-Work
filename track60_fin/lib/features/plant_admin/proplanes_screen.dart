import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/app_models.dart';
import '../../data/services/standard_work_provider.dart';
import '../../data/services/proplanes_excel_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/action_plan_dialog.dart';

class ProPlanesScreen extends StatefulWidget {
  final bool embedded;

  const ProPlanesScreen({super.key, this.embedded = false});

  @override
  State<ProPlanesScreen> createState() => _ProPlanesScreenState();
}

class _ProPlanesScreenState extends State<ProPlanesScreen> {
  String _selectedStatus = 'Todos';
  String _selectedArea = 'Todas';
  String _searchQuery = '';

  void _confirmDeletePlan(BuildContext context, ProPlanModel plan, StandardWorkProvider provider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Eliminar Plan de Acción', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Text('¿Seguro que deseas eliminar "${plan.plan.isNotEmpty ? plan.plan : 'este plan'}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () async {
              Navigator.pop(ctx);
              await provider.deleteProPlan(plan.id!);
            },
            child: const Text('Eliminar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanKpi(String label, String value, Color color, {double? width}) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 24,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: color)),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<StandardWorkProvider>(context);
    final allPlans = provider.proPlans;

    // Filtros
    final filtered = allPlans.where((p) {
      if (_selectedStatus != 'Todos' && p.estado != _selectedStatus) return false;
      if (_selectedArea != 'Todas' && p.area != _selectedArea) return false;
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchPlan = p.plan.toLowerCase().contains(query);
        final matchResp = p.responsable.toLowerCase().contains(query);
        if (!matchPlan && !matchResp) return false;
      }
      return true;
    }).toList();

    final areas = ['Todas', 'Extrusión', 'Termoformado', 'Inyección', 'Calidad', 'Mantenimiento', 'Logística', 'SST / EHS'];

    Widget bodyContent = Column(
      children: [
        // CABECERA / BARRA DE BÚSQUEDA Y EXPORTACIÓN EXCEL
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: 'Buscar plan o responsable...',
                          hintStyle: const TextStyle(fontSize: 12),
                          prefixIcon: const Icon(Icons.search, size: 18),
                          contentPadding: const EdgeInsets.symmetric(vertical: 4),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                        onChanged: (val) => setState(() => _searchQuery = val),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () async {
                      try {
                        await ProPlanesExcelService.instance.exportAndShareProPlanes(
                          plantId: provider.currentUser?.plantId,
                          plansOverride: filtered,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              backgroundColor: Color(0xFF16A34A),
                              content: Text('Archivo Excel (proplanes_export.csv) generado.'),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al exportar: $e')));
                        }
                      }
                    },
                    icon: const Icon(Icons.file_download_rounded, size: 16, color: Colors.white),
                    label: const Text('Excel', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    onPressed: () => ActionPlanDialog.show(context: context),
                    icon: const Icon(Icons.add, size: 16, color: Colors.white),
                    label: const Text('Plan', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF002F6C),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Selectores limpios de Estado y Área (sin desbordes en móvil)
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedStatus,
                      isDense: true,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Estado',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                      ),
                      items: ['Todos', 'Pendiente', 'En Proceso', 'Cumplido', 'Vencido']
                          .map((st) => DropdownMenuItem(value: st, child: Text(st, style: const TextStyle(fontSize: 12))))
                          .toList(),
                      onChanged: (val) => setState(() => _selectedStatus = val ?? 'Todos'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: areas.contains(_selectedArea) ? _selectedArea : 'Todas',
                      isDense: true,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Área',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                      ),
                      items: areas
                          .map((ar) => DropdownMenuItem(value: ar, child: Text(ar, style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (val) => setState(() => _selectedArea = val ?? 'Todas'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // RESUMEN KPI DE PLANES (responsivo, sin textos cortados)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 620;
              final itemWidth = isWide
                  ? (constraints.maxWidth - 32) / 5
                  : (constraints.maxWidth - 16) / 3;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildPlanKpi('Total', '${allPlans.length}', const Color(0xFF002F6C), width: itemWidth),
                  _buildPlanKpi('Pendientes', '${allPlans.where((p) => p.estado == 'Pendiente').length}', const Color(0xFFD97706), width: itemWidth),
                  _buildPlanKpi('En Proceso', '${allPlans.where((p) => p.estado == 'En Proceso').length}', const Color(0xFF0284C7), width: itemWidth),
                  _buildPlanKpi('Cumplidos', '${allPlans.where((p) => p.estado == 'Cumplido').length}', const Color(0xFF16A34A), width: itemWidth),
                  _buildPlanKpi('Vencidos', '${allPlans.where((p) => p.estado == 'Vencido' || p.isVencido).length}', const Color(0xFFDC2626), width: itemWidth),
                ],
              );
            },
          ),
        ),

        // LISTA DE PLANES
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 52, color: Colors.grey.shade400),
                      const SizedBox(height: 10),
                      Text(
                        'No hay compromisos con los filtros seleccionados',
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final plan = filtered[index];
                    final isOverdue = plan.estado == 'Vencido' || plan.isVencido;
                    Color statusColor;
                    switch (plan.estado) {
                      case 'Cumplido':
                        statusColor = const Color(0xFF16A34A);
                        break;
                      case 'En Proceso':
                        statusColor = const Color(0xFF0284C7);
                        break;
                      case 'Vencido':
                        statusColor = const Color(0xFFDC2626);
                        break;
                      default:
                        statusColor = isOverdue ? const Color(0xFFDC2626) : const Color(0xFFD97706);
                    }

                    final pctVal = (plan.porcentajeAvance * 100).clamp(0, 100).toInt();
                    final hasOrigin = plan.activityNombre != null && plan.activityNombre!.trim().isNotEmpty;
                    final titleText = plan.plan.trim().isNotEmpty
                        ? plan.plan.trim()
                        : (hasOrigin ? plan.activityNombre!.trim() : 'Plan de Acción');
                    final respText = plan.responsable.trim().isNotEmpty ? plan.responsable.trim() : 'Sin asignar';
                    final dateText = plan.fechaCompromiso.trim().isNotEmpty ? plan.fechaCompromiso.trim() : 'Sin fecha';

                    return Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: App3D.cardShadow(baseColor: statusColor),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => ActionPlanDialog.show(context: context, existingPlan: plan),
                          child: IntrinsicHeight(
                            child: Row(
                              children: [
                                Container(
                                  width: 4,
                                  decoration: BoxDecoration(
                                    color: statusColor,
                                    borderRadius: const BorderRadius.only(
                                      topLeft: Radius.circular(14),
                                      bottomLeft: Radius.circular(14),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFF002F6C).withValues(alpha: 0.08),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      plan.area.isNotEmpty ? plan.area : 'Operaciones',
                                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF002F6C)),
                                                    ),
                                                  ),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                    decoration: BoxDecoration(
                                                      color: hasOrigin ? const Color(0xFFEFF6FF) : const Color(0xFFF1F5F9),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      hasOrigin ? '🔗 ${plan.activityNombre!.trim()}' : 'Plan de Planta',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w600,
                                                        color: hasOrigin ? const Color(0xFF1D4ED8) : const Color(0xFF64748B),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: statusColor.withValues(alpha: 0.12),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                '${plan.estado.toUpperCase()} · $pctVal%',
                                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                                              ),
                                            ),
                                            if (plan.id != null) ...[
                                              const SizedBox(width: 4),
                                              IconButton(
                                                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFDC2626)),
                                                tooltip: 'Eliminar plan',
                                                visualDensity: VisualDensity.compact,
                                                padding: EdgeInsets.zero,
                                                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                                onPressed: () => _confirmDeletePlan(context, plan, provider),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          titleText,
                                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                        ),
                                        if (plan.comentarios != null && plan.comentarios!.trim().isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            plan.comentarios!.trim(),
                                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: ClipRRect(
                                                borderRadius: BorderRadius.circular(6),
                                                child: LinearProgressIndicator(
                                                  value: plan.porcentajeAvance.clamp(0.0, 1.0),
                                                  minHeight: 6,
                                                  backgroundColor: const Color(0xFFF1F5F9),
                                                  valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              '$pctVal%',
                                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: statusColor),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        const Divider(height: 1),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            const Icon(Icons.person_outline_rounded, size: 14, color: Color(0xFF64748B)),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                respText,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                              ),
                                            ),
                                            Icon(
                                              Icons.event_rounded,
                                              size: 14,
                                              color: isOverdue ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Límite: $dateText',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: isOverdue ? FontWeight.w700 : FontWeight.normal,
                                                color: isOverdue ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            const Text(
                                              'Editar >',
                                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF0284C7)),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );

    if (widget.embedded) {
      return bodyContent;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF002F6C),
        elevation: 0,
        title: const Text('PROPLANES · Compromisos de Planta', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: bodyContent,
    );
  }
}

