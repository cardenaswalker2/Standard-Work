import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/action_plan_dialog.dart';
import '../../core/widgets/announcement_widgets.dart';
import '../../core/widgets/activity_execution_modal.dart';
import '../../core/widgets/activity_subtasks_modal.dart';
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

const Color _kOpBg = Color(0xFFF5F7FB);
const Color _kOpNavy = Color(0xFF002F6C);
const Color _kOpBlue = Color(0xFF007AFF);
const Color _kOpText = Color(0xFF0F172A);
const Color _kOpMuted = Color(0xFF64748B);
const Color _kOpBorder = Color(0xFFE2E8F0);
const Color _kOpGreen = Color(0xFF16A34A);
const Color _kOpAmber = Color(0xFFD97706);
const Color _kOpRed = Color(0xFFDC2626);

const Map<int, String> _kOpDayNames = {
  1: 'Lun',
  2: 'Mar',
  3: 'Mié',
  4: 'Jue',
  5: 'Vie',
  6: 'Sáb',
};

class OperatorDashboardScreen extends StatefulWidget {
  const OperatorDashboardScreen({super.key});

  @override
  State<OperatorDashboardScreen> createState() => _OperatorDashboardScreenState();
}

class _OperatorDashboardScreenState extends State<OperatorDashboardScreen> {
  int _currentScreenIndex = 0;

  int _dayFilter = DateTime.now().weekday <= 6 ? DateTime.now().weekday : 1; // Día actual por defecto
  String _statusFilter = 'Todas'; // Todas, Pendientes, Completadas
  String _searchQuery = '';
  bool _showSearch = false;
  bool _scheduleMode = false;
  String _planFilter = 'Todos';

  void _showNotifications(BuildContext context) {
    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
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
  }

