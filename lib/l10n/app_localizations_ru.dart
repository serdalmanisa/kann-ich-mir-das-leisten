// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Финансовый калькулятор';

  @override
  String get printPdf => 'Сохранить как PDF';

  @override
  String get income => 'Доход';

  @override
  String get expenses => 'Расходы';

  @override
  String get result => 'Результат';
}
