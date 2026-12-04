import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/action_plan_dialog.dart';
import '../../core/widgets/activity_inspection_sheet.dart';
import '../../core/widgets/announcement_widgets.dart';
import '../../core/widgets/activity_execution_modal.dart';
import '../../core/widgets/activity_subtasks_modal.dart';
import '../../core/widgets/collaborator_profile_modal.dart';
import '../../core/widgets/help_guide_modal.dart';
import '../../core/widgets/meeting_record_dialog.dart';
import '../../core/widgets/notifications_sheet.dart';
import '../../core/widgets/reprogramming_dialog.dart';
import '../../core/widgets/role_indicadores_view.dart';
import '../../data/models/app_models.dart';
import '../../data/services/excel_service.dart';
import '../../data/services/standard_work_provider.dart';
import '../../data/services/ultra_report_service.dart';
import '../login/login_screen.dart';

const Color _kSupBg = Color(0xFFF5F7FB);
const Color _kSupNavy = Color(0xFF002F6C);
const Color _kSupBlue = Color(0xFF007AFF);
const Color _kSupText = Color(0xFF0F172A);
const Color _kSupMuted = Color(0xFF64748B);
const Color _kSupBorder = Color(0xFFE2E8F0);
const Color _kSupGreen = Color(0xFF16A34A);
const Color _kSupAmber = Color(0xFFD97706);
const Color _kSupRed = Color(0xFFDC2626);

const Map<int, String> _kSupDayNames = {
  1: 'Lun',
  2: 'Mar',
  3: 'Mié',
  4: 'Jue',
  5: 'Vie',
  6: 'Sáb',
};

class SupervisorShellScreen extends StatefulWidget {
  const SupervisorShellScreen({super.key});

  @override
  State<SupervisorShellScreen> createState() => _SupervisorShellScreenState();
}

class _SupervisorShellScreenState extends State<SupervisorShellScreen> {
  int _currentScreenIndex = 0;

  List<SubtaskExecutionModel> _allExecutions = [];
  bool _loadingExecutions = true;

  // Filtros Mis Actividades
  int _myDayFilter = DateTime.now().weekday <= 6 ? DateTime.now().weekday : 1; // Día actual por defecto
  String _mySearch = '';
  bool _showMySearch = false;
  String _myStatusFilter = 'Todas';

  // Filtros Mi Equipo
  String _teamSearch = '';

  // Filtros Seguimiento
  String _segStatusFilter = 'Todas'; // Todas, Pendientes, Completadas, Por Validar
  String? _segOperatorId;
  int _segDayFilter = 0;

  // Filtros Planes
  String _planFilter = 'Todos';

  @override
  void initState() {
    super.initState();
    _loadExecutions();
  }

  Future<void> _loadExecutions() async {
    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
    if (provider.currentUser == null) return;
    final list = await provider.getPendingReviewsForPlant();
    if (mounted) {
      setState(() {
        _allExecutions = list;
        _loadingExecutions = false;
      });
    }
  }

  Future<void> _refreshAll() async {
    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
    await provider.refreshData();
    await _loadExecutions();
  }

