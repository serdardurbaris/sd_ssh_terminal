import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/l10n/app_l10n.dart';
import 'package:sd_ssh_terminal/src/rust/api/terminal.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';

class RemotePropertiesDialog extends StatefulWidget {
  final String sessionId;
  final RemoteFileProperties properties;

  const RemotePropertiesDialog({
    super.key,
    required this.sessionId,
    required this.properties,
  });

  @override
  State<RemotePropertiesDialog> createState() => _RemotePropertiesDialogState();
}

class _RemotePropertiesDialogState extends State<RemotePropertiesDialog> {
  late int _mode;
  late int _selectedUid;
  late int _selectedGid;
  late final TextEditingController _octalCtrl;
  bool _recursive = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _mode = widget.properties.mode & 0xFFF; // 0o7777
    _selectedUid = widget.properties.uid;
    _selectedGid = widget.properties.gid;
    _octalCtrl = TextEditingController(text: _formatOctal(_mode));
  }

  @override
  void dispose() {
    _octalCtrl.dispose();
    super.dispose();
  }

  String _formatOctal(int mode) {
    return (mode & 0xFFF).toRadixString(8).padLeft(4, '0');
  }

  void _toggleBit(int bit, bool? value) {
    setState(() {
      if (value == true) {
        _mode |= bit;
      } else {
        _mode &= ~bit;
      }
      _octalCtrl.text = _formatOctal(_mode);
    });
  }

  void _onOctalChanged(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed.length > 4) return;
    final parsed = int.tryParse(trimmed, radix: 8);
    if (parsed == null) return;
    setState(() {
      _mode = parsed & 0xFFF;
    });
  }

  String _formatTimestamp(int epochSecs) {
    if (epochSecs <= 0) return '-';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochSecs * 1000);
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$y/$m/$d $hh:$mm:$ss';
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes bytes';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB ($bytes bytes)';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB ($bytes bytes)';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB ($bytes bytes)';
  }

  String _parentLocation(String fullPath) {
    final idx = fullPath.lastIndexOf('/');
    if (idx <= 0) return '/';
    return '${fullPath.substring(0, idx)}/';
  }

  String _typeLabel() {
    if (widget.properties.isDirectory) return 'Directory';
    final name = widget.properties.name;
    final dot = name.lastIndexOf('.');
    if (dot == -1 || dot == name.length - 1) return 'File';
    return '${name.substring(dot + 1).toUpperCase()} File';
  }

  List<RemotePrincipal> _buildPrincipalOptions(
    List<RemotePrincipal> list,
    int currentId,
  ) {
    final items = List<RemotePrincipal>.from(list);
    if (!items.any((p) => p.id == currentId)) {
      items.insert(0, RemotePrincipal(id: currentId, name: 'uid:$currentId'));
    }
    return items;
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final ownerOrGroupChanged =
          _selectedUid != widget.properties.uid ||
          _selectedGid != widget.properties.gid;
      await sftpSetProperties(
        sessionId: widget.sessionId,
        path: widget.properties.path,
        mode: _mode,
        uid: ownerOrGroupChanged ? _selectedUid : null,
        gid: ownerOrGroupChanged ? _selectedGid : null,
        recursive: widget.properties.isDirectory && _recursive,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = _buildPrincipalOptions(
      widget.properties.users,
      widget.properties.uid,
    );
    final groups = _buildPrincipalOptions(
      widget.properties.groups,
      widget.properties.gid,
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 560,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppColors.bgPanel,
          border: Border.all(color: AppColors.borderMedium),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  widget.properties.isDirectory
                      ? Icons.folder_rounded
                      : Icons.insert_drive_file_outlined,
                  size: 26,
                  color: widget.properties.isDirectory
                      ? const Color(0xFF60A5FA)
                      : AppColors.textPrimary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.properties.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(color: AppColors.borderSubtle, height: 1),
            const SizedBox(height: 10),
            _metaRow('Type:', _typeLabel()),
            _metaRow('Location:', _parentLocation(widget.properties.path)),
            const SizedBox(height: 6),
            Divider(color: AppColors.borderSubtle, height: 1),
            const SizedBox(height: 10),
            _metaRow('Size:', _formatSize(widget.properties.sizeBytes.toInt())),
            _metaRow(
              'Modified:',
              _formatTimestamp(widget.properties.modifiedEpochSecs.toInt()),
            ),
            _metaRow(
              'Accessed:',
              _formatTimestamp(widget.properties.accessedEpochSecs.toInt()),
            ),
            const SizedBox(height: 6),
            Divider(color: AppColors.borderSubtle, height: 1),
            const SizedBox(height: 12),
            _principalRow(
              label: 'Owner:',
              value: _selectedUid,
              items: users,
              onChanged: (v) {
                if (v != null) setState(() => _selectedUid = v);
              },
            ),
            const SizedBox(height: 8),
            _principalRow(
              label: 'Group:',
              value: _selectedGid,
              items: groups,
              onChanged: (v) {
                if (v != null) setState(() => _selectedGid = v);
              },
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 100,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Permissions:',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      _permRow(
                        'User',
                        const [
                          ('R', 0x100), // 0400
                          ('W', 0x080), // 0200
                          ('X', 0x040), // 0100
                          ('UID', 0x800), // 04000
                        ],
                      ),
                      const SizedBox(height: 6),
                      _permRow(
                        'Group',
                        const [
                          ('R', 0x020), // 0040
                          ('W', 0x010), // 0020
                          ('X', 0x008), // 0010
                          ('GID', 0x400), // 02000
                        ],
                      ),
                      const SizedBox(height: 6),
                      _permRow(
                        'Others',
                        const [
                          ('R', 0x004), // 0004
                          ('W', 0x002), // 0002
                          ('X', 0x001), // 0001
                          ('Sticky', 0x200), // 01000
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox(width: 100),
                SizedBox(
                  width: 72,
                  child: Text(
                    'Octal:',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  child: SizedBox(
                    height: 30,
                    child: TextField(
                      controller: _octalCtrl,
                      onChanged: _onOctalChanged,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontFamily: 'Menlo',
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: AppColors.borderSubtle),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: AppColors.borderSubtle),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: AppColors.accentPurple),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (widget.properties.isDirectory) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const SizedBox(width: 100),
                  Checkbox(
                    value: _recursive,
                    activeColor: AppColors.accentPurple,
                    onChanged: (v) => setState(() => _recursive = v ?? false),
                  ),
                  Text(
                    l10n(
                      'Apply to subfolders and files',
                      'Alt klasör ve dosyalara da uygula',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(fontSize: 11.5, color: Colors.redAccent),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  child: Text(
                    'Cancel',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('OK'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _principalRow({
    required String label,
    required int value,
    required List<RemotePrincipal> items,
    required ValueChanged<int?> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ),
        Expanded(
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              color: Colors.white.withValues(alpha: 0.06),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: value,
                isExpanded: true,
                dropdownColor: AppColors.bgHeader,
                style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                items: items
                    .map(
                      (p) => DropdownMenuItem<int>(
                        value: p.id,
                        child: Text('${p.name} [${p.id}]'),
                      ),
                    )
                    .toList(),
                onChanged: onChanged,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _permRow(String groupLabel, List<(String, int)> bits) {
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            groupLabel,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ),
        for (final (label, bit) in bits)
          Expanded(
            child: InkWell(
              onTap: () => _toggleBit(bit, (_mode & bit) == 0),
              borderRadius: BorderRadius.circular(4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: Checkbox(
                      value: (_mode & bit) != 0,
                      activeColor: AppColors.accentPurple,
                      onChanged: (v) => _toggleBit(bit, v),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
