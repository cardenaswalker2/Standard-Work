import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../data/models/app_models.dart';
import '../../data/services/standard_work_provider.dart';

class ActivitySubtasksModal extends StatefulWidget {
  final ActivityInstance instance;
  final Future<void> Function(Map<int, Map<String, dynamic>> subtaskData) onComplete;

  const ActivitySubtasksModal({
    super.key,
    required this.instance,
    required this.onComplete,
  });

  @override
  State<ActivitySubtasksModal> createState() => _ActivitySubtasksModalState();
}

class _ActivitySubtasksModalState extends State<ActivitySubtasksModal> {
  final ImagePicker _picker = ImagePicker();
  List<ActivitySubtaskModel> _subtasks = [];
  bool _loading = true;
  bool _submitting = false;
  int? _expandedSubtaskId;

  // { subtaskId: { 'done': bool, 'photo': String?, 'comment': String, 'measurement': double? } }
  final Map<int, Map<String, dynamic>> _data = {};

  final List<String> _catalogPhotos = [
    'assets/images/fotos_track60/1F.jpg',
    'assets/images/fotos_track60/2F.jpg',
    'assets/images/fotos_track60/3F.jpg',
    'assets/images/fotos_track60/4F.jpg',
    'assets/images/fotos_track60/5F.jpg',
    'assets/images/fotos_track60/6F.jpg',
    'assets/images/fotos_track60/7F.jpg',
    'assets/images/fotos_track60/8F.jpg',
  ];

  @override
  void initState() {
    super.initState();
    _loadSubtasks();
  }

  Future<void> _loadSubtasks() async {
    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
    final list = await provider.getSubtasksForActivity(widget.instance.activityId);
    final previousExecs = widget.instance.id != null
        ? await provider.getSubtaskExecutionsForInstance(widget.instance.id!)
        : <SubtaskExecutionModel>[];

    for (final s in list) {
      if (s.id != null) {
        final existing = previousExecs.where((e) => e.subtaskId == s.id).toList();
        if (existing.isNotEmpty) {
          final e = existing.first;
          _data[s.id!] = {
            'done': e.reportada,
            'photo': e.fotoPath,
            'comment': e.comentario ?? '',
            'measurement': e.valorMedido,
          };
        } else {
          _data[s.id!] = {
            'done': false,
            'photo': null,
            'comment': '',
            'measurement': null,
          };
        }
      }
    }

    // Abrir automáticamente la primera subtarea pendiente para que sea obvio qué hacer
    final firstPending = list.where((s) => s.id != null && _data[s.id!]?['done'] != true).firstOrNull;

    if (mounted) {
      setState(() {
        _subtasks = list;
        _expandedSubtaskId = firstPending?.id ?? list.firstOrNull?.id;
        _loading = false;
      });
    }
  }

