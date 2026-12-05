import '../../core/safe_change_notifier.dart';
import '../../data/models/reader_settings.dart';
import '../../data/repositories/settings_repository.dart';

/// App-wide reader preferences, persisted on every change.
class SettingsController extends SafeChangeNotifier {
  SettingsController(this._repository) : _settings = _repository.load();

  final SettingsRepository _repository;
  ReaderSettings _settings;

  ReaderSettings get settings => _settings;

  Future<void> update(ReaderSettings next) async {
    if (next == _settings) return;
    _settings = next;
    notifyListeners();
    await _repository.save(next);
  }

  Future<void> reset() => update(ReaderSettings.defaults);
}