  Widget _buildImageWidget(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return Image.network(
        path,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_rounded, size: 40, color: Colors.grey),
      );
    }
    if (path.startsWith('assets/')) {
      return Image.asset(
        path,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const Icon(Icons.photo_rounded, size: 40, color: Colors.grey),
      );
    }
    if (kIsWeb) {
      return const Icon(Icons.image_rounded, size: 40, color: Colors.grey);
    }
    return Image.file(
      File(path),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => const Icon(Icons.image_rounded, size: 40, color: Colors.grey),
    );
  }

  void _inspectEvidenceModal(BuildContext context, SubtaskExecutionModel rev) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(20),
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.90),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Inspección de Evidencia en Piso',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: _kSupNavy),
                        ),
                        Text(
                          'Operador ID: ${rev.userId} · Subtarea #${rev.subtaskId}',
                          style: const TextStyle(fontSize: 12, color: _kSupMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                ],
              ),
              const Divider(height: 24),
              if (rev.fotoPath != null && rev.fotoPath!.isNotEmpty) ...[
                const Text('Registro Fotográfico Adjunto:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 220,
                    width: double.infinity,
                    color: Colors.grey.shade100,
                    child: _buildImageWidget(rev.fotoPath!),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (rev.valorMedido != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.speed_rounded, color: _kSupGreen),
                      const SizedBox(width: 10),
                      Text(
                        'Medición reportada: ${rev.valorMedido}',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: _kSupGreen, fontSize: 14),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const Text('Comentario del Colaborador:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _kSupBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kSupBorder),
                ),
                child: Text(
                  rev.comentario?.isNotEmpty == true ? rev.comentario! : 'Sin observaciones registradas por el operador.',
                  style: const TextStyle(fontSize: 13, color: _kSupText),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final provider = Provider.of<StandardWorkProvider>(context, listen: false);
                        await provider.rejectSubtaskExecution(
                          executionId: rev.id!,
                          motivoRechazo: 'Evidencia no conforme. Requiere corrección en piso.',
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadExecutions();
                      },
                      icon: const Icon(Icons.thumb_down_alt_rounded, color: _kSupRed),
                      label: const Text('Rechazar', style: TextStyle(color: _kSupRed, fontWeight: FontWeight.w700)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: _kSupRed),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final provider = Provider.of<StandardWorkProvider>(context, listen: false);
                        await provider.approveSubtaskExecution(executionId: rev.id!, instanceId: rev.instanceId);
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadExecutions();
                      },
                      icon: const Icon(Icons.check_circle_rounded, color: Colors.white),
                      label: const Text('Aprobar', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kSupGreen,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPhotoStandardsModal(BuildContext context) {
    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(context).size.height * 0.80,
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Banco de Estándares Visuales 5S', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: _kSupNavy)),
                IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
              ],
            ),
            const Divider(),
            Expanded(
              child: provider.photoStandards.isEmpty
                  ? const Center(
                      child: Text(
                        'No hay fotos modelo registradas aún en esta planta.',
                        style: TextStyle(color: _kSupMuted),
                      ),
                    )
                  : ListView.builder(
                      itemCount: provider.photoStandards.length,
                      itemBuilder: (_, i) {
                        final std = provider.photoStandards[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _kSupBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _kSupBorder),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(width: 54, height: 54, child: _buildImageWidget(std.fotoPath)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(std.titulo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: _kSupText)),
                                    const SizedBox(height: 2),
                                    Text('${std.area} · ${std.descripcion}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: _kSupMuted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showGemba5SModal(BuildContext context) {
    final areaCtrl = TextEditingController(text: 'Piso de Producción');
    final obsCtrl = TextEditingController();
    final scores = <String, int>{
      'Seiri (Clasificar)': 5,
      'Seiton (Ordenar)': 5,
      'Seiso (Limpiar)': 5,
      'Seiketsu (Estandarizar)': 5,
      'Shitsuke (Disciplina)': 5,
    };
    const quickAreas = ['Piso de Producción', 'Extrusión', 'Termoformado', 'Inyección', 'Calidad', 'Logística'];
    bool showHistory = false;
    bool createActionPlanToo = false;
    bool saving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final prov = Provider.of<StandardWorkProvider>(ctx);
          final avg = scores.values.reduce((a, b) => a + b) / scores.length;
          final pctScore = (avg * 20).round();
          final scoreColor = pctScore >= 85 ? _kSupGreen : (pctScore >= 65 ? _kSupAmber : _kSupRed);
          final todayStr = DateTime.now().toIso8601String().substring(0, 10);
          final todayLogs = prov.gembaLogs.where((g) => (g['fecha']?.toString() ?? '') == todayStr).toList();

          return Container(
            height: MediaQuery.of(context).size.height * 0.88,
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Ronda Gemba Walk & Auditoría 5S', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: _kSupNavy)),
                          Text('Registro diario conectado a Planta', style: TextStyle(fontSize: 11.5, color: _kSupMuted)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: scoreColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text('$pctScore%', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: scoreColor)),
                    ),
                    const SizedBox(width: 4),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: todayLogs.isNotEmpty ? _kSupGreen.withValues(alpha: 0.09) : _kSupAmber.withValues(alpha: 0.09),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              todayLogs.isNotEmpty ? Icons.check_circle_rounded : Icons.schedule_rounded,
                              size: 15,
                              color: todayLogs.isNotEmpty ? _kSupGreen : _kSupAmber,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                todayLogs.isNotEmpty
                                    ? 'Hoy ya hay ${todayLogs.length} ronda(s) registrada(s)'
                                    : 'Pendiente ronda 5S de hoy ($todayStr)',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: todayLogs.isNotEmpty ? _kSupGreen : const Color(0xFFB45309),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => setModalState(() => showHistory = !showHistory),
                      icon: Icon(showHistory ? Icons.edit_note_rounded : Icons.history_rounded, size: 16),
                      label: Text(showHistory ? 'Nueva Ronda' : 'Historial (${prov.gembaLogs.length})', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const Divider(),
                if (showHistory)
                  Expanded(
                    child: prov.gembaLogs.isEmpty
                        ? const Center(child: Text('Aún no hay rondas 5S registradas en esta planta.', style: TextStyle(color: _kSupMuted)))
                        : ListView.separated(
                            itemCount: prov.gembaLogs.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final g = prov.gembaLogs[idx];
                              final sc = (g['score'] as num?)?.toInt() ?? 100;
                              final c = sc >= 85 ? _kSupGreen : (sc >= 65 ? _kSupAmber : _kSupRed);
                              final area = g['area']?.toString() ?? 'Piso de Producción';
                              final sup = g['supervisor']?.toString() ?? 'Supervisor';
                              final fecha = g['fecha']?.toString() ?? '';
                              final hall = g['hallazgos']?.toString() ?? '';
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: _kSupBg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: _kSupBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(child: Text(area, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                                          child: Text('$sc%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: c)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text('$sup · $fecha', style: const TextStyle(fontSize: 11, color: _kSupMuted)),
                                    if (g['seiri'] != null) ...[
                                      const SizedBox(height: 5),
                                      Text(
                                        'S1:${g['seiri']} · S2:${g['seiton']} · S3:${g['seiso']} · S4:${g['seiketsu']} · S5:${g['shitsuke']}',
                                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: _kSupNavy),
                                      ),
                                    ],
                                    if (hall.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text('💬 $hall', style: const TextStyle(fontSize: 11.5, color: _kSupText)),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                  )
                else ...[
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: quickAreas.map((a) {
                              final sel = areaCtrl.text.trim() == a;
                              return ChoiceChip(
                                label: Text(a, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: sel ? Colors.white : _kSupText)),
                                selected: sel,
                                selectedColor: _kSupNavy,
                                backgroundColor: _kSupBg,
                                onSelected: (_) => setModalState(() => areaCtrl.text = a),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: areaCtrl,
                            decoration: InputDecoration(
                              labelText: 'Área / Línea Auditada',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ...scores.keys.map((pillar) => Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: _kSupBg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: _kSupBorder),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(pillar, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                    ),
                                    DropdownButton<int>(
                                      value: scores[pillar],
                                      underline: const SizedBox(),
                                      items: [1, 2, 3, 4, 5]
                                          .map((v) => DropdownMenuItem(value: v, child: Text('$v / 5', style: const TextStyle(fontWeight: FontWeight.w700))))
                                          .toList(),
                                      onChanged: (v) {
                                        if (v != null) setModalState(() => scores[pillar] = v);
                                      },
                                    ),
                                  ],
                                ),
                              )),
                          const SizedBox(height: 8),
                          TextField(
                            controller: obsCtrl,
                            maxLines: 3,
                            decoration: InputDecoration(
                              labelText: 'Hallazgos / Observaciones Gemba',
                              hintText: 'Ej. Pasillo despejado, tablero 5S completo, novedad en línea 2...',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                          const SizedBox(height: 8),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: createActionPlanToo,
                            activeColor: _kSupNavy,
                            title: const Text('Generar Plan de Acción por hallazgo 5S', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                            subtitle: const Text('Abre el formulario de Plan al guardar la auditoría', style: TextStyle(fontSize: 11)),
                            onChanged: (v) => setModalState(() => createActionPlanToo = v ?? false),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: saving
                          ? null
                          : () async {
                              setModalState(() => saving = true);
                              final provider = Provider.of<StandardWorkProvider>(context, listen: false);
                              final areaText = areaCtrl.text.trim().isEmpty ? 'Piso de Producción' : areaCtrl.text.trim();
                              final obsText = obsCtrl.text.trim();
                              await provider.submitGemba5SWalk(
                                plantId: provider.currentUser?.plantId ?? 'PL-EXTRUSA',
                                score: pctScore,
                                notes: obsText.isNotEmpty ? '$areaText: $obsText' : areaText,
                                area: areaText,
                                seiri: scores['Seiri (Clasificar)'] ?? 5,
                                seiton: scores['Seiton (Ordenar)'] ?? 5,
                                seiso: scores['Seiso (Limpiar)'] ?? 5,
                                seiketsu: scores['Seiketsu (Estandarizar)'] ?? 5,
                                shitsuke: scores['Shitsuke (Disciplina)'] ?? 5,
                                hallazgos: obsText,
                              );
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: _kSupGreen,
                                    content: Text('Ronda 5S registrada y sincronizada ($pctScore%)'),
                                  ),
                                );
                                if (createActionPlanToo) {
                                  await ActionPlanDialog.show(context: context);
                                }
                              }
                            },
                      icon: const Icon(Icons.check_circle_rounded, color: Colors.white),
                      label: Text(saving ? 'Guardando...' : 'Registrar Auditoría 5S ($pctScore%)', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kSupNavy,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<StandardWorkProvider>(context);
    final user = provider.currentUser;
    final isWide = MediaQuery.of(context).size.width >= 900;

    final myPendingCount = provider.instances
        .where((i) => i.userId == user?.id && i.day == provider.selectedDay && !i.done)
        .length;
    final openPlansCount = provider.proPlans.where((p) => p.estado != 'Cumplido').length;
    final pendingReviewsCount = _allExecutions.where((e) => e.reportada && !e.aprobada && (e.motivoRechazo == null || e.motivoRechazo!.isEmpty)).length;

    final navItems = [
      (label: 'Mis Actividades', icon: Icons.task_alt_rounded, badge: myPendingCount),
      (label: 'Mi Equipo', icon: Icons.groups_rounded, badge: 0),
      (label: 'Seguimiento', icon: Icons.fact_check_rounded, badge: pendingReviewsCount),
      (label: 'Planes', icon: Icons.flag_rounded, badge: openPlansCount),
      (label: 'Indicadores', icon: Icons.bar_chart_rounded, badge: 0),
    ];

    final bodyContent = IndexedStack(
      index: _currentScreenIndex,
      children: [
        _buildMisActividades(context, provider),
        _buildResumenEquipo(context, provider),
        _buildSeguimientoActividades(context, provider),
        _buildSeguimientoPlanes(context, provider),
        _buildSupervisorIndicadores(context, provider),
      ],
    );

    return Scaffold(
      backgroundColor: _kSupBg,
      body: isWide
          ? Row(
              children: [
                _buildDesktopSidebar(user, navItems),
                Expanded(
                  child: Column(
                    children: [
                      _buildTopHeader(context, provider, navItems[_currentScreenIndex].label, isWide: true),
                      Expanded(child: bodyContent),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              children: [
                _buildTopHeader(context, provider, navItems[_currentScreenIndex].label, isWide: false),
                Expanded(child: bodyContent),
              ],
            ),
      bottomNavigationBar: isWide
          ? null
          : BottomNavigationBar(
              currentIndex: _currentScreenIndex,
              onTap: (idx) => setState(() => _currentScreenIndex = idx),
              selectedItemColor: _kSupBlue,
              unselectedItemColor: const Color(0xFF86868B),
              backgroundColor: Colors.white,
              selectedFontSize: 11,
              unselectedFontSize: 10,
              type: BottomNavigationBarType.fixed,
              items: navItems
                  .map((item) => BottomNavigationBarItem(
                        icon: Badge(
                          isLabelVisible: item.badge > 0,
                          label: Text('${item.badge}', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                          child: Icon(item.icon),
                        ),
                        label: item.label,
                      ))
                  .toList(),
            ),
    );
  }

  Widget _buildDesktopSidebar(
    UserProfile? user,
    List<({String label, IconData icon, int badge})> navItems,
  ) {
    return Container(
      width: 240,
      decoration: const BoxDecoration(
        color: Color(0xFFF4F6FA),
        border: Border(right: BorderSide(color: _kSupBorder)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _kSupNavy,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.shield_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('TRACK60', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: _kSupNavy)),
                        Text(
                          'Planta ${user?.plantId ?? "-"}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: _kSupMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                itemCount: navItems.length,
                itemBuilder: (_, idx) {
                  final item = navItems[idx];
                  final selected = _currentScreenIndex == idx;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: InkWell(
                      onTap: () => setState(() => _currentScreenIndex = idx),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        decoration: BoxDecoration(
                          color: selected ? _kSupNavy : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(item.icon, size: 19, color: selected ? Colors.white : _kSupMuted),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                                  color: selected ? Colors.white : _kSupText,
                                ),
                              ),
                            ),
                            if (item.badge > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: selected ? Colors.white.withValues(alpha: 0.2) : _kSupRed,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${item.badge}',
                                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeader(
    BuildContext context,
    StandardWorkProvider provider,
    String title, {
    required bool isWide,
  }) {
    final user = provider.currentUser;
    return Container(
      padding: EdgeInsets.fromLTRB(16, isWide ? 14 : MediaQuery.of(context).padding.top + 10, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _kSupBorder)),
      ),
      child: Row(
        children: [
          Tooltip(
            message: 'Supervisor',
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _kSupNavy,
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(Icons.security_rounded, color: Colors.white, size: 17),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _kSupText)),
                Text(
                  '${user?.nombre ?? "Supervisor"} · ${provider.currentPlant?.nombre ?? user?.plantId ?? ""}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: _kSupMuted),
                ),
              ],
            ),
          ),
          _headerIconButton(
            tooltip: 'Actualizar datos',
            icon: Icons.sync_rounded,
            onPressed: _refreshAll,
          ),
          if (isWide) ...[
            _headerIconButton(
              tooltip: 'Banco Estándares 5S',
              icon: Icons.photo_library_rounded,
              onPressed: () => _showPhotoStandardsModal(context),
            ),
            _headerIconButton(
              tooltip: 'Ronda Gemba 5S',
              icon: Icons.checklist_rtl_rounded,
              onPressed: () => _showGemba5SModal(context),
            ),
          ],
          Stack(
            clipBehavior: Clip.none,
            children: [
              _headerIconButton(
                tooltip: 'Notificaciones',
                icon: Icons.notifications_outlined,
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => NotificationsSheet(
                      notifications: provider.notifications,
                      onMarkAsRead: (id) => provider.markNotificationAsRead(id),
                      onMarkAllAsRead: () => provider.markAllNotificationsAsRead(),
                    ),
                  );
                },
              ),
              if (provider.unreadNotificationsCount > 0)
                Positioned(
                  right: 0,
                  top: 0,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF3B30),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        provider.unreadNotificationsCount > 99 ? '99+' : '${provider.unreadNotificationsCount}',
                        style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (isWide) ...[
            _headerIconButton(
              tooltip: 'Guía de Uso',
              icon: Icons.help_outline_rounded,
              onPressed: () => HelpGuideModal.show(context),
            ),
            _headerIconButton(
              tooltip: 'Cerrar Sesión',
              icon: Icons.logout_rounded,
              onPressed: () {
                provider.logout();
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
              },
            ),
          ] else
            PopupMenuButton<String>(
              tooltip: 'Más opciones',
              icon: const Icon(Icons.more_vert_rounded, color: _kSupText),
              onSelected: (val) {
                if (val == '5s') {
                  _showGemba5SModal(context);
                } else if (val == 'banco') {
                  _showPhotoStandardsModal(context);
                } else if (val == 'help') {
                  HelpGuideModal.show(context);
                } else if (val == 'logout') {
                  provider.logout();
                  Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: '5s', child: Row(children: [Icon(Icons.checklist_rtl_rounded, size: 18), SizedBox(width: 8), Text('Ronda Gemba 5S')])),
                PopupMenuItem(value: 'banco', child: Row(children: [Icon(Icons.photo_library_rounded, size: 18), SizedBox(width: 8), Text('Banco Estándares 5S')])),
                PopupMenuItem(value: 'help', child: Row(children: [Icon(Icons.help_outline_rounded, size: 18), SizedBox(width: 8), Text('Guía de Uso')])),
                PopupMenuDivider(),
                PopupMenuItem(value: 'logout', child: Row(children: [Icon(Icons.logout_rounded, size: 18, color: _kSupRed), SizedBox(width: 8), Text('Cerrar Sesión', style: TextStyle(color: _kSupRed))])),
              ],
            ),
        ],
      ),
    );
  }

  Widget _headerIconButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _kSupBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kSupBorder),
            ),
            child: Icon(icon, size: 17, color: _kSupNavy),
          ),
        ),
      ),
    );
  }

  Widget _buildBentoKpi(String label, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _kSupMuted)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }

  // --- TAB 0: MIS ACTIVIDADES ---
  Widget _buildMisActividades(BuildContext context, StandardWorkProvider provider) {
    final user = provider.currentUser;
    final allMy = provider.instances.where((i) => i.userId == user?.id).toList();
    final filtered = allMy.where((i) {
      if (_myDayFilter != 0 && i.day != _myDayFilter) return false;
      if (_myStatusFilter == 'Pendientes' && i.done) return false;
      if (_myStatusFilter == 'Completadas' && !i.done) return false;
      if (_mySearch.isNotEmpty) {
        final q = _mySearch.toLowerCase();
        if (!i.nombre.toLowerCase().contains(q) && !i.area.toLowerCase().contains(q)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => a.timeStart.compareTo(b.timeStart));

    final doneCount = allMy.where((i) => i.done).length;
    final supPct = allMy.isEmpty ? 0.0 : (doneCount / allMy.length) * 100;

    return Column(
      children: [
        Container(
          color: _kSupBg,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kSupBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Progreso de mi Jornada', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _kSupNavy)),
                        Text(
                          '$doneCount de ${allMy.length} (${supPct.toStringAsFixed(0)}%)',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: supPct >= 80 ? _kSupGreen : _kSupNavy),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: allMy.isEmpty ? 0.0 : (doneCount / allMy.length),
                        minHeight: 6,
                        backgroundColor: const Color(0xFFFEE2E2),
                        valueColor: AlwaysStoppedAnimation<Color>(supPct >= 80 ? _kSupGreen : (supPct >= 40 ? _kSupAmber : _kSupBlue)),
                      ),
                    ),
                  ],
                ),
              ),
              if (_showMySearch) ...[
                const SizedBox(height: 8),
                TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() => _mySearch = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Buscar en mis actividades o áreas...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 19, color: _kSupMuted),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: _kSupMuted),
                      onPressed: () => setState(() {
                        _showMySearch = false;
                        _mySearch = '';
                      }),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _kSupBorder)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _kSupBorder)),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  PopupMenuButton<String>(
                    initialValue: _myStatusFilter,
                    onSelected: (v) => setState(() => _myStatusFilter = v),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'Todas', child: Text('Todas', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                      PopupMenuItem(value: 'Pendientes', child: Text('Pendientes', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                      PopupMenuItem(value: 'Completadas', child: Text('Completadas', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _myStatusFilter == 'Todas' ? Colors.white : _kSupBlue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _myStatusFilter == 'Todas' ? _kSupBorder : _kSupBlue),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.filter_list_rounded, size: 15, color: _myStatusFilter == 'Todas' ? _kSupNavy : _kSupBlue),
                          const SizedBox(width: 6),
                          Text(
                            'Estado: $_myStatusFilter',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _myStatusFilter == 'Todas' ? _kSupText : _kSupBlue,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: _myStatusFilter == 'Todas' ? _kSupMuted : _kSupBlue),
                        ],
                      ),
                    ),
                  ),
                  Material(
                    color: _showMySearch || _mySearch.isNotEmpty ? _kSupNavy : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() {
                        _showMySearch = !_showMySearch;
                        if (!_showMySearch) _mySearch = '';
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _showMySearch || _mySearch.isNotEmpty ? _kSupNavy : _kSupBorder),
                        ),
                        child: Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: _showMySearch || _mySearch.isNotEmpty ? Colors.white : _kSupNavy,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _dayFilterChip(0, 'Todos', _myDayFilter, (d) => setState(() => _myDayFilter = d)),
                  for (final entry in _kSupDayNames.entries)
                    _dayFilterChip(entry.key, entry.value, _myDayFilter, (d) => setState(() => _myDayFilter = d)),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _kSupBorder),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refreshAll,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              children: [
                AnnouncementBannerStrip(dayFilter: _myDayFilter, allowManage: false),
                if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(36),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _kSupBorder)),
                    child: const Column(
                      children: [
                        Icon(Icons.assignment_turned_in_rounded, size: 42, color: _kSupMuted),
                        SizedBox(height: 10),
                        Text('No tienes actividades para este filtro', style: TextStyle(fontWeight: FontWeight.w700, color: _kSupMuted)),
                      ],
                    ),
                  )
                else
                  ...filtered.map((inst) => _buildMyActivityCard(context, provider, inst)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _dayFilterChip(int day, String label, int current, ValueChanged<int> onTap) {
    final selected = day == current;
    final isToday = day != 0 && day == DateTime.now().weekday;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => onTap(day),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? _kSupNavy : (isToday ? const Color(0xFFEFF6FF) : Colors.white),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: selected
                    ? (isToday ? const Color(0xFF38BDF8) : _kSupNavy)
                    : (isToday ? _kSupBlue : _kSupBorder),
                width: isToday ? 1.8 : 1.0,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isToday ? FontWeight.w800 : FontWeight.w700,
                  color: selected ? Colors.white : (isToday ? _kSupBlue : _kSupText),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildScheduleView(List<ActivityInstance> items, ValueChanged<ActivityInstance> onTap) {
    final byHour = <String, List<ActivityInstance>>{};
    for (final inst in items) {
      byHour.putIfAbsent(inst.timeStart, () => []).add(inst);
    }
    final hours = byHour.keys.toList()..sort();
    return hours.map((hour) {
      final list = byHour[hour]!;
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _kSupBorder)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: _kSupNavy.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                  child: Text(hour, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: _kSupNavy)),
                ),
                const SizedBox(width: 8),
                Text('${list.length} actividad(es)', style: const TextStyle(fontSize: 11, color: _kSupMuted, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 10),
            ...list.map((inst) {
              final st = _supStatusStyle(inst);
              return InkWell(
                onTap: () => onTap(inst),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: st.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: st.border, width: 1.2),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        inst.done ? Icons.check_circle_rounded : Icons.pending_actions_rounded,
                        size: 20,
                        color: st.accent,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(inst.nombre, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: _kSupText)),
                            Text(
                              '${_kSupDayNames[inst.day] ?? ""} · ${inst.area} · ${inst.timeStart}-${inst.timeEnd}',
                              style: const TextStyle(fontSize: 11, color: _kSupMuted),
                            ),
                          ],
                        ),
                      ),
                      _buildStatusPill(inst),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      );
    }).toList();
  }

  bool _isSupFutureDay(int day) => day > DateTime.now().weekday;

  void _openSupReprogramming(BuildContext context, ActivityInstance inst) {
    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (_) => ReprogrammingDialog(
        instance: inst,
        onConfirm: (toDay, motivo) async {
          final ok = await provider.requestReprogramming(
            instanceId: inst.id!,
            toDay: toDay,
            motivo: motivo,
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: ok ? _kSupBlue : _kSupRed,
                content: Text(
                  ok
                      ? 'Actividad movida a ${_kSupDayNames[toDay] ?? "otro día"} con éxito.'
                      : 'Esta actividad es fija y no admite reprogramación.',
                ),
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _executeSupervisorActivity(BuildContext context, StandardWorkProvider provider, ActivityInstance inst) async {
    if (_isSupFutureDay(inst.day) && !inst.done) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF475569),
          content: Text('Disponible el día ${_kSupDayNames[inst.day] ?? "programado"}. Aún no está habilitada para cierre.'),
          action: !inst.fija
              ? SnackBarAction(
                  label: 'Mover de día',
                  textColor: const Color(0xFFFDE047),
                  onPressed: () => _openSupReprogramming(context, inst),
                )
              : null,
        ),
      );
      return;
    }
    final isPastDay = inst.day < DateTime.now().weekday;
    if (inst.tipoActividad == 'registro') {
      await MeetingRecordDialog.show(context: context, instance: inst, isReadOnly: isPastDay);
    } else {
      await ActivityExecutionModal.show(context: context, instance: inst, isReadOnly: isPastDay);
    }
    await _refreshAll();
  }

  ({Color bg, Color border, Color accent}) _supStatusStyle(ActivityInstance item) {
    if (item.done) {
      return (bg: const Color(0xFFF0FDF4), border: const Color(0xFF86EFAC), accent: _kSupGreen);
    }
    if (_isSupFutureDay(item.day)) {
      return (bg: const Color(0xFFF1F5F9), border: const Color(0xFFCBD5E1), accent: const Color(0xFF94A3B8));
    }
    if (item.state == 'Reprogramada') {
      return (bg: const Color(0xFFFFFBEB), border: const Color(0xFFFDE68A), accent: _kSupAmber);
    }
    return (bg: const Color(0xFFFEF2F2), border: const Color(0xFFFCA5A5), accent: _kSupRed);
  }

  void _openSupervisorActivityActionsSheet(BuildContext context, StandardWorkProvider provider, ActivityInstance inst) {
    final st = _supStatusStyle(inst);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(inst.nombre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _kSupText)),
                  ),
                  _buildStatusPill(inst),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${_kSupDayNames[inst.day] ?? ""} · ${inst.timeStart}-${inst.timeEnd} · ${inst.area}',
                style: const TextStyle(fontSize: 12, color: _kSupMuted, fontWeight: FontWeight.w600),
              ),
              if (inst.descripcion.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(inst.descripcion, style: const TextStyle(fontSize: 13, color: _kSupText)),
              ],
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),
              if (!inst.done)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _executeSupervisorActivity(context, provider, inst);
                    },
                    icon: const Icon(Icons.play_arrow_rounded, color: Colors.white),
                    label: Text(
                      inst.tipoActividad == 'registro' ? 'Registrar Reunión' : 'Ejecutar / Completar',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kSupNavy,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                )
              else if (inst.id != null)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      try {
                        await provider.reopenActivityInstance(inst.id!);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(backgroundColor: _kSupGreen, content: Text('Actividad devuelta a Pendiente')),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(backgroundColor: _kSupRed, content: Text('No se pudo reabrir: $e')),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.undo_rounded, color: _kSupRed),
                    label: const Text(
                      'Marcar como No Hecha (Volver a Pendiente)',
                      style: TextStyle(fontWeight: FontWeight.w700, color: _kSupRed),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: _kSupRed.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              if (inst.subtasksTotal > 0) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => ActivitySubtasksModal(
                          instance: inst,
                          onComplete: (data) async {
                            for (final e in data.entries) {
                              await provider.reportSubtaskExecution(
                                instanceId: inst.id!,
                                subtaskId: e.key,
                                photoPath: e.value['photo'] as String?,
                                comment: e.value['comment'] as String?,
                                measuredValue: e.value['measurement'] as double?,
                              );
                            }
                            await _refreshAll();
                          },
                        ),
                      );
                    },
                    icon: Icon(Icons.checklist_rounded, color: st.accent),
                    label: Text('Subtareas (${inst.subtasksReported}/${inst.subtasksTotal})', style: const TextStyle(fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _kSupBlue,
                      side: const BorderSide(color: _kSupBorder),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
              if (inst.requierePlanAccion || inst.planAccionObligatorio) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await ActionPlanDialog.show(context: context, instance: inst, isMandatoryForActivity: inst.planAccionObligatorio);
                      await _refreshAll();
                    },
                    icon: const Icon(Icons.flag_rounded, color: _kSupAmber),
                    label: const Text('Plan de Acción', style: TextStyle(fontWeight: FontWeight.w700, color: _kSupAmber)),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: _kSupAmber.withValues(alpha: 0.45)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMyActivityCard(BuildContext context, StandardWorkProvider provider, ActivityInstance inst) {
    final st = _supStatusStyle(inst);
    return InkWell(
      onTap: () => _executeSupervisorActivity(context, provider, inst),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: st.bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: st.border, width: 1.3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(width: 4, height: 36, decoration: BoxDecoration(color: st.accent, borderRadius: BorderRadius.circular(4))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              inst.nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: _kSupText),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildStatusPill(inst),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${_kSupDayNames[inst.day] ?? ""} · ${inst.timeStart}-${inst.timeEnd} · ${inst.area}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, color: _kSupMuted, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (inst.subtasksTotal > 0) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: st.accent.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${inst.subtasksReported}/${inst.subtasksTotal} pasos',
                                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: st.accent),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          InkWell(
                            onTap: (!inst.fija && !inst.done) ? () => _openSupReprogramming(context, inst) : null,
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: (!inst.fija && !inst.done)
                                    ? const Color(0xFFFFFBEB)
                                    : Colors.white.withValues(alpha: 0.9),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: (!inst.fija && !inst.done) ? const Color(0xFFF59E0B) : _kSupBorder,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!inst.fija && !inst.done) ...[
                                    const Icon(Icons.edit_calendar_rounded, size: 11, color: Color(0xFFB45309)),
                                    const SizedBox(width: 3),
                                  ],
                                  Text(
                                    inst.fija ? 'Fija' : (!inst.done ? 'Mover día' : 'Reprogramable'),
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: (!inst.fija && !inst.done) ? const Color(0xFFB45309) : _kSupNavy,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (inst.descripcion.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(inst.descripcion, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: _kSupText)),
            ],
          ],
        ),
      ),
    );
  }

  // --- TAB 1: MI EQUIPO ---
  Widget _buildResumenEquipo(BuildContext context, StandardWorkProvider provider) {
    final plantId = provider.currentUser?.plantId ?? '';
    final operators = provider.allUsers.where((u) => u.isOperator && u.plantId == plantId).where((u) {
      if (_teamSearch.isEmpty) return true;
      final q = _teamSearch.toLowerCase();
      return u.nombre.toLowerCase().contains(q) || u.area.toLowerCase().contains(q);
    }).toList();

    final teamTasks = provider.instances.where((i) => i.plantId == plantId).toList();
    final doneTeam = teamTasks.where((i) => i.done).length;
    final pct = teamTasks.isEmpty ? 0.0 : (doneTeam / teamTasks.length) * 100;
    final pendingRev = _allExecutions.where((e) => e.reportada && !e.aprobada && (e.motivoRechazo == null || e.motivoRechazo!.isEmpty)).length;

    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(child: _buildBentoKpi('Operadores', '${operators.length}', _kSupNavy, Icons.groups_rounded)),
              const SizedBox(width: 8),
              Expanded(child: _buildBentoKpi('Cumplimiento', '${pct.toStringAsFixed(0)}%', _kSupGreen, Icons.verified_rounded)),
              const SizedBox(width: 8),
              Expanded(child: _buildBentoKpi('x Revisar', '$pendingRev', _kSupAmber, Icons.rate_review_rounded)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _showGemba5SModal(context),
                  icon: const Icon(Icons.checklist_rtl_rounded, size: 17, color: Colors.white),
                  label: const Text('Ronda Gemba 5S', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kSupNavy,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showPhotoStandardsModal(context),
                  icon: const Icon(Icons.photo_library_rounded, size: 17),
                  label: const Text('Estándares 5S', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _kSupNavy,
                    side: const BorderSide(color: _kSupBorder),
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            onChanged: (v) => setState(() => _teamSearch = v.trim()),
            decoration: InputDecoration(
              hintText: 'Buscar colaborador por nombre o área...',
              prefixIcon: const Icon(Icons.search_rounded, size: 19, color: _kSupMuted),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _kSupBorder)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _kSupBorder)),
            ),
          ),
          const SizedBox(height: 12),
          if (operators.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _kSupBorder)),
              child: const Center(child: Text('No hay operadores asignados a esta planta.', style: TextStyle(color: _kSupMuted))),
            )
          else
            ...operators.map((op) {
              final opTasks = teamTasks.where((t) => t.userId == op.id).toList();
              final opDone = opTasks.where((t) => t.done).length;
              final opPct = opTasks.isEmpty ? 0.0 : opDone / opTasks.length;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _kSupBorder)),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: _kSupNavy.withValues(alpha: 0.1),
                          child: Text(op.iniciales, style: const TextStyle(color: _kSupNavy, fontWeight: FontWeight.w800, fontSize: 13)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(op.nombre, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: _kSupText)),
                              Text('${op.cargo} · ${op.area}', style: const TextStyle(fontSize: 11, color: _kSupMuted)),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Ver Perfil',
                          icon: const Icon(Icons.person_search_rounded, color: _kSupBlue),
                          onPressed: () => CollaboratorProfileModal.show(context, op, opTasks, provider),
                        ),
                        IconButton(
                          tooltip: 'Ver Actividades',
                          icon: const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: _kSupMuted),
                          onPressed: () {
                            setState(() {
                              _segOperatorId = op.id;
                              _currentScreenIndex = 2;
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: opPct,
                        minHeight: 7,
                        backgroundColor: _kSupBg,
                        valueColor: AlwaysStoppedAnimation<Color>(opPct >= 0.8 ? _kSupGreen : (opPct >= 0.4 ? _kSupAmber : _kSupBlue)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('$opDone/${opTasks.length} completadas', style: const TextStyle(fontSize: 11, color: _kSupMuted, fontWeight: FontWeight.w600)),
                        Text('${(opPct * 100).toStringAsFixed(0)}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _kSupNavy)),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // --- TAB 2: SEGUIMIENTO ---
  Widget _buildSeguimientoActividades(BuildContext context, StandardWorkProvider provider) {
    final plantId = provider.currentUser?.plantId ?? '';
    final operators = provider.allUsers.where((u) => u.isOperator && u.plantId == plantId).toList();
    final usersById = {for (final u in provider.allUsers) u.id: u};

    final pendingReviews = _allExecutions
        .where((e) => e.reportada && !e.aprobada && (e.motivoRechazo == null || e.motivoRechazo!.isEmpty))
        .toList();

    // Agrupar evidencias pendientes por actividad para evitar tarjetas duplicadas y confusas
    final Map<int, List<SubtaskExecutionModel>> reviewsByInstance = {};
    final List<SubtaskExecutionModel> orphanReviews = [];
    for (final rev in pendingReviews) {
      if (rev.instanceId > 0) {
        reviewsByInstance.putIfAbsent(rev.instanceId, () => []).add(rev);
      } else {
        orphanReviews.add(rev);
      }
    }

    final baseFiltered = provider.instances.where((i) {
      if (i.plantId != plantId) return false;
      if (_segOperatorId != null && i.userId != _segOperatorId) return false;
      if (_segDayFilter != 0 && i.day != _segDayFilter) return false;
      return true;
    }).toList();

    final totalCount = baseFiltered.length;
    final doneCount = baseFiltered.where((i) => i.done).length;
    final pendingCount = baseFiltered.where((i) => !i.done).length;
    final toValidateCount = baseFiltered.where((i) => i.state == 'Reportada' || reviewsByInstance.containsKey(i.id)).length;

    final list = baseFiltered.where((i) {
      if (_segStatusFilter == 'Pendientes' && i.done) return false;
      if (_segStatusFilter == 'Completadas' && !i.done) return false;
      if (_segStatusFilter == 'Por Validar' && i.state != 'Reportada' && !reviewsByInstance.containsKey(i.id)) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.day.compareTo(b.day));

    final chipLabels = <String, String>{
      'Todas': 'Todas ($totalCount)',
      'Pendientes': 'Pendientes ($pendingCount)',
      'Completadas': 'Completadas ($doneCount)',
      'Por Validar': 'Por Validar ($toValidateCount)',
    };

    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Resumen KPI rápido del filtro actual (responsivo, sin textos cortados)
          LayoutBuilder(
            builder: (context, constraints) {
              final isWideKpi = constraints.maxWidth >= 600;
              final kpiWidth = isWideKpi
                  ? (constraints.maxWidth - 24) / 4
                  : (constraints.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildSegKpiCard('Actividades', '$totalCount', _kSupNavy, Icons.assignment_outlined, width: kpiWidth),
                  _buildSegKpiCard('Completadas', '$doneCount', _kSupGreen, Icons.check_circle_outline_rounded, width: kpiWidth),
                  _buildSegKpiCard('Pendientes', '$pendingCount', _kSupAmber, Icons.schedule_rounded, width: kpiWidth),
                  _buildSegKpiCard('Por Validar', '${pendingReviews.length}', _kSupBlue, Icons.rate_review_outlined, width: kpiWidth),
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          if (_loadingExecutions)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(),
            )
          else if (pendingReviews.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _kSupAmber.withValues(alpha: 0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.rate_review_rounded, color: _kSupAmber, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Evidencias por Validar (${pendingReviews.length})',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: _kSupText),
                        ),
                      ),
                      const Text(
                        'Toca para revisar y aprobar',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _kSupMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...reviewsByInstance.entries.take(5).map((entry) {
                    final revs = entry.value;
                    final firstRev = revs.first;
                    final ownerName = (firstRev.userId.isEmpty || firstRev.userId == 'UNASSIGNED')
                        ? 'Sin asignar'
                        : (usersById[firstRev.userId]?.nombre ?? firstRev.userId);
                    final matchedInst = provider.instances.where((i) => i.id == entry.key).firstOrNull;
                    final instLabel = matchedInst != null
                        ? '${matchedInst.nombre} (${_kSupDayNames[matchedInst.day] ?? ""})'
                        : 'Actividad asignada';
                    final comments = revs
                        .map((r) => (r.comentario ?? '').trim())
                        .where((c) => c.isNotEmpty)
                        .toList();
                    return InkWell(
                      onTap: () {
                        if (matchedInst != null) {
                          ActivityInspectionSheet.show(
                            context,
                            instance: matchedInst,
                            ownerName: ownerName,
                          ).then((_) => _refreshAll());
                        } else {
                          _inspectEvidenceModal(context, firstRev);
                        }
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _kSupAmber.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: _kSupBlue.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.fact_check_outlined, size: 16, color: _kSupBlue),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '$ownerName · $instLabel',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _kSupText),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: _kSupAmber.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          '${revs.length} ${revs.length == 1 ? 'paso' : 'pasos'}',
                                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (comments.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      '💬 ${comments.join(' · ')}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11, color: _kSupMuted),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: _kSupBlue.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text('Revisar >', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _kSupBlue)),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  ...orphanReviews.take(2).map((rev) {
                    final ownerName = usersById[rev.userId]?.nombre ?? rev.userId;
                    return InkWell(
                      onTap: () => _inspectEvidenceModal(context, rev),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                        child: Row(
                          children: [
                            const Icon(Icons.rate_review_outlined, size: 17, color: _kSupBlue),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$ownerName · Subtarea #${rev.subtaskId}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                            const Text('Revisar >', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _kSupBlue)),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          if (baseFiltered.any((i) => i.state == 'Reprogramada' || (i.orig != null && i.orig != i.day))) ...[
            () {
              final reprogs = baseFiltered
                  .where((i) => i.state == 'Reprogramada' || (i.orig != null && i.orig != i.day))
                  .toList();
              return Container(
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _kSupAmber.withValues(alpha: 0.45)),
                ),
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    leading: const Icon(Icons.edit_calendar_rounded, size: 18, color: _kSupAmber),
                    title: Text(
                      'Actividades Reprogramadas (${reprogs.length})',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _kSupText),
                    ),
                    subtitle: const Text(
                      'Registro de cambios de día y motivo',
                      style: TextStyle(fontSize: 11, color: _kSupMuted),
                    ),
                    children: reprogs.map((inst) {
                      final ownerName = usersById[inst.userId]?.nombre ?? (inst.userId == 'UNASSIGNED' ? 'Sin asignar' : inst.userId);
                      final fromDay = _kSupDayNames[inst.orig ?? inst.day] ?? 'Día ${inst.orig ?? inst.day}';
                      final toDay = _kSupDayNames[inst.day] ?? 'Día ${inst.day}';
                      final motivo = (inst.motivoNoRealizada ?? '').trim();
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text('$ownerName · ${inst.nombre}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                                Text('$fromDay → $toDay', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFB45309))),
                              ],
                            ),
                            if (motivo.isNotEmpty)
                              Text('💬 $motivo', style: const TextStyle(fontSize: 11, color: _kSupMuted)),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              );
            }(),
          ],

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['Todas', 'Pendientes', 'Completadas', 'Por Validar'].map((lbl) {
                final selected = _segStatusFilter == lbl;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(
                      chipLabels[lbl] ?? lbl,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: selected ? Colors.white : _kSupText),
                    ),
                    selected: selected,
                    selectedColor: _kSupNavy,
                    backgroundColor: Colors.white,
                    side: BorderSide(color: selected ? _kSupNavy : _kSupBorder),
                    onSelected: (_) => setState(() => _segStatusFilter = lbl),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<String?>(
                  initialValue: _segOperatorId,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: 'Colaborador',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _kSupBorder)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _kSupBorder)),
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todo el Equipo', style: TextStyle(fontSize: 13))),
                    ...operators.map((op) => DropdownMenuItem(value: op.id, child: Text(op.nombre, style: const TextStyle(fontSize: 13)))),
                  ],
                  onChanged: (v) => setState(() => _segOperatorId = v),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int>(
                  initialValue: _segDayFilter,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: 'Día',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _kSupBorder)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _kSupBorder)),
                  ),
                  items: [
                    const DropdownMenuItem(value: 0, child: Text('Todos los días', style: TextStyle(fontSize: 13))),
                    for (final e in _kSupDayNames.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value, style: const TextStyle(fontSize: 13))),
                  ],
                  onChanged: (v) => setState(() => _segDayFilter = v ?? 0),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (list.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _kSupBorder)),
              child: const Center(child: Text('No hay actividades que coincidan con los filtros.', style: TextStyle(color: _kSupMuted))),
            )
          else ...[
            // 1. Actividades asignadas, agrupadas por colaborador para evitar lista acumulada
            ...() {
              final assigned = list.where((i) => i.userId.trim().isNotEmpty && i.userId != 'UNASSIGNED').toList();
              final Map<String, List<ActivityInstance>> byOp = {};
              for (final inst in assigned) {
                byOp.putIfAbsent(inst.userId, () => []).add(inst);
              }
              final opEntries = byOp.entries.toList()
                ..sort((a, b) {
                  final na = usersById[a.key]?.nombre ?? a.key;
                  final nb = usersById[b.key]?.nombre ?? b.key;
                  return na.compareTo(nb);
                });

              return opEntries.map((entry) {
                final opName = usersById[entry.key]?.nombre ?? entry.key;
                final items = entry.value;
                final opDone = items.where((i) => i.done).length;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8, left: 2, right: 2),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 13,
                              backgroundColor: _kSupNavy.withValues(alpha: 0.1),
                              child: Text(
                                opName.isNotEmpty ? opName[0].toUpperCase() : '?',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _kSupNavy),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                opName,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _kSupText),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: opDone == items.length ? _kSupGreen.withValues(alpha: 0.12) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$opDone/${items.length} completadas',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: opDone == items.length ? _kSupGreen : _kSupMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ...items.map((inst) => _buildSeguimientoActivityCard(context, inst, usersById, reviewsByInstance)),
                    ],
                  ),
                );
              });
            }(),

            // 2. Actividades sin asignar separadas en acordeón para no ensuciar la vista principal
            ...() {
              final unassigned = list.where((i) => i.userId.trim().isEmpty || i.userId == 'UNASSIGNED').toList();
              if (unassigned.isEmpty) return <Widget>[];
              final hasAssigned = list.any((i) => i.userId.trim().isNotEmpty && i.userId != 'UNASSIGNED');
              return [
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kSupBorder),
                  ),
                  child: Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      initiallyExpanded: !hasAssigned,
                      tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      leading: const Icon(Icons.person_off_outlined, size: 18, color: _kSupAmber),
                      title: Text(
                        'Actividades sin colaborador asignado (${unassigned.length})',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _kSupText),
                      ),
                      subtitle: const Text(
                        'Toca para ver o desplegar las rutinas pendientes de asignación',
                        style: TextStyle(fontSize: 11, color: _kSupMuted),
                      ),
                      children: unassigned
                          .map((inst) => _buildSeguimientoActivityCard(context, inst, usersById, reviewsByInstance))
                          .toList(),
                    ),
                  ),
                ),
              ];
            }(),
          ],
        ],
      ),
    );
  }

  Widget _buildSeguimientoActivityCard(
    BuildContext context,
    ActivityInstance inst,
    Map<String, dynamic> usersById,
    Map<int, List<SubtaskExecutionModel>> reviewsByInstance,
  ) {
    final isUnassigned = inst.userId.trim().isEmpty || inst.userId == 'UNASSIGNED';
    final opName = isUnassigned ? 'Sin asignar' : (usersById[inst.userId]?.nombre ?? inst.userId);
    final isLocked = _isSupFutureDay(inst.day) && !inst.done;
    final accentColor = inst.done ? _kSupGreen : (isLocked ? const Color(0xFF94A3B8) : _kSupAmber);
    final hasPendingValidation = reviewsByInstance.containsKey(inst.id);
    final obsClean = (inst.observaciones ?? '').replaceAll(RegExp(r"\[Foto Evidencia:[^\]]+\]"), "📷 Foto adjunta").trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => ActivityInspectionSheet.show(
          context,
          instance: inst,
          ownerName: opName,
        ).then((_) => _refreshAll()),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: hasPendingValidation ? _kSupBlue.withValues(alpha: 0.45) : _kSupBorder),
          ),
          child: IntrinsicHeight(
            child: Row(
              children: [
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(14),
                      bottomLeft: Radius.circular(14),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Icon(
                          inst.done
                              ? Icons.check_circle_rounded
                              : (isLocked ? Icons.lock_outline_rounded : Icons.schedule_rounded),
                          color: accentColor,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                inst.nombre,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: _kSupText),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_kSupDayNames[inst.day] ?? ""} · ${inst.timeStart}-${inst.timeEnd} · $opName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: _kSupMuted),
                              ),
                              if (inst.subtasksTotal > 0 || hasPendingValidation) ...[
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (inst.subtasksTotal > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: inst.subtasksReported >= inst.subtasksTotal
                                              ? _kSupGreen.withValues(alpha: 0.1)
                                              : const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          '${inst.subtasksReported}/${inst.subtasksTotal} pasos',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: inst.subtasksReported >= inst.subtasksTotal ? _kSupGreen : _kSupMuted,
                                          ),
                                        ),
                                      ),
                                    if (hasPendingValidation)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: _kSupBlue.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'Por validar',
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _kSupBlue),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                              if (obsClean.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    '💬 $obsClean',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF002F6C), fontWeight: FontWeight.w600),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildStatusPill(inst),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right_rounded, size: 18, color: _kSupMuted),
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
  }

  Widget _buildSegKpiCard(String label, String value, Color color, IconData icon, {double? width}) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kSupBorder),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: color)),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: _kSupMuted, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- TAB 3: PLANES DE ACCIÓN ---
  Widget _buildSeguimientoPlanes(BuildContext context, StandardWorkProvider provider) {
    final usersById = {for (final u in provider.allUsers) u.id: u};
    final currentId = provider.currentUser?.id ?? '';
    final currentName = provider.currentUser?.nombre ?? '';

    final allPlans = provider.proPlans;
    final plans = allPlans.where((p) {
      if (_planFilter == 'Todos') return true;
      return p.estado == _planFilter;
    }).toList();

    final countByStatus = <String, int>{
      'Todos': allPlans.length,
      'Pendiente': allPlans.where((p) => p.estado == 'Pendiente').length,
      'En Proceso': allPlans.where((p) => p.estado == 'En Proceso').length,
      'Cumplido': allPlans.where((p) => p.estado == 'Cumplido').length,
    };

    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Cabecera limpia sin solapamientos en móvil
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Planes y Compromisos',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _kSupText),
                    ),
                    Text(
                      'Verifica lo entregado por tu equipo o crea planes propios',
                      style: TextStyle(fontSize: 11, color: _kSupMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () async {
                  await ActionPlanDialog.show(context: context);
                  await _refreshAll();
                },
                icon: const Icon(Icons.add_rounded, size: 16, color: Colors.white),
                label: const Text('Nuevo Plan', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kSupNavy,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Chips con Wrap para que nunca se corten ni choquen con botones
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: ['Todos', 'Pendiente', 'En Proceso', 'Cumplido'].map((lbl) {
              final selected = _planFilter == lbl;
              final cnt = countByStatus[lbl] ?? 0;
              return ChoiceChip(
                label: Text(
                  '$lbl ($cnt)',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: selected ? Colors.white : _kSupText),
                ),
                selected: selected,
                selectedColor: _kSupNavy,
                backgroundColor: Colors.white,
                side: BorderSide(color: selected ? _kSupNavy : _kSupBorder),
                onSelected: (_) => setState(() => _planFilter = lbl),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),

          if (plans.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _kSupBorder)),
              child: const Center(child: Text('No hay planes de acción para mostrar.', style: TextStyle(color: _kSupMuted))),
            )
          else
            ...plans.map((p) {
              final isDone = p.estado == 'Cumplido';
              final titleText = p.plan.trim().isNotEmpty
                  ? p.plan.trim()
                  : (p.activityNombre?.trim().isNotEmpty == true ? p.activityNombre!.trim() : 'Plan de Acción');
              final respText = p.responsable.trim().isNotEmpty ? p.responsable.trim() : 'Sin asignar';
              final dateText = p.fechaCompromiso.trim().isNotEmpty ? p.fechaCompromiso.trim() : 'Sin fecha';
              final pctVal = (p.porcentajeAvance * 100).clamp(0, 100).toInt();
              final creatorName = usersById[p.creadoPor]?.nombre ?? (p.creadoPor.isNotEmpty ? p.creadoPor : 'Equipo');
              final isOwnPlan = p.activityInstanceId == null && (p.creadoPor == currentId || p.creadoPor == currentName || p.creadoPor.isEmpty);
              final isVerifiedBySup = (p.comentarios ?? '').contains('[Verificado por');
              final statusColor = isDone ? _kSupGreen : (p.estado == 'En Proceso' ? _kSupBlue : _kSupAmber);

              return InkWell(
                onTap: () async {
                  if (isOwnPlan) {
                    await ActionPlanDialog.show(context: context, existingPlan: p);
                  } else {
                    await _showSupervisorPlanVerifySheet(context, p, creatorName, provider);
                  }
                  await _refreshAll();
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _kSupBorder),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        Container(
                          width: 4,
                          decoration: BoxDecoration(
                            color: statusColor,
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(16),
                              bottomLeft: Radius.circular(16),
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
                                      child: Text(titleText, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: _kSupText)),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: statusColor.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text('${p.estado} · $pctVal%', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: statusColor)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    if (p.activityNombre != null && p.activityNombre!.trim().isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFEFF6FF),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          '📌 ${p.activityNombre!.trim()} · Por: $creatorName',
                                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF002F6C)),
                                        ),
                                      )
                                    else
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          'Por: $creatorName',
                                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: _kSupMuted),
                                        ),
                                      ),
                                    if (isVerifiedBySup)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: _kSupGreen.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          '✓ Verificado',
                                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: _kSupGreen),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Responsable: $respText · Fecha: $dateText',
                                  style: const TextStyle(fontSize: 11.5, color: _kSupMuted),
                                ),
                                if ((p.comentarios ?? '').trim().isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Cierre: ${(p.comentarios ?? '').trim()}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5, color: _kSupText),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: p.porcentajeAvance.clamp(0.0, 1.0),
                                    minHeight: 5,
                                    backgroundColor: const Color(0xFFF1F5F9),
                                    valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(
                                      isOwnPlan ? Icons.edit_outlined : Icons.verified_user_outlined,
                                      size: 14,
                                      color: _kSupBlue,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      isOwnPlan ? 'Toca para editar' : 'Toca para ver y verificar',
                                      style: const TextStyle(fontSize: 11.5, color: _kSupBlue, fontWeight: FontWeight.w700),
                                    ),
                                    const Spacer(),
                                    if (isOwnPlan && !isDone)
                                      TextButton.icon(
                                        onPressed: () => provider.updateProPlanStatus(planId: p.id!, nuevoEstado: 'Cumplido', porcentajeAvance: 1.0),
                                        icon: const Icon(Icons.check_circle_outline_rounded, size: 16, color: _kSupGreen),
                                        label: const Text('Cumplir', style: TextStyle(fontSize: 12, color: _kSupGreen, fontWeight: FontWeight.w700)),
                                      ),
                                    if (isOwnPlan)
                                      IconButton(
                                        tooltip: 'Eliminar Plan',
                                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: _kSupRed),
                                        onPressed: () => provider.deleteProPlan(p.id!),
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
              );
            }),
        ],
      ),
    );
  }

  Future<void> _showSupervisorPlanVerifySheet(
    BuildContext context,
    ProPlanModel plan,
    String creatorName,
    StandardWorkProvider provider,
  ) async {
    final obsCtrl = TextEditingController();
    final supName = provider.currentUser?.nombre ?? 'Supervisor';
    final pctVal = (plan.porcentajeAvance * 100).clamp(0, 100).toInt();
    final isVerified = (plan.comentarios ?? '').contains('[Verificado por');

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.only(
          top: 18,
          left: 20,
          right: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(color: _kSupNavy.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.verified_user_rounded, color: _kSupNavy, size: 22),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Verificación de Plan de Acción', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _kSupNavy)),
                        Text('Solo lectura del envío del colaborador', style: TextStyle(fontSize: 11.5, color: _kSupMuted)),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                ],
              ),
              const Divider(height: 20),
              Text(
                plan.plan.trim().isNotEmpty ? plan.plan.trim() : (plan.activityNombre ?? 'Plan de Acción'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _kSupText),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (plan.activityNombre != null && plan.activityNombre!.trim().isNotEmpty)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFFEFF6FF),
                      label: Text('📌 ${plan.activityNombre}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _kSupNavy)),
                    ),
                  Chip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: const Color(0xFFF1F5F9),
                    label: Text('👤 Entregado por: $creatorName', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  ),
                  Chip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: (plan.estado == 'Cumplido' ? _kSupGreen : _kSupAmber).withValues(alpha: 0.12),
                    label: Text('${plan.estado} · $pctVal%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: plan.estado == 'Cumplido' ? _kSupGreen : _kSupAmber)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kSupBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Responsable: ${plan.responsable} · Fecha Planeada: ${plan.fechaCompromiso}', style: const TextStyle(fontSize: 12, color: _kSupText, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text(
                      'Comentarios / Cierre del operador:\n${(plan.comentarios ?? '').trim().isNotEmpty ? plan.comentarios!.trim() : 'Sin comentarios adicionales.'}',
                      style: const TextStyle(fontSize: 12, color: _kSupMuted, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: obsCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Observación de verificación (opcional)',
                  hintText: 'Ej. Verificado en piso conforme / Falta evidencia fotográfica...',
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final obs = obsCtrl.text.trim();
                        final prev = (plan.comentarios ?? '').trim();
                        final tag = '[Obs. Supervisor ($supName): ${obs.isNotEmpty ? obs : "Requiere ajuste"}]';
                        final merged = prev.isNotEmpty ? '$prev\n$tag' : tag;
                        await provider.updateProPlanStatus(
                          planId: plan.id!,
                          nuevoEstado: 'En Proceso',
                          porcentajeAvance: 0.5,
                          comentarios: merged,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.undo_rounded, size: 16, color: _kSupAmber),
                      label: const Text('Solicitar Ajuste', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _kSupAmber)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: _kSupAmber),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final obs = obsCtrl.text.trim();
                        final prev = (plan.comentarios ?? '').trim();
                        final tag = obs.isNotEmpty ? '[Verificado por $supName: $obs]' : '[Verificado por $supName]';
                        final merged = prev.isNotEmpty ? '$prev\n$tag' : tag;
                        await provider.updateProPlanStatus(
                          planId: plan.id!,
                          nuevoEstado: 'Cumplido',
                          porcentajeAvance: 1.0,
                          comentarios: merged,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.verified_rounded, size: 16, color: Colors.white),
                      label: Text(isVerified ? 'Re-verificar' : 'Aprobar / Verificar', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kSupGreen,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- TAB 4: INDICADORES ---
  Widget _buildSupervisorIndicadores(BuildContext context, StandardWorkProvider provider) {
    final plantId = provider.currentUser?.plantId ?? '';
    final plantTasks = provider.instances.where((i) => i.plantId == plantId).toList();
    final usersById = {for (final u in provider.allUsers) u.id: u};
    final plantGemba = provider.gembaLogs.where((g) {
      final gp = g['plantId']?.toString() ?? '';
      return plantId.isEmpty || gp.isEmpty || gp == plantId;
    }).toList();
    return RoleIndicadoresView(
      mainKpiLabel: 'Cumplimiento Planta',
      instances: plantTasks,
      plans: provider.proPlans,
      gembaLogs: plantGemba,
      usersById: usersById,
      showTeamRanking: true,
      onExportExcel: () async {
        await ExcelService.instance.exportFilteredReport(
          filterSummary: 'Supervisor · Planta $plantId',
          plants: provider.allPlants.where((p) => p.id == plantId).toList(),
          instances: plantTasks,
          plans: provider.proPlans,
          usersById: usersById,
        );
      },
      onExportPdf: () async {
        await UltraReportService.instance.generateFilteredExecutivePdf(
          issuerName: provider.currentUser?.nombre ?? 'Supervisor',
          filterSummary: 'Supervisor · Planta $plantId',
          plants: provider.allPlants.where((p) => p.id == plantId).toList(),
          instances: plantTasks,
          plans: provider.proPlans,
          usersById: usersById,
        );
      },
    );
  }

  Widget _buildStatusPill(ActivityInstance item) {
    final isLocked = _isSupFutureDay(item.day) && !item.done;
    final bg = item.done
        ? _kSupGreen.withValues(alpha: 0.12)
        : (isLocked ? const Color(0xFFE2E8F0) : _kSupAmber.withValues(alpha: 0.12));
    final fg = item.done
        ? _kSupGreen
        : (isLocked ? const Color(0xFF64748B) : _kSupAmber);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLocked) ...[
            Icon(Icons.lock_outline_rounded, size: 11, color: fg),
            const SizedBox(width: 3),
          ],
          Text(isLocked ? 'Próxima' : item.state, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: fg)),
        ],
      ),
    );
  }
}
