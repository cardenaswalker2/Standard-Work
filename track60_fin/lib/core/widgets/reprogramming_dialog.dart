import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/app_models.dart';
import '../../data/services/standard_work_provider.dart';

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
    _timeStart = _isValidClock(widget.instance.timeStart) ? widget.instance.timeStart : '08:00';
    _timeEnd = _isValidClock(widget.instance.timeEnd) ? widget.instance.timeEnd : '09:00';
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
              const SizedBox(height: 16),
              const Text(
                'Ajustar horario (opcional):',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
              ),
              const SizedBox(height: 8),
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
              const SizedBox(height: 16),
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
            if (_formKey.currentState!.validate()) {
              final motivo = _motivoController.text.trim();
              widget.onConfirm(
                _selectedTargetDay,
                motivo.isEmpty ? 'Reprogramada dentro de la semana' : motivo,
                _timeStart,
                _timeEnd,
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
          ],
        ),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF002F6C), foregroundColor: Colors.white),
            onPressed: saving
                ? null
                : () async {
                    setDlgState(() => saving = true);
                    await Provider.of<StandardWorkProvider>(ctx, listen: false).updateInstanceSchedule(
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

