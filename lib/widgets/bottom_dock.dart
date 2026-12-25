import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/models/app_settings.dart';
import 'package:sd_ssh_terminal/models/ssh_models.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';
import 'package:xterm/xterm.dart';

enum BottomDockTab { localTerminal, terminal, transfer }

class BottomDock extends StatelessWidget {
  final double height;
  final bool isCollapsed;
  final BottomDockTab activeTab;
  final AppSettings settings;
  final ServerSession? localSession;
  final ServerSession? session;
  final ValueChanged<double> onResizeDelta;
  final ValueChanged<BottomDockTab> onSelectTab;
  final VoidCallback onToggleCollapse;
  final VoidCallback onClearCompletedTransfers;

  const BottomDock({
    super.key,
    required this.height,
    required this.isCollapsed,
    required this.activeTab,
    this.settings = const AppSettings(),
    required this.localSession,
    required this.session,
    required this.onResizeDelta,
    required this.onSelectTab,
    required this.onToggleCollapse,
    required this.onClearCompletedTransfers,
  });

  @override
  Widget build(BuildContext context) {
    final transfers = session?.transfers ?? const <TransferItem>[];
    final activeTransferCount =
        transfers.where((t) => t.status == TransferStatus.running).length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Draggable splitter handle
        MouseRegion(
          cursor: SystemMouseCursors.resizeRow,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (details) => onResizeDelta(-details.delta.dy),
            child: Container(
              height: 5,
              color: Colors.transparent,
              child: Center(
                child: Container(
                  height: 1,
                  color: AppColors.borderMedium,
                ),
              ),
            ),
          ),
        ),
        // Dock tab bar
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: AppColors.bgHeader,
            border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
          ),
          child: Row(
            children: [
              _DockTabButton(
                label: 'Local Terminal',
                icon: Icons.computer_rounded,
                isActive: activeTab == BottomDockTab.localTerminal,
                onTap: () => onSelectTab(BottomDockTab.localTerminal),
              ),
              if (session != null) ...[
                const SizedBox(width: 6),
                _DockTabButton(
                  label: 'SSH Terminal',
                  icon: Icons.terminal_rounded,
                  isActive: activeTab == BottomDockTab.terminal,
                  onTap: () => onSelectTab(BottomDockTab.terminal),
                ),
              ],
              const SizedBox(width: 6),
              _DockTabButton(
                label: 'Transfer',
                icon: Icons.swap_vert_rounded,
                badgeCount: activeTransferCount,
                isActive: activeTab == BottomDockTab.transfer,
                onTap: () => onSelectTab(BottomDockTab.transfer),
              ),
              const Spacer(),
              if (activeTab == BottomDockTab.transfer && transfers.isNotEmpty)
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 24),
                  ),
                  onPressed: onClearCompletedTransfers,
                  child: Text(
                    'Clear Completed',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                iconSize: 16,
                color: AppColors.textSecondary,
                tooltip: isCollapsed ? 'Expand Panel' : 'Collapse Panel',
                icon: Icon(
                  isCollapsed
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                ),
                onPressed: onToggleCollapse,
              ),
            ],
          ),
        ),
        if (!isCollapsed)
          SizedBox(
            height: height,
            child: switch (activeTab) {
              BottomDockTab.localTerminal => _buildTerminalBody(localSession),
              BottomDockTab.terminal =>
                _buildTerminalBody(session ?? localSession),
              BottomDockTab.transfer => _buildTransferBody(transfers),
            },
          ),
      ],
    );
  }

  Widget _buildTerminalBody(ServerSession? current) {
    if (current == null) {
      return Container(
        color: AppColors.bgDeep,
        child: Center(
          child: Text(
            'Select or add a server to open an SSH terminal',
            style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
          ),
        ),
      );
    }

    final cursorType = switch (settings.terminalCursorType) {
      'Underline' => TerminalCursorType.underline,
      'Vertical Bar' => TerminalCursorType.verticalBar,
      _ => TerminalCursorType.block,
    };

    return Container(
      color: AppColors.terminalBg,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      child: TerminalView(
        current.terminal,
        key: ValueKey(current.id),
        autofocus: true,
        backgroundOpacity: 1.0,
        cursorType: cursorType,
        textStyle: TerminalStyle(
          fontFamily: settings.terminalFontFamily,
          fontSize: settings.terminalFontSize,
        ),
        theme: AppColors.terminalTheme,
      ),
    );
  }

  Widget _buildTransferBody(List<TransferItem> transfers) {
    if (transfers.isEmpty) {
      return Container(
        color: AppColors.bgDeep,
        child: Center(
          child: Text(
            'No transfers queued. Double-click a file or use Upload/Download.',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ),
      );
    }

    return Container(
      color: AppColors.bgDeep,
      child: ListView.separated(
        padding: const EdgeInsets.all(10),
        itemCount: transfers.length,
        separatorBuilder: (_, _) => const SizedBox(height: 6),
        itemBuilder: (context, index) {
          final item = transfers[index];
          final isUpload = item.direction == TransferDirection.upload;
          final pct = (item.progress * 100).clamp(0, 100).toStringAsFixed(0);
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: Colors.white.withValues(alpha: 0.04),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              children: [
                Icon(
                  isUpload ? Icons.upload_rounded : Icons.download_rounded,
                  size: 16,
                  color: isUpload ? AppColors.accentPink : AppColors.statusGreen,
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.fileName,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${item.sourcePath} -> ${item.targetPath}',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 160,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: item.progress,
                      minHeight: 6,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        item.status == TransferStatus.completed
                            ? AppColors.statusGreen
                            : AppColors.accentPurple,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 40,
                  child: Text(
                    '$pct%',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DockTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final int badgeCount;
  final VoidCallback onTap;

  const _DockTabButton({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          color: isActive
              ? AppColors.accentPurple.withValues(alpha: 0.24)
              : Colors.transparent,
          border: Border.all(
            color: isActive
                ? AppColors.accentPurple.withValues(alpha: 0.5)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13.5,
              color: isActive ? Colors.white : AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                color: isActive ? Colors.white : AppColors.textSecondary,
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  color: AppColors.accentPink,
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
