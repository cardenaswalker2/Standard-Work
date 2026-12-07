import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/app_models.dart';
import '../../data/services/standard_work_provider.dart';

class ActionPlanDialog extends StatefulWidget {
  final ActivityInstance? instance;
  final ProPlanModel? existingPlan;
  final bool isMandatoryForActivity;

  const ActionPlanDialog({
    super.key,
    this.instance,
    this.existingPlan,
    this.isMandatoryForActivity = false,
  });

  static Future<bool?> show({
    required BuildContext context,
    ActivityInstance? instance,
    ProPlanModel? existingPlan,
    bool isMandatoryForActivity = false,
  }) async {
    return await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ActionPlanDialog(
        instance: instance,
        existingPlan: existingPlan,
        isMandatoryForActivity: isMandatoryForActivity,
      ),
    );
  }

  @override
  State<ActionPlanDialog> createState() => _ActionPlanDialogState();
}

class _ActionPlanDialogState extends State<ActionPlanDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _descCtrl;
  late final TextEditingController _respCtrl;
  late final TextEditingController _fechaCtrl;
  late final TextEditingController _comentariosCtrl;
  late double _avance;
  late String _selectedArea;
  bool _isSaving = false;

  static const List<String> _kAreas = [
    'Operaciones',
    'Operación y Ejecución',
    'Extrusión',
    'Termoformado',
    'Inyección',
    'Calidad',
    'Mantenimiento',
    'Logística',
    'SST / EHS',
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.existingPlan;
    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
    final defaultResp = provider.currentUser?.nombre ?? 'Colaborador';

    _descCtrl = TextEditingController(
      text: p?.plan ?? (widget.instance != null ? widget.instance!.nombre : ''),
    );
    _respCtrl = TextEditingController(
      text: (p?.responsable.isNotEmpty == true) ? p!.responsable : defaultResp,
    );
    _fechaCtrl = TextEditingController(
      text: (p?.fechaCompromiso.isNotEmpty == true)
          ? p!.fechaCompromiso
          : DateTime.now().add(const Duration(days: 3)).toIso8601String().substring(0, 10),
    );
    _comentariosCtrl = TextEditingController(text: p?.comentarios ?? '');
    _avance = p?.porcentajeAvance ?? (widget.isMandatoryForActivity ? 1.0 : 0.0);
    final initialArea = p?.area ?? widget.instance?.area ?? provider.currentUser?.area ?? 'Operaciones';
    _selectedArea = _kAreas.contains(initialArea) ? initialArea : 'Operaciones';
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _respCtrl.dispose();
    _fechaCtrl.dispose();
    _comentariosCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final initial = DateTime.tryParse(_fechaCtrl.text.trim()) ?? DateTime.now().add(const Duration(days: 3));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked != null && mounted) {
      setState(() {
        _fechaCtrl.text = picked.toIso8601String().substring(0, 10);
      });
    }
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
    final user = provider.currentUser;

    try {
      if (widget.existingPlan != null) {
        await provider.updateProPlanStatus(
          planId: widget.existingPlan!.id!,
          nuevoEstado: _avance >= 1.0 ? 'Cumplido' : (_avance > 0 ? 'En Proceso' : 'Pendiente'),
          porcentajeAvance: _avance,
          comentarios: _comentariosCtrl.text.trim(),
        );
      } else {
        final instPlant = widget.instance?.plantId;
        final resolvedPlant = (instPlant != null && instPlant.isNotEmpty && instPlant != 'ALL')
            ? instPlant
            : (user?.plantId != null && user!.plantId.isNotEmpty && user.plantId != 'ALL' ? user.plantId : 'PL-EXTRUSA');
        await provider.createProPlan(
          plantId: resolvedPlant,
          plan: _descCtrl.text.trim(),
          responsable: _respCtrl.text.trim(),
          area: widget.instance?.area ?? _selectedArea,
          fechaCompromiso: _fechaCtrl.text.trim(),
          activityInstanceId: widget.instance?.id,
          activityId: widget.instance?.activityId,
          activityNombre: widget.instance?.nombre,
          descripcionSituacion: _descCtrl.text.trim(),
          comentarios: _comentariosCtrl.text.trim(),
          porcentajeAvance: _avance,
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF16A34A),
            content: Text('¡Plan de acción guardado con éxito!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFDC2626),
            content: Text('Error: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingPlan != null;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.flag_rounded, color: Color(0xFFD97706), size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEditing
                            ? 'Actualizar Plan de Acción'
                            : (widget.isMandatoryForActivity
                                ? 'Plan de Acción Requerido Obligatorio'
                                : 'Nuevo Plan de Acción'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF002F6C)),
                      ),
                      if (widget.instance != null)
                        Text(
                          'Vinculado a: ${widget.instance!.nombre}',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context, false),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            if (widget.isMandatoryForActivity && !isEditing)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFCD34D)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline, color: Color(0xFFB45309), size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Esta actividad exige completar el plan de acción para poder ser finalizada y enviada a revisión.',
                        style: TextStyle(fontSize: 12, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(height: 20),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildLabel('Descripción del Plan *'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _descCtrl,
                      readOnly: isEditing,
                      maxLines: 3,
                      decoration: _inputDecoration('Describe qué se va a hacer en el plan...', Icons.description_outlined),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                    ),
                    const SizedBox(height: 14),
                    _buildLabel('Responsable *'),
                    const SizedBox(height: 6),
                    Builder(
                      builder: (ctx) {
                        final plantUsers = Provider.of<StandardWorkProvider>(ctx, listen: false).usersForCurrentPlant;
                        if (!isEditing && widget.instance == null && plantUsers.isNotEmpty) {
                          final names = plantUsers.map((u) => u.nombre).toSet().toList();
                          final currentMatch = names.contains(_respCtrl.text.trim()) ? _respCtrl.text.trim() : names.first;
                          if (!names.contains(_respCtrl.text.trim())) {
                            _respCtrl.text = currentMatch;
                          }
                          return DropdownButtonFormField<String>(
                            initialValue: currentMatch,
                            isExpanded: true,
                            decoration: _inputDecoration('Seleccionar colaborador de planta', Icons.group_outlined),
                            items: names
                                .map((n) => DropdownMenuItem(value: n, child: Text(n, overflow: TextOverflow.ellipsis)))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setState(() => _respCtrl.text = val);
                            },
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                          );
                        }
                        return TextFormField(
                          controller: _respCtrl,
                          readOnly: isEditing,
                          decoration: _inputDecoration('Nombre del responsable', Icons.person_outline_rounded),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                        );
                      },
                    ),
                    if (!isEditing && widget.instance == null) ...[
                      const SizedBox(height: 14),
                      _buildLabel('Área Operativa'),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        initialValue: _selectedArea,
                        isExpanded: true,
                        decoration: _inputDecoration('Área Operativa', Icons.category_outlined),
                        items: _kAreas.map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedArea = val);
                        },
                      ),
                    ],
                    const SizedBox(height: 14),
                    _buildLabel('Fecha Planeada *'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _fechaCtrl,
                      readOnly: true,
                      onTap: isEditing ? null : _pickDate,
                      decoration: _inputDecoration('YYYY-MM-DD', Icons.calendar_today_rounded),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                    ),
                    const SizedBox(height: 18),
                    _buildLabel('Porcentaje de Avance del Plan: ${(_avance * 100).toInt()}%'),
                    Slider(
                      value: _avance,
                      min: 0.0,
                      max: 1.0,
                      divisions: 4,
                      activeColor: _avance >= 1.0 ? const Color(0xFF16A34A) : const Color(0xFF0284C7),
                      label: '${(_avance * 100).toInt()}%',
                      onChanged: (val) => setState(() => _avance = val),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('0% (Iniciado)', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                        Text('50% (En Proceso)', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                        const Text('100% (Completado)', style: TextStyle(fontSize: 11, color: Color(0xFF16A34A), fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildLabel('Comentarios de Cierre'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _comentariosCtrl,
                      maxLines: 3,
                      decoration: _inputDecoration('Observaciones, resultado o detalle de cierre...', Icons.comment_outlined),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _handleSave,
                icon: _isSaving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_circle_rounded, color: Colors.white),
                label: Text(
                  _isSaving
                      ? 'Guardando...'
                      : (_avance >= 1.0 ? 'Completar y Guardar Plan' : 'Guardar Avance del Plan'),
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _avance >= 1.0 ? const Color(0xFF16A34A) : const Color(0xFF002F6C),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
    );
  }

  InputDecoration _inputDecoration(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12),
      prefixIcon: Icon(icon, size: 20, color: const Color(0xFF002F6C)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF002F6C), width: 1.5)),
    );
  }
}

