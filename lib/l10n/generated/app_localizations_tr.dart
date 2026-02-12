// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTitle => 'Finans Hesaplayıcı';

  @override
  String get printPdf => 'PDF olarak kaydet';

  @override
  String get income => 'Gelir';

  @override
  String get expenses => 'Giderler';

  @override
  String get result => 'Sonuç';
}
