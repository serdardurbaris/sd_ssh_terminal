import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/models/ssh_models.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';

class DraggedFileEntry {
  final FileEntry entry;
  final bool fromRemote;

  const DraggedFileEntry({
    required this.entry,
    required this.fromRemote,
  });
}

class FilePane extends StatefulWidget {
  final String title;
  final bool isRemote;
  final String currentPath;
  final List<FileEntry> entries;
  final VoidCallback onNavigateUp;
  final VoidCallback onNavigateHome;
  final VoidCallback onRefresh;
  final ValueChanged<FileEntry> onOpenEntry;
  final ValueChanged<FileEntry> onTransferEntry;
  final void Function(FileEntry sourceEntry, String targetDir)? onReceiveDrop;
  final void Function(BuildContext context, Offset globalPosition, FileEntry? entry)?
      onSecondaryTap;

  const FilePane({
    super.key,
    required this.title,
    required this.isRemote,
    required this.currentPath,
    required this.entries,
    required this.onNavigateUp,
    required this.onNavigateHome,
    required this.onRefresh,
    required this.onOpenEntry,
    required this.onTransferEntry,
    this.onReceiveDrop,
    this.onSecondaryTap,
  });

  @override
  State<FilePane> createState() => _FilePaneState();
}

class _FilePaneState extends State<FilePane> {
  String? _selectedPath;
  double _sizeWidth = 72;
  double _modifiedWidth = 116;
  double _permissionsWidth = 92;