/// Historial de todos los planes de acción asociados a una actividad, ubicado debajo de Pasos y Compromisos.
class ActivityPlansHistorySection extends StatelessWidget {
  final ActivityInstance instance;
  final bool isReadOnly;
  final VoidCallback? onChanged;

  const ActivityPlansHistorySection({
    super.key,
    required this.instance,
    this.isReadOnly = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<StandardWorkProvider>(context);
    final plans = provider.proPlans.where((p) {
      return p.activityInstanceId == instance.id ||
          (p.activityId != null && p.activityId == instance.activityId);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Historial de Planes (${plans.length})',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
            ),
            if (instance.planAccionObligatorio)
              const Text(
                '* Al menos 1 cumplido',
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 11),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (plans.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Row(
              children: [
                Icon(Icons.pending_actions_rounded, size: 18, color: Color(0xFF64748B)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Ningún plan registrado aún. Toca "Plan de Acción" para agregar uno o varios.',
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                  ),
                ),
              ],
            ),
          )
        else
          ...plans.map((plan) {
            final isDone = plan.estado == 'Cumplido' || plan.porcentajeAvance >= 1.0;
            final isInProgress = !isDone && (plan.estado == 'En Proceso' || plan.porcentajeAvance > 0);
            final bg = isDone
                ? const Color(0xFFF0FDF4)
                : (isInProgress ? const Color(0xFFFFFBEB) : const Color(0xFFFEF2F2));
            final border = isDone
                ? const Color(0xFFBBF7D0)
                : (isInProgress ? const Color(0xFFFDE68A) : const Color(0xFFFECACA));
            final accent = isDone
                ? const Color(0xFF16A34A)
                : (isInProgress ? const Color(0xFFD97706) : const Color(0xFFDC2626));

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: isReadOnly
                    ? null
                    : () async {
                        final ok = await ActionPlanDialog.show(
                          context: context,
                          instance: instance,
                          existingPlan: plan,
                        );
                        if (ok == true) onChanged?.call();
                      },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isDone ? Icons.check_circle_rounded : Icons.pending_actions_rounded,
                        color: accent,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              plan.plan,
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: accent),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Estado: ${plan.estado} · ${(plan.porcentajeAvance * 100).toInt()}% · Resp: ${plan.responsable}',
                              style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
                            ),
                          ],
                        ),
                      ),
                      if (!isReadOnly)
                        const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF94A3B8)),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}
