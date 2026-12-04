import '../database/database_helper.dart';
import '../models/app_models.dart';
import 'proplanes_excel_web.dart' if (dart.library.io) 'proplanes_excel_io.dart';

class ProPlanesExcelService {
  ProPlanesExcelService._();
  static final ProPlanesExcelService instance = ProPlanesExcelService._();

  /// Exporta los ProPlanes a un archivo CSV compatible con Excel (Web y Móvil/APK)
  Future<void> exportAndShareProPlanes({
    String? plantId,
    List<ProPlanModel>? plansOverride,
  }) async {
    final plans = plansOverride ?? await DatabaseHelper.instance.getProPlans(plantId: plantId);

    final sb = StringBuffer();
    sb.writeln('ID;Plan/Compromiso;Responsable;Area;Origen;Avance;FechaCompromiso;Estado;Comentarios;Planta');

    for (final p in plans) {
      final planEscaped = p.plan.replaceAll(';', ',').replaceAll('\n', ' ').trim();
      final respEscaped = p.responsable.replaceAll(';', ',').trim();
      final areaEscaped = p.area.replaceAll(';', ',').trim();
      final origenEscaped = (p.activityNombre ?? 'Plan de Planta').replaceAll(';', ',').trim();
      final avancePct = '${(p.porcentajeAvance * 100).clamp(0, 100).toInt()}%';
      final comEscaped = (p.comentarios ?? '').replaceAll(';', ',').replaceAll('\n', ' ').trim();

      sb.writeln(
        '${p.id ?? 0};$planEscaped;$respEscaped;$areaEscaped;$origenEscaped;$avancePct;${p.fechaCompromiso};${p.estado};$comEscaped;${p.plantId}',
      );
    }

    await exportProPlanesPlatform(sb.toString(), 'proplanes_export.csv');
  }
}
