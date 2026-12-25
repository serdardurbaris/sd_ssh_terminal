import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/models/ssh_models.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';
import 'package:sd_ssh_terminal/services/onekey_store.dart';
import 'package:sd_ssh_terminal/widgets/new_session_dialog.dart';
import 'package:sd_ssh_terminal/widgets/onekey_manager_dialog.dart';

class HostsSidebar extends StatefulWidget {
  final List<SavedHost> hosts;
  final Set<String> connectedHostIds;
  final String? selectedHostId;
  final OneKeyStore oneKeyStore;
  final ValueChanged<SavedHost> onConnectHost;
  final ValueChanged<SavedHost> onSaveHost;
  final ValueChanged<String> onDeleteHost;
  final ValueChanged<Map<String, String>> onApplyHostOneKeys;
  final ValueChanged<String>? onOneKeyRemoved;

  const HostsSidebar({
    super.key,
    required this.hosts,
    required this.connectedHostIds,
    required this.selectedHostId,
    required this.oneKeyStore,
    required this.onConnectHost,
    required this.onSaveHost,
    required this.onDeleteHost,
    required this.onApplyHostOneKeys,
    this.onOneKeyRemoved,
  });

  @override
  State<HostsSidebar> createState() => _HostsSidebarState();
}

class _HostsSidebarState extends State<HostsSidebar> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.hosts.where((h) {
      if (_filter.isEmpty) return true;
      final q = _filter.toLowerCase();
      return h.name.toLowerCase().contains(q) ||
          h.host.toLowerCase().contains(q) ||
          h.username.toLowerCase().contains(q);
    }).toList();

    return Container(
      width: 236,
      color: AppColors.bgSidebar.withValues(alpha: 0.72),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                Text(
                  'SERVERS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: AppColors.textMuted,
                  ),
                ),
                const Spacer(),
                _HeaderIconButton(
                  icon: Icons.add_rounded,
                  tooltip: 'Add Server',
                  onTap: () => _openHostDialog(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: SizedBox(
              height: 30,
              child: TextField(
                onChanged: (v) => setState(() => _filter = v.trim()),
                style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Filter servers...',
                  hintStyle:
                      TextStyle(fontSize: 12, color: AppColors.textMuted),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 15,
                    color: AppColors.textMuted,
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 30),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: AppColors.borderSubtle),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: AppColors.borderSubtle),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: AppColors.accentPurple.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No servers found',
                      style:
                          TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final host = filtered[index];
                      final isConnected =
                          widget.connectedHostIds.contains(host.id);
                      final isSelected = widget.selectedHostId == host.id;
                      return _HostTile(
                        host: host,
                        isConnected: isConnected,
                        isSelected: isSelected,
                        onTap: () => widget.onConnectHost(host),
                        onEdit: () => _openHostDialog(context, existing: host),
                        onDelete: () => widget.onDeleteHost(host.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _openHostDialog(
    BuildContext context, {
    SavedHost? existing,
  }) async {
    final result = await showDialog<NewSessionResult>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => NewSessionDialog(
        existing: existing,
        oneKeyStore: widget.oneKeyStore,
        onManageOneKeys: () => _openOneKeyManager(dialogContext),
      ),
    );

    if (result != null) {
      widget.onSaveHost(result.host);
      if (result.connectNow) {
        widget.onConnectHost(result.host);
      }
    }
  }

  Future<void> _openOneKeyManager(BuildContext context) async {
    final result = await showDialog<OneKeyManagerResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => OneKeyManagerDialog(
        store: widget.oneKeyStore,
        hosts: widget.hosts,
        onOneKeyRemoved: widget.onOneKeyRemoved,
      ),
    );
    if (result != null && result.hostOneKeyUpdates.isNotEmpty) {
      widget.onApplyHostOneKeys(result.hostOneKeyUpdates);
    }
  }
}

class _HostTile extends StatefulWidget {
  final SavedHost host;
  final bool isConnected;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _HostTile({
    required this.host,
    required this.isConnected,
    required this.isSelected,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_HostTile> createState() => _HostTileState();
}

class _HostTileState extends State<_HostTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 3),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: widget.isSelected
                ? Colors.white.withValues(alpha: 0.13)
                : _hovered
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.transparent,
            border: Border.all(
              color: widget.isSelected
                  ? AppColors.accentPurple.withValues(alpha: 0.5)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.isConnected
                      ? AppColors.statusGreen
                      : Colors.white.withValues(alpha: 0.22),
                  boxShadow: widget.isConnected
                      ? [
                          BoxShadow(
                            color: AppColors.statusGreen.withValues(alpha: 0.6),
                            blurRadius: 6,
                          ),
                        ]
                      : null,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.host.name,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      widget.host.connectionSummary,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (_hovered) ...[
                _HeaderIconButton(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit',
                  onTap: widget.onEdit,
                ),
                const SizedBox(width: 2),
                _HeaderIconButton(
                  icon: Icons.delete_outline_rounded,
                  tooltip: 'Delete',
                  onTap: widget.onDelete,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 15, color: AppColors.textSecondary),
        ),
      ),
    );
  }
}