  void _showPhotoOptionsDialog(int subtaskId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Capturar Evidencia Fotográfica',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 15, color: Color(0xFF475569)),
                  SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Las fotos en la nube aún no están habilitadas (Plan Free). Puedes adjuntar una referencia o continuar con comentario.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: const Color(0xFF002F6C).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.camera_alt_rounded, color: Color(0xFF002F6C)),
              ),
              title: const Text('Tomar Foto con Cámara', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              subtitle: const Text('Abre la cámara del dispositivo', style: TextStyle(fontSize: 12)),
              onTap: () async {
                Navigator.pop(ctx);
                final xfile = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85);
                if (xfile != null && mounted) {
                  setState(() => _data[subtaskId]!['photo'] = xfile.path);
                }
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: const Color(0xFF0284C7).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.photo_library_rounded, color: Color(0xFF0284C7)),
              ),
              title: const Text('Seleccionar de Galería', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              subtitle: const Text('Adjunta una imagen guardada', style: TextStyle(fontSize: 12)),
              onTap: () async {
                Navigator.pop(ctx);
                final xfile = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
                if (xfile != null && mounted) {
                  setState(() => _data[subtaskId]!['photo'] = xfile.path);
                }
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: const Color(0xFF16A34A).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.factory_rounded, color: Color(0xFF16A34A)),
              ),
              title: const Text('Fotos Estándar de Planta (Catálogo)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              subtitle: const Text('Selecciona una toma de referencia', style: TextStyle(fontSize: 12)),
              onTap: () {
                Navigator.pop(ctx);
                _showCatalogSelector(subtaskId);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showCatalogSelector(int subtaskId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Catálogo de Fotos de Planta', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: double.maxFinite,
          child: GridView.builder(
            shrinkWrap: true,
            itemCount: _catalogPhotos.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (context, idx) {
              final photo = _catalogPhotos[idx];
              return InkWell(
                onTap: () {
                  setState(() => _data[subtaskId]!['photo'] = photo);
                  Navigator.pop(ctx);
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(photo, fit: BoxFit.cover),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  String? _validateStep(ActivitySubtaskModel s, Map<String, dynamic> d) {
    if (s.requiereComentario && ((d['comment'] as String?)?.trim().isEmpty ?? true)) {
      return 'Escribe el comentario u observación de este paso.';
    }
    if (s.requiereMedicion && d['measurement'] == null) {
      return 'Ingresa la medición (${s.unidadMedida}) requerida.';
    }
    return null;
  }

  void _completeStep(ActivitySubtaskModel s) {
    final sid = s.id!;
    final d = _data[sid]!;
    final err = _validateStep(s, d);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: const Color(0xFFDC2626), content: Text(err)),
      );
      return;
    }
    setState(() {
      d['done'] = true;
      // Avanzar automáticamente al siguiente paso pendiente si existe
      final next = _subtasks.where((x) => x.id != null && x.id != sid && _data[x.id!]?['done'] != true).firstOrNull;
      _expandedSubtaskId = next?.id;
    });
  }

  bool get _canSubmit {
    if (_subtasks.isEmpty) return true;
    for (final s in _subtasks) {
      if (s.id == null) continue;
      final d = _data[s.id!];
      if (d == null || d['done'] != true) return false;
      if (_validateStep(s, d) != null) return false;
    }
    return true;
  }

  Widget _buildPhotoThumbnail(String path) {
    if (path.startsWith('assets/')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.asset(path, width: 56, height: 56, fit: BoxFit.cover),
      );
    }
    if (kIsWeb || path.startsWith('http://') || path.startsWith('https://') || path.startsWith('blob:')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          path,
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _brokenThumb(),
        ),
      );
    }
    final file = File(path);
    if (file.existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(file, width: 56, height: 56, fit: BoxFit.cover),
      );
    }
    return _brokenThumb();
  }

  Widget _brokenThumb() {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(8)),
      child: const Icon(Icons.photo_camera_rounded, size: 22, color: Colors.grey),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: widget.instance.fija
                                ? const Color(0xFFDC2626).withValues(alpha: 0.12)
                                : const Color(0xFF0284C7).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            widget.instance.fija ? 'ACTIVIDAD FIJA' : 'FLEXIBLE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: widget.instance.fija ? const Color(0xFFDC2626) : const Color(0xFF0284C7),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${widget.instance.timeStart} - ${widget.instance.timeEnd}',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.instance.nombre,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Toca cada paso para diligenciar su evidencia y completarlo.',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(height: 20),

          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          else if (_subtasks.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'Esta actividad no requiere desglose de subtareas paso a paso.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                ),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _subtasks.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final s = _subtasks[index];
                  final sid = s.id!;
                  final d = _data[sid]!;
                  final isDone = d['done'] == true;
                  final isExpanded = _expandedSubtaskId == sid;
                  final photo = d['photo'] as String?;

                  return Container(
                    decoration: BoxDecoration(
                      color: isDone
                          ? const Color(0xFFF0FDF4)
                          : (isExpanded ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC)),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDone
                            ? const Color(0xFF86EFAC)
                            : (isExpanded ? const Color(0xFF007AFF) : Colors.grey.shade300),
                        width: isExpanded ? 1.4 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            setState(() {
                              _expandedSubtaskId = isExpanded ? null : sid;
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: isDone ? const Color(0xFF16A34A) : const Color(0xFF002F6C),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: isDone
                                      ? const Icon(Icons.check_rounded, color: Colors.white, size: 16)
                                      : Text(
                                          '${s.orden}',
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                                        ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Paso ${s.orden}: ${s.nombre}',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: isDone ? const Color(0xFF166534) : const Color(0xFF0F172A),
                                        ),
                                      ),
                                      if (s.descripcion.isNotEmpty)
                                        Text(
                                          s.descripcion,
                                          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                                        ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                  color: const Color(0xFF64748B),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (isExpanded) ...[
                          const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (s.requiereFoto) ...[
                                  Row(
                                    children: [
                                      if (photo != null && photo.isNotEmpty) ...[
                                        _buildPhotoThumbnail(photo),
                                        const SizedBox(width: 10),
                                      ],
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              photo != null ? 'Foto adjunta' : 'Evidencia fotográfica (opcional en Plan Free)',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: photo != null ? const Color(0xFF16A34A) : const Color(0xFF475569),
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            OutlinedButton.icon(
                                              onPressed: () => _showPhotoOptionsDialog(sid),
                                              icon: const Icon(Icons.add_a_photo_rounded, size: 14),
                                              label: Text(photo != null ? 'Cambiar Foto' : 'Adjuntar Foto'),
                                              style: OutlinedButton.styleFrom(
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                textStyle: const TextStyle(fontSize: 11),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if (s.requiereMedicion) ...[
                                  Row(
                                    children: [
                                      Icon(Icons.speed_rounded, size: 16, color: d['measurement'] != null ? const Color(0xFF16A34A) : Colors.grey.shade600),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Medición (${s.unidadMedida}) *',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: d['measurement'] != null ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      SizedBox(
                                        width: 100,
                                        height: 36,
                                        child: TextFormField(
                                          initialValue: d['measurement']?.toString() ?? '',
                                          keyboardType: TextInputType.number,
                                          decoration: InputDecoration(
                                            hintText: '0.00',
                                            filled: true,
                                            fillColor: Colors.white,
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                          ),
                                          onChanged: (val) => setState(() => d['measurement'] = double.tryParse(val)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                TextFormField(
                                  initialValue: d['comment'] as String? ?? '',
                                  maxLines: 2,
                                  decoration: InputDecoration(
                                    labelText: s.requiereComentario ? 'Comentario u observación *' : 'Comentario u observación (opcional)',
                                    hintText: 'Describe lo verificado o novedades encontradas...',
                                    hintStyle: TextStyle(fontSize: 11.5, color: Colors.grey.shade400),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    filled: true,
                                    fillColor: Colors.white,
                                  ),
                                  onChanged: (val) => setState(() => d['comment'] = val),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: () => _completeStep(s),
                                    icon: Icon(isDone ? Icons.check_circle_rounded : Icons.task_alt_rounded, size: 17, color: Colors.white),
                                    label: Text(
                                      isDone ? 'Paso Completado (Actualizar)' : 'Completar Paso ${s.orden}',
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Colors.white),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isDone ? const Color(0xFF16A34A) : const Color(0xFF002F6C),
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: (_canSubmit && !_submitting)
                  ? () async {
                      setState(() => _submitting = true);
                      try {
                        final completedOnly = <int, Map<String, dynamic>>{};
                        _data.forEach((k, v) {
                          if (v['done'] == true) completedOnly[k] = v;
                        });
                        await widget.onComplete(completedOnly);
                        if (context.mounted) Navigator.pop(context);
                      } finally {
                        if (mounted) setState(() => _submitting = false);
                      }
                    }
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                disabledBackgroundColor: Colors.grey.shade300,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(
                _submitting
                    ? 'Guardando Evidencias...'
                    : (_canSubmit ? 'Guardar y Reportar Pasos' : 'Completa todos los pasos para continuar'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: _canSubmit ? Colors.white : Colors.grey.shade600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
