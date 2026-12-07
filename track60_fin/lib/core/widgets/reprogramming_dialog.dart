import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/app_models.dart';
import '../../data/services/standard_work_provider.dart';

class ScheduleConflict {
  final ActivityInstance existing;
  final int day;
  const ScheduleConflict({required this.existing, required this.day});
}

int? parseClockMinutes(String value) {
  final v = value.trim();
  if (v.isEmpty || v == 'Sin hora' || v == '--:--') return null;
  final parts = v.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
  return h * 60 + m;
}

/// Detecta si el rango [timeStart, timeEnd) en alguno de los [days] se traslapa con una actividad existente.
ScheduleConflict? findScheduleConflict({
  required List<ActivityInstance> allInstances,
  required List<int> days,
  required String timeStart,
  required String timeEnd,
  String? userId,
  String? plantId,
  int? excludeInstanceId,
  int? excludeActivityId,
}) {
  final newStart = parseClockMinutes(timeStart);
  final newEnd = parseClockMinutes(timeEnd);
  if (newStart == null || newEnd == null || newStart >= newEnd) return null;

  for (final inst in allInstances) {
    if (excludeInstanceId != null && inst.id == excludeInstanceId) continue;
    if (excludeActivityId != null && inst.activityId == excludeActivityId) continue;
    if (!days.contains(inst.day)) continue;
    if (userId != null && userId.isNotEmpty && userId != 'ALL' && userId != 'UNASSIGNED') {
      if (inst.userId != userId && inst.userId != 'ALL') continue;
    }
    if (plantId != null && plantId.isNotEmpty && plantId != 'ALL') {
      if (inst.plantId != plantId && inst.plantId != 'ALL') continue;
    }
    final exStart = parseClockMinutes(inst.timeStart);
    final exEnd = parseClockMinutes(inst.timeEnd);
    if (exStart == null || exEnd == null || exStart >= exEnd) continue;

    if (newStart < exEnd && exStart < newEnd) {
      return ScheduleConflict(existing: inst, day: inst.day);
    }
  }
  return null;
}

class ReprogrammingDialog extends StatefulWidget {
  final ActivityInstance instance;
  final Function(int toDay, String motivo, String timeStart, String timeEnd) onConfirm;

  const ReprogrammingDialog({
    super.key,
    required this.instance,
    required this.onConfirm,
  });

  @override
  State<ReprogrammingDialog> createState() => _ReprogrammingDialogState();
}

class _ReprogrammingDialogState extends State<ReprogrammingDialog> {
  late int _selectedTargetDay;
  late bool _hasSchedule;
  late String _timeStart;
  late String _timeEnd;
  final TextEditingController _motivoController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  final List<Map<String, dynamic>> _days = [
    {'day': 1, 'name': 'Lunes'},
    {'day': 2, 'name': 'Martes'},
    {'day': 3, 'name': 'Miércoles'},
    {'day': 4, 'name': 'Jueves'},
    {'day': 5, 'name': 'Viernes'},
    {'day': 6, 'name': 'Sábado'},
  ];

  @override
  void initState() {
    super.initState();
    final today = DateTime.now().weekday;
    // Seleccionar por defecto el primer día disponible (hoy o futuro, distinto al actual)
    final validDays = _days
        .map((d) => d['day'] as int)
        .where((d) => d != widget.instance.day && (today > 6 || d >= today))
        .toList();
    _selectedTargetDay = validDays.isNotEmpty
        ? validDays.first
        : (widget.instance.day < 6 ? widget.instance.day + 1 : 1);
    _hasSchedule = _isValidClock(widget.instance.timeStart);
    _timeStart = _hasSchedule ? widget.instance.timeStart : '08:00';
    _timeEnd = (_hasSchedule && _isValidClock(widget.instance.timeEnd)) ? widget.instance.timeEnd : '09:00';
  }

  bool _isValidClock(String value) {
    return RegExp(r'^\d{1,2}:\d{2}$').hasMatch(value.trim());
  }