  void _openSubtasksModal(BuildContext context, ActivityInstance instance) {
    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ActivitySubtasksModal(
        instance: instance,
        onComplete: (data) async {
          for (final entry in data.entries) {
            await provider.reportSubtaskExecution(
              instanceId: instance.id!,
              subtaskId: entry.key,
              photoPath: entry.value['photo'] as String?,
              comment: entry.value['comment'] as String?,
              measuredValue: entry.value['measurement'] as double?,
            );
          }
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                backgroundColor: _kOpGreen,
                content: Text('¡Evidencias de subtarea registradas exitosamente!'),
              ),
            );
          }
        },
      ),
    );
  }

  void _openReprogramming(BuildContext context, ActivityInstance instance) {
    final provider = Provider.of<StandardWorkProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (_) => ReprogrammingDialog(
        instance: instance,
        onConfirm: (toDay, motivo, timeStart, timeEnd) async {
          final ok = await provider.requestReprogramming(
            instanceId: instance.id!,
            toDay: toDay,
            motivo: motivo,
            timeStart: timeStart,
            timeEnd: timeEnd,
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: ok ? _kOpBlue : _kOpRed,
                content: Text(
                  ok
                      ? 'Actividad reprogramada exitosamente.'
                      : 'Esta actividad es fija y no admite reprogramación.',
                ),
              ),
            );
          }
        },
      ),
    );
  }

  bool _isFutureDay(int day) {
    final prov = Provider.of<StandardWorkProvider>(context, listen: false);
    if (!prov.isViewingCurrentWeek) return false;
    final w = DateTime.now().weekday;
    return w == DateTime.sunday || day > w;
  }

  bool _isPastDay(int day) {
    final prov = Provider.of<StandardWorkProvider>(context, listen: false);
    if (!prov.isViewingCurrentWeek) return true;
    final w = DateTime.now().weekday;
    return w <= 6 && day < w;
  }

  Future<void> _handleCompleteActivity(BuildContext context, ActivityInstance item) async {
    if (_isFutureDay(item.day) && !item.done) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 2200),
            backgroundColor: const Color(0xFF475569),
            content: Text('Disponible el día ${_kOpDayNames[item.day] ?? "programado"}. Aún no está habilitada para cierre.'),
            action: !item.fija
                ? SnackBarAction(
                    label: 'Mover de día',
                    textColor: const Color(0xFFFDE047),
                    onPressed: () => _openReprogramming(context, item),
                  )
                : null,
          ),
        );
      return;
    }
    final isPastDay = _isPastDay(item.day);
    if (isPastDay && !item.done && !item.fija) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 2200),
            backgroundColor: const Color(0xFF475569),
            content: Text('Esta actividad del ${_kOpDayNames[item.day] ?? "día anterior"} no es fija. Muévela a hoy o a otro día para completarla.'),
            action: SnackBarAction(
              label: 'Mover de día',
              textColor: const Color(0xFFFDE047),
              onPressed: () => _openReprogramming(context, item),
            ),
          ),
        );
      return;
    }
    if (item.tipoActividad == 'registro') {
      await MeetingRecordDialog.show(context: context, instance: item, isReadOnly: isPastDay);
      return;
    }

    await ActivityExecutionModal.show(context: context, instance: item, isReadOnly: isPastDay);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<StandardWorkProvider>(context);
    final user = provider.currentUser;
    final isWide = MediaQuery.of(context).size.width >= 900;

    final myAll = provider.instances.where((i) => i.userId == user?.id).toList();
    final pendingToday = myAll.where((i) => !i.done).length;
    final pendingPlans = provider.proPlans.where((p) => p.estado != 'Cumplido').length;

    final navItems = [
      (label: 'Mi Día', icon: Icons.today_rounded, badge: pendingToday),
      (label: 'Planes', icon: Icons.flag_rounded, badge: pendingPlans),
      (label: 'Indicadores', icon: Icons.bar_chart_rounded, badge: 0),
    ];

    final safeIndex = _currentScreenIndex.clamp(0, navItems.length - 1);

    final bodyContent = IndexedStack(
      index: safeIndex,
      children: [
        _buildMiDiaTab(context, provider),
        _buildPlanesTab(context, provider),
        _buildIndicadoresTab(context, provider),
      ],
    );

    return Scaffold(
      backgroundColor: _kOpBg,
      body: isWide
          ? Row(
              children: [
                _buildDesktopSidebar(user, navItems),
                Expanded(
                  child: Column(
                    children: [
                      _buildTopHeader(context, provider, navItems[safeIndex].label, isWide: true),
                      Expanded(child: bodyContent),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              children: [
                _buildTopHeader(context, provider, navItems[safeIndex].label, isWide: false),
                Expanded(child: bodyContent),
              ],
            ),
      bottomNavigationBar: isWide
          ? null
          : BottomNavigationBar(
              currentIndex: safeIndex,
              onTap: (idx) => setState(() => _currentScreenIndex = idx),
              selectedItemColor: _kOpBlue,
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
        border: Border(right: BorderSide(color: _kOpBorder)),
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
                    decoration: BoxDecoration(color: _kOpNavy, borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.engineering_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('TRACK60', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: _kOpNavy)),
                        Text(user?.area ?? 'Operación', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: _kOpMuted)),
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
                          color: selected ? _kOpNavy : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(item.icon, size: 19, color: selected ? Colors.white : _kOpMuted),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                                  color: selected ? Colors.white : _kOpText,
                                ),
                              ),
                            ),
                            if (item.badge > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: selected ? Colors.white.withValues(alpha: 0.2) : _kOpRed,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text('${item.badge}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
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
        border: Border(bottom: BorderSide(color: _kOpBorder)),
      ),
      child: Row(
        children: [
          Tooltip(
            message: 'Operador',
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: _kOpNavy, borderRadius: BorderRadius.circular(11)),
              child: const Icon(Icons.engineering_rounded, color: Colors.white, size: 17),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _kOpText)),
                Text(
                  '${user?.nombre ?? "Colaborador"} · ${provider.currentPlant?.nombre ?? user?.plantId ?? ""}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: _kOpMuted),
                ),
              ],
            ),
          ),
          _headerIconButton(
            tooltip: 'Sincronizar',
            icon: Icons.sync_rounded,
            onPressed: () => provider.refreshData(),
          ),
          _headerIconButton(
            tooltip: 'Notificaciones',
            icon: Icons.notifications_rounded,
            badgeCount: provider.unreadNotificationsCount,
            onPressed: () => _showNotifications(context),
          ),
          _headerIconButton(
            tooltip: 'Guía',
            icon: Icons.help_outline_rounded,
            onPressed: () => HelpGuideModal.show(context),
          ),
          _headerIconButton(
            tooltip: 'Cerrar Sesión',
            icon: Icons.logout_rounded,
            onPressed: () {
              ScaffoldMessenger.of(context).clearSnackBars();
              provider.logout();
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
            },
          ),
        ],
      ),
    );
  }

  Widget _headerIconButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    int badgeCount = 0,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(10),
          child: Badge(
            isLabelVisible: badgeCount > 0,
            label: Text('$badgeCount', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _kOpBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _kOpBorder),
              ),
              child: Icon(icon, size: 17, color: _kOpNavy),
            ),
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
              Expanded(child: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _kOpMuted))),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }

  // --- TAB 0: MI DÍA ---
  Widget _buildMiDiaTab(BuildContext context, StandardWorkProvider provider) {
    final userId = provider.currentUser?.id;
    final allMy = provider.instances.where((i) => i.userId == userId).toList();
    final doneCount = allMy.where((i) => i.done).length;
    final pendingCount = allMy.length - doneCount;
    final pct = allMy.isEmpty ? 0.0 : (doneCount / allMy.length) * 100;

    final filtered = allMy.where((i) {
      if (_dayFilter != 0 && i.day != _dayFilter) return false;
      if (_statusFilter == 'Pendientes' && i.done) return false;
      if (_statusFilter == 'Completadas' && !i.done) return false;
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        if (!i.nombre.toLowerCase().contains(q) && !i.area.toLowerCase().contains(q)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => a.timeStart.compareTo(b.timeStart));

    return Column(
      children: [
        // Encabezado compacto fijo (solo barra de progreso + filtros + lupa + Lista/Horario)
        Container(
          color: _kOpBg,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kOpBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Progreso de mi Jornada', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _kOpNavy)),
                        Text(
                          '$doneCount de ${allMy.length} (${pct.toStringAsFixed(0)}%)',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: pct >= 80 ? _kOpGreen : _kOpNavy),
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
                        valueColor: AlwaysStoppedAnimation<Color>(pct >= 80 ? _kOpGreen : (pct >= 40 ? _kOpAmber : _kOpBlue)),
                      ),
                    ),
                  ],
                ),
              ),
              if (!provider.isViewingCurrentWeek) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFCD34D)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.history_rounded, size: 17, color: Color(0xFFB45309)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Viendo historial (${provider.currentWeekKey}) · Solo lectura',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                        ),
                      ),
                      TextButton(
                        onPressed: () => provider.setWeekKey(provider.activeWeekKey),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Volver a esta semana', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _kOpNavy)),
                      ),
                    ],
                  ),
                ),
              ],
              if (DateTime.now().weekday == DateTime.sunday && provider.isViewingCurrentWeek) ...[
                const SizedBox(height: 8),
                _buildSundayPrepBanner(allMy),
              ],
              if (_showSearch) ...[
                const SizedBox(height: 8),
                TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Buscar actividad o área...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 19, color: _kOpMuted),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: _kOpMuted),
                      onPressed: () => setState(() {
                        _showSearch = false;
                        _searchQuery = '';
                      }),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _kOpBorder)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _kOpBorder)),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  PopupMenuButton<String>(
                    initialValue: _statusFilter,
                    onSelected: (v) => setState(() => _statusFilter = v),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'Todas', child: Text('Todas', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                      PopupMenuItem(value: 'Pendientes', child: Text('Pendientes', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                      PopupMenuItem(value: 'Completadas', child: Text('Completadas', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _statusFilter == 'Todas' ? Colors.white : _kOpBlue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _statusFilter == 'Todas' ? _kOpBorder : _kOpBlue),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.filter_list_rounded, size: 15, color: _statusFilter == 'Todas' ? _kOpNavy : _kOpBlue),
                          const SizedBox(width: 6),
                          Text(
                            'Estado: $_statusFilter',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _statusFilter == 'Todas' ? _kOpText : _kOpBlue,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: _statusFilter == 'Todas' ? _kOpMuted : _kOpBlue),
                        ],
                      ),
                    ),
                  ),
                  Material(
                    color: _showSearch || _searchQuery.isNotEmpty ? _kOpNavy : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() {
                        _showSearch = !_showSearch;
                        if (!_showSearch) _searchQuery = '';
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _showSearch || _searchQuery.isNotEmpty ? _kOpNavy : _kOpBorder),
                        ),
                        child: Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: _showSearch || _searchQuery.isNotEmpty ? Colors.white : _kOpNavy,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _dayChip(0, 'Todos'),
                  for (final e in _kOpDayNames.entries) _dayChip(e.key, e.value),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _kOpBorder),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => provider.refreshData(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              children: [
                AnnouncementBannerStrip(dayFilter: _dayFilter, allowManage: false),
                if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(36),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _kOpBorder)),
                    child: const Column(
                      children: [
                        Icon(Icons.check_circle_outline_rounded, size: 42, color: _kOpMuted),
                        SizedBox(height: 10),
                        Text('No hay actividades para este filtro', style: TextStyle(fontWeight: FontWeight.w700, color: _kOpMuted)),
                      ],
                    ),
                  )
                else
                  ...filtered.map((item) => _buildActivityCard(context, provider, item)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _dayChip(int day, String label) {
    final selected = _dayFilter == day;
    final isToday = day != 0 && day == DateTime.now().weekday;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => setState(() => _dayFilter = day),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? _kOpNavy : (isToday ? const Color(0xFFEFF6FF) : Colors.white),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: selected
                    ? (isToday ? const Color(0xFF38BDF8) : _kOpNavy)
                    : (isToday ? _kOpBlue : _kOpBorder),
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
                  color: selected ? Colors.white : (isToday ? _kOpBlue : _kOpText),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  ({Color bg, Color border, Color accent}) _statusStyle(ActivityInstance item) {
    if (item.done) {
      return (bg: const Color(0xFFF0FDF4), border: const Color(0xFF86EFAC), accent: _kOpGreen);
    }
    if (_isFutureDay(item.day)) {
      return (bg: const Color(0xFFF1F5F9), border: const Color(0xFFCBD5E1), accent: const Color(0xFF94A3B8));
    }
    if (item.state == 'Reprogramada') {
      return (bg: const Color(0xFFFFFBEB), border: const Color(0xFFFDE68A), accent: _kOpAmber);
    }
    return (bg: const Color(0xFFFEF2F2), border: const Color(0xFFFCA5A5), accent: _kOpRed);
  }

  List<Widget> _buildScheduleView(BuildContext context, List<ActivityInstance> items) {
    final byHour = <String, List<ActivityInstance>>{};
    for (final i in items) {
      byHour.putIfAbsent(i.timeStart, () => []).add(i);
    }
    final hours = byHour.keys.toList()..sort();
    return hours.map((h) {
      final list = byHour[h]!;
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _kOpBorder)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: _kOpNavy.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                  child: Text(h, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: _kOpNavy)),
                ),
                const SizedBox(width: 8),
                Text('${list.length} actividad(es)', style: const TextStyle(fontSize: 11, color: _kOpMuted)),
              ],
            ),
            const SizedBox(height: 10),
            ...list.map((inst) {
              final st = _statusStyle(inst);
              return InkWell(
                onTap: () => _handleCompleteActivity(context, inst),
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
                            Text(inst.nombre, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: _kOpText)),
                            Text(
                              '${_kOpDayNames[inst.day] ?? ""} · ${inst.area} · ${inst.timeStart}-${inst.timeEnd}',
                              style: const TextStyle(fontSize: 11, color: _kOpMuted),
                            ),
                          ],
                        ),
                      ),
                      _buildStatusBadge(inst),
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

  void _openActivityActionsSheet(BuildContext context, StandardWorkProvider provider, ActivityInstance item) {
    final st = _statusStyle(item);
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
                    child: Text(item.nombre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _kOpText)),
                  ),
                  _buildStatusBadge(item),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${_kOpDayNames[item.day] ?? ""} · ${item.timeStart}-${item.timeEnd} · ${item.area}',
                style: const TextStyle(fontSize: 12, color: _kOpMuted, fontWeight: FontWeight.w600),
              ),
              if (item.descripcion.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(item.descripcion, style: const TextStyle(fontSize: 13, color: _kOpText)),
              ],
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),
              if (!item.done) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _handleCompleteActivity(context, item);
                    },
                    icon: const Icon(Icons.play_arrow_rounded, color: Colors.white),
                    label: Text(
                      item.tipoActividad == 'registro' ? 'Registrar / Cerrar Actividad' : 'Ejecutar / Completar Actividad',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kOpNavy,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                if (!_isPastDay(item.day)) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await showScheduleAdjustDialog(context, item);
                      },
                      icon: const Icon(Icons.schedule_rounded, size: 18, color: _kOpNavy),
                      label: const Text(
                        'Definir / Ajustar Horario',
                        style: TextStyle(fontWeight: FontWeight.w700, color: _kOpNavy),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: const BorderSide(color: _kOpBorder),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ] else if (item.id != null)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      try {
                        await provider.reopenActivityInstance(item.id!);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(backgroundColor: _kOpGreen, content: Text('Actividad devuelta a Pendiente')),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(backgroundColor: _kOpRed, content: Text('No se pudo reabrir: $e')),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.undo_rounded, color: _kOpRed),
                    label: const Text(
                      'Marcar como No Hecha (Volver a Pendiente)',
                      style: TextStyle(fontWeight: FontWeight.w700, color: _kOpRed),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: _kOpRed.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              if (item.subtasksTotal > 0) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openSubtasksModal(context, item);
                    },
                    icon: Icon(Icons.checklist_rounded, color: st.accent),
                    label: Text('Subtareas (${item.subtasksReported}/${item.subtasksTotal})', style: const TextStyle(fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _kOpBlue,
                      side: const BorderSide(color: _kOpBorder),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
              if (item.requierePlanAccion || item.planAccionObligatorio) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      ActionPlanDialog.show(context: context, instance: item, isMandatoryForActivity: item.planAccionObligatorio);
                    },
                    icon: const Icon(Icons.flag_rounded, color: _kOpAmber),
                    label: const Text('Plan de Acción', style: TextStyle(fontWeight: FontWeight.w700, color: _kOpAmber)),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: _kOpAmber.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
              if (!item.fija && !item.done) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openReprogramming(context, item);
                    },
                    icon: const Icon(Icons.event_repeat_rounded, color: _kOpMuted),
                    label: const Text('Reprogramar', style: TextStyle(fontWeight: FontWeight.w700, color: _kOpMuted)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _kOpBorder),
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

  Widget _buildActivityCard(BuildContext context, StandardWorkProvider provider, ActivityInstance item) {
    final st = _statusStyle(item);
    return InkWell(
      onTap: () => _handleCompleteActivity(context, item),
      borderRadius: BorderRadius.circular(16),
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
                              item.nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: _kOpText),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildStatusBadge(item),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: (!item.done && !_isPastDay(item.day))
                                  ? () => showScheduleAdjustDialog(context, item)
                                  : null,
                              borderRadius: BorderRadius.circular(6),
                              child: Text(
                                '${_kOpDayNames[item.day] ?? ""} · ${(item.timeStart.isEmpty || item.timeStart == "Sin hora" || item.timeStart == "--:--") ? "Sin hora" : "${item.timeStart}-${item.timeEnd}"} · ${item.area}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: _kOpMuted, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (item.subtasksTotal > 0) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: st.accent.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${item.subtasksReported}/${item.subtasksTotal} pasos',
                                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: st.accent),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          InkWell(
                            onTap: (!item.fija && !item.done) ? () => _openReprogramming(context, item) : null,
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: (!item.fija && !item.done)
                                    ? const Color(0xFFFFFBEB)
                                    : Colors.white.withValues(alpha: 0.9),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: (!item.fija && !item.done) ? const Color(0xFFF59E0B) : _kOpBorder,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!item.fija && !item.done) ...[
                                    const Icon(Icons.edit_calendar_rounded, size: 11, color: Color(0xFFB45309)),
                                    const SizedBox(width: 3),
                                  ],
                                  Text(
                                    item.fija ? 'Fija' : (!item.done ? 'Mover día' : 'Reprogramable'),
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: (!item.fija && !item.done) ? const Color(0xFFB45309) : _kOpNavy,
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
            if (item.descripcion.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(item.descripcion, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: _kOpText)),
            ],
          ],
        ),
      ),
    );
  }

  // --- TAB 2: PLANES ---
  Widget _buildPlanesTab(BuildContext context, StandardWorkProvider provider) {
    final plans = provider.proPlans.where((p) {
      if (_planFilter == 'Todos') return true;
      return p.estado == _planFilter;
    }).toList();

    return RefreshIndicator(
      onRefresh: () => provider.refreshData(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['Todos', 'Pendiente', 'En Proceso', 'Cumplido'].map((lbl) {
                      final selected = _planFilter == lbl;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(lbl, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: selected ? Colors.white : _kOpText)),
                          selected: selected,
                          selectedColor: _kOpNavy,
                          backgroundColor: Colors.white,
                          side: BorderSide(color: selected ? _kOpNavy : _kOpBorder),
                          onSelected: (_) => setState(() => _planFilter = lbl),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => ActionPlanDialog.show(context: context),
                icon: const Icon(Icons.add_rounded, size: 16, color: Colors.white),
                label: const Text('Nuevo', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kOpNavy,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (plans.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _kOpBorder)),
              child: const Center(child: Text('No hay planes de acción registrados.', style: TextStyle(color: _kOpMuted))),
            )
          else
            ...plans.map((p) {
              final isDone = p.estado == 'Cumplido';
              final titleText = p.plan.trim().isNotEmpty
                  ? p.plan.trim()
                  : (p.activityNombre?.trim().isNotEmpty == true ? p.activityNombre!.trim() : 'Plan de Acción');
              final respText = p.responsable.trim().isNotEmpty ? p.responsable.trim() : 'Sin asignar';
              final dateText = p.fechaCompromiso.trim().isNotEmpty ? p.fechaCompromiso.trim() : 'Sin fecha';
              final pctVal = (p.porcentajeAvance * 100).toInt();

              return InkWell(
                onTap: isDone
                    ? () => ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            backgroundColor: Color(0xFF475569),
                            content: Text('Este plan ya está Cumplido y no se puede volver a editar.'),
                          ),
                        )
                    : () => ActionPlanDialog.show(context: context, existingPlan: p),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _kOpBorder)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(titleText, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: _kOpText))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: (isDone ? _kOpGreen : _kOpAmber).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text('${p.estado} · $pctVal%', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: isDone ? _kOpGreen : _kOpAmber)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('Responsable: $respText · Fecha Planeada: $dateText',
                          style: const TextStyle(fontSize: 11.5, color: _kOpMuted)),
                      if ((p.comentarios ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text('Cierre: ${(p.comentarios ?? '').trim()}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: _kOpText)),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            isDone ? Icons.lock_outline_rounded : Icons.edit_outlined,
                            size: 14,
                            color: isDone ? _kOpGreen : _kOpBlue,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              isDone ? 'Completado · Solo lectura' : 'Toca para editar avance o cierre',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: isDone ? _kOpGreen : _kOpBlue, fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (!isDone)
                            TextButton.icon(
                              onPressed: () => provider.updateProPlanStatus(planId: p.id!, nuevoEstado: 'Cumplido', porcentajeAvance: 1.0),
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 15, color: _kOpGreen),
                              label: const Text('Cumplir', style: TextStyle(fontSize: 11.5, color: _kOpGreen, fontWeight: FontWeight.w700)),
                            ),
                          if (!isDone && p.id != null)
                            IconButton(
                              tooltip: 'Eliminar Plan',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.delete_outline_rounded, size: 18, color: _kOpRed),
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                    title: const Text('Eliminar Plan de Acción', style: TextStyle(color: _kOpRed, fontWeight: FontWeight.bold)),
                                    content: Text('¿Seguro que deseas eliminar "$titleText"?'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(backgroundColor: _kOpRed),
                                        onPressed: () async {
                                          Navigator.pop(ctx);
                                          await provider.deleteProPlan(p.id!);
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('Plan de acción eliminado')),
                                            );
                                          }
                                        },
                                        child: const Text('Eliminar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  // --- TAB 3: INDICADORES ---
  Widget _buildIndicadoresTab(BuildContext context, StandardWorkProvider provider) {
    final userId = provider.currentUser?.id ?? '';
    final userName = provider.currentUser?.nombre ?? '';
    final myAll = provider.instances.where((i) => i.userId == userId).toList();
    final myPlans = provider.proPlans.where((p) {
      return p.creadoPor == userId || p.creadoPor == userName || p.responsable == userName;
    }).toList();
    return RoleIndicadoresView(
      mainKpiLabel: 'Mi Cumplimiento',
      instances: myAll,
      plans: myPlans,
      onExportExcel: () async {
        final usersById = {for (final u in provider.allUsers) u.id: u};
        await ExcelService.instance.exportFilteredReport(
          filterSummary: 'Operador · $userName',
          plants: provider.currentPlant != null ? [provider.currentPlant!] : [],
          instances: myAll,
          plans: myPlans,
          usersById: usersById,
        );
      },
      onExportPdf: () async {
        final usersById = {for (final u in provider.allUsers) u.id: u};
        await UltraReportService.instance.generateFilteredExecutivePdf(
          issuerName: userName.isNotEmpty ? userName : 'Operador',
          filterSummary: 'Operador · $userName',
          plants: provider.currentPlant != null ? [provider.currentPlant!] : [],
          instances: myAll,
          plans: myPlans,
          usersById: usersById,
        );
      },
    );
  }

  ActivityInstance _fallbackInstance(StandardWorkProvider provider, String nombre) {
    final user = provider.currentUser;
    return provider.instances.firstWhere(
      (i) => i.userId == user?.id && !i.done,
      orElse: () => ActivityInstance(
        activityId: 0,
        userId: user?.id ?? '',
        plantId: user?.plantId ?? '',
        weekKey: 'W1',
        nombre: nombre,
        descripcion: '',
        area: user?.area ?? 'Operación',
        category: 'Operación',
        timeStart: '08:00',
        timeEnd: '09:00',
        day: 1,
        orig: 1,
        fija: false,
      ),
    );
  }

  Widget _buildSundayPrepBanner(List<ActivityInstance> allMy) {
    final mondayTasks = allMy.where((i) => i.day == 1).toList();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.wb_sunny_rounded, size: 18, color: Color(0xFF1D4ED8)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Hoy es domingo · No hay actividades programadas',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            mondayTasks.isEmpty
                ? 'Descansa y prepárate para el inicio de semana. No tienes actividades cargadas para mañana lunes.'
                : 'Prepárate para mañana (Lunes · ${mondayTasks.length} actividad(es)):',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
          ),
          if (mondayTasks.isNotEmpty) ...[
            const SizedBox(height: 6),
            ...mondayTasks.take(4).map((t) {
              final hr = (t.timeStart.isEmpty || t.timeStart == 'Sin hora' || t.timeStart == '--:--')
                  ? 'Sin hora'
                  : '${t.timeStart}-${t.timeEnd}';
              return Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '• ${t.nombre} ($hr)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF1E40AF), fontWeight: FontWeight.w600),
                ),
              );
            }),
            if (mondayTasks.length > 4)
              Text(
                '+ ${mondayTasks.length - 4} actividad(es) más para mañana',
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusBadge(ActivityInstance item) {
    final st = _statusStyle(item);
    final isLocked = _isFutureDay(item.day) && !item.done;
    final isPastMissedFixed = _isPastDay(item.day) && !item.done && item.fija;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: st.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLocked || isPastMissedFixed) ...[
            Icon(
              isPastMissedFixed ? Icons.block_rounded : Icons.lock_outline_rounded,
              size: 11,
              color: isPastMissedFixed ? _kOpRed : st.accent,
            ),
            const SizedBox(width: 3),
          ],
          Text(
            isLocked ? 'Próxima' : (isPastMissedFixed ? 'No hecha' : item.state),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: isPastMissedFixed ? _kOpRed : st.accent,
            ),
          ),
        ],
      ),
    );
  }
}
