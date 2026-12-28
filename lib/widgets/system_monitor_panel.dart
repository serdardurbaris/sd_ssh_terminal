import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/l10n/app_l10n.dart';
import 'package:sd_ssh_terminal/models/ssh_models.dart';
import 'package:sd_ssh_terminal/src/rust/api/terminal.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';

class _CorePrev {
  final int total;
  final int idle;
  const _CorePrev(this.total, this.idle);
}

class _SessionMetricsCache {
  int? prevCpuTotal;
  int? prevCpuIdle;
  final Map<String, _CorePrev> prevCores = {};
  int? prevNetRx;
  int? prevNetTx;
  DateTime? lastSampleAt;

  final List<double> cpuHistory = [];
  final List<double> memHistory = [];
  final List<double> netRxHistory = [];
  final List<double> netTxHistory = [];

  RemoteSystemMetrics? latest;
  double cpuPercent = 0;
  List<double> corePercents = [];
  double netRxBps = 0;
  double netTxBps = 0;
  String? error;
}

class SystemMonitorPanel extends StatefulWidget {
  final ServerSession session;
  final double width;
  final VoidCallback onClose;

  static final Map<String, _SessionMetricsCache> _caches = {};

  static void evictSession(String sessionId) {
    _caches.remove(sessionId);
  }

  const SystemMonitorPanel({
    super.key,
    required this.session,
    required this.width,
    required this.onClose,
  });

  @override
  State<SystemMonitorPanel> createState() => _SystemMonitorPanelState();
}

class _SystemMonitorPanelState extends State<SystemMonitorPanel> {
  static const int _maxHistory = 60;

  Timer? _timer;
  bool _isFetching = false;
  bool _paused = false;
  bool _sortByMem = false;

  _SessionMetricsCache get _cache => SystemMonitorPanel._caches
      .putIfAbsent(widget.session.id, _SessionMetricsCache.new);

  @override
  void initState() {
    super.initState();
    _startPolling();
    unawaited(_fetchMetrics());
  }

