import 'package:flutter/foundation.dart';
import 'safe_prefs.dart';
import '../models/app_models.dart';
import '../database/database_helper.dart';
import 'api_client.dart';

class StandardWorkProvider with ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final ApiClient _api = ApiClient.instance;

  bool _cloudAuthenticated = false;
  bool get isCloudAuthenticated => _cloudAuthenticated;

  Future<bool> _loginViaCloudApi(String identifier, {String? pin}) async {
    try {
      final data = await _api.post('/auth/login', {
        'identifier': identifier.trim(),
        if (pin != null && pin.isNotEmpty) 'pin': pin.trim(),
      }, auth: false);

      if (data is Map<String, dynamic> && data['accessToken'] != null) {
        await _api.saveTokens(
          data['accessToken'].toString(),
          data['refreshToken']?.toString() ?? '',
        );
        final uMap = data['user'] as Map<String, dynamic>;
        _currentUser = UserProfile(
          id: uMap['id']?.toString() ?? '',
          cedula: uMap['cedula']?.toString() ?? '',
          nombre: uMap['nombre']?.toString() ?? '',
          cargo: uMap['cargo']?.toString() ?? '',
          area: uMap['area']?.toString() ?? '',
          iniciales: uMap['iniciales']?.toString() ?? 'U',
          email: uMap['email']?.toString() ?? '',
          activo: uMap['activo'] == true,
          rol: uMap['rol']?.toString() ?? 'operador',
          plantId: uMap['plantId']?.toString() ?? 'PL-EXTRUSA',
        );
        _cloudAuthenticated = true;
        return true;
      }
    } catch (e) {
      debugPrint('Cloud login fallback a local: $e');
    }
    return false;
  }

  // Sesión y Usuario Actual
  UserProfile? _currentUser;
  void setCurrentUserForTesting(UserProfile? user) => _currentUser = user;
  PlantModel? _currentPlant;
  int _selectedDay = 1; // 1 = Lunes, 5 = Viernes
  late String _currentWeekKey = computeIsoWeekKey(DateTime.now());
  bool _isRollingOverWeek = false;

  /// Calcula la semana ISO laboral (Lun-Sáb). Desde el domingo (weekday 7) ya prepara la semana entrante.
  static String computeIsoWeekKey(DateTime date) {
    final target = date.weekday == DateTime.sunday ? date.add(const Duration(days: 1)) : date;
    final thursday = target.add(Duration(days: 4 - target.weekday));
    final firstJan = DateTime(thursday.year, 1, 1);
    final daysDiff = thursday.difference(firstJan).inDays;
    final weekNum = (daysDiff ~/ 7) + 1;
    return '${thursday.year}-W${weekNum.toString().padLeft(2, '0')}';
  }

  String get activeWeekKey => computeIsoWeekKey(DateTime.now());
  String get previousWeekKey => computeIsoWeekKey(DateTime.now().subtract(const Duration(days: 7)));
  bool get isViewingCurrentWeek => _currentWeekKey == activeWeekKey;

  List<Map<String, String>> get availableWeekOptions {
    final curr = activeWeekKey;
    final prev = previousWeekKey;
    return [
      {'key': curr, 'label': 'Semana actual ($curr)'},
      if (prev != curr) {'key': prev, 'label': 'Semana anterior ($prev)'},
      if (curr != 'W1' && prev != 'W1') {'key': 'W1', 'label': 'Historial inicial (W1)'},
    ];
  }

  // Colecciones de datos
  List<UserProfile> _allUsers = [];
  List<PlantModel> _allPlants = [];
  List<ActivityInstance> _instances = [];
  List<ActivityModel> _activities = [];
  List<NotificationModel> _notifications = [];
  final List<SubtaskExecutionModel> _subtaskExecutions = [];
  List<AuditLogModel> _auditLogs = [];
  List<ProPlanModel> _proPlans = [];
  List<PlantPhotoStandardModel> _photoStandards = [];
  List<ExtraTaskRequestModel> _extraTaskRequests = [];
  List<MeetingRecordModel> _meetingRecords = [];
  List<ActivityTemplateModel> _templates = [];
  List<AnnouncementModel> _dailyAnnouncements = [];

  List<AnnouncementModel> get dailyAnnouncements => _dailyAnnouncements;

  List<AnnouncementModel> dailyAnnouncementsForDay(int day, {String? plantIdFilter}) {
    final userPlant = plantIdFilter ?? _currentUser?.plantId ?? '';
    return _dailyAnnouncements.where((a) {
      if (plantIdFilter == null &&
          _currentUser != null &&
          !_currentUser!.isSuperAdmin &&
          !_currentUser!.isUltraAdmin) {
        if (a.plantId != 'ALL' && a.plantId != userPlant) return false;
      } else if (plantIdFilter != null && plantIdFilter != 'ALL') {
        if (a.plantId != 'ALL' && a.plantId != plantIdFilter) return false;
      }
      return a.appliesToDay(day);
    }).toList();
  }

  bool _isLoading = false;

  // Getters
  UserProfile? get currentUser => _currentUser;
  PlantModel? get currentPlant => _currentPlant;
  int get selectedDay => _selectedDay;
  String get currentWeekKey => _currentWeekKey;
  bool get isLoading => _isLoading;

  List<UserProfile> get allUsers => _allUsers;
  List<PlantModel> get allPlants => _allPlants;
  List<ActivityInstance> get instances => _instances;
  List<ActivityModel> get activities => _activities;
  List<NotificationModel> get notifications => _notifications;
  List<SubtaskExecutionModel> get subtaskExecutions => _subtaskExecutions;
  List<AuditLogModel> get auditLogs => _auditLogs;
  List<ProPlanModel> get proPlans => _proPlans;
  List<PlantPhotoStandardModel> get photoStandards => _photoStandards;
  List<ExtraTaskRequestModel> get extraTaskRequests => _extraTaskRequests;
  List<MeetingRecordModel> get meetingRecords => _meetingRecords;
  List<ActivityTemplateModel> get templates => _templates;

  // Alertas y Comunicados Corporativos
  bool _emergencyAlertActive = false;
  String _emergencyAlertMessage = '';
  String? _observingPlantId;

  final List<Map<String, dynamic>> _announcements = [];

  final List<Map<String, dynamic>> _gembaLogs = [];
  final List<Map<String, dynamic>> _machineDowntimes = [];

  List<String> _corporateAreas = [];
  List<String> _corporateCategories = [];

  final Map<int, String> _remoteActivityIds = {};
  final Map<int, String> _remoteInstanceIds = {};
  final Map<int, String> _remoteTemplateIds = {};
  final Map<int, String> _remotePlanIds = {};
  final Map<int, String> _remoteSubtaskIds = {};
  final Map<int, String> _remoteSubtaskExecutionIds = {};
  final Map<int, List<ActivitySubtaskModel>> _cloudSubtasksByActivity = {};
  bool _cloudInstancesSyncOk = true;

  int _stableIntId(String remoteId) {
    final parsed = int.tryParse(remoteId);
    if (parsed != null && parsed > 0) return parsed;
    int hash = 2166136261;
    for (final unit in remoteId.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7FFFFFFF;
    }
    return hash == 0 ? 1 : hash;
  }

  Future<bool> _hasCloudToken() async {
    final token = await ApiClient.instance.getAccessToken();
    return token != null && token.isNotEmpty;
  }

  Future<void> _syncCatalogsToCloud() async {
    try {
      if (await _hasCloudToken()) {
        await ApiClient.instance.put('/config/catalogs', {
          'areas': _corporateAreas,
          'categories': _corporateCategories,
        });
      }
    } catch (e) {
      debugPrint('Error sincronizando catalogos cloud: $e');
    }
  }

  Map<String, dynamic> _activityToCloudMap(ActivityModel a) => {
        'plantId': a.plantId,
        'userId': a.userId,
        'nombre': a.nombre,
        'descripcion': a.descripcion,
        'area': a.area,
        'category': a.category,
        'timeStart': a.timeStart,
        'timeEnd': a.timeEnd,
        'fija': a.fija,
        'dias': a.dias,
        'prioridad': a.prioridad,
        'reqFoto': a.reqFoto,
        'reqMedicion': a.reqMedicion,
        'reqComentario': a.reqComentario,
        'esGlobal': a.esGlobal,
        'tipoActividad': a.tipoActividad,
        'requierePlanAccion': a.requierePlanAccion,
        'planAccionObligatorio': a.planAccionObligatorio,
        'instrucciones': a.instrucciones,
        'criteriosCumplimiento': a.criteriosCumplimiento,
        'frecuencia': a.frecuencia,
        'semanaMes': a.semanaMes,
        'anchorWeekKey': a.anchorWeekKey,
      };

  Map<String, dynamic> _instanceToCloudMap(ActivityInstance i, {String? remoteActivityId}) => {
        'activityId': remoteActivityId ?? _remoteActivityIds[i.activityId] ?? '${i.activityId}',
        'userId': i.userId,
        'plantId': i.plantId,
        'weekKey': i.weekKey,
        'nombre': i.nombre,
        'descripcion': i.descripcion,
        'area': i.area,
        'category': i.category,
        'timeStart': i.timeStart,
        'timeEnd': i.timeEnd,
        'prioridad': i.prioridad,
        'day': i.day,
        'orig': i.orig,
        'fija': i.fija,
        'done': i.done,
        'state': i.state,
        'observaciones': i.observaciones,
        'motivoNoRealizada': i.motivoNoRealizada,
        'subtasksTotal': i.subtasksTotal,
        'subtasksReported': i.subtasksReported,
        'subtasksApproved': i.subtasksApproved,
        'tipoActividad': i.tipoActividad,
        'requierePlanAccion': i.requierePlanAccion,
        'planAccionObligatorio': i.planAccionObligatorio,
        'instrucciones': i.instrucciones,
        'criteriosCumplimiento': i.criteriosCumplimiento,
        'reqFoto': i.reqFoto,
        'reqMedicion': i.reqMedicion,
        'reqComentario': i.reqComentario,
      };

  Map<String, dynamic> _subtaskToCloudMap(ActivitySubtaskModel s, String remoteActivityId) => {
        'activityId': remoteActivityId,
        'orden': s.orden,
        'nombre': s.nombre,
        'descripcion': s.descripcion,
        'instruccion': s.instruccion,
        'esObligatoria': s.esObligatoria,
        'requiereFoto': s.requiereFoto,
        'requiereComentario': s.requiereComentario,
        'requiereMedicion': s.requiereMedicion,
        'unidadMedida': s.unidadMedida,
        'valorMinimo': s.valorMinimo,
        'valorMaximo': s.valorMaximo,
      };

  Map<String, dynamic> _templateToCloudMap(ActivityTemplateModel t) => {
        'nombre': t.nombre,
        'descripcion': t.descripcion,
        'area': t.area,
        'category': t.category,
        'prioridad': t.prioridad,
        'fija': t.fija,
        'reqFoto': t.reqFoto,
        'reqMedicion': t.reqMedicion,
        'reqComentario': t.reqComentario,
        'tipoActividad': t.tipoActividad,
        'requierePlanAccion': t.requierePlanAccion,
        'planAccionObligatorio': t.planAccionObligatorio,
        'instrucciones': t.instrucciones,
        'criteriosCumplimiento': t.criteriosCumplimiento,
        'subtareasJson': t.subtareasJson,
      };

  List<String> get corporateAreas => List.unmodifiable(_corporateAreas);
  List<String> get corporateCategories => List.unmodifiable(_corporateCategories);

  Future<void> addCorporateArea(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    if (!_corporateAreas.any((a) => a.toLowerCase() == clean.toLowerCase())) {
      _corporateAreas.add(clean);
      final prefs = SafePrefs.instance;
      await prefs.setStringList('track60_corporate_areas', _corporateAreas);
      await _syncCatalogsToCloud();
      notifyListeners();
    }
  }

  Future<void> removeCorporateArea(String name) async {
    _corporateAreas.remove(name);
    final prefs = SafePrefs.instance;
    await prefs.setStringList('track60_corporate_areas', _corporateAreas);
    await _syncCatalogsToCloud();
    notifyListeners();
  }

  Future<void> addCorporateCategory(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    if (!_corporateCategories.any((c) => c.toLowerCase() == clean.toLowerCase())) {
      _corporateCategories.add(clean);
      final prefs = SafePrefs.instance;
      await prefs.setStringList('track60_corporate_categories', _corporateCategories);
      await _syncCatalogsToCloud();
      notifyListeners();
    }
  }

  Future<void> removeCorporateCategory(String name) async {
    _corporateCategories.remove(name);
    final prefs = SafePrefs.instance;
    await prefs.setStringList('track60_corporate_categories', _corporateCategories);
    await _syncCatalogsToCloud();
    notifyListeners();
  }

  bool get emergencyAlertActive => _emergencyAlertActive;
  String get emergencyAlertMessage => _emergencyAlertMessage;
  String? get observingPlantId => _observingPlantId;
  List<Map<String, dynamic>> get announcements => _announcements;
  List<Map<String, dynamic>> get gembaLogs => _gembaLogs;
  List<Map<String, dynamic>> get machineDowntimes => _machineDowntimes;

  int get unreadNotificationsCount =>
      _notifications.where((n) => !n.isRead).length;

  void toggleEmergencyAlert(bool active, String message) {
    _emergencyAlertActive = active;
    _emergencyAlertMessage = message;
    notifyListeners();
  }

  void setObservingPlant(String? plantId) {
    _observingPlantId = plantId;
    notifyListeners();
  }

  void postAnnouncement({required String title, required String body, required String author}) {
    _announcements.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'title': title,
      'body': body,
      'author': author,
      'date': DateTime.now().toIso8601String().substring(0, 10),
      'type': 'DIRECTIVA',
    });
    notifyListeners();
  }

  /// Relevo Operativo por Incapacidad o Ausencia (Transfiere jornada diaria)
  Future<void> transferOperatorDayTasks({
    required String fromUserId,
    required String toUserId,
    required int day,
  }) async {
    await _db.reassignUserInstances(
      fromUserId: fromUserId,
      toUserId: toUserId,
      day: day,
      weekKey: _currentWeekKey,
    );

    await _db.insertNotification(NotificationModel(
      userId: toUserId,
      title: 'Relevo Operativo Asignado',
      body: 'Se te ha transferido la jornada del día por ausencia del colaborador $fromUserId.',
      type: 'plant_assignment',
      timestamp: DateTime.now(),
      isRead: false,
    ));

    await _db.logAudit(AuditLogModel(
      userId: _currentUser?.id ?? 'ADMIN',
      action: 'RELEVO_OPERATIVO',
      entity: 'INSTANCE',
      details: 'Jornada día $day transferida de $fromUserId a $toUserId',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  /// Parada de Máquina / Mantenimiento no programado
  Future<void> reportMachineDowntime({
    required String lineName,
    required String reason,
    required String plantId,
  }) async {
    _machineDowntimes.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'lineName': lineName,
      'reason': reason,
      'plantId': plantId,
      'timestamp': DateTime.now(),
      'status': 'Activa',
    });

    await _db.logAudit(AuditLogModel(
      userId: _currentUser?.id ?? 'ADMIN',
      action: 'PARADA_MAQUINA',
      entity: 'LINE',
      details: 'Parada en $lineName ($plantId): $reason',
      timestamp: DateTime.now(),
    ));

    notifyListeners();
  }

  /// Ronda 5S / Gemba Walk (persistente en MongoDB + auditoría local)
  Future<void> submitGemba5SWalk({
    required String plantId,
    required int score,
    required String notes,
    String area = 'Piso de Producción',
    int seiri = 5,
    int seiton = 5,
    int seiso = 5,
    int seiketsu = 5,
    int shitsuke = 5,
    String? hallazgos,
  }) async {
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    final cleanHallazgos = (hallazgos ?? notes).trim();
    Map<String, dynamic> entry = {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'supervisor': _currentUser?.nombre ?? 'Supervisor',
      'supervisorId': _currentUser?.id ?? '',
      'plantId': plantId,
      'area': area.trim().isEmpty ? 'Piso de Producción' : area.trim(),
      'score': score,
      'seiri': seiri,
      'seiton': seiton,
      'seiso': seiso,
      'seiketsu': seiketsu,
      'shitsuke': shitsuke,
      'hallazgos': cleanHallazgos,
      'notes': notes,
      'fecha': todayStr,
      'timestamp': DateTime.now(),
    };

    try {
      final res = await ApiClient.instance.post('/gemba-audits', {
        'plantId': plantId,
        'area': entry['area'],
        'score': score,
        'seiri': seiri,
        'seiton': seiton,
        'seiso': seiso,
        'seiketsu': seiketsu,
        'shitsuke': shitsuke,
        'hallazgos': cleanHallazgos,
        'fecha': todayStr,
      });
      if (res is Map) {
        final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : Map<String, dynamic>.from(res);
        entry = {
          'id': data['id']?.toString() ?? entry['id'],
          'supervisor': data['supervisorNombre']?.toString() ?? entry['supervisor'],
          'supervisorId': data['supervisorId']?.toString() ?? entry['supervisorId'],
          'plantId': data['plantId']?.toString() ?? plantId,
          'area': data['area']?.toString() ?? entry['area'],
          'score': (data['score'] as num?)?.toInt() ?? score,
          'seiri': (data['seiri'] as num?)?.toInt() ?? seiri,
          'seiton': (data['seiton'] as num?)?.toInt() ?? seiton,
          'seiso': (data['seiso'] as num?)?.toInt() ?? seiso,
          'seiketsu': (data['seiketsu'] as num?)?.toInt() ?? seiketsu,
          'shitsuke': (data['shitsuke'] as num?)?.toInt() ?? shitsuke,
          'hallazgos': data['hallazgos']?.toString() ?? cleanHallazgos,
          'notes': '${data['area'] ?? entry['area']}: ${data['hallazgos'] ?? cleanHallazgos}',
          'fecha': data['fecha']?.toString() ?? todayStr,
          'timestamp': data['createdAt'] != null
              ? DateTime.tryParse(data['createdAt'].toString())?.toLocal() ?? DateTime.now()
              : DateTime.now(),
        };
      }
    } catch (_) {
      // Mantiene registro local en memoria si no hay conexión
    }

    _gembaLogs.insert(0, entry);

    await _db.logAudit(AuditLogModel(
      userId: _currentUser?.id ?? 'SUPERVISOR',
      action: 'RONDA_5S_GEMBA',
      entity: 'AUDIT',
      details: 'Ronda 5S en $plantId (${entry['area']}) con calificación $score/100: $cleanHallazgos',
      timestamp: DateTime.now(),
    ));

    notifyListeners();
  }

  /// Retorna las instancias del día seleccionado para el usuario logueado
  List<ActivityInstance> get tasksForSelectedDay {
    if (_currentUser == null) return [];
    return _instances.where((i) => i.day == _selectedDay).toList();
  }

  /// Retorna las actividades filtradas por la planta del administrador
  List<UserProfile> get usersForCurrentPlant {
    if (_currentUser == null) return [];
    if (_currentUser!.isSuperAdmin) return _allUsers;
    return _allUsers.where((u) => u.plantId == _currentUser!.plantId).toList();
  }

  void setSelectedDay(int day) {
    if (_selectedDay != day) {
      _selectedDay = day;
      notifyListeners();
    }
  }

  void setWeekKey(String weekKey) {
    if (_currentWeekKey != weekKey) {
      _currentWeekKey = weekKey;
      refreshData();
    }
  }

  /// Evalúa si una actividad debe generarse en [weekKey] según su frecuencia ('diaria', 'semanal', 'quincenal', 'mensual', 'unica').
  static bool shouldGenerateForWeek(ActivityModel act, String weekKey) {
    final freq = act.frecuencia.trim().toLowerCase();
    if (freq == 'diaria' || freq == 'semanal' || freq.isEmpty) return true;
    if (freq == 'unica') {
      return act.anchorWeekKey.isEmpty || act.anchorWeekKey == weekKey;
    }

    int? parseWeekOrd(String wk) {
      final m = RegExp(r'^(\d{4})-W(\d{2})$').firstMatch(wk.trim());
      if (m == null) return null;
      final year = int.parse(m.group(1)!);
      final week = int.parse(m.group(2)!);
      return year * 53 + week;
    }

    if (freq == 'quincenal') {
      final currOrd = parseWeekOrd(weekKey);
      final anchorOrd = parseWeekOrd(act.anchorWeekKey);
      if (currOrd == null || anchorOrd == null) return true;
      return ((currOrd - anchorOrd).abs() % 2) == 0;
    }

    if (freq == 'mensual') {
      final m = RegExp(r'^(\d{4})-W(\d{2})$').firstMatch(weekKey.trim());
      if (m == null) return true;
      final year = int.parse(m.group(1)!);
      final week = int.parse(m.group(2)!);
      final jan4 = DateTime(year, 1, 4);
      final mondayWeek1 = jan4.subtract(Duration(days: jan4.weekday - 1));
      final mondayTarget = mondayWeek1.add(Duration(days: (week - 1) * 7));
      final weekOfMonth = ((mondayTarget.day - 1) ~/ 7 + 1).clamp(1, 4);
      return weekOfMonth == act.semanaMes.clamp(1, 4);
    }

    return true;
  }

  Future<void> _ensureCurrentWeekInstances({
    required bool hasToken,
    required String targetPlantForInst,
  }) async {
    if (!isViewingCurrentWeek || _isRollingOverWeek || _currentUser == null || _activities.isEmpty) {
      return;
    }
    _isRollingOverWeek = true;
    try {
      final existingActIds = _instances.map((i) => i.activityId).toSet();
      final missingActs = _activities.where((a) {
        if (a.id == null) return false;
        if (existingActIds.contains(a.id)) return false;
        if (!shouldGenerateForWeek(a, _currentWeekKey)) return false;
        if (_currentUser!.isOperator) {
          final samePlant = a.plantId == 'ALL' || a.plantId == _currentUser!.plantId;
          if (!samePlant) return false;
          return a.userId == _currentUser!.id || a.userId == 'ALL' || a.userId == 'UNASSIGNED';
        }
        if (_currentUser!.isSuperAdmin) return true;
        return a.plantId == 'ALL' || a.plantId == _currentUser!.plantId;
      }).toList();

      if (missingActs.isEmpty) return;

      // Buscar asignaciones previas (semana anterior o W1) para heredar el responsable real de cada actividad
      final Map<int, Set<String>> prevAssignByAct = {};
      final Map<int, int> prevSubCountByAct = {};

      if (hasToken && _cloudInstancesSyncOk) {
        dynamic prevCloud = await _safeCloudGet('/activities/instances?plantId=$targetPlantForInst&weekKey=$previousWeekKey');
        if (prevCloud is! List || prevCloud.isEmpty) {
          prevCloud = await _safeCloudGet('/activities/instances?plantId=$targetPlantForInst&weekKey=W1');
        }
        if (prevCloud is List) {
          for (final raw in prevCloud.whereType<Map>()) {
            final m = Map<String, dynamic>.from(raw);
            final rActId = m['activityId']?.toString() ?? '';
            final localActId = _remoteActivityIds.entries
                .where((e) => e.value == rActId)
                .map((e) => e.key)
                .firstOrNull;
            if (localActId == null) continue;
            final uid = m['userId']?.toString() ?? '';
            if (uid.isNotEmpty && uid != 'ALL' && uid != 'UNASSIGNED') {
              prevAssignByAct.putIfAbsent(localActId, () => <String>{}).add(uid);
            }
            final st = (m['subtasksTotal'] as num?)?.toInt() ?? 0;
            if (st > 0) prevSubCountByAct[localActId] = st;
          }
        }
      } else {
        final localPrev = await _db.getInstancesForPlant(
          _currentUser!.isSuperAdmin ? 'ALL' : _currentUser!.plantId,
          'W1',
        );
        for (final i in localPrev) {
          if (i.userId.isNotEmpty && i.userId != 'ALL' && i.userId != 'UNASSIGNED') {
            prevAssignByAct.putIfAbsent(i.activityId, () => <String>{}).add(i.userId);
          }
          if (i.subtasksTotal > 0) prevSubCountByAct[i.activityId] = i.subtasksTotal;
        }
      }

      final createdInstances = <ActivityInstance>[];
      for (final act in missingActs) {
        final actId = act.id!;
        final dayList = act.dias
            .split(',')
            .map((e) => int.tryParse(e.trim()))
            .whereType<int>()
            .where((d) => d >= 1 && d <= 6)
            .toList();
        if (dayList.isEmpty) dayList.addAll([1, 2, 3, 4, 5]);

        Set<String> targetUsers = {};
        if (act.userId.isNotEmpty && act.userId != 'ALL' && act.userId != 'UNASSIGNED') {
          targetUsers.add(act.userId);
        } else if (prevAssignByAct[actId]?.isNotEmpty == true) {
          targetUsers.addAll(prevAssignByAct[actId]!);
        } else if (!_currentUser!.isOperator) {
          targetUsers.add('UNASSIGNED');
        }

        if (_currentUser!.isOperator) {
          if (!targetUsers.contains(_currentUser!.id)) continue;
          targetUsers = {_currentUser!.id};
        }

        final subCount = prevSubCountByAct[actId] ?? (await getSubtasksForActivity(actId)).length;
        final targetPlant = (act.plantId == 'ALL' && !_currentUser!.isSuperAdmin)
            ? _currentUser!.plantId
            : act.plantId;

        for (final uid in targetUsers) {
          for (final d in dayList) {
            final inst = ActivityInstance(
              activityId: actId,
              userId: uid,
              plantId: targetPlant,
              weekKey: _currentWeekKey,
              nombre: act.nombre,
              descripcion: act.descripcion,
              area: act.area,
              category: act.category,
              timeStart: act.timeStart,
              timeEnd: act.timeEnd,
              prioridad: act.prioridad,
              day: d,
              orig: d,
              fija: act.fija,
              done: false,
              state: 'Pendiente',
              subtasksTotal: subCount,
              subtasksReported: 0,
              subtasksApproved: 0,
              tipoActividad: act.tipoActividad,
              requierePlanAccion: act.requierePlanAccion,
              planAccionObligatorio: act.planAccionObligatorio,
              instrucciones: act.criteriosCumplimiento,
              criteriosCumplimiento: act.criteriosCumplimiento,
            );
            createdInstances.add(inst);
            await _db.insertInstance(inst);
          }
        }
      }

      if (createdInstances.isEmpty) return;

      if (hasToken && _cloudInstancesSyncOk) {
        final payload = <Map<String, dynamic>>[];
        for (final inst in createdInstances) {
          final rActId = _remoteActivityIds[inst.activityId];
          if (rActId != null) {
            payload.add(_instanceToCloudMap(inst, remoteActivityId: rActId));
          }
        }
        if (payload.isNotEmpty) {
          try {
            await ApiClient.instance.post('/activities/instances/batch', payload);
            final refreshed = await _safeCloudGet('/activities/instances?plantId=$targetPlantForInst&weekKey=$_currentWeekKey');
            if (refreshed is List && refreshed.isNotEmpty) {
              _instances = refreshed.whereType<Map>().map((raw) {
                final m = Map<String, dynamic>.from(raw);
                final rActId = m['activityId']?.toString() ?? '';
                final localActId = _remoteActivityIds.entries
                        .where((e) => e.value == rActId)
                        .map((e) => e.key)
                        .firstOrNull ??
                    0;
                final localId = m['id']?.toString().hashCode ?? DateTime.now().microsecondsSinceEpoch;
                final rId = m['id']?.toString();
                if (rId != null) _remoteInstanceIds[localId] = rId;
                return ActivityInstance(
                  id: localId,
                  activityId: localActId,
                  userId: m['userId']?.toString() ?? 'ALL',
                  plantId: m['plantId']?.toString() ?? 'ALL',
                  weekKey: m['weekKey']?.toString() ?? _currentWeekKey,
                  nombre: m['nombre']?.toString() ?? '',
                  descripcion: m['descripcion']?.toString() ?? '',
                  area: m['area']?.toString() ?? 'General',
                  category: m['category']?.toString() ?? 'General',
                  timeStart: m['timeStart']?.toString() ?? '08:00',
                  timeEnd: m['timeEnd']?.toString() ?? '09:00',
                  prioridad: m['prioridad']?.toString() ?? 'Media',
                  day: (m['day'] as num?)?.toInt() ?? 1,
                  orig: (m['orig'] as num?)?.toInt() ?? (m['day'] as num?)?.toInt() ?? 1,
                  fija: m['fija'] == true,
                  done: m['done'] == true,
                  state: m['state']?.toString() ?? 'Pendiente',
                  observaciones: m['observaciones']?.toString(),
                  motivoNoRealizada: m['motivoNoRealizada']?.toString(),
                  subtasksTotal: (m['subtasksTotal'] as num?)?.toInt() ?? 0,
                  subtasksReported: (m['subtasksReported'] as num?)?.toInt() ?? 0,
                  subtasksApproved: (m['subtasksApproved'] as num?)?.toInt() ?? 0,
                  tipoActividad: m['tipoActividad']?.toString() ?? 'ejecucion',
                  requierePlanAccion: m['requierePlanAccion'] == true,
                  planAccionObligatorio: m['planAccionObligatorio'] == true,
                  instrucciones: m['instrucciones']?.toString() ?? '',
                  criteriosCumplimiento: m['criteriosCumplimiento']?.toString() ?? '',
                  reqFoto: m['reqFoto'] == true,
                  reqMedicion: m['reqMedicion'] == true,
                  reqComentario: m['reqComentario'] == true,
                );
              }).toList();
              return;
            }
          } catch (e) {
            debugPrint('Fallback local en rollover semanal (cloud batch): $e');
          }
        }
      }

      // Fallback local si no hubo nube
      if (_currentUser!.isSuperAdmin) {
        _instances = await _db.getInstancesForPlant('ALL', _currentWeekKey);
      } else if (_currentUser!.isOperator) {
        _instances = await _db.getInstancesForUserAndWeek(_currentUser!.id, _currentWeekKey);
      } else {
        _instances = await _db.getInstancesForPlant(_currentUser!.plantId, _currentWeekKey);
      }
    } catch (e) {
      debugPrint('Error en rollover semanal automático: $e');
    } finally {
      _isRollingOverWeek = false;
    }
  }

  // --- AUTENTICACIÓN ---

  /// Login de Colaborador o Directivo (Cédula o PIN inteligente)
  Future<bool> loginWithCedula(String cedula) async {
    _isLoading = true;
    notifyListeners();

    try {
      final cleanInput = cedula.trim();
      if (await _loginViaCloudApi(cleanInput)) {
        try {
          await _loadUserData();
        } catch (e) {
          debugPrint('Aviso en _loadUserData durante loginWithCedula (cloud): $e');
        }
        _isLoading = false;
        notifyListeners();
        return true;
      }
      final user = await _db.getUserByCedula(cleanInput);
      if (user != null && user.activo) {
        _currentUser = user;
        try {
          await _loadUserData();
        } catch (e) {
          debugPrint('Aviso en _loadUserData durante loginWithCedula: $e');
        }
        _isLoading = false;
        notifyListeners();
        return true;
      }

      // Fallback inteligente: si ingresó un PIN (1428, 1234, 5678, 3344, etc.) o ID en el campo principal
      final pinSuccess = await loginWithPin(cleanInput);
      if (pinSuccess) {
        return true;
      }
    } catch (e) {
      debugPrint('Error en loginWithCedula: $e');
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  /// Login Directivo mediante PIN
  Future<bool> loginWithPin(String pin, {String? targetUserId}) async {
    _isLoading = true;
    notifyListeners();

    try {
      final cleanPin = pin.trim();

      final cloudOk = targetUserId == null
          ? await _loginViaCloudApi(cleanPin)
          : await _loginViaCloudApi(targetUserId, pin: cleanPin);
      if (cloudOk) {
        try {
          await _loadUserData();
        } catch (e) {
          debugPrint('Aviso en _loadUserData durante loginWithPin (cloud): $e');
        }
        _isLoading = false;
        notifyListeners();
        return true;
      }

      final users = await _db.getAllUsers();
      UserProfile? matched;

      // 1. Coincidencia con targetUserId (chips directos o biométrico)
      if (targetUserId != null) {
        final tid = targetUserId.toUpperCase();
        for (final u in users) {
          final isTid = u.id.toUpperCase() == tid ||
              (tid == 'JJ' && (u.id.toUpperCase() == 'JAVIER' || u.isSuperAdmin));
          if (isTid) {
            matched = u;
            break;
          }
        }
      }

      // 2. Coincidencia por PIN directo
      if (matched == null) {
        for (final u in users) {
          if (!u.isOperator &&
              (u.pin == cleanPin ||
                  (cleanPin == '1428' && u.isSuperAdmin) ||
                  (cleanPin == '1234' && u.id == 'YL') ||
                  (cleanPin == '5678' && u.id == 'RG') ||
                  (cleanPin == '3344' && u.id == 'CM') ||
                  (cleanPin == '7788' && u.id == 'MC'))) {
            matched = u;
            break;
          }
        }
      }

      // 3. Fallback de contingencia con credenciales maestras corporativas
      matched ??= _getMasterUserForPinOrId(cleanPin, targetUserId);

      if (matched != null && matched.activo) {
        _currentUser = matched;
        try {
          await _loadUserData();
        } catch (e) {
          debugPrint('Aviso en _loadUserData durante loginWithPin: $e');
        }
        _isLoading = false;
        notifyListeners();
        return true;
      }
    } catch (e) {
      debugPrint('Error en loginWithPin: $e');
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  UserProfile? _getMasterUserForPinOrId(String pin, String? targetUserId) {
    final tid = targetUserId?.toUpperCase();
    if (tid == 'ULTRA' || pin == '147728') {
      return const UserProfile(
        id: 'ULTRA',
        cedula: '0000000000',
        nombre: 'Owner · Ultra Admin',
        cargo: 'Arquitecto y Propietario del Sistema',
        area: 'Control Maestro',
        iniciales: 'UA',
        email: 'owner@track60.darnel.com',
        activo: true,
        rol: 'ultra_admin',
        plantId: 'ALL',
        pin: '147728',
      );
    }
    if (tid == 'JJ' || tid == 'JAVIER' || pin == '1428') {
      return const UserProfile(
        id: 'JAVIER',
        cedula: '0000000001',
        nombre: 'Javier Julio',
        cargo: 'Superadministrador General',
        area: 'Dirección Corporativa',
        iniciales: 'JJ',
        email: 'javier.julio@darnel.com',
        activo: true,
        rol: 'superadmin',
        plantId: 'ALL',
        pin: '1428',
      );
    }
    if (tid == 'YL' || pin == '1234') {
      return const UserProfile(
        id: 'YL',
        cedula: '1098765432',
        nombre: 'Yonny López',
        cargo: 'Jefe de Planta / Operaciones',
        area: 'Dirección de Planta',
        iniciales: 'YL',
        email: 'yonny.lopez@darnel.com',
        activo: true,
        rol: 'admin_planta',
        plantId: 'PL-EXTRUSA',
        pin: '1234',
      );
    }
    if (tid == 'RG' || pin == '5678') {
      return const UserProfile(
        id: 'RG',
        cedula: '1087654321',
        nombre: 'Roberto Gómez',
        cargo: 'Jefe de Planta Termoformado',
        area: 'Dirección de Planta',
        iniciales: 'RG',
        email: 'roberto.gomez@darnel.com',
        activo: true,
        rol: 'admin_planta',
        plantId: 'PL-TERMO',
        pin: '5678',
      );
    }
    if (tid == 'CM' || pin == '3344') {
      return const UserProfile(
        id: 'CM',
        cedula: '1012345678',
        nombre: 'Carlos Méndez',
        cargo: 'Supervisor de Producción Extrusa',
        area: 'Producción Extrusa',
        iniciales: 'CM',
        email: 'carlos.mendez@darnel.com',
        activo: true,
        rol: 'supervisor',
        plantId: 'PL-EXTRUSA',
        pin: '3344',
      );
    }
    if (tid == 'MC' || pin == '7788') {
      return const UserProfile(
        id: 'MC',
        cedula: '1034567890',
        nombre: 'Marcela Castro',
        cargo: 'Supervisora de Calidad',
        area: 'Calidad',
        iniciales: 'MC',
        email: 'marcela.castro@darnel.com',
        activo: true,
        rol: 'supervisor',
        plantId: 'PL-TERMO',
        pin: '7788',
      );
    }
    return null;
  }

  void logout() {
    _currentUser = null;
    _currentPlant = null;
    _instances.clear();
    _notifications.clear();
    _subtaskExecutions.clear();
    notifyListeners();
  }

  // --- CARGA DE DATOS ---

  bool _isRefreshing = false;

  Future<void> refreshData() async {
    if (_currentUser == null || _isRefreshing) return;
    _isRefreshing = true;
    final hadData = _allUsers.isNotEmpty || _activities.isNotEmpty || _instances.isNotEmpty;
    if (!hadData) {
      _isLoading = true;
      notifyListeners();
    }
    try {
      await _loadUserData();
    } finally {
      _isLoading = false;
      _isRefreshing = false;
      notifyListeners();
    }
  }

  Future<dynamic> _safeCloudGet(String path) async {
    try {
      return await ApiClient.instance.get(path);
    } catch (e) {
      debugPrint('Error cargando $path cloud: $e');
      return null;
    }
  }

  Future<void> _loadUserData() async {
    if (_currentUser == null) return;

    try {
      final prefs = SafePrefs.instance;
      _corporateAreas = List<String>.from((await prefs.getStringList('track60_corporate_areas')) ?? []);
      _corporateCategories = List<String>.from((await prefs.getStringList('track60_corporate_categories')) ?? []);
    } catch (_) {}

    final hasToken = await _hasCloudToken();
    final plantIdFilter = _currentUser!.isSuperAdmin ? null : _currentUser!.plantId;
    final targetPlantForInst = _currentUser!.isSuperAdmin ? 'ALL' : _currentUser!.plantId;
    final plansQuery = plantIdFilter != null ? '?plantId=$plantIdFilter' : '';

    // Ejecutar peticiones locales y en la nube EN PARALELO para eliminar el lag
    final localUsersFuture = _db.getAllUsers().catchError((_) => <UserProfile>[]);
    final localPlantsFuture = _db.getAllPlants().catchError((_) => <PlantModel>[]);
    final localAuditFuture = _db.getAuditLogs().catchError((_) => <AuditLogModel>[]);
    final localPhotoStdFuture = _db.getPlantPhotoStandards(plantId: plantIdFilter).catchError((_) => <PlantPhotoStandardModel>[]);
    final localExtraFuture = _db.getExtraTaskRequests(plantId: plantIdFilter).catchError((_) => <ExtraTaskRequestModel>[]);
    final localMeetingsFuture = _db.getMeetingRecords(plantId: plantIdFilter).catchError((_) => <MeetingRecordModel>[]);
    final localNotifsFuture = _db.getNotificationsForUser(_currentUser!.id).catchError((_) => <NotificationModel>[]);

    final cloudFutures = hasToken
        ? Future.wait<dynamic>([
            _safeCloudGet('/users'),
            _safeCloudGet('/plants'),
            _safeCloudGet('/config/catalogs'),
            _safeCloudGet('/activities'),
            _safeCloudGet('/activities/subtasks'),
            _safeCloudGet('/action-plans$plansQuery'),
            _safeCloudGet('/templates'),
            _cloudInstancesSyncOk
                ? _safeCloudGet('/activities/instances?plantId=$targetPlantForInst&weekKey=$_currentWeekKey')
                : Future.value(null),
            _safeCloudGet('/notifications'),
            _safeCloudGet('/announcements'),
            _safeCloudGet('/meeting-records${plantIdFilter != null ? "?plantId=$plantIdFilter" : ""}'),
            _safeCloudGet('/gemba-audits${plantIdFilter != null ? "?plantId=$plantIdFilter" : ""}'),
          ])
        : Future.value(List<dynamic>.filled(12, null));

    final results = await Future.wait<dynamic>([
      localUsersFuture,
      localPlantsFuture,
      localAuditFuture,
      localPhotoStdFuture,
      localExtraFuture,
      localMeetingsFuture,
      localNotifsFuture,
      cloudFutures,
    ]);

    List<UserProfile> loadedUsers = results[0] as List<UserProfile>;
    List<PlantModel> loadedPlants = results[1] as List<PlantModel>;
    _auditLogs = results[2] as List<AuditLogModel>;
    _photoStandards = results[3] as List<PlantPhotoStandardModel>;
    _extraTaskRequests = results[4] as List<ExtraTaskRequestModel>;
    _meetingRecords = results[5] as List<MeetingRecordModel>;
    final localNotifs = results[6] as List<NotificationModel>;
    final cloudResList = results[7] as List<dynamic>;

    final cloudUsers = cloudResList[0];
    final cloudPlants = cloudResList[1];
    final catalogs = cloudResList[2];
    final cloudActs = cloudResList[3];
    final cloudSubs = cloudResList[4];
    final cloudPlans = cloudResList[5];
    final cloudTpls = cloudResList[6];
    final cloudInsts = cloudResList[7];
    final cloudNotifsRes = cloudResList[8];
    final cloudAnnouncements = cloudResList.length > 9 ? cloudResList[9] : null;
    final cloudMeetings = cloudResList.length > 10 ? cloudResList[10] : null;
    final cloudGembaAudits = cloudResList.length > 11 ? cloudResList[11] : null;

    if (cloudGembaAudits is List) {
      _gembaLogs
        ..clear()
        ..addAll(cloudGembaAudits.whereType<Map>().map((item) {
          final m = Map<String, dynamic>.from(item);
          final areaStr = m['area']?.toString() ?? 'Piso de Producción';
          final hallazgosStr = m['hallazgos']?.toString() ?? '';
          return {
            'id': m['id']?.toString() ?? '',
            'supervisor': m['supervisorNombre']?.toString() ?? 'Supervisor',
            'supervisorId': m['supervisorId']?.toString() ?? '',
            'plantId': m['plantId']?.toString() ?? '',
            'area': areaStr,
            'score': (m['score'] as num?)?.toInt() ?? 100,
            'seiri': (m['seiri'] as num?)?.toInt() ?? 5,
            'seiton': (m['seiton'] as num?)?.toInt() ?? 5,
            'seiso': (m['seiso'] as num?)?.toInt() ?? 5,
            'seiketsu': (m['seiketsu'] as num?)?.toInt() ?? 5,
            'shitsuke': (m['shitsuke'] as num?)?.toInt() ?? 5,
            'hallazgos': hallazgosStr,
            'notes': hallazgosStr.isNotEmpty ? '$areaStr: $hallazgosStr' : areaStr,
            'fecha': m['fecha']?.toString() ?? '',
            'timestamp': m['createdAt'] != null
                ? DateTime.tryParse(m['createdAt'].toString())?.toLocal() ?? DateTime.now()
                : DateTime.now(),
          };
        }));
    }

    if (cloudMeetings is List) {
      _meetingRecords = cloudMeetings.whereType<Map>().map((item) {
        final m = Map<String, dynamic>.from(item);
        final rInstId = m['instanceId']?.toString() ?? '';
        final rActId = m['activityId']?.toString() ?? '';
        return MeetingRecordModel(
          id: _stableIntId(m['id']?.toString() ?? rInstId),
          instanceId: int.tryParse(rInstId) ?? _stableIntId(rInstId),
          activityId: int.tryParse(rActId) ?? _stableIntId(rActId),
          plantId: m['plantId']?.toString() ?? '',
          usuarioId: m['usuarioId']?.toString() ?? '',
          usuarioNombre: m['usuarioNombre']?.toString() ?? '',
          titulo: m['titulo']?.toString() ?? '',
          fecha: m['fecha']?.toString() ?? '',
          descripcion: m['descripcion']?.toString() ?? '',
          participantes: m['participantes']?.toString() ?? '',
          observaciones: m['observaciones']?.toString() ?? '',
          compromisos: m['compromisos']?.toString() ?? '',
          responsablesCompromisos: m['responsablesCompromisos']?.toString() ?? '',
          fechaCumplimientoCompromisos: m['fechaCumplimientoCompromisos']?.toString() ?? '',
          fotoOAdjuntoPath: m['fotoOAdjuntoPath']?.toString(),
          fechaRegistro: m['fechaRegistro'] != null
              ? DateTime.tryParse(m['fechaRegistro'].toString())?.toLocal() ?? DateTime.now()
              : DateTime.now(),
        );
      }).toList();
    }

    if (cloudAnnouncements is List) {
      _dailyAnnouncements = cloudAnnouncements
          .whereType<Map>()
          .map((m) => AnnouncementModel.fromMap(Map<String, dynamic>.from(m)))
          .toList();
    }

    if (cloudUsers is List) {
      _cloudUserIds.clear();
      loadedUsers = cloudUsers.whereType<Map>().map((item) {
        final m = Map<String, dynamic>.from(item);
        final uid = m['id']?.toString() ?? '';
        if (uid.isNotEmpty) _cloudUserIds.add(uid);
        return UserProfile(
          id: uid,
          cedula: m['cedula']?.toString() ?? '',
          nombre: m['nombre']?.toString() ?? '',
          cargo: m['cargo']?.toString() ?? '',
          area: m['area']?.toString() ?? '',
          iniciales: m['iniciales']?.toString() ?? 'US',
          email: m['email']?.toString() ?? '',
          activo: m['activo'] != false,
          rol: m['rol']?.toString() ?? 'operador',
          plantId: m['plantId']?.toString() ?? 'PL-EXTRUSA',
        );
      }).toList();
      if (!loadedUsers.any((u) => u.id == _currentUser!.id)) {
        loadedUsers = [_currentUser!, ...loadedUsers];
      }
    } else if (hasToken) {
      loadedUsers = [_currentUser!];
    }
    _allUsers = loadedUsers.isNotEmpty ? loadedUsers : [_currentUser!];

    if (cloudPlants is List) {
      loadedPlants = cloudPlants.whereType<Map>().map((item) {
        final m = Map<String, dynamic>.from(item);
        return PlantModel(
          id: m['id']?.toString() ?? '',
          codigo: m['codigo']?.toString() ?? m['id']?.toString() ?? '',
          nombre: m['nombre']?.toString() ?? '',
          ubicacion: m['ubicacion']?.toString() ?? '',
          adminId: m['adminId']?.toString() ?? '',
          activa: m['activa'] != false,
        );
      }).toList();
    } else if (hasToken) {
      loadedPlants = [];
    }
    _allPlants = loadedPlants;

    if (catalogs is Map) {
      try {
        final prefs = SafePrefs.instance;
        final m = Map<String, dynamic>.from(catalogs);
        if (m['areas'] is List) {
          _corporateAreas = (m['areas'] as List).map((e) => e.toString()).toList();
          await prefs.setStringList('track60_corporate_areas', _corporateAreas);
        }
        if (m['categories'] is List) {
          _corporateCategories = (m['categories'] as List).map((e) => e.toString()).toList();
          await prefs.setStringList('track60_corporate_categories', _corporateCategories);
        }
      } catch (_) {}
    }

    if (cloudActs is List) {
      _remoteActivityIds.clear();
      _activities = cloudActs.whereType<Map>().map((item) {
        final m = Map<String, dynamic>.from(item);
        final rId = m['id']?.toString() ?? '';
        final intId = _stableIntId(rId);
        if (rId.isNotEmpty) _remoteActivityIds[intId] = rId;
        return ActivityModel(
          id: intId,
          plantId: m['plantId']?.toString() ?? 'ALL',
          userId: m['userId']?.toString() ?? 'ALL',
          nombre: m['nombre']?.toString() ?? '',
          descripcion: m['descripcion']?.toString() ?? '',
          area: m['area']?.toString() ?? 'General',
          category: m['category']?.toString() ?? 'General',
          timeStart: m['timeStart']?.toString() ?? '08:00',
          timeEnd: m['timeEnd']?.toString() ?? '09:00',
          fija: m['fija'] == true,
          dias: m['dias']?.toString() ?? '1,2,3,4,5',
          prioridad: m['prioridad']?.toString() ?? 'Media',
          reqFoto: m['reqFoto'] == true,
          reqMedicion: m['reqMedicion'] == true,
          reqComentario: m['reqComentario'] == true,
          esGlobal: m['esGlobal'] == true,
          tipoActividad: m['tipoActividad']?.toString() ?? 'ejecucion',
          requierePlanAccion: m['requierePlanAccion'] == true,
          planAccionObligatorio: m['planAccionObligatorio'] == true,
          instrucciones: m['instrucciones']?.toString() ?? '',
          criteriosCumplimiento: m['criteriosCumplimiento']?.toString() ?? '',
          frecuencia: m['frecuencia']?.toString() ?? 'semanal',
          semanaMes: (m['semanaMes'] as num?)?.toInt() ?? 1,
          anchorWeekKey: m['anchorWeekKey']?.toString() ?? '',
        );
      }).toList();
    } else {
      try {
        _activities = await _db.getAllActivities();
      } catch (_) {
        _activities = [];
      }
    }

    if (cloudSubs is List) {
      _cloudSubtasksByActivity.clear();
      _remoteSubtaskIds.clear();
      for (final item in cloudSubs.whereType<Map>()) {
        final m = Map<String, dynamic>.from(item);
        final actRemoteId = m['activityId']?.toString() ?? '';
        final actIntId = _stableIntId(actRemoteId);
        final rSubId = m['id']?.toString() ?? '';
        final intSubId = _stableIntId(rSubId.isNotEmpty ? rSubId : '${actIntId}_${m['orden'] ?? 0}');
        if (rSubId.isNotEmpty) _remoteSubtaskIds[intSubId] = rSubId;
        final sub = ActivitySubtaskModel(
          id: intSubId,
          activityId: actIntId,
          orden: (m['orden'] as num?)?.toInt() ?? 1,
          nombre: m['nombre']?.toString() ?? '',
          descripcion: m['descripcion']?.toString() ?? '',
          instruccion: m['instruccion']?.toString() ?? '',
          esObligatoria: m['esObligatoria'] != false,
          requiereFoto: m['requiereFoto'] == true,
          requiereComentario: m['requiereComentario'] == true,
          requiereMedicion: m['requiereMedicion'] == true,
          unidadMedida: m['unidadMedida']?.toString() ?? '',
          valorMinimo: (m['valorMinimo'] as num?)?.toDouble(),
          valorMaximo: (m['valorMaximo'] as num?)?.toDouble(),
        );
        _cloudSubtasksByActivity.putIfAbsent(actIntId, () => []).add(sub);
      }
    }

    if (cloudPlans is List) {
      _remotePlanIds.clear();
      _proPlans = cloudPlans.whereType<Map>().map((item) {
        final m = Map<String, dynamic>.from(item);
        final rId = m['id']?.toString() ?? '';
        final intId = _stableIntId(rId);
        if (rId.isNotEmpty) _remotePlanIds[intId] = rId;
        return ProPlanModel(
          id: intId,
          plantId: m['plantId']?.toString() ?? '',
          plan: m['plan']?.toString() ?? '',
          responsable: m['responsable']?.toString() ?? '',
          area: m['area']?.toString() ?? 'General',
          fechaCompromiso: m['fechaCompromiso']?.toString() ?? '',
          estado: m['estado']?.toString() ?? 'Pendiente',
          porcentajeAvance: (m['porcentajeAvance'] as num?)?.toDouble() ?? 0.0,
          comentarios: m['comentarios']?.toString() ?? '',
          evidencia: m['evidencia']?.toString() ?? '',
          creadoPor: m['creadoPor']?.toString() ?? 'Admin',
          fechaCreacion: m['fechaCreacion'] != null
              ? DateTime.tryParse(m['fechaCreacion'].toString()) ?? DateTime.now()
              : DateTime.now(),
          activityInstanceId: m['activityInstanceId'] != null ? _stableIntId(m['activityInstanceId'].toString()) : null,
          activityId: m['activityId'] != null ? _stableIntId(m['activityId'].toString()) : null,
          activityNombre: m['activityNombre']?.toString(),
          descripcionSituacion: m['descripcionSituacion']?.toString(),
          requiereRevision: m['requiereRevision'] == true,
        );
      }).toList();
    } else {
      try {
        _proPlans = await _db.getProPlans(plantId: plantIdFilter);
      } catch (_) {
        _proPlans = [];
      }
    }

    if (cloudTpls is List) {
      _remoteTemplateIds.clear();
      _templates = cloudTpls.whereType<Map>().map((item) {
        final m = Map<String, dynamic>.from(item);
        final rId = m['id']?.toString() ?? '';
        final intId = _stableIntId(rId);
        if (rId.isNotEmpty) _remoteTemplateIds[intId] = rId;
        return ActivityTemplateModel(
          id: intId,
          nombre: m['nombre']?.toString() ?? '',
          descripcion: m['descripcion']?.toString() ?? '',
          area: m['area']?.toString() ?? 'Producción',
          category: m['category']?.toString() ?? 'Operación',
          prioridad: m['prioridad']?.toString() ?? 'Alta',
          fija: m['fija'] == true,
          reqFoto: m['reqFoto'] == true,
          reqMedicion: m['reqMedicion'] == true,
          reqComentario: m['reqComentario'] != false,
          tipoActividad: m['tipoActividad']?.toString() ?? 'ejecucion',
          requierePlanAccion: m['requierePlanAccion'] == true,
          planAccionObligatorio: m['planAccionObligatorio'] == true,
          instrucciones: m['instrucciones']?.toString() ?? '',
          criteriosCumplimiento: m['criteriosCumplimiento']?.toString() ?? '',
          subtareasJson: m['subtareasJson']?.toString() ?? '[]',
          fechaCreacion: m['createdAt']?.toString() ?? DateTime.now().toIso8601String(),
        );
      }).toList();
    } else {
      try {
        _templates = await _db.getAllTemplates();
      } catch (_) {
        _templates = [];
      }
    }

    // Planta actual e instancias
    if (_currentUser!.isSuperAdmin) {
      _currentPlant = _allPlants.isNotEmpty ? _allPlants.first : null;
    } else {
      _currentPlant = _allPlants.where((p) => p.id == _currentUser!.plantId).firstOrNull;
    }

    if (cloudInsts is List && (cloudInsts.isNotEmpty || _activities.isEmpty)) {
      _remoteInstanceIds.clear();
      _instances = cloudInsts.whereType<Map>().map((item) {
        final m = Map<String, dynamic>.from(item);
        final rId = m['id']?.toString() ?? '';
        final intId = _stableIntId(rId);
        if (rId.isNotEmpty) _remoteInstanceIds[intId] = rId;
        final actRemoteId = m['activityId']?.toString() ?? '';
        return ActivityInstance(
          id: intId,
          activityId: _stableIntId(actRemoteId),
          userId: m['userId']?.toString() ?? 'UNASSIGNED',
          plantId: m['plantId']?.toString() ?? targetPlantForInst,
          weekKey: m['weekKey']?.toString() ?? _currentWeekKey,
          nombre: m['nombre']?.toString() ?? '',
          descripcion: m['descripcion']?.toString() ?? '',
          area: m['area']?.toString() ?? 'General',
          category: m['category']?.toString() ?? 'General',
          timeStart: m['timeStart']?.toString() ?? '08:00',
          timeEnd: m['timeEnd']?.toString() ?? '09:00',
          prioridad: m['prioridad']?.toString() ?? 'Media',
          day: (m['day'] as num?)?.toInt() ?? 1,
          orig: (m['orig'] as num?)?.toInt() ?? ((m['day'] as num?)?.toInt() ?? 1),
          fija: m['fija'] == true,
          done: m['done'] == true,
          state: m['state']?.toString() ?? 'Pendiente',
          completedAt: m['completedAt'] != null ? DateTime.tryParse(m['completedAt'].toString()) : null,
          observaciones: m['observaciones']?.toString(),
          motivoNoRealizada: m['motivoNoRealizada']?.toString(),
          subtasksTotal: (m['subtasksTotal'] as num?)?.toInt() ?? 0,
          subtasksReported: (m['subtasksReported'] as num?)?.toInt() ?? 0,
          subtasksApproved: (m['subtasksApproved'] as num?)?.toInt() ?? 0,
          tipoActividad: m['tipoActividad']?.toString() ?? 'ejecucion',
          requierePlanAccion: m['requierePlanAccion'] == true,
          planAccionObligatorio: m['planAccionObligatorio'] == true,
          instrucciones: m['instrucciones']?.toString() ?? '',
          criteriosCumplimiento: m['criteriosCumplimiento']?.toString() ?? '',
          reqFoto: m['reqFoto'] == true,
          reqMedicion: m['reqMedicion'] == true,
          reqComentario: m['reqComentario'] == true,
        );
      }).toList();
    } else {
      try {
        if (_currentUser!.isSuperAdmin) {
          _instances = await _db.getInstancesForPlant('ALL', _currentWeekKey);
        } else if (_currentUser!.isOperator) {
          _instances = await _db.getInstancesForUserAndWeek(_currentUser!.id, _currentWeekKey);
        } else {
          _instances = await _db.getInstancesForPlant(_currentUser!.plantId, _currentWeekKey);
        }
      } catch (_) {
        _instances = [];
      }
    }

    // Reinicio semanal automático: si es la semana actual y faltan instancias, crearlas limpias heredando responsables
    await _ensureCurrentWeekInstances(hasToken: hasToken, targetPlantForInst: targetPlantForInst);

    // Notificaciones filtradas por usuario / planta
    try {
      final merged = <NotificationModel>[];
      if (cloudNotifsRes is List) {
        for (final item in cloudNotifsRes.whereType<Map>()) {
          final map = Map<String, dynamic>.from(item);
          final targetUid = map['targetUserId']?.toString() ?? map['userId']?.toString() ?? '';
          final targetPid = map['plantId']?.toString() ?? '';
          final titleStr = map['titulo']?.toString() ?? map['title']?.toString() ?? 'Comunicado';
          final bodyStr = map['mensaje']?.toString() ?? map['message']?.toString() ?? '';
          if (targetUid.isNotEmpty && targetUid != 'ALL' && targetUid != _currentUser!.id) {
            continue;
          }
          if (targetPid.isNotEmpty &&
              targetPid != 'ALL' &&
              !_currentUser!.isSuperAdmin &&
              !_currentUser!.isUltraAdmin &&
              targetPid != _currentUser!.plantId) {
            continue;
          }
          // Evitar que comunicados exclusivos de Admin de Planta aparezcan a Operadores/Supervisores
          if ((_currentUser!.isOperator || _currentUser!.isSupervisor) &&
              (bodyStr.contains('Corporativas') || titleStr.contains('Paquete Standard Work Asignado'))) {
            continue;
          }
          final rawType = (map['tipo']?.toString() ?? map['type']?.toString() ?? 'INFO').toLowerCase();
          final normType = rawType == 'alert'
              ? 'alert'
              : (rawType == 'assignment' ? 'assignment' : 'corporate_assignment');
          final remoteNId = map['id']?.toString() ?? '';
          final rawId = remoteNId.isNotEmpty ? remoteNId : '$titleStr::$bodyStr::${map['createdAt'] ?? ''}';
          final intNId = _stableIntId(rawId);
          if (remoteNId.isNotEmpty) _remoteNotificationIds[intNId] = remoteNId;
          merged.add(NotificationModel(
            id: intNId,
            userId: _currentUser!.id,
            title: titleStr,
            body: bodyStr,
            type: normType,
            timestamp: map['createdAt'] != null
                ? DateTime.tryParse(map['createdAt'].toString())?.toLocal() ?? DateTime.now()
                : DateTime.now(),
            isRead: map['leida'] == true,
          ));
        }
      }
      for (final n in localNotifs) {
        final dup = merged.any((c) => c.title == n.title && c.body == n.body);
        if (!dup) merged.add(n);
      }
      final readKeys = (await SafePrefs.instance.getStringList('track60_read_notif_keys')) ?? [];
      final readSet = readKeys.toSet();
      final dismissedKeys = (await SafePrefs.instance.getStringList('track60_dismissed_notif_keys')) ?? [];
      final dismissedSet = dismissedKeys.toSet();
      _notifications = merged
          .where((n) => !dismissedSet.contains('${n.title}::${n.body}'))
          .map((n) {
        final key = '${n.title}::${n.body}';
        if (!n.isRead && readSet.contains(key)) {
          return NotificationModel(
            id: n.id,
            userId: n.userId,
            title: n.title,
            body: n.body,
            type: n.type,
            timestamp: n.timestamp,
            isRead: true,
          );
        }
        return n;
      }).toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    } catch (e) {
      debugPrint('Error cargando notifications: $e');
      _notifications = [];
    }
  }

  // --- SUPER ADMINISTRADOR (JAVIER JULIO) ---

  /// Crea un nuevo proceso industrial y a su Administrador en una única operación atómica
  Future<String?> createProcessWithAdmin({
    required String processId,
    required String codigo,
    required String nombreProceso,
    required String ubicacion,
    required String adminCedula,
    required String adminNombre,
    required String adminEmail,
    required String adminPin,
    String adminCargo = 'Gerente / Admin de Proceso',
  }) async {
    try {
      if (processId.trim().isEmpty) return 'El ID del proceso es obligatorio';
      if (nombreProceso.trim().isEmpty) return 'El nombre del proceso es obligatorio';
      if (adminCedula.trim().isEmpty) return 'La cédula del administrador es obligatoria';
      if (adminNombre.trim().isEmpty) return 'El nombre del administrador es obligatorio';
      if (adminPin.trim().length < 4) return 'El PIN de acceso debe tener mínimo 4 dígitos';

      final cleanProcessId = processId.trim().toUpperCase();
      final cleanCedula = adminCedula.trim();

      // Validación de duplicidad
      if (_allPlants.any((p) => p.id.toUpperCase() == cleanProcessId)) {
        return 'Ya existe un proceso con el identificador "$cleanProcessId"';
      }
      if (_allUsers.any((u) => u.cedula == cleanCedula)) {
        return 'Ya existe un usuario registrado con la cédula "$cleanCedula"';
      }

      final adminId = 'ADM_${cleanProcessId.replaceAll('PL-', '').replaceAll('-', '_')}';
      final initials = adminNombre.trim().split(' ').map((p) => p.isNotEmpty ? p[0] : '').take(2).join().toUpperCase();

      // 1. Crear modelo de Proceso/Planta
      final plant = PlantModel(
        id: cleanProcessId,
        codigo: codigo.trim().isNotEmpty ? codigo.trim().toUpperCase() : 'PRC-${cleanProcessId.replaceAll('PL-', '')}',
        nombre: nombreProceso.trim(),
        ubicacion: ubicacion.trim().isNotEmpty ? ubicacion.trim() : 'Planta Industrial',
        adminId: adminId,
        activa: true,
      );

      // 2. Crear modelo de Administrador de Planta
      final admin = UserProfile(
        id: adminId,
        cedula: cleanCedula,
        nombre: adminNombre.trim(),
        cargo: adminCargo.trim(),
        area: 'Dirección de Proceso',
        iniciales: initials.isNotEmpty ? initials : 'AP',
        email: adminEmail.trim(),
        activo: true,
        rol: 'admin_planta',
        plantId: cleanProcessId,
        pin: adminPin.trim(),
      );

      // Operación atómica con compensación
      await _db.savePlant(plant);
      try {
        if (await _hasCloudToken()) {
          await ApiClient.instance.post('/plants', {
            'id': plant.id,
            'codigo': plant.codigo,
            'nombre': plant.nombre,
            'descripcion': plant.ubicacion,
            'activa': plant.activa,
          });
        }
      } catch (e) {
        debugPrint('Error creando planta cloud: $e');
      }
      try {
        await _db.saveUser(admin);
    try {
      await ApiClient.instance.post('/users', {
          'id': admin.id,
          'cedula': admin.cedula,
          'nombre': admin.nombre,
          'cargo': admin.cargo,
          'area': admin.area,
          'email': admin.email,
          'rol': admin.rol,
          'plantId': admin.plantId,
          'pin': admin.pin,
        });
      } catch (e) {
        debugPrint('Error sincronizando admin con nube: $e');
      }
      } catch (e) {
        // Compensación de fallo
        await _db.deletePlant(cleanProcessId);
        return 'Error al registrar administrador ($e). Creación de proceso cancelada.';
      }

      await _db.logAudit(AuditLogModel(
        userId: _currentUser?.id ?? 'JJ',
        action: 'CREAR_PROCESO_Y_ADMIN',
        entity: 'PROCESO',
        details: 'Creado proceso "$nombreProceso" ($cleanProcessId) y administrador "${admin.nombre}" asignado con éxito',
        timestamp: DateTime.now(),
      ));

      await refreshData();
      return null; // Éxito
    } catch (e) {
      return 'Error general al crear proceso y administrador: $e';
    }
  }

  /// Filtra la bitácora y auditoría por proceso específico
  List<AuditLogModel> getAuditLogsForPlant(String plantId) {
    if (plantId == 'ALL') return _auditLogs;
    final plantUsers = _allUsers.where((u) => u.plantId == plantId).map((u) => u.id).toSet();
    return _auditLogs.where((log) {
      final userMatches = plantUsers.contains(log.userId);
      final detailsMatch = log.details.toUpperCase().contains(plantId.toUpperCase());
      return userMatches || detailsMatch;
    }).toList();
  }

  /// Crea una nueva plantilla de actividad
  Future<void> createTemplate(ActivityTemplateModel template) async {
    await _db.insertTemplate(template);
    try {
      if (await _hasCloudToken()) {
        final created = await ApiClient.instance.post('/templates', _templateToCloudMap(template));
        if (created is Map && created['id'] != null) {
          final rId = created['id'].toString();
          _remoteTemplateIds[_stableIntId(rId)] = rId;
        }
      }
    } catch (e) {
      debugPrint('Error creando plantilla cloud: $e');
    }
    await refreshData();
  }

  /// Edita una plantilla sin modificar retroactivamente actividades pasadas
  Future<void> updateTemplate(ActivityTemplateModel template) async {
    await _db.updateTemplate(template);
    try {
      final rId = template.id != null ? _remoteTemplateIds[template.id!] : null;
      if (rId != null && await _hasCloudToken()) {
        await ApiClient.instance.put('/templates/$rId', _templateToCloudMap(template));
      }
    } catch (e) {
      debugPrint('Error actualizando plantilla cloud: $e');
    }
    await refreshData();
  }

  /// Elimina una plantilla
  Future<void> deleteTemplate(int id) async {
    await _db.deleteTemplate(id);
    try {
      final rId = _remoteTemplateIds[id];
      if (rId != null && await _hasCloudToken()) {
        await ApiClient.instance.delete('/templates/$rId');
      }
    } catch (e) {
      debugPrint('Error eliminando plantilla cloud: $e');
    }
    await refreshData();
  }

  /// Crea una nueva planta industrial
  Future<void> createPlant({
    required String id,
    required String codigo,
    required String nombre,
    required String ubicacion,
    required String adminId,
  }) async {
    if (_currentUser == null || !_currentUser!.isSuperAdmin) return;

    final plant = PlantModel(
      id: id,
      codigo: codigo,
      nombre: nombre,
      ubicacion: ubicacion,
      adminId: adminId,
      activa: true,
    );

    await _db.savePlant(plant);
    try {
      if (await _hasCloudToken()) {
        await ApiClient.instance.post('/plants', {
          'id': plant.id,
          'codigo': plant.codigo,
          'nombre': plant.nombre,
          'descripcion': plant.ubicacion,
          'activa': plant.activa,
        });
      }
    } catch (e) {
      debugPrint('Error creando planta cloud: $e');
    }
    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'CREAR_PLANTA',
      entity: 'PLANT',
      details: 'Planta ${plant.nombre} ($codigo) creada por Javier Julio',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  /// Crea un Administrador de Planta con sus credenciales y PIN
  Future<void> createPlantAdmin({
    required String id,
    required String cedula,
    required String nombre,
    required String cargo,
    required String email,
    required String plantId,
    required String pin,
  }) async {
    if (_currentUser == null || !_currentUser!.isSuperAdmin) return;

    final initials = nombre.split(' ').map((p) => p.isNotEmpty ? p[0] : '').take(2).join().toUpperCase();

    final admin = UserProfile(
      id: id,
      cedula: cedula,
      nombre: nombre,
      cargo: cargo,
      area: 'Dirección Operativa',
      iniciales: initials.isNotEmpty ? initials : 'AD',
      email: email,
      activo: true,
      fechaRegistro: '2026-10-01',
      rol: 'admin_planta',
      plantId: plantId,
      pin: pin,
    );

    await _db.saveUser(admin);
    try {
      await ApiClient.instance.post('/users', {
          'id': admin.id,
          'cedula': admin.cedula,
          'nombre': admin.nombre,
          'cargo': admin.cargo,
          'area': admin.area,
          'email': admin.email,
          'rol': admin.rol,
          'plantId': admin.plantId,
          'pin': admin.pin,
        });
      } catch (e) {
        debugPrint('Error sincronizando admin con nube: $e');
      }
    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'CREAR_ADMIN_PLANTA',
      entity: 'USER',
      details: 'Administrador ${admin.nombre} asignado a la planta $plantId por Javier Julio',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  int get localActivitiesCountForPlant => _activities.where((a) => a.plantId == _currentUser?.plantId && !a.esGlobal).length;
  int get allowedCreationCapacityForPlant {
    final approvedExtra = _extraTaskRequests.where((r) => r.plantId == _currentUser?.plantId && r.estado == 'Aprobada').length;
    return 2 + approvedExtra;
  }
  bool get canCreateMorePlantActivities => localActivitiesCountForPlant < allowedCreationCapacityForPlant;

  /// Despacha una actividad corporativa global para TODAS las plantas o plantas específicas
  Future<void> dispatchCorporateActivity({
    required String nombre,
    required String descripcion,
    required String area,
    required String category,
    required String timeStart,
    required String timeEnd,
    required bool fija,
    required String dias,
    String prioridad = 'Alta',
    required List<ActivitySubtaskModel> subtasks,
    String tipoActividad = 'ejecucion',
    bool requierePlanAccion = false,
    bool planAccionObligatorio = false,
    String instrucciones = '',
    String criteriosCumplimiento = '',
    String frecuencia = 'semanal',
    int semanaMes = 1,
    String? anchorWeekKey,
    List<String>? targetPlantIds,
    List<String>? targetUserIds,
    bool skipRefresh = false,
    bool skipNotification = false,
  }) async {
    if (_currentUser == null || !_currentUser!.isSuperAdmin) return;

    final resolvedPlants = (targetPlantIds != null && targetPlantIds.isNotEmpty && !targetPlantIds.contains('ALL'))
        ? targetPlantIds
        : (_allPlants.isNotEmpty ? _allPlants.map((p) => p.id).toList() : ['ALL']);
    final activityPlantId = resolvedPlants.length == 1 ? resolvedPlants.first : 'ALL';

    // 1. Insertar actividad maestra corporativa
    final act = ActivityModel(
      plantId: activityPlantId,
      userId: 'ALL',
      nombre: nombre,
      descripcion: descripcion,
      area: area,
      category: category,
      timeStart: timeStart,
      timeEnd: timeEnd,
      fija: fija,
      dias: dias,
      prioridad: prioridad,
      reqFoto: subtasks.any((s) => s.requiereFoto),
      reqMedicion: subtasks.any((s) => s.requiereMedicion),
      reqComentario: subtasks.any((s) => s.requiereComentario),
      esGlobal: true,
      tipoActividad: tipoActividad,
      requierePlanAccion: requierePlanAccion,
      planAccionObligatorio: planAccionObligatorio,
      instrucciones: instrucciones,
      criteriosCumplimiento: criteriosCumplimiento,
      frecuencia: frecuencia,
      semanaMes: semanaMes,
      anchorWeekKey: anchorWeekKey ?? _currentWeekKey,
    );

    final actId = await _db.insertActivity(act);

    // 2. Insertar subtareas si es modalidad ejecución
    final orderedSubtasks = <ActivitySubtaskModel>[];
    for (int i = 0; i < subtasks.length; i++) {
      final s = subtasks[i].copyWith(activityId: actId, orden: i + 1);
      orderedSubtasks.add(s);
      await _db.insertSubtask(s);
    }

    // 3. Crear instancias: si SuperAdmin eligió usuario específico va directo a ese usuario;
    // si eligió Planta(s), queda UNASSIGNED para que el Admin de Planta la asigne a su equipo.
    final dbUsers = await _db.getAllUsers();
    final Map<String, UserProfile> mergedUsers = {
      for (final u in dbUsers) u.id: u,
      for (final u in _allUsers) u.id: u,
    };
    final specificTargets = (targetUserIds != null && targetUserIds.isNotEmpty)
        ? mergedUsers.values.where((u) => targetUserIds.contains(u.id)).toList()
        : <UserProfile>[];
    final diasList = dias.split(',').map((s) => int.parse(s.trim())).toList();
    final createdInstances = <ActivityInstance>[];

    if (specificTargets.isEmpty) {
      for (final pId in resolvedPlants) {
        for (final d in diasList) {
          final inst = ActivityInstance(
            activityId: actId,
            userId: 'UNASSIGNED',
            plantId: pId,
            weekKey: _currentWeekKey,
            nombre: nombre,
            descripcion: descripcion,
            area: area,
            category: category,
            timeStart: timeStart,
            timeEnd: timeEnd,
            prioridad: prioridad,
            day: d,
            orig: d,
            fija: fija,
            done: false,
            state: 'Pendiente',
            subtasksTotal: subtasks.length,
            subtasksReported: 0,
            subtasksApproved: 0,
            tipoActividad: tipoActividad,
            requierePlanAccion: requierePlanAccion,
            planAccionObligatorio: planAccionObligatorio,
            instrucciones: instrucciones,
            criteriosCumplimiento: criteriosCumplimiento,
          );
          createdInstances.add(inst);
          await _db.insertInstance(inst);
        }

        // Notificar al Admin de Planta correspondiente
        if (!skipNotification) {
          final plantName = _allPlants.where((p) => p.id == pId).map((p) => p.nombre).firstOrNull ?? pId;
          final plantAdmins = mergedUsers.values.where((u) => u.isPlantAdmin && (u.plantId == pId || pId == 'ALL')).toList();
          if (plantAdmins.isEmpty) {
            await _pushNotification(
              targetUserId: 'ALL',
              targetPlantId: pId,
              title: 'Nuevas Actividades de Super Admin · $plantName',
              body: 'El Super Admin asignó "$nombre" para $plantName. Asígnala a tu equipo en Corporativas.',
              type: 'corporate_assignment',
            );
          } else {
            for (final admin in plantAdmins) {
              await _pushNotification(
                targetUserId: admin.id,
                targetPlantId: pId,
                title: 'Nuevas Actividades de Super Admin · $plantName',
                body: 'El Super Admin asignó "$nombre" para $plantName. Asígnala a tu equipo en Corporativas.',
                type: 'corporate_assignment',
              );
            }
          }
        }
      }
    } else {
      for (final op in specificTargets) {
        if (op.isPlantAdmin) {
          for (final d in diasList) {
            final inst = ActivityInstance(
              activityId: actId,
              userId: 'UNASSIGNED',
              plantId: op.plantId,
              weekKey: _currentWeekKey,
              nombre: nombre,
              descripcion: descripcion,
              area: area,
              category: category,
              timeStart: timeStart,
              timeEnd: timeEnd,
              prioridad: prioridad,
              day: d,
              orig: d,
              fija: fija,
              done: false,
              state: 'Pendiente',
              subtasksTotal: subtasks.length,
              subtasksReported: 0,
              subtasksApproved: 0,
              tipoActividad: tipoActividad,
              requierePlanAccion: requierePlanAccion,
              planAccionObligatorio: planAccionObligatorio,
              instrucciones: instrucciones,
              criteriosCumplimiento: criteriosCumplimiento,
            );
            createdInstances.add(inst);
            await _db.insertInstance(inst);
          }

          if (!skipNotification) {
            final plantName = _allPlants.where((p) => p.id == op.plantId).map((p) => p.nombre).firstOrNull ?? op.plantId;
            await _pushNotification(
              targetUserId: op.id,
              targetPlantId: op.plantId,
              title: 'Nuevas Actividades de Super Admin · $plantName',
              body: 'El Super Admin asignó "$nombre" para $plantName. Asígnala a tu equipo en Corporativas.',
              type: 'corporate_assignment',
            );
          }
          continue;
        }
        for (final d in diasList) {
          final inst = ActivityInstance(
            activityId: actId,
            userId: op.id,
            plantId: op.plantId,
            weekKey: _currentWeekKey,
            nombre: nombre,
            descripcion: descripcion,
            area: area,
            category: category,
            timeStart: timeStart,
            timeEnd: timeEnd,
            prioridad: prioridad,
            day: d,
            orig: d,
            fija: fija,
            done: false,
            state: 'Pendiente',
            subtasksTotal: subtasks.length,
            subtasksReported: 0,
            subtasksApproved: 0,
            tipoActividad: tipoActividad,
            requierePlanAccion: requierePlanAccion,
            planAccionObligatorio: planAccionObligatorio,
            instrucciones: instrucciones,
            criteriosCumplimiento: criteriosCumplimiento,
          );
          createdInstances.add(inst);
          await _db.insertInstance(inst);
        }

        if (!skipNotification) {
          await _pushNotification(
            targetUserId: op.id,
            targetPlantId: op.plantId,
            title: 'Nueva Actividad Corporativa Asignada',
            body: 'El Super Admin te asignó la actividad: $nombre',
            type: 'corporate_assignment',
          );
        }
      }
    }

    await _syncNewActivityToCloud(act, actId, orderedSubtasks, createdInstances);

    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'DESPACHO_CORPORATIVO_GLOBAL',
      entity: 'ACTIVITY',
      entityId: actId,
      details: 'Actividad global "$nombre" ($tipoActividad) despachada a ${specificTargets.isEmpty ? resolvedPlants.join(", ") : "${specificTargets.length} colaboradores"}',
      timestamp: DateTime.now(),
    ));

    if (!skipRefresh) {
      await refreshData();
    }
  }

  /// Carga un paquete completo de Standard Work por código secreto (ej. YONNY / SW-YONNY)
  Future<({int created, int skipped})> loadStandardWorkPackByCode({
    required String code,
    required String plantId,
    String? targetUserId,
    void Function(int done, int total, String current)? onProgress,
  }) async {
    if (_currentUser == null || !_currentUser!.isSuperAdmin) {
      throw StateError('Solo el Super Admin puede cargar paquetes por código.');
    }
    final normalized = code.trim().toUpperCase();
    if (normalized != 'YONNY' && normalized != 'SW-YONNY') {
      throw ArgumentError('Código "$code" no reconocido. Usa YONNY o SW-YONNY.');
    }

    const pack = <({
      String nombre,
      String descripcion,
      String area,
      String category,
      String timeStart,
      String timeEnd,
      String dias,
      String tipo,
      String prioridad,
      bool reqPlan,
      List<String> pasos,
    })>[
      (
        nombre: 'Gemba Walk',
        descripcion: 'Recorrido diario en piso para verificar seguridad, 5S, equipos críticos y novedades del turno.',
        area: 'Operación y Ejecución',
        category: 'Operación y Ejecución',
        timeStart: '07:00',
        timeEnd: '07:30',
        dias: '1,2,3,4,5',
        tipo: 'ejecucion',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Verificar condiciones de seguridad y orden 5S', 'Revisar novedades operativas de máquinas y líneas'],
      ),
      (
        nombre: "Revisión de BI's / Cubos",
        descripcion: 'Revisión diaria de tableros BI y cubos de producción, desperdicio y eficiencia.',
        area: 'Administración',
        category: 'Administración',
        timeStart: '08:00',
        timeEnd: '08:30',
        dias: '1,2,3,4,5',
        tipo: 'ejecucion',
        prioridad: 'Alta',
        reqPlan: false,
        pasos: ['Revisar indicadores en BI / Cubos', 'Identificar desviaciones principales del turno'],
      ),
      (
        nombre: 'Tareas Pendientes, Aprobaciones y Correos',
        descripcion: 'Gestión diaria de pendientes, aprobaciones operativas, solicitudes y correos.',
        area: 'Administración',
        category: 'Administración',
        timeStart: '08:30',
        timeEnd: '09:00',
        dias: '1,2,3,4,5',
        tipo: 'ejecucion',
        prioridad: 'Media',
        reqPlan: false,
        pasos: ['Revisar correos y solicitudes prioritarias', 'Ejecutar aprobaciones pendientes'],
      ),
      (
        nombre: 'Reunión de Piso Operacional',
        descripcion: 'Reunión diaria de alineación operativa en piso con líderes y supervisores.',
        area: 'Operación y Ejecución',
        category: 'Operación y Ejecución',
        timeStart: '09:00',
        timeEnd: '09:30',
        dias: '1,2,3,4,5',
        tipo: 'registro',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Revisar cumplimiento del día anterior y seguridad', 'Definir prioridades del turno'],
      ),
      (
        nombre: 'Pre-Revisión de Mejoras y Proyectos',
        descripcion: 'Seguimiento semanal previo a comité de mejoras y proyectos de planta.',
        area: 'Proyectos y Mejora Continua',
        category: 'Proyectos y Mejora Continua',
        timeStart: '09:30',
        timeEnd: '10:00',
        dias: '3',
        tipo: 'registro',
        prioridad: 'Media',
        reqPlan: true,
        pasos: ['Revisar avance de proyectos de mejora', 'Validar bloqueos y próximos entregables'],
      ),
      (
        nombre: 'Semanal Poliolefina',
        descripcion: 'Revisión semanal de resultados y productividad de línea Poliolefina.',
        area: 'Resultados y Productividad',
        category: 'Resultados y Productividad',
        timeStart: '09:30',
        timeEnd: '10:00',
        dias: '4',
        tipo: 'registro',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Revisar OEE, merma y productividad Poliolefina', 'Acordar acciones correctivas'],
      ),
      (
        nombre: 'Revisión RMNC y Concesiones',
        descripcion: 'Revisión semanal de Reportes de Material No Conforme y concesiones de calidad.',
        area: 'Calidad e Inocuidad',
        category: 'Calidad e Inocuidad',
        timeStart: '09:30',
        timeEnd: '10:00',
        dias: '5',
        tipo: 'registro',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Revisar RMNC abiertos y concesiones vigentes', 'Definir cierre y responsables'],
      ),
      (
        nombre: 'Revisión Calidad Alertas y Reclamos',
        descripcion: 'Revisión de alertas de calidad, trazabilidad y reclamos de clientes.',
        area: 'Calidad e Inocuidad',
        category: 'Calidad e Inocuidad',
        timeStart: '10:00',
        timeEnd: '10:30',
        dias: '1',
        tipo: 'registro',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Analizar alertas y reclamos activos', 'Verificar eficacia de acciones'],
      ),
      (
        nombre: 'Capacidad y Productividad de Máquinas',
        descripcion: 'Análisis de capacidad instalada, cuellos de botella y productividad de máquinas.',
        area: 'Resultados y Productividad',
        category: 'Resultados y Productividad',
        timeStart: '10:00',
        timeEnd: '10:30',
        dias: '2',
        tipo: 'ejecucion',
        prioridad: 'Media',
        reqPlan: false,
        pasos: ['Evaluar velocidad y disponibilidad por máquina', 'Documentar oportunidades de mejora'],
      ),
      (
        nombre: 'Revisión de Desarrollos de Productos POF',
        descripcion: 'Seguimiento semanal a pruebas y desarrollos de productos POF.',
        area: 'Proyectos y Mejora Continua',
        category: 'Proyectos y Mejora Continua',
        timeStart: '10:00',
        timeEnd: '10:30',
        dias: '3',
        tipo: 'registro',
        prioridad: 'Media',
        reqPlan: true,
        pasos: ['Revisar estado de ensayos POF', 'Validar parámetros y próximos pasos'],
      ),
      (
        nombre: '1:1 Alberto',
        descripcion: 'Sesión semanal 1:1 de seguimiento operativo y liderazgo con Alberto.',
        area: 'Liderazgo y Personas',
        category: 'Liderazgo y Personas',
        timeStart: '10:00',
        timeEnd: '10:30',
        dias: '5',
        tipo: 'registro',
        prioridad: 'Media',
        reqPlan: true,
        pasos: ['Revisar KPIs y pendientes de la semana', 'Acordar compromisos y soporte'],
      ),
      (
        nombre: 'Desarrollo de Competencias Operacionales',
        descripcion: 'Seguimiento a formación técnica, entrenamiento y desarrollo de competencias del equipo.',
        area: 'Liderazgo y Personas',
        category: 'Liderazgo y Personas',
        timeStart: '10:30',
        timeEnd: '11:00',
        dias: '2,3,4,5',
        tipo: 'ejecucion',
        prioridad: 'Media',
        reqPlan: false,
        pasos: ['Verificar avance de matriz de competencias', 'Registrar entrenamientos en piso'],
      ),
      (
        nombre: '1:1 Geisson',
        descripcion: 'Sesión semanal 1:1 de seguimiento con Geisson.',
        area: 'Liderazgo y Personas',
        category: 'Liderazgo y Personas',
        timeStart: '11:30',
        timeEnd: '12:00',
        dias: '2',
        tipo: 'registro',
        prioridad: 'Media',
        reqPlan: true,
        pasos: ['Revisar pendientes y proyectos asignados', 'Definir compromisos'],
      ),
      (
        nombre: '1:1 Naren',
        descripcion: 'Sesión semanal 1:1 de seguimiento con Naren.',
        area: 'Liderazgo y Personas',
        category: 'Liderazgo y Personas',
        timeStart: '11:30',
        timeEnd: '12:00',
        dias: '3',
        tipo: 'registro',
        prioridad: 'Media',
        reqPlan: true,
        pasos: ['Revisar pendientes del área', 'Definir compromisos'],
      ),
      (
        nombre: '1:1 Emily',
        descripcion: 'Sesión semanal 1:1 de seguimiento con Emily.',
        area: 'Liderazgo y Personas',
        category: 'Liderazgo y Personas',
        timeStart: '11:30',
        timeEnd: '12:00',
        dias: '4',
        tipo: 'registro',
        prioridad: 'Media',
        reqPlan: true,
        pasos: ['Revisar pendientes del área', 'Definir compromisos'],
      ),
      (
        nombre: 'Semanal General Gerencia JD',
        descripcion: 'Reunión semanal general con Gerencia JD.',
        area: 'Resultados y Productividad',
        category: 'Resultados y Productividad',
        timeStart: '12:00',
        timeEnd: '12:30',
        dias: '1',
        tipo: 'registro',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Presentar resultados de planta Extrusa', 'Registrar acuerdos gerenciales'],
      ),
      (
        nombre: 'Revisar Planes de Acción Seguridad',
        descripcion: 'Revisión semanal de cierre y avance de planes de acción de Seguridad / SST.',
        area: 'Seguridad',
        category: 'Seguridad',
        timeStart: '12:00',
        timeEnd: '12:30',
        dias: '3',
        tipo: 'ejecucion',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Verificar puntos críticos de SST', 'Validar fechas de cierre de planes'],
      ),
      (
        nombre: 'Adherencia al Plan de Producción',
        descripcion: 'Control diario de adherencia al programa de producción y cumplimiento de órdenes.',
        area: 'Operación y Ejecución',
        category: 'Operación y Ejecución',
        timeStart: '13:30',
        timeEnd: '14:00',
        dias: '1,2,3,4,5',
        tipo: 'ejecucion',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Comparar producción real vs programada', 'Documentar causas de desviación'],
      ),
      (
        nombre: '1:1 Edwin',
        descripcion: 'Sesión semanal 1:1 de seguimiento con Edwin.',
        area: 'Liderazgo y Personas',
        category: 'Liderazgo y Personas',
        timeStart: '14:00',
        timeEnd: '14:30',
        dias: '4',
        tipo: 'registro',
        prioridad: 'Media',
        reqPlan: true,
        pasos: ['Revisar pendientes y KPIs', 'Definir acuerdos'],
      ),
      (
        nombre: '1:1 JJ - YL',
        descripcion: 'Sesión semanal 1:1 entre Javier Julio y Yonny López.',
        area: 'Liderazgo y Personas',
        category: 'Liderazgo y Personas',
        timeStart: '14:00',
        timeEnd: '14:30',
        dias: '5',
        tipo: 'registro',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Revisar indicadores semanales de Extrusa', 'Alinear prioridades estratégicas'],
      ),
      (
        nombre: 'Revisión Semanal Extrusa Gerencia JD',
        descripcion: 'Revisión semanal específica de Planta Extrusa con Gerencia JD.',
        area: 'Resultados y Productividad',
        category: 'Resultados y Productividad',
        timeStart: '14:30',
        timeEnd: '15:00',
        dias: '1',
        tipo: 'registro',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Presentar KPIs semanales de Extrusa', 'Registrar compromisos'],
      ),
      (
        nombre: 'Avance Plan de Mantto EXTRUSA',
        descripcion: 'Seguimiento semanal al plan de mantenimiento preventivo y correctivo de Extrusa.',
        area: 'Proyectos y Mejora Continua',
        category: 'Proyectos y Mejora Continua',
        timeStart: '14:30',
        timeEnd: '15:00',
        dias: '3',
        tipo: 'registro',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Revisar cumplimiento de mantenimientos programados', 'Priorizar equipos críticos'],
      ),
      (
        nombre: 'Semanal Inocuidad',
        descripcion: 'Comité semanal de Inocuidad y BRC de Planta Extrusa.',
        area: 'Calidad e Inocuidad',
        category: 'Calidad e Inocuidad',
        timeStart: '14:30',
        timeEnd: '15:30',
        dias: '4',
        tipo: 'registro',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Revisar hallazgos de inocuidad y BRC', 'Definir acciones preventivas'],
      ),
      (
        nombre: 'Confiabilidad de Equipos Críticos',
        descripcion: 'Revisión semanal de confiabilidad, paros y disponibilidad de equipos críticos.',
        area: 'Resultados y Productividad',
        category: 'Resultados y Productividad',
        timeStart: '14:30',
        timeEnd: '15:00',
        dias: '5',
        tipo: 'ejecucion',
        prioridad: 'Alta',
        reqPlan: true,
        pasos: ['Revisar fallas recurrentes de equipos críticos', 'Validar acciones de confiabilidad'],
      ),
      (
        nombre: 'Revisión Agenda Próximo Día',
        descripcion: 'Cierre diario de jornada y preparación de agenda operativa del día siguiente.',
        area: 'Administración',
        category: 'Administración',
        timeStart: '15:45',
        timeEnd: '16:00',
        dias: '1,2,4,5',
        tipo: 'ejecucion',
        prioridad: 'Media',
        reqPlan: false,
        pasos: ['Verificar pendientes del día', 'Organizar prioridades del día siguiente'],
      ),
    ];

    final existingNames = _activities
        .where((a) => a.plantId == plantId || a.plantId == 'ALL')
        .map((a) => a.nombre.trim().toLowerCase())
        .toSet();

    int created = 0;
    int skipped = 0;

    for (int i = 0; i < pack.length; i++) {
      final item = pack[i];
      onProgress?.call(i + 1, pack.length, item.nombre);
      if (existingNames.contains(item.nombre.trim().toLowerCase())) {
        skipped++;
        continue;
      }

      final subtasks = [
        for (int idx = 0; idx < item.pasos.length; idx++)
          ActivitySubtaskModel(
            activityId: 0,
            orden: idx + 1,
            nombre: item.pasos[idx],
            esObligatoria: true,
            requiereFoto: false,
            requiereComentario: false,
          ),
      ];

      final isDaily = item.dias.split(',').length >= 4;
      final isFixed = isDaily || item.tipo == 'registro';
      final lowName = item.nombre.toLowerCase();
      final freq = isDaily
          ? 'diaria'
          : (lowName.contains('capacidad y productividad')
              ? 'quincenal'
              : ((lowName.contains('alertas y reclamos') ||
                      lowName.contains('global safety') ||
                      lowName.contains('informe de indicadores'))
                  ? 'mensual'
                  : 'semanal'));

      await dispatchCorporateActivity(
        nombre: item.nombre,
        descripcion: item.descripcion,
        area: item.area,
        category: item.category,
        timeStart: item.timeStart,
        timeEnd: item.timeEnd,
        fija: isFixed,
        dias: item.dias,
        prioridad: item.prioridad,
        subtasks: subtasks,
        tipoActividad: item.tipo,
        requierePlanAccion: item.reqPlan,
        planAccionObligatorio: false,
        frecuencia: freq,
        semanaMes: 1,
        anchorWeekKey: _currentWeekKey,
        targetPlantIds: [plantId],
        targetUserIds: (targetUserId != null && targetUserId != 'ALL') ? [targetUserId] : null,
        skipRefresh: true,
        skipNotification: true,
      );
      created++;
    }

    if (created > 0) {
      final plantName = _allPlants.where((p) => p.id == plantId).map((p) => p.nombre).firstOrNull ?? plantId;
      final plantAdmins = _allUsers.where((u) => u.isPlantAdmin && u.plantId == plantId).toList();
      if (targetUserId != null && targetUserId != 'ALL') {
        await _pushNotification(
          targetUserId: targetUserId,
          targetPlantId: plantId,
          title: 'Paquete Standard Work Asignado · $plantName',
          body: 'El Super Admin cargó $created rutinas del Weekly Review para $plantName.',
          type: 'corporate_assignment',
        );
      } else if (plantAdmins.isEmpty) {
        await _pushNotification(
          targetUserId: 'ALL',
          targetPlantId: plantId,
          title: 'Paquete Standard Work Asignado · $plantName',
          body: 'El Super Admin cargó $created rutinas del Weekly Review para $plantName. Asígnalas a tu equipo en Corporativas.',
          type: 'corporate_assignment',
        );
      } else {
        for (final admin in plantAdmins) {
          await _pushNotification(
            targetUserId: admin.id,
            targetPlantId: plantId,
            title: 'Paquete Standard Work Asignado · $plantName',
            body: 'El Super Admin cargó $created rutinas del Weekly Review para $plantName. Asígnalas a tu equipo en Corporativas.',
            type: 'corporate_assignment',
          );
        }
      }
    }

    await refreshData();
    return (created: created, skipped: skipped);
  }

  // --- ADMINISTRADOR DE PLANTA ---

  /// Crea un supervisor local para su planta
  Future<void> createSupervisor({
    required String id,
    required String cedula,
    required String nombre,
    required String cargo,
    required String area,
    required String email,
    required String pin,
  }) async {
    if (_currentUser == null || !_currentUser!.isPlantAdmin) return;

    final initials = nombre.split(' ').map((p) => p.isNotEmpty ? p[0] : '').take(2).join().toUpperCase();

    final sup = UserProfile(
      id: id,
      cedula: cedula,
      nombre: nombre,
      cargo: cargo,
      area: area,
      iniciales: initials.isNotEmpty ? initials : 'SP',
      email: email,
      activo: true,
      fechaRegistro: '2026-10-01',
      rol: 'supervisor',
      plantId: _currentUser!.plantId,
      pin: pin,
    );

    await _db.saveUser(sup);
    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'CREAR_SUPERVISOR',
      entity: 'USER',
      details: 'Supervisor ${sup.nombre} creado para planta ${_currentUser!.plantId}',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  /// Crea un operador para su planta
  Future<void> createOperator({
    required String id,
    required String cedula,
    required String nombre,
    required String cargo,
    required String area,
    required String email,
  }) async {
    if (_currentUser == null || !_currentUser!.isPlantAdmin) return;

    final initials = nombre.split(' ').map((p) => p.isNotEmpty ? p[0] : '').take(2).join().toUpperCase();

    final op = UserProfile(
      id: id,
      cedula: cedula,
      nombre: nombre,
      cargo: cargo,
      area: area,
      iniciales: initials.isNotEmpty ? initials : 'OP',
      email: email,
      activo: true,
      fechaRegistro: '2026-10-01',
      rol: 'operador',
      plantId: _currentUser!.plantId,
      pin: '',
    );

    await _db.saveUser(op);
    try {
      await ApiClient.instance.post('/users', {
          'id': op.id,
          'cedula': op.cedula,
          'nombre': op.nombre,
          'cargo': op.cargo,
          'area': op.area,
          'email': op.email,
          'rol': op.rol,
          'plantId': op.plantId,
          'pin': op.pin,
        });
      } catch (e) {
        debugPrint('Error sincronizando operador con nube: $e');
      }
    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'CREAR_OPERADOR',
      entity: 'USER',
      details: 'Operador ${op.nombre} registrado en planta ${_currentUser!.plantId}',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  /// Diseña y crea una actividad para un operador de su planta respetando el límite de capacidad
  Future<void> createPlantActivity({
    required String userId,
    required String nombre,
    required String descripcion,
    required String area,
    required String category,
    required String timeStart,
    required String timeEnd,
    required bool fija,
    required String dias,
    required List<ActivitySubtaskModel> subtasks,
    String tipoActividad = 'ejecucion',
    bool requierePlanAccion = false,
    bool planAccionObligatorio = false,
    String instrucciones = '',
    String criteriosCumplimiento = '',
    String frecuencia = 'semanal',
    int semanaMes = 1,
  }) async {
    if (_currentUser == null || !_currentUser!.isPlantAdmin) return;

    // Validación de límite de capacidad (Base 2 para Admin de Planta + adicionales aprobadas)
    final localCount = _activities.where((a) => a.plantId == _currentUser!.plantId && !a.esGlobal).length;
    final approvedExtra = _extraTaskRequests.where((r) => r.plantId == _currentUser!.plantId && r.estado == 'Aprobada').length;
    final maxAllowed = 2 + approvedExtra;
    if (localCount >= maxAllowed) {
      throw StateError('Has alcanzado el límite de capacidad de creación ($maxAllowed actividades locales). Debes solicitar una ampliación de capacidad al Super Admin.');
    }

    final act = ActivityModel(
      plantId: _currentUser!.plantId,
      userId: userId,
      nombre: nombre,
      descripcion: descripcion,
      area: area,
      category: category,
      timeStart: timeStart,
      timeEnd: timeEnd,
      fija: fija,
      dias: dias,
      prioridad: 'Alta',
      reqFoto: subtasks.any((s) => s.requiereFoto),
      reqMedicion: subtasks.any((s) => s.requiereMedicion),
      reqComentario: subtasks.any((s) => s.requiereComentario),
      esGlobal: false,
      tipoActividad: tipoActividad,
      requierePlanAccion: requierePlanAccion,
      planAccionObligatorio: planAccionObligatorio,
      instrucciones: instrucciones,
      criteriosCumplimiento: criteriosCumplimiento,
      frecuencia: frecuencia,
      semanaMes: semanaMes,
      anchorWeekKey: _currentWeekKey,
    );

    final actId = await _db.insertActivity(act);

    // Guardar subtareas
    final orderedSubtasks = <ActivitySubtaskModel>[];
    for (int i = 0; i < subtasks.length; i++) {
      final s = subtasks[i].copyWith(activityId: actId, orden: i + 1);
      orderedSubtasks.add(s);
      await _db.insertSubtask(s);
    }

    // Generar instancias
    final diasList = dias.split(',').map((s) => int.parse(s.trim())).toList();
    final createdInstances = <ActivityInstance>[];
    for (final d in diasList) {
      final inst = ActivityInstance(
        activityId: actId,
        userId: userId,
        plantId: _currentUser!.plantId,
        weekKey: _currentWeekKey,
        nombre: nombre,
        descripcion: descripcion,
        area: area,
        category: category,
        timeStart: timeStart,
        timeEnd: timeEnd,
        prioridad: 'Alta',
        day: d,
        orig: d,
        fija: fija,
        done: false,
        state: 'Pendiente',
        subtasksTotal: subtasks.length,
        subtasksReported: 0,
        subtasksApproved: 0,
        tipoActividad: tipoActividad,
        requierePlanAccion: requierePlanAccion,
        planAccionObligatorio: planAccionObligatorio,
        instrucciones: instrucciones,
        criteriosCumplimiento: criteriosCumplimiento,
      );
      createdInstances.add(inst);
      await _db.insertInstance(inst);
    }

    await _syncNewActivityToCloud(act, actId, orderedSubtasks, createdInstances);

    // Notificar al operador asignado (local + nube)
    await _pushNotification(
      targetUserId: userId,
      targetPlantId: _currentUser!.plantId,
      title: 'Nueva Actividad Asignada',
      body: 'Se ha programado la actividad "$nombre" en tu estándar operativo.',
      type: 'assignment',
    );

    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'CREAR_ACTIVIDAD_PLANTA',
      entity: 'ACTIVITY',
      entityId: actId,
      details: 'Actividad "$nombre" ($tipoActividad) asignada a $userId por el Admin de Planta',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  // --- OPERADOR / COLABORADOR ---

  /// Reporta la ejecución de una subtarea con evidencia fotográfica y comentario
  Future<void> reportSubtaskExecution({
    required int instanceId,
    required int subtaskId,
    String? photoPath,
    String? comment,
    double? measuredValue,
  }) async {
    if (_currentUser == null) return;

    final exec = SubtaskExecutionModel(
      subtaskId: subtaskId,
      instanceId: instanceId,
      userId: _currentUser!.id,
      reportada: true,
      aprobada: false,
      fotoPath: photoPath,
      comentario: comment,
      valorMedido: measuredValue,
      fechaReporte: DateTime.now(),
    );

    await _db.saveSubtaskExecution(exec);
    final instance = _instances.firstWhere((i) => i.id == instanceId);

    if (await _hasCloudToken()) {
      try {
        await ApiClient.instance.post('/subtask-executions', {
          'subtaskId': _remoteSubtaskIds[subtaskId] ?? '$subtaskId',
          'instanceId': _remoteInstanceIds[instanceId] ?? '$instanceId',
          'activityId': _remoteActivityIds[instance.activityId] ?? '${instance.activityId}',
          'plantId': instance.plantId,
          'fotoPath': photoPath,
          'comentario': comment,
          'valorMedido': measuredValue,
        });
      } catch (e) {
        debugPrint('Error reportando subtarea cloud: $e');
      }
    }

    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'REPORTE_SUBTAREA',
      entity: 'SUBTASK',
      entityId: subtaskId,
      details: 'Evidencia reportada para instancia $instanceId: ${comment ?? ""}',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  /// Solicita reprogramación justificada para una actividad flexible
  Future<bool> requestReprogramming({
    required int instanceId,
    required int toDay,
    required String motivo,
    String? timeStart,
    String? timeEnd,
  }) async {
    if (_currentUser == null) return false;
    final instance = _instances.firstWhere((i) => i.id == instanceId);

    if (instance.fija) {
      // Actividades fijas no pueden ser reprogramadas
      return false;
    }

    final newStart = (timeStart != null && timeStart.trim().isNotEmpty) ? timeStart.trim() : instance.timeStart;
    final newEnd = (timeEnd != null && timeEnd.trim().isNotEmpty) ? timeEnd.trim() : instance.timeEnd;

    await _db.updateInstanceDay(
      instanceId,
      toDay,
      motivo,
      timeStart: newStart,
      timeEnd: newEnd,
    );

    try {
      final rId = _remoteInstanceIds[instanceId];
      if (rId != null && await _hasCloudToken()) {
        await ApiClient.instance.put('/activities/instances/$rId', {
          'day': toDay,
          'orig': instance.orig ?? instance.day,
          'timeStart': newStart,
          'timeEnd': newEnd,
          'fija': instance.fija,
          'userId': instance.userId,
          'plantId': instance.plantId,
          'done': instance.done,
          'state': 'Reprogramada',
          'observaciones': instance.observaciones,
          'motivoNoRealizada': motivo,
          'subtasksTotal': instance.subtasksTotal,
          'subtasksReported': instance.subtasksReported,
          'subtasksApproved': instance.subtasksApproved,
        });
      }
    } catch (e) {
      debugPrint('Error reprogramando instancia cloud: $e');
    }

    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'SOLICITUD_REPROGRAMACION',
      entity: 'INSTANCE',
      entityId: instanceId,
      details: 'Reprogramada de día ${instance.day} a día $toDay ($newStart-$newEnd). Motivo: $motivo',
      timestamp: DateTime.now(),
    ));

    await refreshData();
    return true;
  }

  /// Permite que cualquier colaborador defina o ajuste el horario de su actividad asignada
  Future<void> updateInstanceSchedule({
    required int instanceId,
    required String timeStart,
    required String timeEnd,
  }) async {
    final idx = _instances.indexWhere((i) => i.id == instanceId);
    if (idx == -1) return;
    final inst = _instances[idx];
    final updated = inst.copyWith(timeStart: timeStart.trim(), timeEnd: timeEnd.trim());
    await _db.updateInstance(updated);

    try {
      final rId = _remoteInstanceIds[instanceId];
      if (rId != null && await _hasCloudToken()) {
        await ApiClient.instance.put(
          '/activities/instances/$rId',
          _instanceToCloudMap(updated, remoteActivityId: _remoteActivityIds[inst.activityId]),
        );
      }
    } catch (e) {
      debugPrint('Error actualizando horario instancia cloud: $e');
    }

    await refreshData();
  }

  /// Completa una actividad validando evidencias y plan de acción obligatorio previo al cierre
  Future<String?> completeActivityInstance({
    required int instanceId,
    String? observaciones,
    String? fotoPath,
  }) async {
    final instance = _instances.firstWhere((i) => i.id == instanceId);

    // 1. Validación fundamental: Plan de acción obligatorio
    if (instance.planAccionObligatorio) {
      final relatedPlan = _proPlans.firstWhere(
        (p) => p.activityInstanceId == instanceId || (p.activityId != null && p.activityId == instance.activityId),
        orElse: () => ProPlanModel(
          id: -1,
          plantId: '',
          plan: '',
          responsable: '',
          area: '',
          fechaCompromiso: '',
          creadoPor: '',
          fechaCreacion: DateTime.now(),
        ),
      );

      final isFulfilled = relatedPlan.id != -1 && (relatedPlan.estado == 'Cumplido' || relatedPlan.porcentajeAvance >= 1.0);
      if (!isFulfilled) {
        return 'Para completar esta actividad debes diligenciar y cumplir el plan de acción obligatorio asociado.';
      }
    }

    final obsFinal = [
      if (observaciones != null && observaciones.trim().isNotEmpty) observaciones.trim(),
      if (fotoPath != null && fotoPath.trim().isNotEmpty) '[Foto Evidencia: $fotoPath]',
    ].join(' · ');

    await _db.updateInstanceStatus(instanceId, true, state: 'Reportada', obs: obsFinal.isNotEmpty ? obsFinal : null);
    try {
      final rId = _remoteInstanceIds[instanceId];
      if (rId != null && await _hasCloudToken()) {
        final query = obsFinal.isNotEmpty ? '?observaciones=${Uri.encodeComponent(obsFinal)}' : '';
        await ApiClient.instance.patch('/activities/instances/$rId/complete$query');
      }
    } catch (e) {
      debugPrint('Error completando instancia cloud: $e');
    }

    await _db.logAudit(AuditLogModel(
      userId: _currentUser?.id ?? 'OPERADOR',
      action: 'COMPLETAR_ACTIVIDAD',
      entity: 'INSTANCE',
      entityId: instanceId,
      details: 'Actividad "${instance.nombre}" finalizada por ${_currentUser?.nombre ?? "Usuario"}${fotoPath != null ? " con evidencia fotográfica" : ""}',
      timestamp: DateTime.now(),
    ));

    await refreshData();
    return null; // Éxito
  }

  /// Revierte una actividad completada a estado Pendiente (por error al marcarla)
  Future<void> reopenActivityInstance(int instanceId) async {
    final idx = _instances.indexWhere((i) => i.id == instanceId);
    final prev = idx != -1 ? _instances[idx] : null;
    if (idx != -1) {
      _instances[idx] = _instances[idx].copyWith(done: false, state: 'Pendiente');
      notifyListeners();
    }
    await _db.updateInstanceStatus(instanceId, false, state: 'Pendiente');
    final rId = _remoteInstanceIds[instanceId];
    if (rId != null && await _hasCloudToken()) {
      try {
        await ApiClient.instance.patch('/activities/instances/$rId/reopen');
      } catch (e) {
        if (prev != null && idx != -1) {
          _instances[idx] = prev;
          notifyListeners();
        }
        await _db.updateInstanceStatus(instanceId, prev?.done ?? true, state: prev?.state ?? 'Reportada');
        rethrow;
      }
    }
    await _db.logAudit(AuditLogModel(
      userId: _currentUser?.id ?? 'OPERADOR',
      action: 'REABRIR_ACTIVIDAD',
      entity: 'INSTANCE',
      entityId: instanceId,
      details: 'Actividad revertida a Pendiente por ${_currentUser?.nombre ?? "Usuario"}',
      timestamp: DateTime.now(),
    ));
    await refreshData();
  }

  /// Diligencia y envía un registro de información o reunión
  Future<void> submitMeetingRecord({
    required int instanceId,
    required String titulo,
    required String fecha,
    required String descripcion,
    required String participantes,
    required String observaciones,
    required String compromisos,
    required String responsablesCompromisos,
    required String fechaCumplimientoCompromisos,
    String? fotoOAdjuntoPath,
  }) async {
    if (_currentUser == null) return;
    final instance = _instances.firstWhere((i) => i.id == instanceId);

    final record = MeetingRecordModel(
      instanceId: instanceId,
      activityId: instance.activityId,
      plantId: instance.plantId,
      usuarioId: _currentUser!.id,
      usuarioNombre: _currentUser!.nombre,
      titulo: titulo,
      fecha: fecha,
      descripcion: descripcion,
      participantes: participantes,
      observaciones: observaciones,
      compromisos: compromisos,
      responsablesCompromisos: responsablesCompromisos,
      fechaCumplimientoCompromisos: fechaCumplimientoCompromisos,
      fotoOAdjuntoPath: fotoOAdjuntoPath,
      fechaRegistro: DateTime.now(),
    );

    await _db.insertMeetingRecord(record);
    final obsSummary = 'Registro: $titulo${participantes.isNotEmpty ? " · Asistentes: $participantes" : ""}';
    await _db.updateInstanceStatus(instanceId, true, state: 'Reportada', obs: obsSummary);
    try {
      final rId = _remoteInstanceIds[instanceId];
      if (await _hasCloudToken()) {
        await ApiClient.instance.post('/meeting-records', {
          'instanceId': rId ?? '$instanceId',
          'activityId': _remoteActivityIds[instance.activityId] ?? '${instance.activityId}',
          'plantId': instance.plantId,
          'titulo': titulo,
          'fecha': fecha,
          'descripcion': descripcion,
          'participantes': participantes,
          'observaciones': observaciones,
          'compromisos': compromisos,
          'responsablesCompromisos': responsablesCompromisos,
          'fechaCumplimientoCompromisos': fechaCumplimientoCompromisos,
          'fotoOAdjuntoPath': fotoOAdjuntoPath,
        });
        if (rId != null) {
          final query = '?observaciones=${Uri.encodeComponent(obsSummary)}';
          await ApiClient.instance.patch('/activities/instances/$rId/complete$query');
        }
      }
    } catch (e) {
      debugPrint('Error guardando registro de reunión cloud: $e');
    }

    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'REGISTRO_INFORMACION_REUNION',
      entity: 'MEETING_RECORD',
      entityId: instanceId,
      details: 'Registro "$titulo" diligenciado por ${_currentUser!.nombre}',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  /// Consulta el registro informativo de una instancia
  Future<MeetingRecordModel?> getMeetingRecordForInstance(int instanceId) async {
    final cached = _meetingRecords.where((m) => m.instanceId == instanceId);
    if (cached.isNotEmpty) return cached.first;
    if (await _hasCloudToken()) {
      try {
        final rInstId = _remoteInstanceIds[instanceId] ?? '$instanceId';
        final res = await _safeCloudGet('/meeting-records?instanceId=$rInstId');
        if (res is List && res.isNotEmpty && res.first is Map) {
          final m = Map<String, dynamic>.from(res.first as Map);
          return MeetingRecordModel(
            id: _stableIntId(m['id']?.toString() ?? rInstId),
            instanceId: instanceId,
            activityId: int.tryParse(m['activityId']?.toString() ?? '') ?? _stableIntId(m['activityId']?.toString() ?? ''),
            plantId: m['plantId']?.toString() ?? '',
            usuarioId: m['usuarioId']?.toString() ?? '',
            usuarioNombre: m['usuarioNombre']?.toString() ?? '',
            titulo: m['titulo']?.toString() ?? '',
            fecha: m['fecha']?.toString() ?? '',
            descripcion: m['descripcion']?.toString() ?? '',
            participantes: m['participantes']?.toString() ?? '',
            observaciones: m['observaciones']?.toString() ?? '',
            compromisos: m['compromisos']?.toString() ?? '',
            responsablesCompromisos: m['responsablesCompromisos']?.toString() ?? '',
            fechaCumplimientoCompromisos: m['fechaCumplimientoCompromisos']?.toString() ?? '',
            fotoOAdjuntoPath: m['fotoOAdjuntoPath']?.toString(),
            fechaRegistro: m['fechaRegistro'] != null
                ? DateTime.tryParse(m['fechaRegistro'].toString())?.toLocal() ?? DateTime.now()
                : DateTime.now(),
          );
        }
      } catch (_) {}
    }
    return await _db.getMeetingRecordForInstance(instanceId);
  }

  /// Crea un plan de acción formal
  Future<int> createProPlan({
    required String plantId,
    required String plan,
    required String responsable,
    required String area,
    required String fechaCompromiso,
    int? activityInstanceId,
    int? activityId,
    String? activityNombre,
    String? descripcionSituacion,
    String? comentarios,
    double porcentajeAvance = 0.0,
    bool requiereRevision = false,
  }) async {
    final estado = porcentajeAvance >= 1.0 ? 'Cumplido' : (porcentajeAvance > 0 ? 'En Proceso' : 'Pendiente');
    final newPlan = ProPlanModel(
      plantId: plantId,
      plan: plan,
      responsable: responsable,
      area: area,
      fechaCompromiso: fechaCompromiso,
      estado: estado,
      porcentajeAvance: porcentajeAvance,
      comentarios: comentarios ?? '',
      creadoPor: _currentUser?.id ?? 'Admin',
      fechaCreacion: DateTime.now(),
      activityInstanceId: activityInstanceId,
      activityId: activityId,
      activityNombre: activityNombre,
      descripcionSituacion: descripcionSituacion,
      requiereRevision: requiereRevision,
    );

    final id = await _db.insertProPlan(newPlan);
    try {
      if (await _hasCloudToken()) {
        final created = await ApiClient.instance.post('/action-plans', {
          'plantId': newPlan.plantId,
          'plan': newPlan.plan,
          'responsable': newPlan.responsable,
          'area': newPlan.area,
          'fechaCompromiso': newPlan.fechaCompromiso,
          'estado': newPlan.estado,
          'porcentajeAvance': newPlan.porcentajeAvance,
          'comentarios': newPlan.comentarios,
          'evidencia': newPlan.evidencia,
          'creadoPor': newPlan.creadoPor,
          'activityId': activityId != null ? (_remoteActivityIds[activityId] ?? '$activityId') : null,
          'activityInstanceId': activityInstanceId != null ? (_remoteInstanceIds[activityInstanceId] ?? '$activityInstanceId') : null,
          'activityNombre': newPlan.activityNombre,
          'descripcionSituacion': newPlan.descripcionSituacion,
          'requiereRevision': newPlan.requiereRevision,
        });
        if (created is Map && created['id'] != null) {
          final rId = created['id'].toString();
          _remotePlanIds[_stableIntId(rId)] = rId;
        }
      }
    } catch (e) {
      debugPrint('Error creando plan cloud: $e');
    }
    if (_currentUser != null && !_currentUser!.isPlantAdmin && !_currentUser!.isSuperAdmin) {
      final plantAdmins = _allUsers.where((u) => u.isPlantAdmin && u.plantId == plantId).toList();
      for (final admin in plantAdmins) {
        await _pushNotification(
          targetUserId: admin.id,
          targetPlantId: plantId,
          title: 'Nuevo Plan de Acción · ${_currentUser!.nombre}',
          body: '${_currentUser!.nombre} registró el plan: "$plan" (Resp: $responsable).',
          type: 'assignment',
        );
      }
    }
    await refreshData();
    return id;
  }

  /// Actualiza avance y estado de un plan de acción
  Future<void> updateProPlanStatus({
    required int planId,
    required String nuevoEstado,
    double? porcentajeAvance,
    String? evidencia,
    String? comentarios,
  }) async {
    final idx = _proPlans.indexWhere((p) => p.id == planId);
    if (idx != -1) {
      final current = _proPlans[idx];
      final updated = current.copyWith(
        estado: nuevoEstado,
        porcentajeAvance: porcentajeAvance ?? current.porcentajeAvance,
        evidencia: evidencia ?? current.evidencia,
        comentarios: comentarios ?? current.comentarios,
      );
      await _db.updateProPlan(updated);
      try {
        final rId = _remotePlanIds[planId];
        if (rId != null && await _hasCloudToken()) {
          final obs = comentarios ?? updated.comentarios ?? '';
          final pct = updated.porcentajeAvance;
          final ev = updated.evidencia ?? '';
          await ApiClient.instance.patch(
            '/action-plans/$rId/status?estado=${Uri.encodeComponent(nuevoEstado)}&observaciones=${Uri.encodeComponent(obs)}&porcentajeAvance=$pct&evidencia=${Uri.encodeComponent(ev)}',
          );
        }
      } catch (e) {
        debugPrint('Error actualizando plan cloud: $e');
      }
      await refreshData();
    }
  }

  // --- SUPERVISOR ---

  /// Obtiene las ejecuciones de subtareas para una instancia específica (desde MongoDB si hay sesión cloud)
  Future<List<SubtaskExecutionModel>> getSubtaskExecutionsForInstance(int instanceId) async {
    if (await _hasCloudToken()) {
      try {
        final rInstId = _remoteInstanceIds[instanceId] ?? '$instanceId';
        final res = await _safeCloudGet('/subtask-executions?instanceId=$rInstId');
        if (res is List) {
          final list = <SubtaskExecutionModel>[];
          for (final item in res.whereType<Map>()) {
            final m = Map<String, dynamic>.from(item);
            final rId = m['id']?.toString() ?? '';
            final intId = _stableIntId(rId);
            if (rId.isNotEmpty) _remoteSubtaskExecutionIds[intId] = rId;
            final rSubId = m['subtaskId']?.toString() ?? '';
            final matchedSubId = _remoteSubtaskIds.entries
                .where((e) => e.value == rSubId)
                .map((e) => e.key)
                .firstOrNull;
            list.add(SubtaskExecutionModel(
              id: intId,
              subtaskId: matchedSubId ?? int.tryParse(rSubId) ?? _stableIntId(rSubId),
              instanceId: instanceId,
              userId: m['userId']?.toString() ?? '',
              reportada: m['reportada'] == true,
              aprobada: m['aprobada'] == true,
              fotoPath: m['fotoPath']?.toString(),
              comentario: m['comentario']?.toString(),
              valorMedido: (m['valorMedido'] as num?)?.toDouble(),
              fechaReporte: m['fechaReporte'] != null ? DateTime.tryParse(m['fechaReporte'].toString())?.toLocal() : null,
              fechaValidacion: m['fechaValidacion'] != null ? DateTime.tryParse(m['fechaValidacion'].toString())?.toLocal() : null,
              revisorId: m['revisorId']?.toString(),
              motivoRechazo: m['motivoRechazo']?.toString(),
            ));
          }
          return list;
        }
      } catch (e) {
        debugPrint('Error cargando ejecuciones de subtarea por instancia cloud: $e');
      }
    }
    return await _db.getSubtaskExecutionsForInstance(instanceId);
  }

  /// Obtiene las evidencias de piso para revisión del supervisor
  Future<List<SubtaskExecutionModel>> getPendingReviewsForPlant() async {
    if (_currentUser == null || (!_currentUser!.isSupervisor && !_currentUser!.isPlantAdmin && !_currentUser!.isSuperAdmin)) {
      return [];
    }
    if (await _hasCloudToken()) {
      try {
        final query = _currentUser!.isSuperAdmin ? '' : '?plantId=${_currentUser!.plantId}';
        final res = await _safeCloudGet('/subtask-executions$query');
        if (res is List) {
          _remoteSubtaskExecutionIds.clear();
          final list = <SubtaskExecutionModel>[];
          for (final item in res.whereType<Map>()) {
            final m = Map<String, dynamic>.from(item);
            final rId = m['id']?.toString() ?? '';
            final intId = _stableIntId(rId);
            if (rId.isNotEmpty) _remoteSubtaskExecutionIds[intId] = rId;
            final rSubId = m['subtaskId']?.toString() ?? '';
            final rInstId = m['instanceId']?.toString() ?? '';
            final reportada = m['reportada'] == true;
            final aprobada = m['aprobada'] == true;
            final rechazada = m['rechazada'] == true;
            if (!reportada || aprobada || rechazada) continue;
            list.add(SubtaskExecutionModel(
              id: intId,
              subtaskId: int.tryParse(rSubId) ?? _stableIntId(rSubId),
              instanceId: int.tryParse(rInstId) ?? _stableIntId(rInstId),
              userId: m['userId']?.toString() ?? '',
              reportada: reportada,
              aprobada: aprobada,
              fotoPath: m['fotoPath']?.toString(),
              comentario: m['comentario']?.toString(),
              valorMedido: (m['valorMedido'] as num?)?.toDouble(),
              fechaReporte: m['fechaReporte'] != null ? DateTime.tryParse(m['fechaReporte'].toString())?.toLocal() : null,
              motivoRechazo: m['motivoRechazo']?.toString(),
            ));
          }
          return list;
        }
      } catch (e) {
        debugPrint('Error cargando revisiones cloud: $e');
      }
    }
    return await _db.getPendingReviewsForPlant(_currentUser!.plantId);
  }

  /// Aprueba la ejecución de una subtarea tras inspección de evidencia
  Future<void> approveSubtaskExecution({
    required int executionId,
    required int instanceId,
  }) async {
    if (_currentUser == null) return;

    await _db.reviewSubtaskExecution(
      executionId: executionId,
      aprobada: true,
      revisorId: _currentUser!.id,
    );

    final rExecId = _remoteSubtaskExecutionIds[executionId];
    if (rExecId != null && await _hasCloudToken()) {
      try {
        await ApiClient.instance.patch(
          '/subtask-executions/$rExecId/review',
          body: {'aprobada': true},
        );
      } catch (e) {
        debugPrint('Error aprobando subtarea cloud: $e');
      }
    }

    // Actualizar conteo en la instancia
    final executions = await _db.getSubtaskExecutionsForInstance(instanceId);
    final approvedCount = executions.where((e) => e.aprobada).length;
    final idx = _instances.indexWhere((i) => i.id == instanceId);
    if (idx != -1 && approvedCount >= _instances[idx].subtasksTotal && _instances[idx].subtasksTotal > 0) {
      await _db.updateInstanceStatus(instanceId, true, state: 'Validada');
    }

    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'APROBACION_EVIDENCIA',
      entity: 'SUBTASK_EXECUTION',
      entityId: executionId,
      details: 'Evidencia aprobada por supervisor ${_currentUser!.nombre}',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  /// Rechaza la evidencia solicitando corrección
  Future<void> rejectSubtaskExecution({
    required int executionId,
    required String motivoRechazo,
  }) async {
    if (_currentUser == null) return;

    await _db.reviewSubtaskExecution(
      executionId: executionId,
      aprobada: false,
      revisorId: _currentUser!.id,
      motivoRechazo: motivoRechazo,
    );

    final rExecId = _remoteSubtaskExecutionIds[executionId];
    if (rExecId != null && await _hasCloudToken()) {
      try {
        await ApiClient.instance.patch(
          '/subtask-executions/$rExecId/review',
          body: {'aprobada': false, 'motivoRechazo': motivoRechazo},
        );
      } catch (e) {
        debugPrint('Error rechazando subtarea cloud: $e');
      }
    }

    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'RECHAZO_EVIDENCIA',
      entity: 'SUBTASK_EXECUTION',
      entityId: executionId,
      details: 'Evidencia rechazada: $motivoRechazo',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  /// Elimina una ejecución de subtarea duplicada o errónea en MongoDB
  Future<void> deleteSubtaskExecution(int executionId) async {
    if (_currentUser == null) return;
    final rExecId = _remoteSubtaskExecutionIds[executionId];
    if (rExecId != null && await _hasCloudToken()) {
      try {
        await ApiClient.instance.delete('/subtask-executions/$rExecId');
      } catch (e) {
        debugPrint('Error eliminando subtarea cloud: $e');
      }
    }
    await refreshData();
  }

  // --- NOTIFICACIONES ---

  Future<void> markNotificationAsRead(int id) async {
    await _db.markNotificationAsRead(id);
    final existing = (await SafePrefs.instance.getStringList('track60_read_notif_keys')) ?? [];
    final readSet = existing.toSet();
    _notifications = _notifications.map((n) {
      if (n.id == id) {
        readSet.add('${n.title}::${n.body}');
        return NotificationModel(
          id: n.id,
          userId: n.userId,
          title: n.title,
          body: n.body,
          type: n.type,
          timestamp: n.timestamp,
          isRead: true,
        );
      }
      return n;
    }).toList();
    await SafePrefs.instance.setStringList('track60_read_notif_keys', readSet.toList());
    notifyListeners();

    final rId = _remoteNotificationIds[id];
    if (rId != null && await _hasCloudToken()) {
      try {
        await ApiClient.instance.patch('/notifications/$rId/read');
      } catch (e) {
        debugPrint('Error marcando notificación leída cloud: $e');
      }
    }
  }

  Future<void> markAllNotificationsAsRead() async {
    if (_currentUser == null) return;
    await _db.markAllNotificationsAsRead(_currentUser!.id);
    final existing = (await SafePrefs.instance.getStringList('track60_read_notif_keys')) ?? [];
    final readSet = existing.toSet();
    _notifications = _notifications.map((n) {
      readSet.add('${n.title}::${n.body}');
      return NotificationModel(
        id: n.id,
        userId: n.userId,
        title: n.title,
        body: n.body,
        type: n.type,
        timestamp: n.timestamp,
        isRead: true,
      );
    }).toList();
    await SafePrefs.instance.setStringList('track60_read_notif_keys', readSet.toList());
    notifyListeners();

    if (await _hasCloudToken()) {
      try {
        await ApiClient.instance.patch('/notifications/read-all');
      } catch (e) {
        debugPrint('Error marcando todas las notificaciones leídas cloud: $e');
      }
    }
  }

  final Map<int, String> _remoteNotificationIds = {};

  /// Crea un anuncio corporativo o de planta visible en los días configurados
  Future<void> createAnnouncement({
    required String plantId,
    required String tipo,
    required String titulo,
    required String mensaje,
    required String dias,
  }) async {
    if (_currentUser == null) return;
    final resolvedPlant = (_currentUser!.isSuperAdmin || _currentUser!.isUltraAdmin)
        ? plantId
        : _currentUser!.plantId;
    if (await _hasCloudToken()) {
      final res = await ApiClient.instance.post('/announcements', {
        'plantId': resolvedPlant,
        'tipo': tipo,
        'titulo': titulo,
        'mensaje': mensaje,
        'dias': dias,
      });
      if (res is Map) {
        _dailyAnnouncements.insert(0, AnnouncementModel.fromMap(Map<String, dynamic>.from(res)));
      }
    } else {
      _dailyAnnouncements.insert(
        0,
        AnnouncementModel(
          id: 'local_${DateTime.now().millisecondsSinceEpoch}',
          plantId: resolvedPlant,
          tipo: tipo,
          titulo: titulo,
          mensaje: mensaje,
          dias: dias,
          creadoPor: _currentUser!.nombre,
          creadoPorRol: _currentUser!.rol,
          createdAt: DateTime.now(),
        ),
      );
    }
    await _pushNotification(
      targetUserId: 'ALL',
      targetPlantId: resolvedPlant,
      title: 'Nuevo Anuncio ($tipo): $titulo',
      body: mensaje.isNotEmpty ? mensaje : 'Revisa el anuncio fijado en tu Día a Día.',
      type: 'alert',
    );
    await refreshData();
  }

  /// Edita un anuncio corporativo o de planta existente
  Future<void> updateAnnouncement({
    required String id,
    required String plantId,
    required String tipo,
    required String titulo,
    required String mensaje,
    required String dias,
  }) async {
    if (_currentUser == null) return;
    final resolvedPlant = (_currentUser!.isSuperAdmin || _currentUser!.isUltraAdmin)
        ? plantId
        : _currentUser!.plantId;
    if (await _hasCloudToken() && !id.startsWith('local_')) {
      final res = await ApiClient.instance.put('/announcements/$id', {
        'plantId': resolvedPlant,
        'tipo': tipo,
        'titulo': titulo,
        'mensaje': mensaje,
        'dias': dias,
      });
      if (res is Map) {
        final updated = AnnouncementModel.fromMap(Map<String, dynamic>.from(res));
        final idx = _dailyAnnouncements.indexWhere((a) => a.id == id);
        if (idx != -1) {
          _dailyAnnouncements[idx] = updated;
        }
      }
    } else {
      final idx = _dailyAnnouncements.indexWhere((a) => a.id == id);
      if (idx != -1) {
        final old = _dailyAnnouncements[idx];
        _dailyAnnouncements[idx] = AnnouncementModel(
          id: old.id,
          plantId: resolvedPlant,
          tipo: tipo,
          titulo: titulo,
          mensaje: mensaje,
          dias: dias,
          creadoPor: old.creadoPor,
          creadoPorRol: old.creadoPorRol,
          createdAt: old.createdAt,
        );
      }
    }
    notifyListeners();
    await refreshData();
  }

  Future<void> deleteAnnouncement(String id) async {
    if (await _hasCloudToken() && !id.startsWith('local_')) {
      await ApiClient.instance.delete('/announcements/$id');
    }
    _dailyAnnouncements.removeWhere((a) => a.id == id);
    notifyListeners();
  }

  /// Elimina una notificación definitivamente de MongoDB Atlas (Super/Ultra Admin) o la oculta para el usuario actual
  Future<void> deleteCloudNotification(NotificationModel notif) async {
    final rId = notif.id != null ? _remoteNotificationIds[notif.id!] : null;
    if (rId != null && await _hasCloudToken()) {
      try {
        if (_currentUser?.isSuperAdmin == true || _currentUser?.isUltraAdmin == true) {
          await ApiClient.instance.delete('/notifications/$rId');
        } else {
          await ApiClient.instance.patch('/notifications/$rId/dismiss');
        }
      } catch (e) {
        debugPrint('Error eliminando notificación cloud: $e');
      }
    }
    final existing = (await SafePrefs.instance.getStringList('track60_dismissed_notif_keys')) ?? [];
    final dismissedSet = existing.toSet()..add('${notif.title}::${notif.body}');
    await SafePrefs.instance.setStringList('track60_dismissed_notif_keys', dismissedSet.toList());
    _notifications.removeWhere((n) => n.id == notif.id && n.title == notif.title && n.body == notif.body);
    notifyListeners();
  }

  /// Oculta/limpia las notificaciones ya leídas para mantener la bandeja limpia
  Future<void> dismissReadNotifications() async {
    final existing = (await SafePrefs.instance.getStringList('track60_dismissed_notif_keys')) ?? [];
    final dismissedSet = existing.toSet();
    for (final n in _notifications.where((n) => n.isRead)) {
      dismissedSet.add('${n.title}::${n.body}');
    }
    await SafePrefs.instance.setStringList('track60_dismissed_notif_keys', dismissedSet.toList());
    _notifications = _notifications.where((n) => !n.isRead).toList();
    notifyListeners();

    if (await _hasCloudToken()) {
      try {
        await ApiClient.instance.patch('/notifications/dismiss-read');
      } catch (e) {
        debugPrint('Error ocultando notificaciones leídas cloud: $e');
      }
    }
  }

  // --- REGLA 10 TAREAS: CONTEO DIARIO ---
  /// Retorna cuántas tareas tiene asignadas el operador o planta en un día específico
  int getTaskCountForDay({required String userId, required int day}) {
    return _instances.where((i) => i.userId == userId && i.day == day).length;
  }

  // --- SOLICITUD DE TAREA ADICIONAL (>10 TAREAS) ---
  Future<void> requestExtraTask({
    required String nombre,
    required String descripcion,
    required String area,
    required String prioridad,
    required String justificacion,
    required String dias,
    required String timeStart,
    required String timeEnd,
  }) async {
    if (_currentUser == null) return;

    final req = ExtraTaskRequestModel(
      plantId: _currentUser!.plantId,
      adminId: _currentUser!.id,
      nombre: nombre,
      descripcion: descripcion,
      area: area,
      prioridad: prioridad,
      justificacion: justificacion,
      dias: dias,
      timeStart: timeStart,
      timeEnd: timeEnd,
      estado: 'Pendiente',
      fechaSolicitud: DateTime.now(),
    );

    await _db.insertExtraTaskRequest(req);

    // Notificar a Javier Julio (Super Admin)
    final superAdmins = _allUsers.where((u) => u.isSuperAdmin);
    for (final sa in superAdmins) {
      await _db.insertNotification(NotificationModel(
        userId: sa.id,
        title: 'Solicitud Tarea Extra (>10) · ${_currentUser!.plantId}',
        body: '${_currentUser!.nombre} solicita habilitar la tarea "$nombre" ($prioridad). Motivo: $justificacion',
        type: 'extra_task_request',
        timestamp: DateTime.now(),
        isRead: false,
      ));
    }

    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'SOLICITUD_TAREA_EXTRA',
      entity: 'EXTRA_TASK',
      details: 'Solicitud de tarea #11+ "$nombre" ($prioridad) enviada a Superadmin',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  /// Super Admin aprueba o rechaza solicitud de ampliación de capacidad
  Future<void> reviewExtraTaskRequest({
    required int requestId,
    required bool approve,
    String? motivoRechazo,
    String? assignedUserId,
  }) async {
    if (_currentUser == null || !_currentUser!.isSuperAdmin) return;

    final reqList = await _db.getExtraTaskRequests();
    final req = reqList.firstWhere((r) => r.id == requestId);

    if (approve) {
      // 1. Marcar como aprobada y registrar decisión
      final updatedReq = ExtraTaskRequestModel(
        id: req.id,
        plantId: req.plantId,
        adminId: req.adminId,
        nombre: req.nombre,
        descripcion: req.descripcion,
        area: req.area,
        prioridad: req.prioridad,
        justificacion: req.justificacion,
        dias: req.dias,
        timeStart: req.timeStart,
        timeEnd: req.timeEnd,
        estado: 'Aprobada',
        motivoRechazo: motivoRechazo ?? 'Capacidad ampliada por Dirección General',
        fechaSolicitud: req.fechaSolicitud,
      );
      await _db.updateExtraTaskRequest(updatedReq);

      // Notificar al Admin de Planta que su capacidad fue ampliada
      await _db.insertNotification(NotificationModel(
        userId: req.adminId,
        title: '¡Ampliación de Capacidad Aprobada!',
        body: 'Javier Julio aprobó la ampliación para "${req.nombre}". Tu cupo de creación en planta ha aumentado y ya puedes registrar tu actividad.',
        type: 'request_approved',
        timestamp: DateTime.now(),
        isRead: false,
      ));

      await _db.logAudit(AuditLogModel(
        userId: _currentUser!.id,
        action: 'AMPLIACION_CAPACIDAD_APROBADA',
        entity: 'CAPACIDAD_PLANTA',
        details: 'Ampliación de cupo aprobada para ${req.plantId} por solicitud "${req.nombre}". Comentario: ${motivoRechazo ?? "Autorizado"}',
        timestamp: DateTime.now(),
      ));
    } else {
      final updatedReq = ExtraTaskRequestModel(
        id: req.id,
        plantId: req.plantId,
        adminId: req.adminId,
        nombre: req.nombre,
        descripcion: req.descripcion,
        area: req.area,
        prioridad: req.prioridad,
        justificacion: req.justificacion,
        dias: req.dias,
        timeStart: req.timeStart,
        timeEnd: req.timeEnd,
        estado: 'Rechazada',
        motivoRechazo: motivoRechazo ?? 'No autorizada por capacidad operativa',
        fechaSolicitud: req.fechaSolicitud,
      );
      await _db.updateExtraTaskRequest(updatedReq);

      await _db.insertNotification(NotificationModel(
        userId: req.adminId,
        title: 'Solicitud de Capacidad Rechazada',
        body: 'Javier Julio no autorizó la ampliación para "${req.nombre}". Motivo: ${motivoRechazo ?? "Capacidad excedida"}',
        type: 'request_rejected',
        timestamp: DateTime.now(),
        isRead: false,
      ));

      await _db.logAudit(AuditLogModel(
        userId: _currentUser!.id,
        action: 'AMPLIACION_CAPACIDAD_RECHAZADA',
        entity: 'CAPACIDAD_PLANTA',
        details: 'Ampliación rechazada para ${req.plantId} ("${req.nombre}"). Motivo: ${motivoRechazo ?? "Sin justificación suficiente"}',
        timestamp: DateTime.now(),
      ));
    }

    await refreshData();
  }

  /// Envía una notificación local y la sincroniza en la nube sin bloquear la operación
  Future<void> _pushNotification({
    required String targetUserId,
    String? targetPlantId,
    required String title,
    required String body,
    String type = 'assignment',
  }) async {
    await _db.insertNotification(NotificationModel(
      userId: targetUserId,
      title: title,
      body: body,
      type: type,
      timestamp: DateTime.now(),
      isRead: false,
    ));
    try {
      if (await _hasCloudToken()) {
        await ApiClient.instance.post('/notifications', {
          'title': title,
          'message': body,
          'type': type,
          'userId': targetUserId,
          if (targetPlantId != null && targetPlantId.isNotEmpty) 'plantId': targetPlantId,
        });
      }
    } catch (e) {
      debugPrint('Error enviando notificación cloud: $e');
    }
  }

  // --- ASIGNACIÓN DE ACTIVIDADES CORPORATIVAS POR ADMIN DE PLANTA ---
  /// El admin de planta toma una actividad corporativa global y la asigna a un operador o tableta de turno
  Future<void> assignCorporateActivityToOperator({
    required int activityId,
    required String targetUserId,
    required String plantId,
  }) async {
    if (_currentUser == null) return;

    // 1. Reasignar instancias locales de esa actividad en esa planta
    await _db.reassignActivityInstances(
      activityId: activityId,
      plantId: plantId,
      newUserId: targetUserId,
    );

    final act = _activities.where((a) => a.id == activityId).firstOrNull ??
        (await _db.getAllActivities()).firstWhere((a) => a.id == activityId);

    // 2. Sincronizar reasignación en MongoDB Atlas
    if (await _hasCloudToken()) {
      final remoteActId = _remoteActivityIds[activityId];
      final pendingInsts = _instances
          .where((i) => i.activityId == activityId && i.plantId == plantId && !i.done)
          .toList();

      for (final inst in pendingInsts) {
        final rInstId = inst.id != null ? _remoteInstanceIds[inst.id!] : null;
        if (rInstId != null) {
          try {
            await ApiClient.instance.delete('/activities/instances/$rInstId');
          } catch (_) {}
        }
      }

      final uniqueByDay = <int, ActivityInstance>{};
      for (final i in pendingInsts) {
        uniqueByDay.putIfAbsent(i.day, () => i);
      }
      final dedupedPending = uniqueByDay.values.toList();

      final newInsts = dedupedPending.isNotEmpty
          ? dedupedPending.map((i) => i.copyWith(userId: targetUserId)).toList()
          : act.dias
              .split(',')
              .map((s) => int.tryParse(s.trim()))
              .whereType<int>()
              .map((d) => ActivityInstance(
                    activityId: activityId,
                    userId: targetUserId,
                    plantId: plantId,
                    weekKey: _currentWeekKey,
                    nombre: act.nombre,
                    descripcion: act.descripcion,
                    area: act.area,
                    category: act.category,
                    timeStart: act.timeStart,
                    timeEnd: act.timeEnd,
                    prioridad: act.prioridad,
                    day: d,
                    orig: d,
                    fija: act.fija,
                    done: false,
                    state: 'Pendiente',
                    subtasksTotal: _cloudSubtasksByActivity[activityId]?.length ?? 0,
                    subtasksReported: 0,
                    subtasksApproved: 0,
                    tipoActividad: act.tipoActividad,
                    requierePlanAccion: act.requierePlanAccion,
                    planAccionObligatorio: act.planAccionObligatorio,
                    instrucciones: act.instrucciones,
                    criteriosCumplimiento: act.criteriosCumplimiento,
                    reqFoto: act.reqFoto,
                    reqMedicion: act.reqMedicion,
                    reqComentario: act.reqComentario,
                  ))
              .toList();

      if (newInsts.isNotEmpty) {
        try {
          await ApiClient.instance.post(
            '/activities/instances/batch',
            newInsts.map((i) => _instanceToCloudMap(i, remoteActivityId: remoteActId)).toList(),
          );
        } catch (e) {
          debugPrint('Error sincronizando reasignación corporativa cloud: $e');
        }
      }
    }

    // 3. Notificar al operador asignado (local + nube)
    await _pushNotification(
      targetUserId: targetUserId,
      targetPlantId: plantId,
      title: 'Actividad Corporativa Asignada',
      body: '${_currentUser!.nombre} te asignó la responsabilidad de "${act.nombre}".',
      type: 'assignment',
    );

    await _db.logAudit(AuditLogModel(
      userId: _currentUser!.id,
      action: 'ASIGNAR_ACTIVIDAD_CORPORATIVA',
      entity: 'ACTIVITY',
      entityId: activityId,
      details: 'Actividad "${act.nombre}" asignada a $targetUserId en planta $plantId',
      timestamp: DateTime.now(),
    ));

    await refreshData();
  }

  // --- CRUD GESTIÓN PROPLANES ---
  Future<void> addProPlan({
    required String plan,
    required String responsable,
    required String area,
    required String fechaCompromiso,
    String? comentarios,
    String? evidencia,
  }) async {
    if (_currentUser == null) return;
    await createProPlan(
      plantId: _currentUser!.plantId,
      plan: plan,
      responsable: responsable,
      area: area,
      fechaCompromiso: fechaCompromiso,
      comentarios: comentarios,
    );
  }


  Future<void> deleteProPlan(int planId) async {
    await _db.deleteProPlan(planId);
    try {
      final rId = _remotePlanIds[planId];
      if (rId != null && await _hasCloudToken()) {
        await ApiClient.instance.delete('/action-plans/$rId');
      }
    } catch (e) {
      debugPrint('Error eliminando plan cloud: $e');
    }
    await refreshData();
  }

  // --- CRUD GESTIÓN ESTÁNDARES VISUALES SUPERVISOR ---
  Future<void> addPlantPhotoStandard({
    required String titulo,
    required String descripcion,
    required String fotoPath,
    required String area,
  }) async {
    if (_currentUser == null) return;

    final std = PlantPhotoStandardModel(
      plantId: _currentUser!.plantId,
      supervisorId: _currentUser!.id,
      titulo: titulo,
      descripcion: descripcion,
      fotoPath: fotoPath,
      area: area,
      fechaRegistro: DateTime.now(),
    );

    await _db.insertPlantPhotoStandard(std);
    await refreshData();
  }

  Future<void> deletePlantPhotoStandard(int id) async {
    await _db.deletePlantPhotoStandard(id);
    await refreshData();
  }

  // --- CRUD COMPLETO GENÉRICO TOTAL ---
  Future<void> deletePlant(String plantId) async {
    await _db.deletePlant(plantId);
    try {
      if (await _hasCloudToken()) {
        await ApiClient.instance.delete('/plants/$plantId');
      }
    } catch (e) {
      debugPrint('Error eliminando planta cloud: $e');
    }
    await refreshData();
  }

  Future<void> updatePlant(PlantModel plant) async {
    await _db.updatePlant(plant);
    try {
      if (await _hasCloudToken()) {
        await ApiClient.instance.put('/plants/${plant.id}', {
          'nombre': plant.nombre,
          'descripcion': plant.ubicacion,
          'activa': plant.activa,
        });
      }
    } catch (e) {
      debugPrint('Error actualizando planta cloud: $e');
    }
    await refreshData();
  }

  Future<void> deleteUser(String userId) async {
    await _db.deleteUser(userId);
    await refreshData();
  }

  Future<void> resetUserPin(String userId, String newPin) async {
    try {
      await ApiClient.instance.patch('/users/$userId/reset-pin', body: {'pin': newPin});
    } catch (e) {
      debugPrint('Error reseteando PIN en nube: $e');
    }
    final idx = _allUsers.indexWhere((u) => u.id == userId);
    if (idx != -1) {
      final updated = _allUsers[idx].copyWith(pin: newPin);
      await _db.updateUser(updated);
    }
    await refreshData();
  }

  Future<void> toggleUserActive(String userId, bool active) async {
    try {
      await ApiClient.instance.patch('/users/$userId/status?activo=$active');
    } catch (e) {
      debugPrint('Error actualizando estado en nube: $e');
    }
    final idx = _allUsers.indexWhere((u) => u.id == userId);
    if (idx != -1) {
      final updated = _allUsers[idx].copyWith(activo: active);
      await _db.updateUser(updated);
    }
    await refreshData();
  }

  Future<void> updateUserRoleAndPlant(String userId, String rol, String plantId) async {
    try {
      await ApiClient.instance.patch('/users/$userId/role', body: {'rol': rol, 'plantId': plantId});
    } catch (e) {
      debugPrint('Error actualizando rol/planta en nube: $e');
    }
    final idx = _allUsers.indexWhere((u) => u.id == userId);
    if (idx != -1) {
      final updated = _allUsers[idx].copyWith(rol: rol, plantId: plantId);
      await _db.updateUser(updated);
    }
    await refreshData();
  }

  Future<void> updateUser(UserProfile user) async {
    await _db.updateUser(user);
    await refreshData();
  }

  Future<List<AccessLogEntry>> fetchAccessLogs() async {
    final res = await ApiClient.instance.get('/access-logs');
    if (res is List) {
      return res
          .whereType<Map>()
          .map((e) => AccessLogEntry.fromMap(Map<String, dynamic>.from(e)))
          .toList();
    }
    return [];
  }

  Future<void> clearAccessLogs({bool onlyFailed = false}) async {
    await ApiClient.instance.delete('/access-logs?onlyFailed=$onlyFailed');
  }

  Future<void> updateFullUser({
    required String userId,
    required String cedula,
    required String nombre,
    required String cargo,
    required String area,
    required String email,
    required String rol,
    required String plantId,
    required bool activo,
    String? newPin,
  }) async {
    final body = <String, dynamic>{
      'cedula': cedula.trim(),
      'nombre': nombre.trim(),
      'cargo': cargo.trim(),
      'area': area.trim(),
      'email': email.trim(),
      'rol': rol.trim(),
      'plantId': plantId.trim(),
      'activo': activo,
      if (newPin != null && newPin.trim().isNotEmpty) 'pin': newPin.trim(),
    };
    try {
      await ApiClient.instance.put('/users/$userId', body);
    } on ApiExceptionClient catch (e) {
      if (e.statusCode != 404) rethrow;
      // Si el usuario solo existía en caché local, lo creamos en la nube.
      await ApiClient.instance.post('/users', body);
    }
    final idx = _allUsers.indexWhere((u) => u.id == userId);
    if (idx != -1) {
      final updated = _allUsers[idx].copyWith(
        cedula: cedula.trim(),
        nombre: nombre.trim(),
        cargo: cargo.trim(),
        area: area.trim(),
        email: email.trim(),
        rol: rol.trim(),
        plantId: plantId.trim(),
        activo: activo,
        pin: (newPin != null && newPin.trim().isNotEmpty) ? newPin.trim() : _allUsers[idx].pin,
      );
      await _db.updateUser(updated);
    }
    await refreshData();
  }

  Future<void> createFullUser({
    required String cedula,
    required String nombre,
    required String cargo,
    required String area,
    required String email,
    required String rol,
    required String plantId,
    String? pin,
  }) async {
    final cleanName = nombre.trim();
    final parts = cleanName.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    final initials = parts.length >= 2
        ? '${parts.first[0]}${parts[1][0]}'.toUpperCase()
        : (cleanName.isNotEmpty ? cleanName.substring(0, cleanName.length >= 2 ? 2 : 1).toUpperCase() : 'US');

    final created = await ApiClient.instance.post('/users', {
      'cedula': cedula.trim(),
      'nombre': cleanName,
      'cargo': cargo.trim(),
      'area': area.trim(),
      'iniciales': initials,
      'email': email.trim(),
      'rol': rol.trim(),
      'plantId': plantId.trim(),
      if (pin != null && pin.trim().isNotEmpty) 'pin': pin.trim(),
    });
    if (created is Map) {
      final map = Map<String, dynamic>.from(created);
      final newUser = UserProfile(
        id: map['id']?.toString() ?? 'USR-${DateTime.now().millisecondsSinceEpoch}',
        cedula: map['cedula']?.toString() ?? cedula.trim(),
        nombre: map['nombre']?.toString() ?? cleanName,
        cargo: map['cargo']?.toString() ?? cargo.trim(),
        area: map['area']?.toString() ?? area.trim(),
        iniciales: map['iniciales']?.toString() ?? initials,
        email: map['email']?.toString() ?? email.trim(),
        activo: map['activo'] != false,
        rol: map['rol']?.toString() ?? rol.trim(),
        plantId: map['plantId']?.toString() ?? plantId.trim(),
        pin: pin?.trim() ?? '',
      );
      await _db.insertUser(newUser);
    }
    await refreshData();
  }

  final Set<String> _cloudUserIds = {};

  Future<void> deleteUserFromCloud(String userId) async {
    try {
      await ApiClient.instance.delete('/users/$userId');
    } on ApiExceptionClient catch (e) {
      if (e.statusCode == 404) {
        // Usuario fantasma de caché local: se elimina localmente.
      } else if (e.statusCode == 403) {
        if (_cloudUserIds.contains(userId)) {
          // Si Admin de Planta no tiene permiso de DELETE físico, dar de baja (desactivar) en la nube
          await ApiClient.instance.patch('/users/$userId/status?activo=false');
          await refreshData();
          return;
        }
        // Si no existe en la nube (caché local antiguo), eliminar localmente sin error.
      } else {
        rethrow;
      }
    }
    await _db.deleteUser(userId);
    _allUsers.removeWhere((u) => u.id == userId);
    await refreshData();
  }

  Future<void> sendGlobalBroadcast({required String title, required String message, String type = 'INFO'}) async {
    await ApiClient.instance.post('/notifications', {
      'title': title,
      'message': message,
      'type': type,
    });
    await refreshData();
  }

  Future<void> _syncNewActivityToCloud(
    ActivityModel act,
    int localActId,
    List<ActivitySubtaskModel> subtasks,
    List<ActivityInstance> instances,
  ) async {
    try {
      if (!await _hasCloudToken()) return;
      final createdAct = await ApiClient.instance.post('/activities', _activityToCloudMap(act));
      if (createdAct is Map && createdAct['id'] != null) {
        final remoteActId = createdAct['id'].toString();
        _remoteActivityIds[localActId] = remoteActId;
        _remoteActivityIds[_stableIntId(remoteActId)] = remoteActId;
        if (subtasks.isNotEmpty) {
          await ApiClient.instance.post(
            '/activities/$remoteActId/subtasks/batch',
            subtasks.map((s) => _subtaskToCloudMap(s, remoteActId)).toList(),
          );
        }
        if (instances.isNotEmpty) {
          await ApiClient.instance.post(
            '/activities/instances/batch',
            instances.map((i) => _instanceToCloudMap(i, remoteActivityId: remoteActId)).toList(),
          );
        }
        _cloudInstancesSyncOk = true;
      }
    } catch (e) {
      _cloudInstancesSyncOk = false;
      debugPrint('Error sincronizando actividad cloud: $e');
    }
  }

  Future<void> deleteSingleInstance(int instanceId) async {
    await _db.deleteInstance(instanceId);
    try {
      final rId = _remoteInstanceIds[instanceId];
      if (rId != null && await _hasCloudToken()) {
        await ApiClient.instance.delete('/activities/instances/$rId');
      }
    } catch (e) {
      debugPrint('Error eliminando instancia cloud: $e');
    }
    _instances.removeWhere((i) => i.id == instanceId);
    await refreshData();
  }

  Future<void> deleteActivity(int activityId) async {
    await _db.deleteActivity(activityId);
    try {
      final rId = _remoteActivityIds[activityId];
      if (rId != null && await _hasCloudToken()) {
        await ApiClient.instance.delete('/activities/$rId');
      }
    } catch (e) {
      debugPrint('Error eliminando actividad cloud: $e');
    }
    await refreshData();
  }

  Future<List<ActivitySubtaskModel>> getSubtasksForActivity(int activityId) async {
    final cloudSubs = _cloudSubtasksByActivity[activityId];
    if (cloudSubs != null && cloudSubs.isNotEmpty) return cloudSubs;
    final rId = _remoteActivityIds[activityId];
    if (rId != null && await _hasCloudToken()) {
      try {
        final res = await ApiClient.instance.get('/activities/subtasks?activityId=$rId');
        if (res is List && res.isNotEmpty) {
          final parsed = res.whereType<Map>().map((item) {
            final m = Map<String, dynamic>.from(item);
            return ActivitySubtaskModel(
              id: _stableIntId(m['id']?.toString() ?? '${activityId}_${m['orden'] ?? 0}'),
              activityId: activityId,
              orden: (m['orden'] as num?)?.toInt() ?? 1,
              nombre: m['nombre']?.toString() ?? '',
              descripcion: m['descripcion']?.toString() ?? '',
              instruccion: m['instruccion']?.toString() ?? '',
              esObligatoria: m['esObligatoria'] != false,
              requiereFoto: m['requiereFoto'] == true,
              requiereComentario: m['requiereComentario'] == true,
              requiereMedicion: m['requiereMedicion'] == true,
              unidadMedida: m['unidadMedida']?.toString() ?? '',
              valorMinimo: (m['valorMinimo'] as num?)?.toDouble(),
              valorMaximo: (m['valorMaximo'] as num?)?.toDouble(),
            );
          }).toList();
          _cloudSubtasksByActivity[activityId] = parsed;
          return parsed;
        }
      } catch (e) {
        debugPrint('Error cargando subtareas por demanda: $e');
      }
    }
    return _db.getSubtasksForActivity(activityId);
  }

  Future<void> updateActivityGroup({
    required int activityId,
    required String nombre,
    required String descripcion,
    required String area,
    required String category,
    required String timeStart,
    required String timeEnd,
    required bool fija,
    required String prioridad,
    required String tipoActividad,
    required bool requierePlanAccion,
    required bool planAccionObligatorio,
    String? criteriosCumplimiento,
    List<int>? days,
    String? targetPlantId,
    String? targetUserId,
    List<ActivitySubtaskModel>? subtasks,
    String? frecuencia,
    int? semanaMes,
  }) async {
    final existing = _instances.where((i) => i.activityId == activityId).toList();
    final subCount = subtasks != null ? subtasks.length : (existing.isNotEmpty ? existing.first.subtasksTotal : 0);
    final remoteActId = _remoteActivityIds[activityId];
    final hasToken = await _hasCloudToken();

    if (remoteActId != null && hasToken) {
      try {
        final actModel = _activities.firstWhere(
          (a) => a.id == activityId,
          orElse: () => ActivityModel(
            id: activityId,
            plantId: targetPlantId ?? (existing.isNotEmpty ? existing.first.plantId : 'ALL'),
            userId: targetUserId ?? (existing.isNotEmpty ? existing.first.userId : 'ALL'),
            nombre: nombre,
            descripcion: descripcion,
            area: area,
            category: category,
            timeStart: timeStart,
            timeEnd: timeEnd,
            fija: fija,
            dias: days != null && days.isNotEmpty ? days.join(',') : '1,2,3,4,5',
            prioridad: prioridad,
            esGlobal: true,
            tipoActividad: tipoActividad,
            requierePlanAccion: requierePlanAccion,
            planAccionObligatorio: planAccionObligatorio,
            criteriosCumplimiento: criteriosCumplimiento ?? '',
          ),
        );
        await ApiClient.instance.put('/activities/$remoteActId', _activityToCloudMap(actModel.copyWith(
          nombre: nombre,
          descripcion: descripcion,
          area: area,
          category: category,
          timeStart: timeStart,
          timeEnd: timeEnd,
          fija: fija,
          prioridad: prioridad,
          dias: days != null && days.isNotEmpty ? days.join(',') : actModel.dias,
          tipoActividad: tipoActividad,
          requierePlanAccion: requierePlanAccion,
          planAccionObligatorio: planAccionObligatorio,
          criteriosCumplimiento: criteriosCumplimiento ?? actModel.criteriosCumplimiento,
          frecuencia: frecuencia ?? actModel.frecuencia,
          semanaMes: semanaMes ?? actModel.semanaMes,
          plantId: targetPlantId ?? actModel.plantId,
          userId: targetUserId ?? actModel.userId,
        )));
        if (subtasks != null) {
          final ordered = [
            for (int i = 0; i < subtasks.length; i++) subtasks[i].copyWith(activityId: activityId, orden: i + 1),
          ];
          await ApiClient.instance.post(
            '/activities/$remoteActId/subtasks/batch',
            ordered.map((s) => _subtaskToCloudMap(s, remoteActId)).toList(),
          );
        }
      } catch (e) {
        debugPrint('Error actualizando actividad cloud: $e');
      }
    }

    final currentDef = _activities.where((a) => a.id == activityId).firstOrNull;
    final effectiveAct = (currentDef ??
            ActivityModel(
              id: activityId,
              plantId: targetPlantId ?? 'ALL',
              userId: targetUserId ?? 'ALL',
              nombre: nombre,
              descripcion: descripcion,
              area: area,
              category: category,
              timeStart: timeStart,
              timeEnd: timeEnd,
              fija: fija,
              prioridad: prioridad,
            ))
        .copyWith(
      frecuencia: frecuencia ?? currentDef?.frecuencia ?? 'semanal',
      semanaMes: semanaMes ?? currentDef?.semanaMes ?? 1,
    );

    if (isViewingCurrentWeek && !shouldGenerateForWeek(effectiveAct, _currentWeekKey)) {
      for (final inst in existing) {
        if (!inst.done && inst.id != null) {
          await _db.deleteInstance(inst.id!);
          final rInstId = _remoteInstanceIds[inst.id!];
          if (rInstId != null && hasToken) {
            try {
              await ApiClient.instance.delete('/activities/instances/$rInstId');
            } catch (_) {}
          }
        }
      }
      await refreshData();
      return;
    }

    // Si cambiaron los días o el alcance de planta/usuario, reconstruir las instancias pendientes conservando las completadas
    if (days != null && days.isNotEmpty && (targetPlantId != null || targetUserId != null)) {
      for (final inst in existing) {
        if (!inst.done && inst.id != null) {
          await _db.deleteInstance(inst.id!);
          final rInstId = _remoteInstanceIds[inst.id!];
          if (rInstId != null && hasToken) {
            try {
              await ApiClient.instance.delete('/activities/instances/$rInstId');
            } catch (_) {}
          }
        }
      }
      final dbUsers = await _db.getAllUsers();
      final Map<String, UserProfile> mergedUsers = {
        for (final u in dbUsers) u.id: u,
        for (final u in _allUsers) u.id: u,
      };
      final operators = mergedUsers.values.where((u) {
        if (targetUserId != null && targetUserId != 'ALL') {
          return u.id == targetUserId;
        }
        if (!u.isOperator) return false;
        if (targetPlantId != null && targetPlantId != 'ALL') {
          return u.plantId == targetPlantId;
        }
        return true;
      }).toList();

      final newCloudInstances = <ActivityInstance>[];
      if (operators.isEmpty) {
        final fallbackPlants = (targetPlantId != null && targetPlantId != 'ALL')
            ? [targetPlantId]
            : (_allPlants.isNotEmpty ? _allPlants.map((p) => p.id).toList() : ['ALL']);
        for (final pId in fallbackPlants) {
          for (final d in days) {
            final newInst = ActivityInstance(
              activityId: activityId,
              userId: 'UNASSIGNED',
              plantId: pId,
              weekKey: _currentWeekKey,
              nombre: nombre,
              descripcion: descripcion,
              area: area,
              category: category,
              timeStart: timeStart,
              timeEnd: timeEnd,
              prioridad: prioridad,
              day: d,
              orig: d,
              fija: fija,
              done: false,
              state: 'Pendiente',
              subtasksTotal: subCount,
              subtasksReported: 0,
              subtasksApproved: 0,
              tipoActividad: tipoActividad,
              requierePlanAccion: requierePlanAccion,
              planAccionObligatorio: planAccionObligatorio,
              criteriosCumplimiento: criteriosCumplimiento ?? '',
            );
            newCloudInstances.add(newInst);
            await _db.insertInstance(newInst);
          }
        }
      } else {
        for (final op in operators) {
          for (final d in days) {
            final alreadyDone = existing.any((e) => e.done && e.userId == op.id && e.day == d);
            if (alreadyDone) continue;
            final newInst = ActivityInstance(
              activityId: activityId,
              userId: op.id,
              plantId: op.plantId,
              weekKey: _currentWeekKey,
              nombre: nombre,
              descripcion: descripcion,
              area: area,
              category: category,
              timeStart: timeStart,
              timeEnd: timeEnd,
              prioridad: prioridad,
              day: d,
              orig: d,
              fija: fija,
              done: false,
              state: 'Pendiente',
              subtasksTotal: subCount,
              subtasksReported: 0,
              subtasksApproved: 0,
              tipoActividad: tipoActividad,
              requierePlanAccion: requierePlanAccion,
              planAccionObligatorio: planAccionObligatorio,
              criteriosCumplimiento: criteriosCumplimiento ?? '',
            );
            newCloudInstances.add(newInst);
            await _db.insertInstance(newInst);
          }
        }
      }
      if (remoteActId != null && hasToken && newCloudInstances.isNotEmpty) {
        try {
          await ApiClient.instance.post(
            '/activities/instances/batch',
            newCloudInstances.map((i) => _instanceToCloudMap(i, remoteActivityId: remoteActId)).toList(),
          );
        } catch (e) {
          debugPrint('Error batch instancias cloud: $e');
        }
      }
    } else {
      for (final inst in existing) {
        final updatedInst = inst.copyWith(
          nombre: nombre,
          descripcion: descripcion,
          area: area,
          category: category,
          timeStart: timeStart,
          timeEnd: timeEnd,
          fija: fija,
          prioridad: prioridad,
          tipoActividad: tipoActividad,
          requierePlanAccion: requierePlanAccion,
          planAccionObligatorio: planAccionObligatorio,
          criteriosCumplimiento: criteriosCumplimiento ?? inst.criteriosCumplimiento,
          subtasksTotal: subCount,
        );
        await _db.updateInstance(updatedInst);
        final rInstId = inst.id != null ? _remoteInstanceIds[inst.id!] : null;
        if (rInstId != null && hasToken) {
          try {
            await ApiClient.instance.put(
              '/activities/instances/$rInstId',
              _instanceToCloudMap(updatedInst, remoteActivityId: remoteActId),
            );
          } catch (_) {}
        }
      }
    }

    await refreshData();
  }
}
