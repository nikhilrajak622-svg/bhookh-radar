import 'package:flutter/widgets.dart';

import '../../models/spot_model.dart';
import '../../services/local_json_store.dart';
import 'app_strings.dart';

typedef Translate = String Function(String key, [Map<String, String>? args]);

enum AppLang {
  english('en'),
  hinglish('hi');

  const AppLang(this.code);
  final String code;

  /// Pehle se kuch save na ho to Hinglish (app ka purana look).
  static AppLang fromCode(Object? value) =>
      value == 'en' ? AppLang.english : AppLang.hinglish;
}

class LangController extends ChangeNotifier {
  LangController({LocalJsonStore? store})
      : _store = store ?? LocalJsonStore.forNamespace('settings');

  final LocalJsonStore _store;
  AppLang _current = AppLang.hinglish;

  AppLang get current => _current;

  Future<void> load() async {
    try {
      final JsonMap saved = await _store.readMap();
      final AppLang loaded = AppLang.fromCode(saved['lang']);
      if (loaded != _current) {
        _current = loaded;
        notifyListeners();
      }
    } catch (_) {
      // Padh na paye to default bhasha chalegi
    }
  }

  Future<void> setLang(AppLang lang) async {
    if (lang == _current) return;
    _current = lang;
    notifyListeners();
    try {
      await _store.writeMap(<String, dynamic>{'lang': lang.code});
    } catch (_) {
      // Save na ho to bhi is session mein bhasha badli rahegi
    }
  }

  String t(String key, [Map<String, String>? args]) {
    final Map<String, String> table =
        _current == AppLang.english ? stringsEn : stringsHi;
    String text = table[key] ?? stringsEn[key] ?? key;
    if (args != null) {
      args.forEach((String name, String value) {
        text = text.replaceAll('{$name}', value);
      });
    }
    return text;
  }

  String statusLabel(SpotStatus s) => switch (s) {
        SpotStatus.open => t('status.open'),
        SpotStatus.closingSoon => t('status.closingSoon'),
        SpotStatus.closed => t('status.closed'),
        SpotStatus.needsCheck => t('status.needsCheck'),
      };

  String categoryLabel(SpotCategory c) => switch (c) {
        SpotCategory.chaiSnacks => t('cat.chai'),
        SpotCategory.paratha => t('cat.paratha'),
        SpotCategory.fullMeal => t('cat.fullMeal'),
        SpotCategory.medicalOrPaan => t('cat.medical'),
      };

  String alertChip(SpotAlert a) => switch (a) {
        SpotAlert.none => t('alert.none'),
        SpotAlert.policeRound => t('alert.police'),
        SpotAlert.heavyRush => t('alert.rush'),
      };

  String? alertBadge(SpotAlert a) => switch (a) {
        SpotAlert.none => null,
        SpotAlert.policeRound => t('alertBadge.police'),
        SpotAlert.heavyRush => t('alertBadge.rush'),
      };
}

/// App ke sabse upar lagta hai, taaki har screen bhasha badalne par khud badle.
class LangScope extends InheritedNotifier<LangController> {
  const LangScope({
    super.key,
    required LangController controller,
    required super.child,
  }) : super(notifier: controller);

  /// build() ke andar use karo (bhasha badalne par screen rebuild hoti hai).
  static LangController of(BuildContext context) {
    final LangScope? scope =
        context.dependOnInheritedWidgetOfExactType<LangScope>();
    assert(scope != null, 'LangScope upar nahi laga hai');
    return scope!.notifier!;
  }

  /// Button ke handler ya await ke baad use karo (rebuild nahi chahiye).
  static LangController read(BuildContext context) {
    final LangScope? scope = context.getInheritedWidgetOfExactType<LangScope>();
    assert(scope != null, 'LangScope upar nahi laga hai');
    return scope!.notifier!;
  }
}