  FileEntry? get _selectedEntry {
    if (_selectedPath == null) return null;
    for (final entry in widget.entries) {
      if (entry.fullPath == _selectedPath) return entry;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedEntry;

    return Container(
      color: AppColors.bgPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Pane header
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: AppColors.bgHeader,
              border: Border(
                bottom: BorderSide(color: AppColors.borderSubtle),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    color: widget.isRemote
                        ? AppColors.accentPurple.withValues(alpha: 0.25)
                        : Colors.white.withValues(alpha: 0.10),
                    border: Border.all(
                      color: widget.isRemote
                          ? AppColors.accentPurple.withValues(alpha: 0.5)
                          : AppColors.borderSubtle,
                    ),
                  ),
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.currentPath,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontFamily: 'Menlo',
                      color: AppColors.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _PaneActionButton(
                  icon: Icons.arrow_upward_rounded,
                  tooltip: 'Parent Directory',
                  onTap: widget.onNavigateUp,
                ),
                _PaneActionButton(
                  icon: Icons.home_outlined,
                  tooltip: 'Home Directory',
                  onTap: widget.onNavigateHome,
                ),
                _PaneActionButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Refresh',
                  onTap: widget.onRefresh,
                ),
                if (selected != null)
                  _PaneActionButton(
                    icon: widget.isRemote
                        ? Icons.download_rounded
                        : Icons.upload_rounded,
                    tooltip: widget.isRemote
                        ? 'Download to Local'
                        : 'Upload to Server',
                    highlight: true,
                    onTap: () => widget.onTransferEntry(selected),
                  ),
              ],
            ),
          ),
          // Column headers & file list share computed column widths
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final handlesWidth = widget.isRemote ? 18.0 : 12.0;
                final maxFixed = (constraints.maxWidth - 24 - 60 - handlesWidth)
                    .clamp(120.0, double.infinity);
                var sizeW = _sizeWidth;
                var modW = _modifiedWidth;
                var permW = widget.isRemote ? _permissionsWidth : 0.0;
                final sum = sizeW + modW + permW;
                if (sum > maxFixed && sum > 0) {
                  final scale = maxFixed / sum;
                  sizeW *= scale;
                  modW *= scale;
                  permW *= scale;
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Column headers
                    Container(
                      height: 26,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.02),
                        border: Border(
                          bottom: BorderSide(color: AppColors.borderSubtle),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Name',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textMuted,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          _ColumnResizeHandle(
                            onDrag: (dx) {
                              setState(() {
                                _sizeWidth = (_sizeWidth - dx).clamp(48.0, 220.0);
                              });
                            },
                          ),
                          SizedBox(
                            width: sizeW,
                            child: Text(
                              'Size',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textMuted,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          _ColumnResizeHandle(
                            onDrag: (dx) {
                              setState(() {
                                _sizeWidth = (_sizeWidth + dx).clamp(48.0, 220.0);
                                _modifiedWidth =
                                    (_modifiedWidth - dx).clamp(80.0, 240.0);
                              });
                            },
                          ),
                          SizedBox(
                            width: modW,
                            child: Text(
                              'Modified',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textMuted,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (widget.isRemote) ...[
                            _ColumnResizeHandle(
                              onDrag: (dx) {
                                setState(() {
                                  _modifiedWidth =
                                      (_modifiedWidth + dx).clamp(80.0, 240.0);
                                  _permissionsWidth =
                                      (_permissionsWidth - dx).clamp(72.0, 180.0);
                                });
                              },
                            ),
                            SizedBox(
                              width: permW,
                              child: Text(
                                'Permissions',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textMuted,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // File list (also acts as drop target from the opposite pane)
                    Expanded(
                      child: DragTarget<DraggedFileEntry>(
                        onWillAcceptWithDetails: (details) =>
                            widget.onReceiveDrop != null &&
                            details.data.fromRemote != widget.isRemote,
                        onAcceptWithDetails: (details) {
                          widget.onReceiveDrop?.call(
                            details.data.entry,
                            widget.currentPath,
                          );
                        },
                        builder: (context, candidateData, rejectedData) {
                          final isDropping = candidateData.isNotEmpty;
                          return Stack(
                            children: [
                              Container(
                                decoration: isDropping
                                    ? BoxDecoration(
                                        border: Border.all(
                                          color: widget.isRemote
                                              ? AppColors.accentPink
                                              : AppColors.statusGreen,
                                          width: 1.5,
                                        ),
                                        color: (widget.isRemote
                                                ? AppColors.accentPink
                                                : AppColors.statusGreen)
                                            .withValues(alpha: 0.06),
                                      )
                                    : null,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onSecondaryTapUp: widget.onSecondaryTap == null
                                      ? null
                                      : (details) => widget.onSecondaryTap!(
                                            context,
                                            details.globalPosition,
                                            null,
                                          ),
                                  child: widget.entries.isEmpty
                                      ? Center(
                                          child: Text(
                                            'Empty directory',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: AppColors.textMuted,
                                            ),
                                          ),
                                        )
                                      : ListView.builder(
                                          itemCount: widget.entries.length,
                                          itemExtent: 28,
                                          itemBuilder: (context, index) {
                                            final entry = widget.entries[index];
                                            final isSelected =
                                                entry.fullPath == _selectedPath;
                                            return _buildDraggableRow(
                                              entry,
                                              index,
                                              isSelected,
                                              sizeWidth: sizeW,
                                              modifiedWidth: modW,
                                              permissionsWidth: permW,
                                            );
                                          },
                                        ),
                                ),
                              ),
                              if (isDropping)
                                Positioned(
                                  left: 10,
                                  right: 10,
                                  bottom: 8,
                                  child: IgnorePointer(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(6),
                                        color: AppColors.bgHeader
                                            .withValues(alpha: 0.92),
                                        border: Border.all(
                                          color: widget.isRemote
                                              ? AppColors.accentPink
                                              : AppColors.statusGreen,
                                        ),
                                      ),
                                      child: Text(
                                        widget.isRemote
                                            ? 'Upload to ${widget.currentPath}'
                                            : 'Download to ${widget.currentPath}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textPrimary,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          // Footer summary
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.borderSubtle)),
            ),
            child: Row(
              children: [
                Text(
                  '${widget.entries.length} items',
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDraggableRow(
    FileEntry entry,
    int index,
    bool isSelected, {
    required double sizeWidth,
    required double modifiedWidth,
    required double permissionsWidth,
  }) {
    Widget rowContent({bool dropHighlight = false}) {
      return GestureDetector(
        onTap: () => setState(() => _selectedPath = entry.fullPath),
        onSecondaryTapUp: widget.onSecondaryTap == null
            ? null
            : (details) {
                setState(() => _selectedPath = entry.fullPath);
                widget.onSecondaryTap!(context, details.globalPosition, entry);
              },
        onDoubleTap: () {
          if (entry.isDirectory) {
            widget.onOpenEntry(entry);
          } else {
            widget.onTransferEntry(entry);
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: dropHighlight
                ? AppColors.accentPink.withValues(alpha: 0.22)
                : isSelected
                    ? AppColors.accentPurple.withValues(alpha: 0.24)
                    : index.isEven
                        ? Colors.transparent
                        : Colors.white.withValues(alpha: 0.015),
            border: dropHighlight
                ? Border.all(color: AppColors.accentPink, width: 1)
                : null,
          ),
          child: Row(
            children: [
              Icon(
                entry.isDirectory
                    ? Icons.folder_rounded
                    : Icons.insert_drive_file_outlined,
                size: 15,
                color: entry.isDirectory
                    ? const Color(0xFF60A5FA)
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.name,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: sizeWidth,
                child: Text(
                  entry.formattedSize,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: modifiedWidth,
                child: Text(
                  _formatDate(entry.modified),
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.isRemote) ...[
                const SizedBox(width: 6),
                SizedBox(
                  width: permissionsWidth,
                  child: Text(
                    '${entry.isDirectory ? 'd' : '-'}${entry.permissions}',
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'Menlo',
                      color: AppColors.textMuted,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    Widget row = rowContent();
    if (entry.isDirectory) {
      row = DragTarget<DraggedFileEntry>(
        onWillAcceptWithDetails: (details) =>
            widget.onReceiveDrop != null &&
            details.data.fromRemote != widget.isRemote,
        onAcceptWithDetails: (details) {
          widget.onReceiveDrop?.call(details.data.entry, entry.fullPath);
        },
        builder: (context, candidateData, rejectedData) =>
            rowContent(dropHighlight: candidateData.isNotEmpty),
      );
    }

    return Draggable<DraggedFileEntry>(
      data: DraggedFileEntry(entry: entry, fromRemote: widget.isRemote),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            color: AppColors.bgHeader.withValues(alpha: 0.95),
            border: Border.all(color: AppColors.accentPurple),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 10,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                entry.isDirectory
                    ? Icons.folder_rounded
                    : Icons.insert_drive_file_outlined,
                size: 14,
                color: entry.isDirectory
                    ? const Color(0xFF60A5FA)
                    : AppColors.textPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                entry.name,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: row),
      child: row,
    );
  }

  String _formatDate(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d $hh:$mm';
  }
}

class _ColumnResizeHandle extends StatelessWidget {
  final ValueChanged<double> onDrag;

  const _ColumnResizeHandle({required this.onDrag});

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (details) => onDrag(details.delta.dx),
        child: SizedBox(
          width: 6,
          height: 26,
          child: Center(
            child: Container(
              width: 1,
              height: 14,
              color: AppColors.borderSubtle,
            ),
          ),
        ),
      ),
    );
  }
}

class _PaneActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool highlight;

  const _PaneActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(
            icon,
            size: 15,
            color: highlight ? AppColors.accentPink : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
