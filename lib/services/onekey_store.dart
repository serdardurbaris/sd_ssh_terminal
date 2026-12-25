import 'package:flutter/foundation.dart';
import 'package:sd_ssh_terminal/models/onekey_models.dart';

class OneKeyStore extends ChangeNotifier {
  final List<OneKeyProfile> _profiles = [];

  bool enableAutofillCompletion = true;

  void Function(OneKeyProfile profile)? onUpsert;
  void Function(String id)? onRemove;
  void Function(bool enabled)? onAutofillChanged;

  void loadFromVault(List<OneKeyProfile> profiles, {required bool enableAutofill}) {
    _profiles
      ..clear()
      ..addAll(profiles);
    enableAutofillCompletion = enableAutofill;
    notifyListeners();
  }

  void clearInMemory() {
    _profiles.clear();
    notifyListeners();
  }

  void setAutofillCompletion(bool enabled) {
    if (enableAutofillCompletion == enabled) return;
    enableAutofillCompletion = enabled;
    onAutofillChanged?.call(enabled);
    notifyListeners();
  }

  List<OneKeyProfile> get profiles => List.unmodifiable(_profiles);

  List<String> get dropdownOptions => [
        'None',
        ..._profiles.map((p) => p.name),
      ];

  List<OneKeyProfile> profilesOfType(OneKeyType type) =>
      _profiles.where((p) => p.type == type).toList();

  OneKeyProfile? byId(String id) {
    for (final profile in _profiles) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  OneKeyProfile? byName(String name) {
    if (name == 'None' || name.isEmpty) return null;
    for (final profile in _profiles) {
      if (profile.name == name) return profile;
    }
    return null;
  }

  bool containsName(String name, {String? exceptId}) {
    return _profiles.any(
      (p) => p.name == name && p.id != exceptId,
    );
  }

  void upsert(OneKeyProfile profile) {
    final idx = _profiles.indexWhere((p) => p.id == profile.id);
    if (idx == -1) {
      _profiles.add(profile);
    } else {
      _profiles[idx] = profile;
    }
    notifyListeners();
    onUpsert?.call(profile);
  }

  void remove(String id) {
    _profiles.removeWhere((p) => p.id == id);
    notifyListeners();
    onRemove?.call(id);
  }

  OneKeyProfile createDraft(OneKeyType type) {
    final suffix = DateTime.now().microsecondsSinceEpoch;
    return OneKeyProfile(
      id: 'ok-$suffix',
      name: type == OneKeyType.ssh ? 'New SSH OneKey' : 'New Expect OneKey',
      type: type,
      expectRules: type == OneKeyType.expect
          ? const [
              ExpectRule(expectText: 'login:', sendText: ''),
              ExpectRule(expectText: 'Password:', sendText: ''),
            ]
          : const [],
    );
  }

  /// Builds autofill credential entries from SSH OneKey profiles.
  List<({String username, String password})> autofillEntries() {
    final entries = <({String username, String password})>[];
    for (final profile in _profiles) {
      if (profile.type != OneKeyType.ssh) continue;
      if (profile.username.isEmpty) continue;
      entries.add((username: profile.username, password: profile.password));
    }
    return entries;
  }
}