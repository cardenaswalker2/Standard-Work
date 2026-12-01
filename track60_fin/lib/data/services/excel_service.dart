import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../database/database_helper.dart';
import '../models/app_models.dart';

class ExcelService {
  static final ExcelService instance = ExcelService._init();
  ExcelService._init();

  /// Genera un dump consolidado en formato CSV de todas las tablas empresariales
  Future<String> generateConsolidatedCsv() async {
    final dbHelper = DatabaseHelper.instance;
    final users = await dbHelper.getAllUsers();
    final plants = await dbHelper.getAllPlants();
    final activities = await dbHelper.getAllActivities();
    final auditLogs = await dbHelper.getAuditLogs();

    final StringBuffer buffer = StringBuffer('\uFEFF');

    buffer.writeln('=== PLANTAS ===');
    buffer.writeln('ID;Codigo;Nombre;Ubicacion;AdminID;Activa');
    for (final p in plants) {
      buffer.writeln('${p.id};"${p.codigo}";"${p.nombre}";"${p.ubicacion}";"${p.adminId}";${p.activa ? 1 : 0}');
    }
    buffer.writeln();

    buffer.writeln('=== USUARIOS Y ROLES ===');
    buffer.writeln('ID;Cedula;Nombre;Cargo;Area;Rol;PlantaID;Activo;PIN');
    for (final u in users) {
      buffer.writeln('${u.id};"${u.cedula}";"${u.nombre}";"${u.cargo}";"${u.area}";"${u.rol}";"${u.plantId}";${u.activo ? 1 : 0};"${u.pin}"');
    }
    buffer.writeln();

    buffer.writeln('=== ACTIVIDADES MAESTRAS ===');
    buffer.writeln('ID;PlantaID;ResponsableID;Nombre;Descripcion;Area;Categoria;HoraInicio;HoraFin;EsFija;Dias;Prioridad;ReqFoto;ReqMedicion;ReqComentario');
    for (final a in activities) {
      buffer.writeln('${a.id};"${a.plantId}";"${a.userId}";"${a.nombre}";"${a.descripcion}";"${a.area}";"${a.category}";"${a.timeStart}";"${a.timeEnd}";${a.fija ? 1 : 0};"${a.dias}";"${a.prioridad}";${a.reqFoto ? 1 : 0};${a.reqMedicion ? 1 : 0};${a.reqComentario ? 1 : 0}');
    }
    buffer.writeln();

    buffer.writeln('=== AUDITORIA Y TRAZABILIDAD ===');
    buffer.writeln('ID;UsuarioID;Accion;Entidad;EntidadID;Detalles;Timestamp');
    for (final log in auditLogs) {
      buffer.writeln('${log.id};"${log.userId}";"${log.action}";"${log.entity}";${log.entityId ?? ""};"${log.details.replaceAll('"', '""')}";"${log.timestamp}"');
    }

    return buffer.toString();
  }

  /// Exporta el archivo consolidado a disco y abre el diálogo nativo para compartir/enviar
  Future<String> exportAndShare() async {
    final csvContent = await generateConsolidatedCsv();
    final tempDir = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final file = File('${tempDir.path}/track60_export_$timestamp.csv');
    await file.writeAsString(csvContent);

    await Share.shareXFiles(
      [XFile(file.path)],
      subject: 'TRACK60 V2 - Exportación de Datos Operativos',
      text: 'Reporte consolidado de datos operativos, plantas y actividades TRACK60.',
    );

    return file.path;
  }

  /// Exporta un libro Excel nativo (.xlsx) con múltiples hojas, columnas ajustadas y diseño corporativo Darnel
  Future<void> exportFilteredReport({
    required String filterSummary,
    required List<PlantModel> plants,
    required List<ActivityInstance> instances,
    required List<ProPlanModel> plans,
    required Map<String, UserProfile> usersById,
    bool includeSummary = true,
    bool includeActivities = true,
    bool includeSubtasks = true,
    bool includePlans = true,
    bool includeRanking = true,
  }) async {
    final sheets = <({String name, List<_ExcelRow> rows})>[];
    final nowStr = DateTime.now().toString().substring(0, 16);

    if (includeSummary) {
      final total = instances.length;
      final done = instances.where((i) => i.done).length;
      final pct = total > 0 ? ((done / total) * 100).toStringAsFixed(1) : '0.0';
      sheets.add((
        name: 'Resumen',
        rows: [
          _ExcelRow(['GRUPO DARNEL - REPORTE EJECUTIVO TRACK60'], style: _CellStyle.title),
          _ExcelRow(['Filtros aplicados', filterSummary], style: _CellStyle.meta),
          _ExcelRow(['Fecha de generación', nowStr], style: _CellStyle.meta),
          _ExcelRow([]),
          _ExcelRow(
            ['Total Actividades', 'Completadas', 'Pendientes', 'Cumplimiento %', 'Planes de Acción'],
            style: _CellStyle.header,
          ),
          _ExcelRow(['$total', '$done', '${total - done}', '$pct%', '${plans.length}'], style: _CellStyle.data),
        ],
      ));
    }

    if (includeRanking && plants.isNotEmpty) {
      final rows = <_ExcelRow>[
        _ExcelRow(['RANKING DE CUMPLIMIENTO POR PLANTA'], style: _CellStyle.title),
        _ExcelRow(['Planta', 'Código', 'Total Tareas', 'Completadas', 'Pendientes', 'Cumplimiento %'], style: _CellStyle.header),
      ];
      for (int idx = 0; idx < plants.length; idx++) {
        final p = plants[idx];
        final pInst = instances.where((i) => i.plantId == p.id).toList();
        final pDone = pInst.where((i) => i.done).length;
        final pPct = pInst.isNotEmpty ? ((pDone / pInst.length) * 100).toStringAsFixed(1) : '0.0';
        rows.add(_ExcelRow(
          [p.nombre, p.codigo, '${pInst.length}', '$pDone', '${pInst.length - pDone}', '$pPct%'],
          style: idx.isOdd ? _CellStyle.alt : _CellStyle.data,
        ));
      }
      sheets.add((name: 'Ranking', rows: rows));
    }

    if (includeActivities) {
      const days = {1: 'Lun', 2: 'Mar', 3: 'Mié', 4: 'Jue', 5: 'Vie', 6: 'Sáb'};
      final headers = [
        'Actividad',
        'Planta',
        'Área',
        'Categoría',
        'Responsable',
        'Día',
        'Horario',
        'Prioridad',
        'Estado',
        if (includeSubtasks) 'Subtareas',
        'Plan Obligatorio',
      ];
      final rows = <_ExcelRow>[
        _ExcelRow(['DETALLE DE ACTIVIDADES OPERATIVAS'], style: _CellStyle.title),
        _ExcelRow(headers, style: _CellStyle.header),
      ];
      for (int idx = 0; idx < instances.length; idx++) {
        final i = instances[idx];
        final resp = usersById[i.userId]?.nombre ?? i.userId;
        final status = i.done ? 'Completada' : i.state;
        rows.add(_ExcelRow(
          [
            i.nombre,
            i.plantId,
            i.area,
            i.category,
            resp,
            '${days[i.day] ?? i.day}',
            '${i.timeStart}-${i.timeEnd}',
            i.prioridad,
            status,
            if (includeSubtasks) '${i.subtasksReported}/${i.subtasksTotal}',
            i.planAccionObligatorio ? 'Sí' : 'No',
          ],
          style: i.done ? _CellStyle.ok : (idx.isOdd ? _CellStyle.alt : _CellStyle.data),
        ));
      }
      sheets.add((name: 'Actividades', rows: rows));
    }

    if (includePlans) {
      final rows = <_ExcelRow>[
        _ExcelRow(['PLANES DE ACCIÓN Y COMPROMISOS'], style: _CellStyle.title),
        _ExcelRow(['Descripción del Plan', 'Planta', 'Responsable', 'Fecha Planeada', 'Estado', 'Avance %', 'Comentarios de Cierre'],
            style: _CellStyle.header),
      ];
      for (int idx = 0; idx < plans.length; idx++) {
        final pl = plans[idx];
        final desc = pl.plan.trim().isNotEmpty ? pl.plan.trim() : (pl.activityNombre ?? 'Plan de Acción');
        final pctStr = '${(pl.porcentajeAvance * 100).toStringAsFixed(0)}%';
        rows.add(_ExcelRow(
          [desc, pl.plantId, pl.responsable, pl.fechaCompromiso, pl.estado, pctStr, pl.comentarios ?? ''],
          style: pl.estado == 'Cumplido' ? _CellStyle.ok : (idx.isOdd ? _CellStyle.alt : _CellStyle.data),
        ));
      }
      sheets.add((name: 'Planes de Accion', rows: rows));
    }

    if (sheets.isEmpty) {
      sheets.add((name: 'Reporte', rows: [_ExcelRow(['Sin secciones seleccionadas'], style: _CellStyle.data)]));
    }

    final bytes = _buildXlsxBytes(sheets);
    final ts = DateTime.now().millisecondsSinceEpoch;
    await Share.shareXFiles(
      [
        XFile.fromData(
          bytes,
          name: 'TRACK60_Reporte_$ts.xlsx',
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
      ],
      subject: 'TRACK60 · Reporte Ejecutivo Excel',
      text: 'Reporte operativo generado desde TRACK60.',
    );
  }

  Uint8List _buildXlsxBytes(List<({String name, List<_ExcelRow> rows})> sheets) {
    final archive = Archive();

    void addXml(String path, String xml) {
      final data = utf8.encode(xml);
      archive.addFile(ArchiveFile(path, data.length, data));
    }

    final sheetOverrides = StringBuffer();
    final workbookSheets = StringBuffer();
    final workbookRels = StringBuffer();

    for (int i = 0; i < sheets.length; i++) {
      final idx = i + 1;
      final safeName = _xmlEsc(sheets[i].name.length > 31 ? sheets[i].name.substring(0, 31) : sheets[i].name);
      sheetOverrides.writeln(
          '<Override PartName="/xl/worksheets/sheet$idx.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>');
      workbookSheets.writeln('<sheet name="$safeName" sheetId="$idx" r:id="rId$idx"/>');
      workbookRels.writeln(
          '<Relationship Id="rId$idx" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$idx.xml"/>');
      addXml('xl/worksheets/sheet$idx.xml', _buildSheetXml(sheets[i].rows));
    }

    addXml(
      '[Content_Types].xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '$sheetOverrides'
      '</Types>',
    );

    addXml(
      '_rels/.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>',
    );

    addXml(
      'xl/workbook.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets>$workbookSheets</sheets>'
      '</workbook>',
    );

    addXml(
      'xl/_rels/workbook.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '$workbookRels'
      '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>',
    );

    addXml('xl/styles.xml', _stylesXml);

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  String _buildSheetXml(List<_ExcelRow> rows) {
    final maxCols = rows.fold<int>(1, (m, r) => r.cells.length > m ? r.cells.length : m);
    final colWidths = List<int>.filled(maxCols, 14);
    for (final r in rows) {
      for (int c = 0; c < r.cells.length; c++) {
        final len = r.cells[c].length + 4;
        if (len > colWidths[c]) colWidths[c] = len.clamp(14, 46);
      }
    }

    final colsXml = StringBuffer('<cols>');
    for (int c = 0; c < maxCols; c++) {
      colsXml.write('<col min="${c + 1}" max="${c + 1}" width="${colWidths[c]}" customWidth="1"/>');
    }
    colsXml.write('</cols>');

    final sheetData = StringBuffer('<sheetData>');
    for (int rIdx = 0; rIdx < rows.length; rIdx++) {
      final rNum = rIdx + 1;
      final row = rows[rIdx];
      if (row.cells.isEmpty) {
        sheetData.write('<row r="$rNum"/>');
        continue;
      }
      final ht = row.style == _CellStyle.title ? '24' : (row.style == _CellStyle.header ? '22' : '19');
      sheetData.write('<row r="$rNum" ht="$ht" customHeight="1">');
      for (int cIdx = 0; cIdx < row.cells.length; cIdx++) {
        final ref = '${_colLetter(cIdx)}$rNum';
        final sId = row.style.styleId;
        sheetData.write('<c r="$ref" t="inlineStr" s="$sId"><is><t>${_xmlEsc(row.cells[cIdx])}</t></is></c>');
      }
      sheetData.write('</row>');
    }
    sheetData.write('</sheetData>');

    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '$colsXml$sheetData'
        '</worksheet>';
  }

  String _colLetter(int index) {
    var n = index;
    var s = '';
    while (n >= 0) {
      s = String.fromCharCode(65 + (n % 26)) + s;
      n = (n ~/ 26) - 1;
    }
    return s;
  }

  String _xmlEsc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  // 0=data, 1=title, 2=header(navy/white), 3=meta, 4=alt(zebra), 5=ok(green)
  static const String _stylesXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<fonts count="4">'
      '<font><sz val="10"/><name val="Calibri"/><color rgb="FF0F172A"/></font>'
      '<font><b/><sz val="13"/><name val="Calibri"/><color rgb="FF002F6C"/></font>'
      '<font><b/><sz val="10"/><name val="Calibri"/><color rgb="FFFFFFFF"/></font>'
      '<font><b/><sz val="10"/><name val="Calibri"/><color rgb="FF166534"/></font>'
      '</fonts>'
      '<fills count="6">'
      '<fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FF002F6C"/></patternFill></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FFF1F5F9"/></patternFill></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FFF8FAFC"/></patternFill></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FFDCFCE7"/></patternFill></fill>'
      '</fills>'
      '<borders count="2">'
      '<border/>'
      '<border><left style="thin"><color rgb="FFE2E8F0"/></left><right style="thin"><color rgb="FFE2E8F0"/></right>'
      '<top style="thin"><color rgb="FFE2E8F0"/></top><bottom style="thin"><color rgb="FFE2E8F0"/></bottom></border>'
      '</borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="6">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" applyBorder="1"><alignment vertical="center"/></xf>'
      '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" applyFont="1"><alignment vertical="center"/></xf>'
      '<xf numFmtId="0" fontId="2" fillId="2" borderId="1" applyFont="1" applyFill="1" applyBorder="1"><alignment vertical="center"/></xf>'
      '<xf numFmtId="0" fontId="0" fillId="3" borderId="1" applyFill="1" applyBorder="1"><alignment vertical="center"/></xf>'
      '<xf numFmtId="0" fontId="0" fillId="4" borderId="1" applyFill="1" applyBorder="1"><alignment vertical="center"/></xf>'
      '<xf numFmtId="0" fontId="3" fillId="5" borderId="1" applyFont="1" applyFill="1" applyBorder="1"><alignment vertical="center"/></xf>'
      '</cellXfs>'
      '</styleSheet>';
}

enum _CellStyle {
  data(0),
  title(1),
  header(2),
  meta(3),
  alt(4),
  ok(5);

  final int styleId;
  const _CellStyle(this.styleId);
}

class _ExcelRow {
  final List<String> cells;
  final _CellStyle style;
  _ExcelRow(this.cells, {this.style = _CellStyle.data});
}