  TimeOfDay _parseClock(String value) {
    final parts = value.split(':');
    final h = int.tryParse(parts.first) ?? 8;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseClock(isStart ? _timeStart : _timeEnd),
    );
    if (picked == null) return;
    final formatted = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (isStart) {
        _timeStart = formatted;
      } else {
        _timeEnd = formatted;
      }
    });
  }

  @override
  void dispose() {
    _motivoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.instance.fija) {
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.lock_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 8),
            Text('Actividad Fija'),
          ],
        ),
        content: const Text(
          'Esta actividad está catalogada como Estándar Fijo de Operación. Por directriz de planta, las actividades fijas no pueden ser reprogramadas.',
          style: TextStyle(fontSize: 14, color: Color(0xFF475569)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendido'),
          ),
        ],
      );
    }

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.edit_calendar_rounded, color: Color(0xFFF59E0B), size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Reprogramación Justificada',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            widget.instance.nombre,
            style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Seleccionar nuevo día de ejecución:',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _days.map((d) {
                  final dayNum = d['day'] as int;
                  final today = DateTime.now().weekday;
                  final isPast = today <= 6 && dayNum < today;
                  final isCurrent = dayNum == widget.instance.day;
                  final isDisabled = isCurrent || isPast;
                  final isSelected = dayNum == _selectedTargetDay;

                  return ChoiceChip(
                    label: Text(d['name']),
                    selected: isSelected,
                    onSelected: isDisabled
                        ? null
                        : (val) {
                            if (val) {
                              setState(() => _selectedTargetDay = dayNum);
                            }
                          },
                    selectedColor: const Color(0xFF002F6C),
                    labelStyle: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : (isDisabled ? Colors.grey.shade400 : const Color(0xFF1E293B)),
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: 12,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              SwitchListTile.adaptive(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Definir / ajustar horario', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                subtitle: Text(
                  _hasSchedule ? '$_timeStart - $_timeEnd' : 'Sin hora definida',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
                value: _hasSchedule,
                onChanged: (v) => setState(() => _hasSchedule = v),
              ),
              if (_hasSchedule) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _pickTime(true),
                        borderRadius: BorderRadius.circular(10),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Hora Inicio',
                            labelStyle: const TextStyle(fontSize: 11.5),
                            prefixIcon: const Icon(Icons.schedule_rounded, size: 18, color: Color(0xFF002F6C)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(_timeStart, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () => _pickTime(false),
                        borderRadius: BorderRadius.circular(10),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Hora Fin',
                            labelStyle: const TextStyle(fontSize: 11.5),
                            prefixIcon: const Icon(Icons.timer_off_outlined, size: 18, color: Color(0xFF002F6C)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(_timeEnd, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Builder(
                  builder: (ctx) {
                    final provider = Provider.of<StandardWorkProvider>(ctx, listen: false);
                    final sMin = parseClockMinutes(_timeStart);
                    final eMin = parseClockMinutes(_timeEnd);
                    final invalidRange = sMin != null && eMin != null && sMin >= eMin;
                    final conflict = invalidRange
                        ? null
                        : findScheduleConflict(
                            allInstances: provider.instances,
                            days: [_selectedTargetDay],
                            timeStart: _timeStart,
                            timeEnd: _timeEnd,
                            userId: widget.instance.userId,
                            plantId: widget.instance.plantId,
                            excludeInstanceId: widget.instance.id,
                          );
                    if (!invalidRange && conflict == null) return const SizedBox.shrink();
                    const dayNames = {1: 'Lunes', 2: 'Martes', 3: 'Miércoles', 4: 'Jueves', 5: 'Viernes', 6: 'Sábado'};
                    final msg = invalidRange
                        ? 'La Hora Fin debe ser posterior a la Hora Inicio.'
                        : 'Cruce el ${dayNames[conflict!.day] ?? "día"}: ya tienes "${conflict.existing.nombre}" (${conflict.existing.timeStart} - ${conflict.existing.timeEnd}).';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFFDC2626)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              msg,
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF991B1B)),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              const Text(
                'Motivo (opcional):',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _motivoController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Opcional: escribe por qué se mueve esta actividad...',
                  hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF002F6C), width: 1.5),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar', style: TextStyle(color: Color(0xFF64748B))),
        ),
        ElevatedButton(
          onPressed: () {
            if (_hasSchedule) {
              final provider = Provider.of<StandardWorkProvider>(context, listen: false);
              final sMin = parseClockMinutes(_timeStart);
              final eMin = parseClockMinutes(_timeEnd);
              if (sMin != null && eMin != null && sMin >= eMin) return;
              final conflict = findScheduleConflict(
                allInstances: provider.instances,
                days: [_selectedTargetDay],
                timeStart: _timeStart,
                timeEnd: _timeEnd,
                userId: widget.instance.userId,
                plantId: widget.instance.plantId,
                excludeInstanceId: widget.instance.id,
              );
              if (conflict != null) return;
            }
            if (_formKey.currentState!.validate()) {
              final motivo = _motivoController.text.trim();
              widget.onConfirm(
                _selectedTargetDay,
                motivo.isEmpty ? 'Reprogramada dentro de la semana' : motivo,
                _hasSchedule ? _timeStart : 'Sin hora',
                _hasSchedule ? _timeEnd : '--:--',
              );
              Navigator.pop(context);
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF002F6C),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          ),
          child: const Text('Confirmar Reprogramación', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}

/// Permite que cualquier usuario (Operador, Supervisor, Admin) defina o ajuste el horario de una actividad.
Future<bool> showScheduleAdjustDialog(BuildContext context, ActivityInstance instance) async {
  if (instance.id == null) return false;
  final validClock = RegExp(r'^\d{1,2}:\d{2}$');
  String start = validClock.hasMatch(instance.timeStart.trim()) ? instance.timeStart.trim() : '08:00';
  String end = validClock.hasMatch(instance.timeEnd.trim()) ? instance.timeEnd.trim() : '09:00';
  bool saving = false;

  TimeOfDay parseClock(String v) {
    final parts = v.split(':');
    final h = int.tryParse(parts.first) ?? 8;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlgState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.schedule_rounded, color: Color(0xFF002F6C)),
            SizedBox(width: 8),
            Expanded(child: Text('Definir / Ajustar Horario', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(instance.nombre, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final picked = await showTimePicker(context: ctx, initialTime: parseClock(start));
                      if (picked != null) {
                        setDlgState(() {
                          start = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                        });
                      }
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Hora Inicio',
                        prefixIcon: const Icon(Icons.play_arrow_rounded, size: 18, color: Color(0xFF002F6C)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(start, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final picked = await showTimePicker(context: ctx, initialTime: parseClock(end));
                      if (picked != null) {
                        setDlgState(() {
                          end = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                        });
                      }
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Hora Fin',
                        prefixIcon: const Icon(Icons.stop_rounded, size: 18, color: Color(0xFF002F6C)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(end, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ],
            ),
            Builder(
              builder: (bCtx) {
                final provider = Provider.of<StandardWorkProvider>(bCtx, listen: false);
                final sMin = parseClockMinutes(start);
                final eMin = parseClockMinutes(end);
                final invalidRange = sMin != null && eMin != null && sMin >= eMin;
                final conflict = invalidRange
                    ? null
                    : findScheduleConflict(
                        allInstances: provider.instances,
                        days: [instance.day],
                        timeStart: start,
                        timeEnd: end,
                        userId: instance.userId,
                        plantId: instance.plantId,
                        excludeInstanceId: instance.id,
                      );
                if (!invalidRange && conflict == null) return const SizedBox.shrink();
                final msg = invalidRange
                    ? 'La Hora Fin debe ser mayor a la Hora Inicio.'
                    : 'Cruce de horario: ya existe "${conflict!.existing.nombre}" (${conflict.existing.timeStart} - ${conflict.existing.timeEnd}).';
                return Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, size: 17, color: Color(0xFFDC2626)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          msg,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF991B1B)),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF002F6C), foregroundColor: Colors.white),
            onPressed: saving
                ? null
                : () async {
                    final provider = Provider.of<StandardWorkProvider>(ctx, listen: false);
                    final sMin = parseClockMinutes(start);
                    final eMin = parseClockMinutes(end);
                    if (sMin != null && eMin != null && sMin >= eMin) return;
                    final conflict = findScheduleConflict(
                      allInstances: provider.instances,
                      days: [instance.day],
                      timeStart: start,
                      timeEnd: end,
                      userId: instance.userId,
                      plantId: instance.plantId,
                      excludeInstanceId: instance.id,
                    );
                    if (conflict != null) return;
                    setDlgState(() => saving = true);
                    await provider.updateInstanceSchedule(
                      instanceId: instance.id!,
                      timeStart: start,
                      timeEnd: end,
                    );
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
            child: Text(saving ? 'Guardando...' : 'Guardar Horario'),
          ),
        ],
      ),
    ),
  );
  return saved == true;
}

/// Selector compacto de semana (Semana actual, Semana anterior, Historial W1) para líderes y administradores.
class WeekSelectorPill extends StatelessWidget {
  const WeekSelectorPill({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<StandardWorkProvider>(context);
    final options = provider.availableWeekOptions;
    final isCurrent = provider.isViewingCurrentWeek;
    final currentLabel = options.firstWhere(
      (o) => o['key'] == provider.currentWeekKey,
      orElse: () => {'key': provider.currentWeekKey, 'label': provider.currentWeekKey},
    )['label']!;

    return PopupMenuButton<String>(
      tooltip: 'Cambiar semana consultada',
      onSelected: (key) => provider.setWeekKey(key),
      itemBuilder: (_) => options
          .map(
            (o) => PopupMenuItem<String>(
              value: o['key']!,
              child: Row(
                children: [
                  Icon(
                    o['key'] == provider.currentWeekKey
                        ? Icons.radio_button_checked_rounded
                        : Icons.history_rounded,
                    size: 16,
                    color: o['key'] == provider.currentWeekKey
                        ? const Color(0xFF002F6C)
                        : const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    o['label']!,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: o['key'] == provider.currentWeekKey ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isCurrent ? const Color(0xFFEFF6FF) : const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isCurrent ? const Color(0xFFBFDBFE) : const Color(0xFFFCD34D),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isCurrent ? Icons.date_range_rounded : Icons.history_rounded,
              size: 15,
              color: isCurrent ? const Color(0xFF002F6C) : const Color(0xFFB45309),
            ),
            const SizedBox(width: 5),
            Text(
              isCurrent ? provider.currentWeekKey : currentLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: isCurrent ? const Color(0xFF002F6C) : const Color(0xFF92400E),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 16,
              color: isCurrent ? const Color(0xFF002F6C) : const Color(0xFFB45309),
            ),
          ],
        ),
      ),
    );
  }
}

String formatFrequencyLabel(String frecuencia, [int semanaMes = 1]) {
  switch (frecuencia.trim().toLowerCase()) {
    case 'diaria':
      return 'Diaria';
    case 'quincenal':
      return 'Quincenal';
    case 'mensual':
      return 'Mensual (${semanaMes}ª sem)';
    case 'unica':
      return 'No se repite';
    case 'semanal':
    default:
      return 'Semanal';
  }
}

/// Selector visual estilo Google Calendar para frecuencia de repetición al crear o editar actividades.
class FrequencySelectorBlock extends StatelessWidget {
  final String frequency;
  final int weekOfMonth;
  final ValueChanged<String> onFrequencyChanged;
  final ValueChanged<int> onWeekOfMonthChanged;

  const FrequencySelectorBlock({
    super.key,
    required this.frequency,
    required this.weekOfMonth,
    required this.onFrequencyChanged,
    required this.onWeekOfMonthChanged,
  });

  static const _options = [
    ('diaria', 'Diaria'),
    ('semanal', 'Semanal'),
    ('quincenal', 'Quincenal'),
    ('mensual', 'Mensual'),
    ('unica', 'No se repite'),
  ];

  String _subtitleFor(String f) {
    switch (f) {
      case 'diaria':
        return 'Se repite todas las semanas en los días laborales marcados.';
      case 'quincenal':
        return 'Se repite cada 2 semanas (semana por medio) en los días elegidos.';
      case 'mensual':
        return 'Se repite 1 vez al mes en la ${weekOfMonth}ª semana del mes.';
      case 'unica':
        return 'Solo aplica esta semana; no se vuelve a generar en las siguientes.';
      case 'semanal':
      default:
        return 'Se repite todas las semanas en los días seleccionados.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.repeat_rounded, size: 16, color: Color(0xFF002F6C)),
              SizedBox(width: 6),
              Text(
                'Frecuencia / Repetición',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _options.map((opt) {
              final key = opt.$1;
              final label = opt.$2;
              final selected = frequency == key;
              return InkWell(
                onTap: () => onFrequencyChanged(key),
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: selected ? const Color(0xFF002F6C) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: selected ? const Color(0xFF002F6C) : const Color(0xFFCBD5E1),
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : const Color(0xFF334155),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          if (frequency == 'mensual') ...[
            const SizedBox(height: 10),
            const Text(
              'Semana del mes:',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 6),
            Row(
              children: [1, 2, 3, 4].map((w) {
                final sel = weekOfMonth == w;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: w == 4 ? 0 : 6),
                    child: InkWell(
                      onTap: () => onWeekOfMonthChanged(w),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: sel ? const Color(0xFF007AFF) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: sel ? const Color(0xFF007AFF) : const Color(0xFFCBD5E1)),
                        ),
                        child: Text(
                          '${w}ª sem',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: sel ? Colors.white : const Color(0xFF334155),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            _subtitleFor(frequency),
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}

