import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/app_models.dart';
import '../../data/services/standard_work_provider.dart';
import 'action_plan_dialog.dart';
import 'activity_subtasks_modal.dart';

/// Helper para pre-configurar campos de Reunión / Registro en `criteriosCumplimiento`
/// sin interferir con la guía de Plan de Acción.
class MeetingPrefillData {
  final String participantes;
  final String observaciones;
  final String compromisos;
  final String responsables;

  const MeetingPrefillData({
    this.participantes = '',
    this.observaciones = '',
    this.compromisos = '',
    this.responsables = '',
  });

  static const _marker = '[[MEETING_PREFILL:';
  static const _endMarker = ']]';

  static String encode({
    required MeetingPrefillData data,
    String baseCriteria = '',
  }) {
    final cleanBase = strip(baseCriteria);
    final hasData = data.participantes.trim().isNotEmpty ||
        data.observaciones.trim().isNotEmpty ||
        data.compromisos.trim().isNotEmpty ||
        data.responsables.trim().isNotEmpty;
    if (!hasData) return cleanBase;
    final payload = jsonEncode({
      'p': data.participantes.trim(),
      'o': data.observaciones.trim(),
      'c': data.compromisos.trim(),
      'r': data.responsables.trim(),
    });
    return cleanBase.isEmpty
        ? '$_marker$payload$_endMarker'
        : '$cleanBase\n$_marker$payload$_endMarker';
  }

  static String strip(String raw) {
    final start = raw.indexOf(_marker);
    if (start == -1) return raw.trim();
    final end = raw.indexOf(_endMarker, start + _marker.length);
    if (end == -1) return raw.trim();
    final before = raw.substring(0, start).trim();
    final after = raw.substring(end + _endMarker.length).trim();
    return [before, after].where((s) => s.isNotEmpty).join('\n');
  }

  static MeetingPrefillData decode(String raw) {
    final start = raw.indexOf(_marker);
    if (start == -1) return const MeetingPrefillData();
    final end = raw.indexOf(_endMarker, start + _marker.length);
    if (end == -1) return const MeetingPrefillData();
    final jsonStr = raw.substring(start + _marker.length, end);
    try {
      final map = jsonDecode(jsonStr);
      if (map is Map) {
        return MeetingPrefillData(
          participantes: map['p']?.toString() ?? '',
          observaciones: map['o']?.toString() ?? '',
          compromisos: map['c']?.toString() ?? '',
          responsables: map['r']?.toString() ?? '',
        );
      }
    } catch (_) {}
    return const MeetingPrefillData();
  }
}

class MeetingRecordDialog extends StatefulWidget {
  final ActivityInstance instance;
  final MeetingRecordModel? existingRecord;
  final bool isReadOnly;

  const MeetingRecordDialog({
    super.key,
    required this.instance,
    this.existingRecord,
    this.isReadOnly = false,
  });

  static Future<void> show({
    required BuildContext context,
    required ActivityInstance instance,
    MeetingRecordModel? existingRecord,
    bool isReadOnly = false,
  }) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MeetingRecordDialog(
        instance: instance,
        existingRecord: existingRecord,
        isReadOnly: isReadOnly,
      ),
    );
  }

  @override
  State<MeetingRecordDialog> createState() => _MeetingRecordDialogState();
}