  @override
  void didUpdateWidget(covariant SystemMonitorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.id != widget.session.id) {
      unawaited(_fetchMetrics());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_paused && widget.session.isConnected) {
        unawaited(_fetchMetrics());
      }
    });
  }

  Future<void> _fetchMetrics() async {
    if (_isFetching || !widget.session.isConnected) return;
    _isFetching = true;
    final sessionId = widget.session.id;

    try {
      final data = await sshFetchSystemMetrics(sessionId: sessionId);
      if (!mounted || widget.session.id != sessionId) return;

      final cache = _cache;
      final now = DateTime.now();

      final curTotal = data.cpuTotal.toInt();
      final curIdle = data.cpuIdle.toInt();
      if (cache.prevCpuTotal != null && cache.prevCpuIdle != null) {
        final dTotal = curTotal - cache.prevCpuTotal!;
        final dIdle = curIdle - cache.prevCpuIdle!;
        if (dTotal > 0) {
          cache.cpuPercent =
              (((dTotal - dIdle) / dTotal) * 100.0).clamp(0.0, 100.0);
        }
      }
      cache.prevCpuTotal = curTotal;
      cache.prevCpuIdle = curIdle;

      final corePcts = <double>[];
      for (final core in data.cores) {
        final cTot = core.total.toInt();
        final cIdle = core.idle.toInt();
        final prev = cache.prevCores[core.coreId];
        var pct = 0.0;
        if (prev != null) {
          final dt = cTot - prev.total;
          final di = cIdle - prev.idle;
          if (dt > 0) {
            pct = (((dt - di) / dt) * 100.0).clamp(0.0, 100.0);
          }
        }
        cache.prevCores[core.coreId] = _CorePrev(cTot, cIdle);
        corePcts.add(pct);
      }
      cache.corePercents = corePcts;

      final rx = data.netRxBytes.toInt();
      final tx = data.netTxBytes.toInt();
      if (cache.prevNetRx != null &&
          cache.prevNetTx != null &&
          cache.lastSampleAt != null) {
        final secs =
            now.difference(cache.lastSampleAt!).inMilliseconds / 1000.0;
        if (secs > 0.1) {
          cache.netRxBps = math.max(0.0, (rx - cache.prevNetRx!) / secs);
          cache.netTxBps = math.max(0.0, (tx - cache.prevNetTx!) / secs);
        }
      }
      cache.prevNetRx = rx;
      cache.prevNetTx = tx;
      cache.lastSampleAt = now;

      final memPct = data.memTotalKb > BigInt.zero
          ? ((data.memUsedKb.toDouble() / data.memTotalKb.toDouble()) * 100.0)
              .clamp(0.0, 100.0)
          : 0.0;

      _pushSample(cache.cpuHistory, cache.cpuPercent);
      _pushSample(cache.memHistory, memPct);
      _pushSample(cache.netRxHistory, cache.netRxBps);
      _pushSample(cache.netTxHistory, cache.netTxBps);

      cache.latest = data;
      cache.error = null;
      setState(() {});
    } catch (e) {
      if (!mounted || widget.session.id != sessionId) return;
      _cache.error = e.toString();
      setState(() {});
    } finally {
      _isFetching = false;
    }
  }

  void _pushSample(List<double> list, double value) {
    list.add(value);
    if (list.length > _maxHistory) {
      list.removeAt(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cache = _cache;
    final data = cache.latest;

    return Container(
      width: widget.width,
      color: AppColors.bgSidebar,
      child: Column(
        children: [
          _buildHeader(cache),
          Expanded(
            child: data == null
                ? _buildEmptyState(cache)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 14),
                    children: [
                      _buildHostStrip(data),
                      const SizedBox(height: 8),
                      _buildCpuCard(cache, data),
                      const SizedBox(height: 8),
                      _buildMemoryCard(cache, data),
                      const SizedBox(height: 8),
                      _buildNetworkCard(cache),
                      if (data.disks.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _buildDiskCard(data),
                      ],
                      if (data.topProcesses.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _buildProcessesCard(data),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(_SessionMetricsCache cache) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.bgHeader,
        border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _paused
                  ? AppColors.statusAmber
                  : (widget.session.isConnected
                      ? AppColors.statusGreen
                      : AppColors.textMuted),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            l10n('SYSTEM MONITOR', 'SİSTEM MONİTÖRÜ'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          _headerIconButton(
            tooltip: _paused
                ? l10n('Resume', 'Devam Et')
                : l10n('Pause', 'Duraklat'),
            icon: _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            onTap: () => setState(() => _paused = !_paused),
          ),
          const SizedBox(width: 2),
          _headerIconButton(
            tooltip: l10n('Refresh', 'Yenile'),
            icon: Icons.refresh_rounded,
            onTap: () => unawaited(_fetchMetrics()),
          ),
          const SizedBox(width: 2),
          _headerIconButton(
            tooltip: l10n('Close Panel', 'Paneli Kapat'),
            icon: Icons.close_rounded,
            onTap: widget.onClose,
          ),
        ],
      ),
    );
  }

  Widget _headerIconButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 14, color: AppColors.textSecondary),
        ),
      ),
    );
  }

  Widget _buildEmptyState(_SessionMetricsCache cache) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (cache.error == null) ...[
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.accentPurple,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n(
                  'Fetching system metrics...',
                  'Sistem metrikleri alınıyor...',
                ),
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ] else ...[
              Icon(
                Icons.monitor_heart_outlined,
                size: 28,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 8),
              Text(
                l10n('Failed to fetch metrics', 'Metrik alınamadı'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                cache.error!,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () => unawaited(_fetchMetrics()),
                icon: const Icon(Icons.refresh_rounded, size: 14),
                label: Text(
                  l10n('Retry', 'Tekrar Dene'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.bgSurface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: child,
    );
  }

  Widget _buildHostStrip(RemoteSystemMetrics data) {
    final hostLabel =
        data.hostname.isNotEmpty ? data.hostname : widget.session.host.host;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.dns_rounded, size: 13, color: AppColors.accentPurple),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  hostLabel,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                'up ${_formatUptime(data.uptimeSecs.toInt())}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontFamily: 'monospace',
                  color: AppColors.statusGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _miniStat(
                'LOAD',
                '${data.load1.toStringAsFixed(2)}  ${data.load5.toStringAsFixed(2)}  ${data.load15.toStringAsFixed(2)}',
              ),
              const Spacer(),
              _miniStat(
                'TASKS',
                '${data.tasksRunning}/${data.tasksTotal}',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.textMuted,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 10.5,
            fontFamily: 'monospace',
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildCpuCard(
    _SessionMetricsCache cache,
    RemoteSystemMetrics data,
  ) {
    final cpuColor = _usageColor(cache.cpuPercent);
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'CPU',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              if (data.cores.isNotEmpty) ...[
                const SizedBox(width: 5),
                Text(
                  '(${data.cores.length}c)',
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
              ],
              const Spacer(),
              Text(
                '${cache.cpuPercent.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                  color: cpuColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 52,
            width: double.infinity,
            child: CustomPaint(
              painter: _AreaSparklinePainter(
                values: cache.cpuHistory,
                maxValue: 100.0,
                lineColor: cpuColor,
                gridColor: AppColors.borderSubtle,
              ),
            ),
          ),
          if (cache.corePercents.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildCoreBars(cache.corePercents),
          ],
        ],
      ),
    );
  }

  Widget _buildCoreBars(List<double> cores) {
    final rows = <Widget>[];
    for (var i = 0; i < cores.length; i += 2) {
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + 2 < cores.length ? 4 : 0),
          child: Row(
            children: [
              Expanded(child: _singleCoreBar(i, cores[i])),
              const SizedBox(width: 8),
              Expanded(
                child: i + 1 < cores.length
                    ? _singleCoreBar(i + 1, cores[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _singleCoreBar(int index, double pct) {
    final color = _usageColor(pct);
    return Row(
      children: [
        SizedBox(
          width: 20,
          child: Text(
            'C$index',
            style: TextStyle(
              fontSize: 9.5,
              fontFamily: 'monospace',
              color: AppColors.textMuted,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (pct / 100.0).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.06),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 28,
          child: Text(
            '${pct.round()}%',
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 9.5,
              fontFamily: 'monospace',
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMemoryCard(
    _SessionMetricsCache cache,
    RemoteSystemMetrics data,
  ) {
    final totalKb = data.memTotalKb.toDouble();
    final usedKb = data.memUsedKb.toDouble();
    final cachedKb = data.memCachedKb.toDouble();
    final memPct = totalKb > 0 ? ((usedKb / totalKb) * 100.0).clamp(0.0, 100.0) : 0.0;
    final cachedPct =
        totalKb > 0 ? (cachedKb / totalKb).clamp(0.0, 1.0 - (memPct / 100.0)) : 0.0;

    final swapTotalKb = data.swapTotalKb.toDouble();
    final swapUsedKb = data.swapUsedKb.toDouble();
    final swapPct =
        swapTotalKb > 0 ? ((swapUsedKb / swapTotalKb) * 100.0).clamp(0.0, 100.0) : 0.0;

    final memColor = AppColors.accentPurple;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: CustomPaint(
                  painter: _RingGaugePainter(
                    percent: memPct,
                    color: memColor,
                    trackColor: Colors.white.withValues(alpha: 0.08),
                  ),
                  child: Center(
                    child: Text(
                      '${memPct.round()}%',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'monospace',
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'MEMORY',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${_formatKb(usedKb)} / ${_formatKb(totalKb)}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontFamily: 'monospace',
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: SizedBox(
                        height: 7,
                        child: Row(
                          children: [
                            Expanded(
                              flex: (memPct * 10).round().clamp(0, 1000),
                              child: Container(color: memColor),
                            ),
                            Expanded(
                              flex: (cachedPct * 1000).round().clamp(0, 1000),
                              child: Container(
                                color: AppColors.statusAmber.withValues(alpha: 0.75),
                              ),
                            ),
                            Expanded(
                              flex: math.max(
                                1,
                                1000 -
                                    (memPct * 10).round() -
                                    (cachedPct * 1000).round(),
                              ),
                              child: Container(
                                color: Colors.white.withValues(alpha: 0.06),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Text(
                          'Cached: ${_formatKb(cachedKb)}',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const Spacer(),
                        if (swapTotalKb > 0)
                          Text(
                            'Swp: ${swapPct.round()}% (${_formatKb(swapUsedKb)})',
                            style: TextStyle(
                              fontSize: 10,
                              fontFamily: 'monospace',
                              color: AppColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            width: double.infinity,
            child: CustomPaint(
              painter: _AreaSparklinePainter(
                values: cache.memHistory,
                maxValue: 100.0,
                lineColor: memColor,
                gridColor: AppColors.borderSubtle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNetworkCard(_SessionMetricsCache cache) {
    final maxVal = [
      ...cache.netRxHistory,
      ...cache.netTxHistory,
      1024.0,
    ].reduce(math.max);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'NETWORK',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                '↓ ${_formatRate(cache.netRxBps)}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontFamily: 'monospace',
                  color: AppColors.statusGreen,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '↑ ${_formatRate(cache.netTxBps)}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontFamily: 'monospace',
                  color: AppColors.accentPink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 44,
            width: double.infinity,
            child: CustomPaint(
              painter: _DualSparklinePainter(
                primary: cache.netRxHistory,
                secondary: cache.netTxHistory,
                maxValue: maxVal * 1.15,
                primaryColor: AppColors.statusGreen,
                secondaryColor: AppColors.accentPink,
                gridColor: AppColors.borderSubtle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiskCard(RemoteSystemMetrics data) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'DISKS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          ...data.disks.map((d) {
            final total = d.totalKb.toDouble();
            final used = d.usedKb.toDouble();
            final pct = total > 0 ? ((used / total) * 100.0).clamp(0.0, 100.0) : 0.0;
            final color = _usageColor(pct);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          d.mount,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontFamily: 'monospace',
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        '${_formatKb(used)} / ${_formatKb(total)} (${pct.round()}%)',
                        style: TextStyle(
                          fontSize: 10,
                          fontFamily: 'monospace',
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: (pct / 100.0).clamp(0.0, 1.0),
                      minHeight: 5,
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildProcessesCard(RemoteSystemMetrics data) {
    final procs = List<ProcessMetric>.from(data.topProcesses);
    if (_sortByMem) {
      procs.sort((a, b) => b.memPercent.compareTo(a.memPercent));
    } else {
      procs.sort((a, b) => b.cpuPercent.compareTo(a.cpuPercent));
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'TOP PROCESSES',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => setState(() => _sortByMem = !_sortByMem),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    _sortByMem
                        ? l10n('Sort: MEM%', 'Sırala: MEM%')
                        : l10n('Sort: CPU%', 'Sırala: CPU%'),
                    style: TextStyle(
                      fontSize: 9.5,
                      color: AppColors.accentPurple,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              SizedBox(
                width: 40,
                child: Text('PID', style: _procHeaderStyle()),
              ),
              SizedBox(
                width: 44,
                child: Text('CPU%', textAlign: TextAlign.right, style: _procHeaderStyle()),
              ),
              SizedBox(
                width: 40,
                child: Text('MEM%', textAlign: TextAlign.right, style: _procHeaderStyle()),
              ),
              const SizedBox(width: 6),
              Expanded(child: Text('CMD', style: _procHeaderStyle())),
            ],
          ),
          const SizedBox(height: 3),
          ...procs.take(10).map((p) {
            final cpuColor = _usageColor(p.cpuPercent);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${p.pid}',
                      style: TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      p.cpuPercent.toStringAsFixed(1),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: cpuColor,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      p.memPercent.toStringAsFixed(1),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      p.command,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontFamily: 'monospace',
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  TextStyle _procHeaderStyle() {
    return TextStyle(
      fontSize: 9.5,
      fontWeight: FontWeight.w700,
      color: AppColors.textMuted,
    );
  }

  Color _usageColor(double pct) {
    if (pct >= 85) return AppColors.accentPink;
    if (pct >= 60) return AppColors.statusAmber;
    return AppColors.statusGreen;
  }

  String _formatUptime(int secs) {
    if (secs <= 0) return '0m';
    final d = secs ~/ 86400;
    final h = (secs % 86400) ~/ 3600;
    final m = (secs % 3600) ~/ 60;
    if (d > 0) return '${d}d ${h}h ${m}m';
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  String _formatKb(double kb) {
    if (kb >= 1024 * 1024) {
      return '${(kb / (1024 * 1024)).toStringAsFixed(1)}G';
    }
    if (kb >= 1024) {
      return '${(kb / 1024).toStringAsFixed(0)}M';
    }
    return '${kb.toStringAsFixed(0)}K';
  }

  String _formatRate(double bps) {
    if (bps >= 1024 * 1024) {
      return '${(bps / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    if (bps >= 1024) {
      return '${(bps / 1024).toStringAsFixed(1)} KB/s';
    }
    return '${bps.toStringAsFixed(0)} B/s';
  }
}

class _AreaSparklinePainter extends CustomPainter {
  final List<double> values;
  final double maxValue;
  final Color lineColor;
  final Color gridColor;

  _AreaSparklinePainter({
    required this.values,
    required this.maxValue,
    required this.lineColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.7;
    for (final frac in [0.25, 0.5, 0.75]) {
      final y = size.height * frac;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (values.isEmpty) return;

    final maxV = maxValue <= 0 ? 1.0 : maxValue;
    final count = values.length;
    final step = count > 1 ? size.width / (count - 1) : size.width;

    final linePath = Path();
    final fillPath = Path();

    for (var i = 0; i < count; i++) {
      final x = count == 1 ? size.width : i * step;
      final norm = (values[i] / maxV).clamp(0.0, 1.0);
      final y = size.height - (norm * (size.height - 4)) - 2;
      if (i == 0) {
        linePath.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        linePath.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }

    fillPath.lineTo(count == 1 ? size.width : (count - 1) * step, size.height);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.35),
          lineColor.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _AreaSparklinePainter oldDelegate) => true;
}

class _DualSparklinePainter extends CustomPainter {
  final List<double> primary;
  final List<double> secondary;
  final double maxValue;
  final Color primaryColor;
  final Color secondaryColor;
  final Color gridColor;

  _DualSparklinePainter({
    required this.primary,
    required this.secondary,
    required this.maxValue,
    required this.primaryColor,
    required this.secondaryColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.7;
    canvas.drawLine(
      Offset(0, size.height * 0.5),
      Offset(size.width, size.height * 0.5),
      gridPaint,
    );

    _drawLine(canvas, size, primary, primaryColor);
    _drawLine(canvas, size, secondary, secondaryColor);
  }

  void _drawLine(Canvas canvas, Size size, List<double> values, Color color) {
    if (values.isEmpty) return;
    final maxV = maxValue <= 0 ? 1.0 : maxValue;
    final count = values.length;
    final step = count > 1 ? size.width / (count - 1) : size.width;
    final path = Path();
    for (var i = 0; i < count; i++) {
      final x = count == 1 ? size.width : i * step;
      final norm = (values[i] / maxV).clamp(0.0, 1.0);
      final y = size.height - (norm * (size.height - 4)) - 2;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _DualSparklinePainter oldDelegate) => true;
}

class _RingGaugePainter extends CustomPainter {
  final double percent;
  final Color color;
  final Color trackColor;

  _RingGaugePainter({
    required this.percent,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 4;
    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, radius, trackPaint);

    final sweep = (percent.clamp(0.0, 100.0) / 100.0) * 2 * math.pi;
    final arcPaint = Paint()
      ..color = color
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingGaugePainter oldDelegate) =>
      oldDelegate.percent != percent || oldDelegate.color != color;
}
