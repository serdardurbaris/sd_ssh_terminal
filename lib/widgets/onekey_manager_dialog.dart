import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/l10n/app_l10n.dart';
import 'package:sd_ssh_terminal/models/onekey_models.dart';
import 'package:sd_ssh_terminal/models/ssh_models.dart';
import 'package:sd_ssh_terminal/services/onekey_store.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';
import 'package:sd_ssh_terminal/widgets/session_advanced_sections.dart';

class OneKeyManagerResult {
  final Map<String, String> hostOneKeyUpdates;

  const OneKeyManagerResult({this.hostOneKeyUpdates = const {}});
}

class OneKeyManagerDialog extends StatefulWidget {
  final OneKeyStore store;
  final List<SavedHost> hosts;
  final ValueChanged<String>? onOneKeyRemoved;

  const OneKeyManagerDialog({
    super.key,
    required this.store,
    required this.hosts,
    this.onOneKeyRemoved,
  });

  @override
  State<OneKeyManagerDialog> createState() => _OneKeyManagerDialogState();
}

class _OneKeyManagerDialogState extends State<OneKeyManagerDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  OneKeyType _activeKeyType = OneKeyType.ssh;
  OneKeyProfile? _selectedProfile;
  final Set<String> _selectedHostIds = {};
  String _sessionFilter = '';
  String _batchOneKey = 'None';
  String _profileFilter = '';

  late TextEditingController _nameCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _userCtrl;
  late TextEditingController _passwordCtrl;
  late TextEditingController _keyPathCtrl;
  AuthMethod _authMethod = AuthMethod.password;
  bool _useAgent = true;
  List<ExpectRule> _expectRules = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(_onTabChanged);
    _nameCtrl = TextEditingController();
    _descCtrl = TextEditingController();
    _userCtrl = TextEditingController();
    _passwordCtrl = TextEditingController();
    _keyPathCtrl = TextEditingController();
    widget.store.addListener(_onStoreChanged);
    _pickInitialProfile();
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _userCtrl.dispose();
    _passwordCtrl.dispose();
    _keyPathCtrl.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) return;
    setState(() {
      if (_selectedProfile != null) {
        final refreshed = widget.store.byId(_selectedProfile!.id);
        if (refreshed != null) {
          _loadProfileIntoEditors(refreshed);
        } else {
          _selectedProfile = null;
          _pickInitialProfile();
        }
      }
    });
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    if (_tabController.index <= 1) {
      final type =
          _tabController.index == 0 ? OneKeyType.ssh : OneKeyType.expect;
      if (_activeKeyType != type) {
        setState(() {
          _activeKeyType = type;
          _pickInitialProfile();
        });
      }
    }
  }

  void _pickInitialProfile() {
    final list = _filteredProfiles();
    if (list.isEmpty) {
      _selectedProfile = null;
      _clearEditors();
      return;
    }
    final currentId = _selectedProfile?.id;
    OneKeyProfile next = list.first;
    if (currentId != null) {
      for (final profile in list) {
        if (profile.id == currentId) {
          next = profile;
          break;
        }
      }
    }
    _loadProfileIntoEditors(next);
  }

  List<OneKeyProfile> _filteredProfiles() {
    final list = widget.store.profilesOfType(_activeKeyType);
    if (_profileFilter.trim().isEmpty) return list;
    final terms = _profileFilter.toLowerCase().split(RegExp(r'\s+'));
    return list.where((p) {
      final hay =
          '${p.name} ${p.summary} ${p.description}'.toLowerCase();
      return terms.every(hay.contains);
    }).toList();
  }

  void _loadProfileIntoEditors(OneKeyProfile profile) {
    _selectedProfile = profile;
    _nameCtrl.text = profile.name;
    _descCtrl.text = profile.description;
    _userCtrl.text = profile.username;
    _passwordCtrl.text = profile.password;
    _keyPathCtrl.text = profile.keyPath;
    _authMethod = profile.authMethod;
    _useAgent = profile.useAgent;
    _expectRules = profile.expectRules
        .map((r) => r.copyWith())
        .toList(growable: true);
  }

  void _clearEditors() {
    _nameCtrl.clear();
    _descCtrl.clear();
    _userCtrl.clear();
    _passwordCtrl.clear();
    _keyPathCtrl.clear();
    _expectRules = [];
  }

  void _createProfile() {
    final draft = widget.store.createDraft(_activeKeyType);
    widget.store.upsert(draft);
    _loadProfileIntoEditors(draft);
    setState(() {});
  }

  void _deleteProfile() {
    final profile = _selectedProfile;
    if (profile == null) return;
    final removedName = profile.name;
    widget.store.remove(profile.id);
    widget.onOneKeyRemoved?.call(removedName);
    setState(_pickInitialProfile);
  }

  void _saveProfile() {
    final profile = _selectedProfile;
    if (profile == null) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _showSnack(l10n('OneKey name cannot be empty.', 'OneKey adı boş olamaz.'));
      return;
    }
    if (widget.store.containsName(name, exceptId: profile.id)) {
      _showSnack(
        l10n(
          'Another OneKey with this name already exists.',
          'Bu isimde başka bir OneKey zaten var.',
        ),
      );
      return;
    }
    widget.store.upsert(
      profile.copyWith(
        name: name,
        description: _descCtrl.text.trim(),
        username: _userCtrl.text.trim(),
        password: _passwordCtrl.text,
        keyPath: _keyPathCtrl.text.trim(),
        authMethod: _authMethod,
        useAgent: _useAgent,
        expectRules: List<ExpectRule>.from(_expectRules),
      ),
    );
    _showSnack('OneKey kaydedildi.');
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  List<SavedHost> _filteredHosts() {
    if (_sessionFilter.trim().isEmpty) return widget.hosts;
    final terms = _sessionFilter.toLowerCase().split(RegExp(r'\s+'));
    return widget.hosts.where((host) {
      final hay =
          '${host.name} ${host.host} ${host.username} ${host.group} ${host.oneKey}'
              .toLowerCase();
      return terms.every(hay.contains);
    }).toList();
  }

  Map<String, String> _collectHostUpdates() {
    return {for (final h in widget.hosts) h.id: h.oneKey};
  }

  void _applyBatchOneKey() {
    if (_selectedHostIds.isEmpty) {
      _showSnack(
        l10n('Select at least one session first.', 'Önce en az bir oturum seçin.'),
      );
      return;
    }
    final updates = _collectHostUpdates();
    for (final id in _selectedHostIds) {
      updates[id] = _batchOneKey;
    }
    Navigator.of(context).pop(OneKeyManagerResult(hostOneKeyUpdates: updates));
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 28),
      child: Container(
        width: 920,
        height: 620,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: const Color(0xFF1D192B),
          border: Border.all(color: AppColors.borderMedium),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 32,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTitleBar(),
            _buildTabBar(),
            Expanded(child: _buildTabBody()),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildTitleBar() {
    return Container(
      height: 44,
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
      decoration: BoxDecoration(
        color: AppColors.bgHeader.withValues(alpha: 0.95),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Row(
        children: [
          Icon(Icons.vpn_key_outlined, size: 16, color: AppColors.statusAmber),
          const SizedBox(width: 8),
          Text(
            'OneKey Manager',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Material(
      color: Colors.transparent,
      child: TabBar(
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        labelColor: AppColors.textPrimary,
        unselectedLabelColor: AppColors.textMuted,
        indicatorColor: AppColors.accentPurple,
        dividerColor: AppColors.borderSubtle,
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(fontSize: 12),
        tabs: const [
          Tab(text: 'SSH OneKey'),
          Tab(text: 'Expect OneKey'),
          Tab(text: 'Sessions'),
          Tab(text: 'Autofill'),
        ],
      ),
    );
  }

  Widget _buildTabBody() {
    return TabBarView(
      controller: _tabController,
      children: [
        _buildProfileWorkspace(),
        _buildProfileWorkspace(),
        _buildSessionsWorkspace(),
        _buildAutofillWorkspace(),
      ],
    );
  }

  Widget _buildProfileWorkspace() {
    final profiles = _filteredProfiles();
    return Row(
      children: [
        SizedBox(
          width: 250,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: SizedBox(
                  height: 30,
                  child: TextField(
                    onChanged: (v) => setState(() => _profileFilter = v),
                    style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                    decoration: _inputDecoration('Filter OneKeys...'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    _smallActionButton(
                      icon: Icons.add_rounded,
                      label: 'New',
                      onTap: _createProfile,
                    ),
                    const SizedBox(width: 6),
                    _smallActionButton(
                      icon: Icons.delete_outline_rounded,
                      label: 'Delete',
                      enabled: _selectedProfile != null,
                      onTap: _deleteProfile,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: profiles.isEmpty
                    ? Center(
                        child: Text(
                          'No OneKeys',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        itemCount: profiles.length,
                        itemBuilder: (context, index) {
                          final profile = profiles[index];
                          final selected = _selectedProfile?.id == profile.id;
                          return _ProfileListTile(
                            profile: profile,
                            selected: selected,
                            onTap: () => setState(
                              () => _loadProfileIntoEditors(profile),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        Container(width: 1, color: AppColors.borderSubtle),
        Expanded(
          child: _selectedProfile == null
              ? Center(
                  child: Text(
                    l10n(
                      'Select or create a OneKey.',
                      'Bir OneKey seçin veya yeni oluşturun.',
                    ),
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                  child: _activeKeyType == OneKeyType.ssh
                      ? _buildSshEditor()
                      : _buildExpectEditor(),
                ),
        ),
      ],
    );
  }

  Widget _buildSshEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SessionSectionHeader(
          title: 'SSH OneKey',
          subtitle:
              l10n(
                'Shared username, password, and key settings for server sessions.',
                'Sunucu oturumlarında paylaşılan kullanıcı adı, parola ve anahtar ayarları.',
              ),
        ),
        SessionFormRow(
          label: 'Name:',
          labelColor: AppColors.statusAmber,
          child: SessionCompactInput(
            controller: _nameCtrl,
            hint: 'OneKey name',
          ),
        ),
        const SizedBox(height: 10),
        SessionFormRow(
          label: 'Description:',
          child: SessionCompactInput(
            controller: _descCtrl,
            hint: 'Optional notes',
          ),
        ),
        const SizedBox(height: 10),
        SessionFormRow(
          label: 'Username:',
          child: SessionCompactInput(
            controller: _userCtrl,
            hint: 'Login username',
          ),
        ),
        const SizedBox(height: 10),
        SessionFormRow(
          label: 'Authentication:',
          child: SessionCompactDropdown(
            value: _authMethod.name,
            items: AuthMethod.values.map((m) => m.name).toList(),
            onChanged: (v) => setState(
              () => _authMethod = AuthMethod.values.byName(v),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_authMethod == AuthMethod.password ||
            _authMethod == AuthMethod.keyboardInteractive) ...[
          SessionFormRow(
            label: 'Password:',
            child: SessionCompactInput(
              controller: _passwordCtrl,
              hint: 'Password',
              obscureText: true,
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (_authMethod == AuthMethod.privateKey) ...[
          SessionFormRow(
            label: 'Private Key:',
            child: SessionPrivateKeyField(
              controller: _keyPathCtrl,
            ),
          ),
          const SizedBox(height: 10),
        ],
        SessionFormRow(
          label: 'SSH Agent:',
          child: Switch.adaptive(
            value: _useAgent,
            activeTrackColor: AppColors.accentPurple.withValues(alpha: 0.45),
            thumbColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? AppColors.accentPurple
                  : null,
            ),
            onChanged: (v) => setState(() => _useAgent = v),
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _saveProfile,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accentPurple,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ),
            child: const Text('Save OneKey'),
          ),
        ),
      ],
    );
  }

  Widget _buildExpectEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SessionSectionHeader(
          title: 'Expect OneKey',
          subtitle:
              l10n(
                'Auto-respond to expected prompts in Telnet and interactive consoles.',
                'Telnet ve etkileşimli konsollarda beklenen metinlere otomatik yanıt.',
              ),
        ),
        SessionFormRow(
          label: 'Name:',
          labelColor: AppColors.statusAmber,
          child: SessionCompactInput(
            controller: _nameCtrl,
            hint: 'OneKey name',
          ),
        ),
        const SizedBox(height: 10),
        SessionFormRow(
          label: 'Description:',
          child: SessionCompactInput(
            controller: _descCtrl,
            hint: 'Optional notes',
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Text(
              'Expect rules',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            _smallActionButton(
              icon: Icons.add_rounded,
              label: 'Add rule',
              onTap: () => setState(
                () => _expectRules.add(const ExpectRule()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_expectRules.isEmpty)
          Text(
            l10n('No rules yet.', 'Henüz kural yok.'),
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          )
        else
          ...List.generate(_expectRules.length, (index) {
            final rule = _expectRules[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ExpectRuleCard(
                rule: rule,
                onChanged: (next) => setState(() => _expectRules[index] = next),
                onDelete: () => setState(() => _expectRules.removeAt(index)),
              ),
            );
          }),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _saveProfile,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accentPurple,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ),
            child: const Text('Save OneKey'),
          ),
        ),
      ],
    );
  }

  Widget _buildSessionsWorkspace() {
    final hosts = _filteredHosts();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: SessionSectionHeader(
            title: 'Session Manager',
            subtitle:
                l10n(
                  'Assign the same OneKey to multiple sessions. Filter keywords are space-separated.',
                  'Birden çok oturuma aynı OneKey atayın. Filtre kelimeleri boşlukla ayrılır.',
                ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            height: 30,
            child: TextField(
              onChanged: (v) => setState(() => _sessionFilter = v),
              style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
              decoration: _inputDecoration('Filter sessions...'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: hosts.isEmpty
              ? Center(
                  child: Text(
                    l10n('No matching sessions', 'Eşleşen oturum yok'),
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: hosts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 2),
                  itemBuilder: (context, index) {
                    final host = hosts[index];
                    final selected = _selectedHostIds.contains(host.id);
                    return _SessionAssignRow(
                      host: host,
                      selected: selected,
                      oneKeyOptions: widget.store.dropdownOptions,
                      onSelectedChanged: (v) => setState(() {
                        if (v) {
                          _selectedHostIds.add(host.id);
                        } else {
                          _selectedHostIds.remove(host.id);
                        }
                      }),
                      onOneKeyChanged: (oneKey) {
                        final updates = _collectHostUpdates();
                        updates[host.id] = oneKey;
                        Navigator.of(context).pop(
                          OneKeyManagerResult(hostOneKeyUpdates: updates),
                        );
                      },
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.borderSubtle)),
          ),
          child: Row(
            children: [
              Text(
                '${_selectedHostIds.length} selected',
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 220,
                child: SessionCompactDropdown(
                  value: widget.store.dropdownOptions.contains(_batchOneKey)
                      ? _batchOneKey
                      : 'None',
                  items: widget.store.dropdownOptions,
                  onChanged: (v) => setState(() => _batchOneKey = v),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _applyBatchOneKey,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentPurple,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Apply to selected'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAutofillWorkspace() {
    final entries = widget.store.autofillEntries();
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SessionSectionHeader(
            title: 'OneKey Autofill',
            subtitle:
                l10n(
                  'Auto-complete from SSH OneKey list when terminal prompts for username/password.',
                  'Terminal kullanıcı adı/parola istediğinde SSH OneKey listesinden tamamlama.',
                ),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Enable OneKey completion',
              style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
            ),
            subtitle: Text(
              l10n(
                'Usernames from SSH OneKey records are added to the suggestion list.',
                'SSH OneKey kayıtlarındaki kullanıcı adları öneri listesine eklenir.',
              ),
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
            value: widget.store.enableAutofillCompletion,
            activeTrackColor: AppColors.accentPurple.withValues(alpha: 0.45),
            thumbColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? AppColors.accentPurple
                  : null,
            ),
            onChanged: (v) =>
                setState(() => widget.store.setAutofillCompletion(v)),
          ),
          const SizedBox(height: 12),
          Text(
            l10n(
              'Source entries (${entries.length})',
              'Kaynak girişler (${entries.length})',
            ),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: entries.isEmpty
                ? Text(
                    l10n(
                      'Listed here once you define an SSH OneKey.',
                      'SSH OneKey tanımlayınca burada listelenir.',
                    ),
                    style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                  )
                : ListView.separated(
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: Colors.white.withValues(alpha: 0.04),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.person_outline_rounded,
                              size: 14,
                              color: AppColors.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                entry.username,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              entry.password.isEmpty ? 'no password' : '••••••',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Row(
        children: [
          Text(
            '${widget.store.profiles.length} OneKey · ${widget.hosts.length} session',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          const Spacer(),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontSize: 12, color: AppColors.textMuted),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.05),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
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
          color: AppColors.accentPurple.withValues(alpha: 0.75),
        ),
      ),
    );
  }

  Widget _smallActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    return Expanded(
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(7),
          child: Container(
            height: 28,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              color: Colors.white.withValues(alpha: 0.06),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: AppColors.textSecondary),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileListTile extends StatelessWidget {
  final OneKeyProfile profile;
  final bool selected;
  final VoidCallback onTap;

  const _ProfileListTile({
    required this.profile,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: selected
                  ? AppColors.accentPurple.withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.03),
              border: Border.all(
                color: selected
                    ? AppColors.accentPurple.withValues(alpha: 0.55)
                    : Colors.transparent,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  profile.summary,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpectRuleCard extends StatefulWidget {
  final ExpectRule rule;
  final ValueChanged<ExpectRule> onChanged;
  final VoidCallback onDelete;

  const _ExpectRuleCard({
    required this.rule,
    required this.onChanged,
    required this.onDelete,
  });

  @override
  State<_ExpectRuleCard> createState() => _ExpectRuleCardState();
}

class _ExpectRuleCardState extends State<_ExpectRuleCard> {
  late final TextEditingController _expectCtrl;
  late final TextEditingController _sendCtrl;

  @override
  void initState() {
    super.initState();
    _expectCtrl = TextEditingController(text: widget.rule.expectText);
    _sendCtrl = TextEditingController(text: widget.rule.sendText);
  }

  @override
  void didUpdateWidget(covariant _ExpectRuleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rule.expectText != widget.rule.expectText) {
      _expectCtrl.text = widget.rule.expectText;
    }
    if (oldWidget.rule.sendText != widget.rule.sendText) {
      _sendCtrl.text = widget.rule.sendText;
    }
  }

  @override
  void dispose() {
    _expectCtrl.dispose();
    _sendCtrl.dispose();
    super.dispose();
  }

  void _patch(ExpectRule Function(ExpectRule current) transform) {
    widget.onChanged(transform(widget.rule));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: Colors.white.withValues(alpha: 0.03),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        children: [
          SessionFormRow(
            label: 'Expect:',
            child: SessionCompactInput(
              controller: _expectCtrl,
              hint: 'login:',
              onChanged: (v) => _patch((r) => r.copyWith(expectText: v)),
            ),
          ),
          const SizedBox(height: 8),
          SessionFormRow(
            label: 'Send:',
            child: SessionCompactInput(
              controller: _sendCtrl,
              hint: 'Reply text',
              obscureText: widget.rule.expectText.toLowerCase().contains('pass'),
              onChanged: (v) => _patch((r) => r.copyWith(sendText: v)),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Checkbox(
                value: widget.rule.useRegex,
                activeColor: AppColors.accentPurple,
                onChanged: (v) =>
                    _patch((r) => r.copyWith(useRegex: v ?? false)),
              ),
              Text(
                'Regex',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
              const SizedBox(width: 12),
              Checkbox(
                value: widget.rule.sendCarriageReturn,
                activeColor: AppColors.accentPurple,
                onChanged: (v) => _patch(
                  (r) => r.copyWith(sendCarriageReturn: v ?? true),
                ),
              ),
              Text(
                'Send CR',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
              const Spacer(),
              IconButton(
                onPressed: widget.onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 16,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SessionAssignRow extends StatelessWidget {
  final SavedHost host;
  final bool selected;
  final List<String> oneKeyOptions;
  final ValueChanged<bool> onSelectedChanged;
  final ValueChanged<String> onOneKeyChanged;

  const _SessionAssignRow({
    required this.host,
    required this.selected,
    required this.oneKeyOptions,
    required this.onSelectedChanged,
    required this.onOneKeyChanged,
  });

  @override
  Widget build(BuildContext context) {
    final oneKey =
        oneKeyOptions.contains(host.oneKey) ? host.oneKey : 'None';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: selected
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.transparent,
      ),
      child: Row(
        children: [
          Checkbox(
            value: selected,
            activeColor: AppColors.accentPurple,
            onChanged: (v) => onSelectedChanged(v ?? false),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  host.name,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  host.connectionSummary,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: SessionCompactDropdown(
              value: oneKey,
              items: oneKeyOptions,
              onChanged: onOneKeyChanged,
            ),
          ),
        ],
      ),
    );
  }
}