class _MeetingRecordDialogState extends State<MeetingRecordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _tituloCtrl;
  late final TextEditingController _fechaCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _participantesCtrl;
  late final TextEditingController _observacionesCtrl;
  late final TextEditingController _compromisosCtrl;
  late final TextEditingController _responsablesCtrl;
  late final TextEditingController _fechaCumplimientoCtrl;
  String? _fotoAdjunto;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final rec = widget.existingRecord;
    final prefill = MeetingPrefillData.decode(widget.instance.criteriosCumplimiento);
    _tituloCtrl = TextEditingController(text: rec?.titulo ?? widget.instance.nombre);
    _fechaCtrl = TextEditingController(text: rec?.fecha ?? DateTime.now().toIso8601String().substring(0, 10));
    _descCtrl = TextEditingController(text: rec?.descripcion ?? widget.instance.descripcion);
    _participantesCtrl = TextEditingController(
      text: (rec != null && rec.participantes.isNotEmpty) ? rec.participantes : prefill.participantes,
    );
    _observacionesCtrl = TextEditingController(
      text: (rec != null && rec.observaciones.isNotEmpty) ? rec.observaciones : prefill.observaciones,
    );
    _compromisosCtrl = TextEditingController(
      text: (rec != null && rec.compromisos.isNotEmpty) ? rec.compromisos : prefill.compromisos,
    );
    _responsablesCtrl = TextEditingController(
      text: (rec != null && rec.responsablesCompromisos.isNotEmpty) ? rec.responsablesCompromisos : prefill.responsables,
    );
    _fechaCumplimientoCtrl = TextEditingController(text: rec?.fechaCumplimientoCompromisos ?? '');
    _fotoAdjunto = rec?.fotoOAdjuntoPath;
  }

  @override
  void dispose() {
    _tituloCtrl.dispose();
    _fechaCtrl.dispose();
    _descCtrl.dispose();
    _participantesCtrl.dispose();
    _observacionesCtrl.dispose();
    _compromisosCtrl.dispose();
    _responsablesCtrl.dispose();
    _fechaCumplimientoCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSave(StandardWorkProvider provider) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    try {
      await provider.submitMeetingRecord(
        instanceId: widget.instance.id!,
        titulo: _tituloCtrl.text.trim(),
        fecha: _fechaCtrl.text.trim(),
        descripcion: _descCtrl.text.trim(),
        participantes: _participantesCtrl.text.trim(),
        observaciones: _observacionesCtrl.text.trim(),
        compromisos: _compromisosCtrl.text.trim(),
        responsablesCompromisos: _responsablesCtrl.text.trim(),
        fechaCumplimientoCompromisos: _fechaCumplimientoCtrl.text.trim(),
        fotoOAdjuntoPath: _fotoAdjunto,
      );

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF16A34A),
            content: Text('¡Registro de reunión guardado y completado!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFDC2626),
            content: Text('Error al guardar el registro: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleReopen(StandardWorkProvider provider) async {
    if (widget.instance.id == null) return;
    setState(() => _isSaving = true);
    try {
      await provider.reopenActivityInstance(widget.instance.id!);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFFD97706),
            content: Text('Actividad devuelta a Pendiente'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
    final inst = widget.instance;
    final hasPlan = provider.proPlans.any((p) => p.activityId == inst.activityId);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 12,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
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
            const SizedBox(height: 14),
            // HEADER UNIFICADO CON ActivityExecutionModal
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF002F6C).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.groups_rounded, color: Color(0xFF002F6C), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        inst.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF002F6C)),
                      ),
                      Text(
                        '${inst.timeStart} - ${inst.timeEnd} · Área: ${inst.area}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _tagBadge(
                  inst.fija ? '🔒 Estándar Fijo' : '🔄 Reprogramable',
                  const Color(0xFFF1F5F9),
                  const Color(0xFF334155),
                ),
                _tagBadge(
                  '📋 Registro / Reunión',
                  const Color(0xFFEFF6FF),
                  const Color(0xFF1D4ED8),
                ),
                if (inst.done)
                  _tagBadge(
                    '✓ Reportada',
                    const Color(0xFFDCFCE7),
                    const Color(0xFF15803D),
                  ),
              ],
            ),
            const Divider(height: 20),

            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSectionTitle('1. Datos Generales de la Reunión'),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _tituloCtrl,
                      readOnly: widget.isReadOnly,
                      decoration: _inputDecoration('Título del registro o reunión *', Icons.title_rounded),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _fechaCtrl,
                            readOnly: widget.isReadOnly,
                            decoration: _inputDecoration('Fecha (YYYY-MM-DD)', Icons.calendar_today_rounded),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _participantesCtrl,
                            readOnly: widget.isReadOnly,
                            decoration: _inputDecoration('Participantes / Asistentes', Icons.group_rounded),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _descCtrl,
                      readOnly: widget.isReadOnly,
                      maxLines: 2,
                      decoration: _inputDecoration('Objetivo o descripción de la sesión', Icons.description_rounded),
                    ),

                    const SizedBox(height: 16),
                    _buildSectionTitle('2. Observaciones y Novedades del Proceso'),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _observacionesCtrl,
                      readOnly: widget.isReadOnly,
                      maxLines: 3,
                      decoration: _inputDecoration('Escribe las notas, acuerdos y puntos clave tratados...', Icons.edit_note_rounded),
                    ),

                    const SizedBox(height: 16),
                    _buildSectionTitle('3. Compromisos y Plan de Seguimiento'),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _compromisosCtrl,
                      readOnly: widget.isReadOnly,
                      maxLines: 2,
                      decoration: _inputDecoration('Compromisos pactados...', Icons.check_circle_outline_rounded),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _responsablesCtrl,
                            readOnly: widget.isReadOnly,
                            decoration: _inputDecoration('Responsables', Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _fechaCumplimientoCtrl,
                            readOnly: widget.isReadOnly,
                            decoration: _inputDecoration('Fecha límite', Icons.event_available_rounded),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),
                    _buildSectionTitle('4. Soporte y Evidencias Adjuntas'),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.attachment_rounded, color: Colors.blue.shade700),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _fotoAdjunto ?? 'Sin archivo adjunto',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                                const Text('Fotografía del acta, minuta o estándar firmado', style: TextStyle(fontSize: 11, color: Colors.grey)),
                              ],
                            ),
                          ),
                          if (!widget.isReadOnly)
                            TextButton.icon(
                              onPressed: () {
                                setState(() {
                                  _fotoAdjunto = 'acta_${DateTime.now().millisecondsSinceEpoch}.jpg';
                                });
                              },
                              icon: const Icon(Icons.camera_alt_rounded, size: 16),
                              label: const Text('Adjuntar'),
                            ),
                        ],
                      ),
                    ),
                    if (!widget.isReadOnly) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Pasos y Compromisos de la Actividad',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (inst.subtasksTotal > 0) ...[
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        showModalBottomSheet(
                                          context: context,
                                          isScrollControlled: true,
                                          backgroundColor: Colors.transparent,
                                          builder: (_) => ActivitySubtasksModal(
                                            instance: inst,
                                            onComplete: (data) async {
                                              for (final entry in data.entries) {
                                                await provider.reportSubtaskExecution(
                                                  instanceId: inst.id!,
                                                  subtaskId: entry.key,
                                                  photoPath: entry.value['photo'] as String?,
                                                  comment: entry.value['comment'] as String?,
                                                  measuredValue: entry.value['measurement'] as double?,
                                                );
                                              }
                                              if (mounted) setState(() {});
                                            },
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.checklist_rounded, size: 16),
                                      label: Text('Subtareas (${inst.subtasksReported}/${inst.subtasksTotal})', style: const TextStyle(fontSize: 12)),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF007AFF),
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => ActionPlanDialog.show(context: context, instance: inst),
                                    icon: const Icon(Icons.flag_rounded, size: 16, color: Color(0xFFD97706)),
                                    label: Text(
                                      hasPlan ? 'Ver Plan' : 'Plan de Acción',
                                      style: const TextStyle(fontSize: 12, color: Color(0xFFD97706), fontWeight: FontWeight.w700),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: Color(0xFFF59E0B)),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),

            // BARRA INFERIOR UNIFICADA CON ActivityExecutionModal
            if (!widget.isReadOnly) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isSaving ? null : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Cerrar', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF002F6C))),
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (inst.done) ...[
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : () => _handleReopen(provider),
                        icon: const Icon(Icons.undo_rounded, size: 17, color: Colors.white),
                        label: const Text('Devolver', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isSaving ? null : () => _handleSave(provider),
                      icon: _isSaving
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_circle_rounded, size: 18, color: Colors.white),
                      label: Text(
                        _isSaving
                            ? 'Guardando...'
                            : (inst.done ? 'Actualizar Acta' : 'Marcar como Completada'),
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tagBadge(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(fontSize: 12),
      prefixIcon: Icon(icon, size: 19, color: const Color(0xFF002F6C)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF002F6C), width: 1.5)),
    );
  }
}
