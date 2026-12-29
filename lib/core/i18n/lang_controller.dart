import 'package:flutter/widgets.dart';

import '../../models/spot_model.dart';
import 'app_strings.dart';

typedef Translate = String Function(String key, [Map<String, String>? args]);

/// App ka text yahin se aata hai (abhi sirf English).
class LangController extends ChangeNotifier {
  String t(String key, [Map<String, String>? args]) {
    String text = stringsEn[key] ?? key;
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
        SpotCategory.fuelPump => t('cat.fuel'),
        SpotCategory.evCharging => t('cat.ev'),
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

/// App ke sabse upar lagta hai, taaki har screen ko text mil sake.
class LangScope extends InheritedNotifier<LangController> {
  const LangScope({
    super.key,
    required LangController controller,
    required super.child,
  }) : super(notifier: controller);

  static LangController of(BuildContext context) {
    final LangScope? scope =
        context.dependOnInheritedWidgetOfExactType<LangScope>();
    assert(scope != null, 'LangScope is missing above this widget');
    return scope!.notifier!;
  }

  /// Button ke handler ya await ke baad use karo.
  static LangController read(BuildContext context) {
    final LangScope? scope = context.getInheritedWidgetOfExactType<LangScope>();
    assert(scope != null, 'LangScope is missing above this widget');
    return scope!.notifier!;
  }
}
