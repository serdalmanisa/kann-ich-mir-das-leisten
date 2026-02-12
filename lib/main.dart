import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// PDF Export (benötigt: pdf + printing in pubspec.yaml)
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

void main() => runApp(const DecisionApp());

class DecisionApp extends StatelessWidget {
  const DecisionApp({super.key});

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF2B59FF),
      brightness: Brightness.light,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Entscheidungs-App',
      theme: base.copyWith(
        scaffoldBackgroundColor: const Color(0xFFF6F7FB),
        cardTheme: const CardThemeData(
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(18)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        dividerTheme: const DividerThemeData(space: 1, thickness: 1),
      ),
      home: const DecisionHome(),
    );
  }
}

enum TopTab { income, fixed, flex, finance, compare, scan, result, pro }
enum DecisionColor { green, yellow, red, neutral }

// ✅ Finanzierung als Kern-Modul (statt nur Auto)
enum DecisionMode {
  financing, // ✅ generische Finanzierung
  leasing,
  vacation,
  rentChange,
  incomeBoost,
}

enum FinancingType { car, driverLicense, phone, furniture, garden, credit, apartment, house, other }

// ✅ Nur noch 1 Plan: FREE oder PRO 1€
enum ProPlan { free, pro1 }

class LineItem {
  LineItem({required this.nameCtrl, required this.amountCtrl});
  final TextEditingController nameCtrl;
  final TextEditingController amountCtrl;

  void dispose() {
    nameCtrl.dispose();
    amountCtrl.dispose();
  }
}

class DecisionHome extends StatefulWidget {
  const DecisionHome({super.key});

  @override
  State<DecisionHome> createState() => _DecisionHomeState();
}

class _DecisionHomeState extends State<DecisionHome> {
  // =========================
  // UI: Top Tabs
  // =========================
  TopTab _tab = TopTab.income;

  // =========================
  // Monetization + KI Beratung (Pro)
  // =========================
  bool _isPro = false; // Demo-Schalter (wird später durch Billing gesetzt)
  ProPlan _plan = ProPlan.free;

  int _evalUsesLeft = 0;
  String _aiAdvice = '';

  static const String _prefsKeyIsPro = 'is_pro';
  static const String _prefsKeyPlan = 'pro_plan';
  static const String _prefsKeyEvalLeft = 'eval_uses_left';
  static const String _prefsKeyMonth = 'quota_month_key';

  // Persistenz
  static const String _prefsKeyData = 'app_data_v2_financing';

  // ✅ Produkt-ID (Play Console)
  static const String _productId = 'pro_monthly_1eur';

  // ✅ Hinweis (nur 1€)
  static const String _proFeatureHint =
      'PRO (1€ / Monat): Alles freischalten (PDF, KI, Beleg/Foto, alle Berechnungen).';

  // =========================
  // Decision Mode
  // =========================
  DecisionMode _mode = DecisionMode.financing;

  // Finanzierung Typ
  FinancingType _finType = FinancingType.car;

  // =========================
  // Budget Lists
  // =========================
  final List<LineItem> _incomeItems = [];
  final List<LineItem> _fixedExpenseItems = [];
  final List<LineItem> _flexExpenseItems = [];

  // =========================
  // Buffer
  // =========================
  double _bufferPercent = 10.0;

  // =========================
  // ✅ Finanzierung (generisch)
  // =========================
  final _finPriceCtrl = TextEditingController();
  final _finDownCtrl = TextEditingController();
  final _finMonthsCtrl = TextEditingController(text: '60');
  final _finAprCtrl = TextEditingController(text: '6,9');

  // Optional: zusätzliche Kosten (monatlich/jährlich)
  final _finExtraM = TextEditingController(); // z.B. Versicherung/Service/sonstiges
  final _finExtraY = TextEditingController(); // z.B. Wartung/Jahr

  // =========================
  // Leasing
  // =========================
  final _leaseRateM = TextEditingController();
  final _leaseInsM = TextEditingController();
  final _leaseFuelM = TextEditingController();
  final _leaseServiceM = TextEditingController(); // optional

  // =========================
  // Vacation
  // =========================
  final _vacCountY = TextEditingController(text: '1');
  final _vacCostTrip = TextEditingController();

  // =========================
  // Rent change
  // =========================
  final _rentNow = TextEditingController();
  final _rentNew = TextEditingController();
  final _moveOnce = TextEditingController();
  final _moveMonths = TextEditingController(text: '12');

  // =========================
  // Income boost
  // =========================
  final _targetFree = TextEditingController();
  final _hoursMonth = TextEditingController(text: '20');
  final _netPerHour = TextEditingController(text: '15');

  // =========================
  // Receipt/Scan
  // =========================
  final _scanAmountCtrl = TextEditingController();
  String _scanCategory = 'Essen & Trinken';
  final _scanPhotoNoteCtrl = TextEditingController();

  static const List<String> _scanCategories = [
    'Essen & Trinken',
    'Gesundheit',
    'Tools',
    'Freizeit',
    'Shopping',
    'Verkehrsmittel',
    'Fixkosten',
    'Sonstiges'
  ];

  // =========================
  // Results
  // =========================
  bool _calculated = false;

  double _incomeSum = 0.0;
  double _fixedSum = 0.0;
  double _flexSum = 0.0;
  double _vacMonthly = 0.0;

  double _rest = 0.0;
  double _bufferAmount = 0.0;
  double _restAfterBuffer = 0.0;

  // ✅ Finanzierung Resultate
  double _finPrincipal = 0.0;
  double _finRateM = 0.0;
  double _finExtrasM = 0.0;
  double _finTotalM = 0.0;

  double _finTotalPaid = 0.0; // Summe über Laufzeit + Anzahlung + Extras
  double _finTotalInterest = 0.0;

  double _leaseTotalM = 0.0;
  double _rentChangeM = 0.0;

  double _boostNeed = 0.0;
  double _boostPotential = 0.0;

  DecisionColor _color = DecisionColor.neutral;
  String _ampel = '—';
  String _decision = 'Noch nicht berechnet';
  String _why = '';
  List<String> _nextSteps = [];

  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();

    _incomeItems.addAll([
      _makeLine('Gehalt (Netto)', ''),
      _makeLine('Kindergeld', ''),
      _makeLine('Kinderzuschlag / Zuschuss', ''),
      _makeLine('Nebenjob / sonstige', ''),
    ]);

    _fixedExpenseItems.addAll([
      _makeLine('Warmmiete', ''),
      _makeLine('Strom', ''),
      _makeLine('Handy/Internet', ''),
      _makeLine('Versicherungen (gesamt)', ''),
      _makeLine('Kredite/Raten', ''),
      _makeLine('ÖPNV/Verkehr', ''),
    ]);

    _flexExpenseItems.addAll([
      _makeLine('Essen & Trinken', ''),
      _makeLine('Gesundheit', ''),
      _makeLine('Freizeit', ''),
      _makeLine('Shopping', ''),
      _makeLine('Tools / Sonstiges', ''),
    ]);

    _initAll();
  }

  Future<void> _initAll() async {
    await _initProState();
    await _loadAllData();
    setState(() {});
  }

  Future<void> _initProState() async {
    final prefs = await SharedPreferences.getInstance();
    final isPro = prefs.getBool(_prefsKeyIsPro) ?? false;
    final planIndex = prefs.getInt(_prefsKeyPlan) ?? ProPlan.free.index;

    _isPro = isPro;
    _plan = ProPlan.values[min(planIndex, ProPlan.values.length - 1)];

    await _ensureMonthlyReset(prefs);
  }

  Future<void> _ensureMonthlyReset(SharedPreferences prefs) async {
    final now = DateTime.now();
    final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    final savedMonthKey = prefs.getString(_prefsKeyMonth) ?? '';
    int left = prefs.getInt(_prefsKeyEvalLeft) ?? 0;

    if (savedMonthKey != monthKey) {
      await prefs.setString(_prefsKeyMonth, monthKey);
      left = _isPro ? _planMonthlyQuota(_plan) : 0;
      await prefs.setInt(_prefsKeyEvalLeft, left);
    }

    if (savedMonthKey.isEmpty) {
      await prefs.setString(_prefsKeyMonth, monthKey);
      left = _isPro ? _planMonthlyQuota(_plan) : 0;
      await prefs.setInt(_prefsKeyEvalLeft, left);
    }

    _evalUsesLeft = left;
  }

  int _planMonthlyQuota(ProPlan plan) {
    switch (plan) {
      case ProPlan.pro1:
        return 10; // wie im Screenshot: 10 Auswertungen/Monat
      case ProPlan.free:
        return 0;
    }
  }

  // ✅ In PRO ist alles drin
  bool get _hasPdf => _isPro;
  bool get _hasAi => _isPro;
  bool get _hasPhotoReceipt => _isPro;

  Future<void> _setPlan(ProPlan plan, {required bool proEnabled}) async {
    final prefs = await SharedPreferences.getInstance();
    _plan = plan;
    _isPro = proEnabled;

    await prefs.setBool(_prefsKeyIsPro, _isPro);
    await prefs.setInt(_prefsKeyPlan, _plan.index);

    final now = DateTime.now();
    final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    await prefs.setString(_prefsKeyMonth, monthKey);

    _evalUsesLeft = _isPro ? _planMonthlyQuota(_plan) : 0;
    await prefs.setInt(_prefsKeyEvalLeft, _evalUsesLeft);

    setState(() {
      _aiAdvice = '';
    });

    _toast('Status gesetzt: ${_planLabel(_plan)}');
  }

  String _planLabel(ProPlan p) {
    switch (p) {
      case ProPlan.free:
        return 'FREE';
      case ProPlan.pro1:
        return 'PRO 1€ (10 Auswertungen/Monat, PDF, KI, Beleg/Foto, alles)';
    }
  }

  LineItem _makeLine(String name, String amount) {
    return LineItem(
      nameCtrl: TextEditingController(text: name),
      amountCtrl: TextEditingController(text: amount),
    );
  }

  @override
  void dispose() {
    for (final x in _incomeItems) x.dispose();
    for (final x in _fixedExpenseItems) x.dispose();
    for (final x in _flexExpenseItems) x.dispose();

    _finPriceCtrl.dispose();
    _finDownCtrl.dispose();
    _finMonthsCtrl.dispose();
    _finAprCtrl.dispose();
    _finExtraM.dispose();
    _finExtraY.dispose();

    _leaseRateM.dispose();
    _leaseInsM.dispose();
    _leaseFuelM.dispose();
    _leaseServiceM.dispose();

    _vacCountY.dispose();
    _vacCostTrip.dispose();

    _rentNow.dispose();
    _rentNew.dispose();
    _moveOnce.dispose();
    _moveMonths.dispose();

    _targetFree.dispose();
    _hoursMonth.dispose();
    _netPerHour.dispose();

    _scanAmountCtrl.dispose();
    _scanPhotoNoteCtrl.dispose();

    super.dispose();
  }

  // =========================
  // Persistenz
  // =========================
  Future<void> _saveAllData({bool force = false}) async {
    final now = DateTime.now();
    if (!force && now.difference(_lastSave).inMilliseconds < 450) return;
    _lastSave = now;

    final prefs = await SharedPreferences.getInstance();

    Map<String, dynamic> encodeLineItems(List<LineItem> items) => {
      'names': items.map((e) => e.nameCtrl.text).toList(),
      'amounts': items.map((e) => e.amountCtrl.text).toList(),
    };

    final data = <String, dynamic>{
      'tab': _tab.index,
      'mode': _mode.index,
      'buffer': _bufferPercent,
      'finType': _finType.index,
      'income': encodeLineItems(_incomeItems),
      'fixed': encodeLineItems(_fixedExpenseItems),
      'flex': encodeLineItems(_flexExpenseItems),
      'fin': {
        'price': _finPriceCtrl.text,
        'down': _finDownCtrl.text,
        'months': _finMonthsCtrl.text,
        'apr': _finAprCtrl.text,
        'extraM': _finExtraM.text,
        'extraY': _finExtraY.text,
      },
      'lease': {
        'rate': _leaseRateM.text,
        'ins': _leaseInsM.text,
        'fuel': _leaseFuelM.text,
        'serv': _leaseServiceM.text,
      },
      'vac': {
        'countY': _vacCountY.text,
        'costTrip': _vacCostTrip.text,
      },
      'rent': {
        'now': _rentNow.text,
        'new': _rentNew.text,
        'once': _moveOnce.text,
        'months': _moveMonths.text,
      },
      'boost': {
        'target': _targetFree.text,
        'hours': _hoursMonth.text,
        'netH': _netPerHour.text,
      },
      'scan': {
        'cat': _scanCategory,
        'amount': _scanAmountCtrl.text,
        'photoNote': _scanPhotoNoteCtrl.text,
      },
    };

    await prefs.setString(_prefsKeyData, jsonEncode(data));
  }

  Future<void> _loadAllData() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKeyData);
    if (raw == null || raw.trim().isEmpty) return;

    final data = (jsonDecode(raw) as Map).cast<String, dynamic>();

    List<LineItem> decodeLineItems(Map<String, dynamic> x) {
      final names = (x['names'] as List?)?.map((e) => e.toString()).toList() ?? [];
      final amounts = (x['amounts'] as List?)?.map((e) => e.toString()).toList() ?? [];
      final n = min(names.length, amounts.length);
      final items = <LineItem>[];
      for (int i = 0; i < n; i++) {
        items.add(_makeLine(names[i], amounts[i]));
      }
      return items;
    }

    _tab = TopTab.values[min((data['tab'] ?? 0) as int, TopTab.values.length - 1)];
    _mode = DecisionMode.values[min((data['mode'] ?? 0) as int, DecisionMode.values.length - 1)];
    _bufferPercent = ((data['buffer'] ?? 10.0) as num).toDouble();
    _finType = FinancingType.values[min((data['finType'] ?? 0) as int, FinancingType.values.length - 1)];

    void replaceList(List<LineItem> target, List<LineItem> incoming) {
      for (final it in target) it.dispose();
      target.clear();
      if (incoming.isNotEmpty) target.addAll(incoming);
    }

    if (data['income'] is Map) {
      replaceList(_incomeItems, decodeLineItems((data['income'] as Map).cast<String, dynamic>()));
    }
    if (data['fixed'] is Map) {
      replaceList(_fixedExpenseItems, decodeLineItems((data['fixed'] as Map).cast<String, dynamic>()));
    }
    if (data['flex'] is Map) {
      replaceList(_flexExpenseItems, decodeLineItems((data['flex'] as Map).cast<String, dynamic>()));
    }

    Map<String, dynamic> mapAt(String key) => ((data[key] ?? {}) as Map).cast<String, dynamic>();

    final fin = mapAt('fin');
    _finPriceCtrl.text = (fin['price'] ?? '').toString();
    _finDownCtrl.text = (fin['down'] ?? '').toString();
    _finMonthsCtrl.text = (fin['months'] ?? '60').toString();
    _finAprCtrl.text = (fin['apr'] ?? '6,9').toString();
    _finExtraM.text = (fin['extraM'] ?? '').toString();
    _finExtraY.text = (fin['extraY'] ?? '').toString();

    final lease = mapAt('lease');
    _leaseRateM.text = (lease['rate'] ?? '').toString();
    _leaseInsM.text = (lease['ins'] ?? '').toString();
    _leaseFuelM.text = (lease['fuel'] ?? '').toString();
    _leaseServiceM.text = (lease['serv'] ?? '').toString();

    final vac = mapAt('vac');
    _vacCountY.text = (vac['countY'] ?? '1').toString();
    _vacCostTrip.text = (vac['costTrip'] ?? '').toString();

    final rent = mapAt('rent');
    _rentNow.text = (rent['now'] ?? '').toString();
    _rentNew.text = (rent['new'] ?? '').toString();
    _moveOnce.text = (rent['once'] ?? '').toString();
    _moveMonths.text = (rent['months'] ?? '12').toString();

    final boost = mapAt('boost');
    _targetFree.text = (boost['target'] ?? '').toString();
    _hoursMonth.text = (boost['hours'] ?? '20').toString();
    _netPerHour.text = (boost['netH'] ?? '15').toString();

    final scan = mapAt('scan');
    _scanCategory = (scan['cat'] ?? _scanCategory).toString();
    _scanAmountCtrl.text = (scan['amount'] ?? '').toString();
    _scanPhotoNoteCtrl.text = (scan['photoNote'] ?? '').toString();
  }

  // =========================
  // Parsing & Helpers
  // =========================
  double _parseMoney(String raw) {
    final s = raw
        .trim()
        .replaceAll('€', '')
        .replaceAll(' ', '')
        .replaceAll('.', '')
        .replaceAll(',', '.');
    if (s.isEmpty) return 0.0;
    return double.tryParse(s) ?? 0.0;
  }

  String _euro(double v) {
    final x = v.isFinite ? v : 0.0;
    return '${x.toStringAsFixed(2).replaceAll('.', ',')} €';
  }

  double _sumLines(List<LineItem> items) {
    double sum = 0.0;
    for (final it in items) {
      sum += _parseMoney(it.amountCtrl.text);
    }
    return sum;
  }

  // ✅ Echte Annuität (Rate)
  double _monthlyLoanPayment({
    required double principal,
    required double aprPercent,
    required int months,
  }) {
    if (months <= 0) return 0.0;
    if (principal <= 0) return 0.0;

    final r = (aprPercent / 100.0) / 12.0;
    if (r <= 0) return principal / months;

    final powVal = pow(1.0 + r, months).toDouble();
    final payment = principal * (r * powVal) / (powVal - 1.0);
    return payment.isFinite ? payment : 0.0;
  }

  Color _chipColor(DecisionColor c) {
    switch (c) {
      case DecisionColor.green:
        return Colors.green;
      case DecisionColor.yellow:
        return Colors.orange;
      case DecisionColor.red:
        return Colors.red;
      case DecisionColor.neutral:
        return Theme.of(context).colorScheme.outline;
    }
  }

  String _modeLabel(DecisionMode m) {
    switch (m) {
      case DecisionMode.financing:
        return 'Finanzierung prüfen?';
      case DecisionMode.leasing:
        return 'Leasing prüfen?';
      case DecisionMode.vacation:
        return 'Urlaub leisten?';
      case DecisionMode.rentChange:
        return 'Miete wechseln?';
      case DecisionMode.incomeBoost:
        return 'Mehr Geld schaffen?';
    }
  }

  String _finTypeLabel(FinancingType t) {
    switch (t) {
      case FinancingType.car:
        return 'Auto';
      case FinancingType.driverLicense:
        return 'Führerschein';
      case FinancingType.phone:
        return 'Handy';
      case FinancingType.furniture:
        return 'Möbel';
      case FinancingType.garden:
        return 'Garten';
      case FinancingType.credit:
        return 'Kredit';
      case FinancingType.apartment:
        return 'Wohnung';
      case FinancingType.house:
        return 'Haus';
      case FinancingType.other:
        return 'Sonstiges';
    }
  }

  // =========================
  // Calculation + Decision
  // =========================
  void _calculate() {
    final incomeSum = _sumLines(_incomeItems);
    final fixedSum = _sumLines(_fixedExpenseItems);

    final vacCount = max(0, int.tryParse(_vacCountY.text.trim()) ?? 0);
    final vacTrip = max(0.0, _parseMoney(_vacCostTrip.text));
    final vacMonthly = (vacCount.toDouble() * vacTrip) / 12.0;

    final flexBase = _sumLines(_flexExpenseItems);
    final flexSum = flexBase + vacMonthly;

    final rest = incomeSum - (fixedSum + flexSum);
    final bufferAmount = max(0.0, incomeSum * (_bufferPercent / 100.0));
    final restAfterBuffer = rest - bufferAmount;

    // ✅ Finanzierung (generisch)
    final finPrice = max(0.0, _parseMoney(_finPriceCtrl.text));
    final finDown = max(0.0, _parseMoney(_finDownCtrl.text));
    final finMonths = max(0, int.tryParse(_finMonthsCtrl.text.trim()) ?? 0);
    final finApr = max(0.0, _parseMoney(_finAprCtrl.text));
    final finPrincipal = max(0.0, finPrice - finDown);

    final finRateM = _monthlyLoanPayment(
      principal: finPrincipal,
      aprPercent: finApr,
      months: finMonths,
    );

    final extraM = max(0.0, _parseMoney(_finExtraM.text));
    final extraY = max(0.0, _parseMoney(_finExtraY.text));
    final extraYtoM = extraY / 12.0;

    final finExtrasM = extraM + extraYtoM;
    final finTotalM = finRateM + finExtrasM;

    // Endpreise
    final totalPaidLoan = finRateM * finMonths; // nur Kredit-Teil
    final totalPaidAll = totalPaidLoan + finDown + (finExtrasM * finMonths);
    final totalInterest = max(0.0, totalPaidLoan - finPrincipal);

    // Leasing
    final leaseRate = max(0.0, _parseMoney(_leaseRateM.text));
    final leaseIns = max(0.0, _parseMoney(_leaseInsM.text));
    final leaseFuel = max(0.0, _parseMoney(_leaseFuelM.text));
    final leaseServ = max(0.0, _parseMoney(_leaseServiceM.text));
    final leaseTotal = leaseRate + leaseIns + leaseFuel + leaseServ;

    // Rent change
    final rentNow = max(0.0, _parseMoney(_rentNow.text));
    final rentNew = max(0.0, _parseMoney(_rentNew.text));
    final moveOnce = max(0.0, _parseMoney(_moveOnce.text));
    final moveMonths = max(1, int.tryParse(_moveMonths.text.trim()) ?? 12);
    final rentDelta = rentNew - rentNow;
    final rentChangeM = rentDelta + (moveOnce / moveMonths);

    // Income boost
    final target = max(0.0, _parseMoney(_targetFree.text));
    final hours = max(0.0, _parseMoney(_hoursMonth.text));
    final netH = max(0.0, _parseMoney(_netPerHour.text));
    final boostPotential = hours * netH;
    final need = max(0.0, target - restAfterBuffer);

    bool missing = false;
    String missingHint = '';
    double compare = 0.0;
    String labelCost = 'Kosten';

    switch (_mode) {
      case DecisionMode.financing:
        if (finPrice <= 0 || finMonths <= 0) {
          missing = true;
          missingHint = 'Preis + Monate eintragen (Anzahlung optional).';
        }
        compare = finTotalM;
        labelCost = '${_finTypeLabel(_finType)}/Monat';
        break;

      case DecisionMode.leasing:
        if (leaseRate <= 0) {
          missing = true;
          missingHint = 'Leasingrate/Monat eintragen (Rest optional).';
        }
        compare = leaseTotal;
        labelCost = 'Leasing/Monat';
        break;

      case DecisionMode.vacation:
        if (vacCount <= 0 || vacTrip <= 0) {
          missing = true;
          missingHint = 'Urlaube/Jahr + Kosten/Urlaub eintragen.';
        }
        compare = vacMonthly;
        labelCost = 'Urlaub/Monat';
        break;

      case DecisionMode.rentChange:
        if (rentNow <= 0 || rentNew <= 0) {
          missing = true;
          missingHint = 'Aktuelle + neue Warmmiete eintragen.';
        }
        compare = max(0.0, rentChangeM);
        labelCost = 'Mehrbelastung/Monat';
        break;

      case DecisionMode.incomeBoost:
        if (target <= 0) {
          missing = true;
          missingHint = 'Ziel „frei pro Monat“ eintragen (z.B. 300).';
        }
        compare = need;
        labelCost = 'Fehlbetrag/Monat';
        break;
    }

    _buildDecision(
      missing: missing,
      missingHint: missingHint,
      incomeSum: incomeSum,
      restAfterBuffer: restAfterBuffer,
      costToCompare: compare,
      labelCost: labelCost,
      boostPotential: boostPotential,
      target: target,
      need: need,
    );

    setState(() {
      _calculated = true;

      _incomeSum = incomeSum;
      _fixedSum = fixedSum;
      _flexSum = flexSum;
      _vacMonthly = vacMonthly;

      _rest = rest;
      _bufferAmount = bufferAmount;
      _restAfterBuffer = restAfterBuffer;

      _finPrincipal = finPrincipal;
      _finRateM = finRateM;
      _finExtrasM = finExtrasM;
      _finTotalM = finTotalM;

      _finTotalPaid = totalPaidAll;
      _finTotalInterest = totalInterest;

      _leaseTotalM = leaseTotal;
      _rentChangeM = rentChangeM;

      _boostNeed = need;
      _boostPotential = boostPotential;
    });

    _saveAllData();
  }

  void _buildDecision({
    required bool missing,
    required String missingHint,
    required double incomeSum,
    required double restAfterBuffer,
    required double costToCompare,
    required String labelCost,
    required double boostPotential,
    required double target,
    required double need,
  }) {
    if (incomeSum <= 0) {
      _color = DecisionColor.red;
      _ampel = 'ROT';
      _decision = 'Bitte Einnahmen eintragen';
      _why = 'Ohne Einnahmen ist keine Prüfung möglich.';
      _nextSteps = ['Einnahmen eintragen', 'Dann erneut berechnen'];
      return;
    }

    if (restAfterBuffer <= 0 && _mode != DecisionMode.incomeBoost) {
      _color = DecisionColor.red;
      _ampel = 'ROT';
      _decision = 'Nicht machbar (Budget)';
      _why = 'Nach Ausgaben + Puffer bleibt nichts übrig.';
      _nextSteps = [
        'Fixkosten senken (Miete/Verträge/Versicherungen)',
        'Flex-Kosten senken (Essen/Freizeit/Shopping)',
        'Einnahmen erhöhen (Nebenjob/Zuschüsse)',
      ];
      return;
    }

    if (missing) {
      _color = DecisionColor.neutral;
      _ampel = '—';
      _decision = 'Daten fehlen';
      _why = missingHint;
      _nextSteps = ['Felder ausfüllen', 'Dann erneut berechnen'];
      return;
    }

    // IncomeBoost special
    if (_mode == DecisionMode.incomeBoost) {
      if (need <= 0) {
        _color = DecisionColor.green;
        _ampel = 'GRÜN';
        _decision = 'Ziel erreicht';
        _why = 'Du hast genug Rest nach Puffer. Ziel: ${_euro(target)}';
        _nextSteps = [
          'Stabilisieren: 1–2 Monate echte Ausgaben tracken',
          'Puffer ggf. erhöhen',
          'Dann erst neue Verpflichtungen eingehen',
        ];
        return;
      }
      final potential = boostPotential;
      if (potential >= need) {
        _color = DecisionColor.yellow;
        _ampel = 'GELB';
        _decision = 'Machbar mit zusätzlichem Einkommen';
        _why = 'Es fehlen ${_euro(need)} / Monat. Mit ${_euro(potential)} könntest du das ausgleichen.';
        _nextSteps = [
          'Nebenjob/Mehrstunden prüfen',
          'Zuschüsse prüfen (Wohngeld/Kinderzuschlag)',
          'Fixkosten senken als Plan B',
        ];
      } else {
        _color = DecisionColor.red;
        _ampel = 'ROT';
        _decision = 'Noch nicht machbar';
        _why = 'Es fehlen ${_euro(need)} / Monat. Extra-Job bringt nur ca. ${_euro(potential)}.';
        _nextSteps = [
          'Mehr Stunden / besserer Stundenlohn',
          'Fixkosten senken (Miete/Verträge)',
          'Flex-Kosten limitieren',
        ];
      }
      return;
    }

    final greenLimit = restAfterBuffer * 0.80;
    final yellowLimit = restAfterBuffer * 1.00;

    if (costToCompare <= greenLimit) {
      _color = DecisionColor.green;
      _ampel = 'GRÜN';
      _decision = 'Ja, machbar';
      _why = '$labelCost liegt unter dem sicheren Limit.\n'
          '$labelCost: ${_euro(costToCompare)} | Rest nach Puffer: ${_euro(restAfterBuffer)}';
      _nextSteps = [
        'Zinsen/Angebote vergleichen (APR senken)',
        'Zusatzkosten realistisch halten',
        '1–2 Monate „Testbudget“ fahren',
      ];
      return;
    }

    if (costToCompare <= yellowLimit) {
      _color = DecisionColor.yellow;
      _ampel = 'GELB';
      _decision = 'Grenzwertig';
      _why = '$labelCost ist nah am Rest nach Puffer.\n'
          '$labelCost: ${_euro(costToCompare)} | Rest nach Puffer: ${_euro(restAfterBuffer)}';
      _nextSteps = [
        'Puffer erhöhen (15–20%)',
        'Kosten senken (mehr Anzahlung/mehr Monate/günstiger)',
        'Alternativen prüfen (Leasing/Kauf/gebraucht)',
      ];
      return;
    }

    final neededForGreen = max(0.0, costToCompare - greenLimit);
    _color = DecisionColor.red;
    _ampel = 'ROT';
    _decision = 'Nein, zu teuer';
    _why = '$labelCost übersteigt dein sicheres Limit.\n'
        'Für GRÜN bräuchtest du ca. ${_euro(neededForGreen)} / Monat Entlastung.';
    _nextSteps = [
      'Kosten senken (Preis runter, Laufzeit rauf, mehr Anzahlung)',
      'Fix/Flex reduzieren (Abos/Versicherungen/Essen/Shopping)',
      'Einnahmen erhöhen (Nebenjob/Zuschüsse/Umschuldung)',
    ];
  }

  // =========================
  // Compare: Finanzierung vs Leasing
  // =========================
  Map<String, double> _compareFinanceVsLease() {
    final fin = _finTotalM;
    final lease = _leaseTotalM;
    final diff = fin - lease;
    return {'fin': fin, 'lease': lease, 'diff': diff};
  }

  // =========================
  // Receipt -> add into lists
  // =========================
  void _applyScannedExpense() {
    if (!_isPro) {
      _toast('Beleg-Funktionen sind Pro.');
      return;
    }

    final amount = max(0.0, _parseMoney(_scanAmountCtrl.text));
    if (amount <= 0) {
      _toast('Bitte Betrag eingeben.');
      return;
    }

    setState(() {
      _calculated = false;
      _aiAdvice = '';
      if (_scanCategory == 'Fixkosten') {
        _fixedExpenseItems.add(_makeLine('Beleg: Fixkosten', _scanAmountCtrl.text));
      } else if (_scanCategory == 'Verkehrsmittel') {
        _fixedExpenseItems.add(_makeLine('Beleg: Verkehr', _scanAmountCtrl.text));
      } else {
        _flexExpenseItems.add(_makeLine('Beleg: $_scanCategory', _scanAmountCtrl.text));
      }

      // Foto-Notiz ist in PRO auch drin
      if (_scanPhotoNoteCtrl.text.trim().isNotEmpty) {
        _flexExpenseItems.add(_makeLine('Foto-Notiz', _scanPhotoNoteCtrl.text.trim()));
      }

      _scanAmountCtrl.clear();
      _scanPhotoNoteCtrl.clear();
    });

    _saveAllData();
    _toast('Eingefügt: $_scanCategory / ${_euro(amount)}');
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // =========================
  // Auswertung / KI-Beratung (Pro)
  // =========================
  Future<void> _requestAiAdvice() async {
    if (!_calculated) {
      _toast('Bitte erst „Ergebnis berechnen“ drücken.');
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await _ensureMonthlyReset(prefs);

    // Sichtbar immer – aber nur PRO funktioniert
    if (!_isPro || _plan == ProPlan.free) {
      setState(() {
        _aiAdvice = '🔒 KI-Auswertung funktioniert nur in PRO (1€ / Monat).';
      });
      return;
    }

    if (_evalUsesLeft == 0) {
      setState(() {
        _aiAdvice = '⚠️ Kontingent aufgebraucht (10/Monat). Warte bis nächsten Monat.';
      });
      return;
    }

    final advice = _buildAiAdviceText();

    if (_evalUsesLeft > 0) {
      _evalUsesLeft = max(0, _evalUsesLeft - 1);
      await prefs.setInt(_prefsKeyEvalLeft, _evalUsesLeft);
    }

    setState(() => _aiAdvice = advice);
  }

  String _buildAiAdviceText() {
    final modeName = _modeLabel(_mode);
    final compare = _currentMonthlyCompare();

    String status;
    switch (_color) {
      case DecisionColor.green:
        status = 'machbar';
        break;
      case DecisionColor.yellow:
        status = 'grenzwertig';
        break;
      case DecisionColor.red:
        status = 'nicht empfehlenswert';
        break;
      case DecisionColor.neutral:
        status = 'nicht berechenbar';
        break;
    }

    final header =
        'KI-Auswertung – $modeName\n'
        'Status: $_ampel ($status)\n'
        'Monatsbelastung: ${_euro(compare)} | Rest nach Puffer: ${_euro(_restAfterBuffer)}\n';

    if (_color == DecisionColor.neutral) {
      return '$header\n'
          'Ich kann noch keine klare Empfehlung geben, weil Daten fehlen.\n'
          '➡️ Trage die fehlenden Felder ein und berechne neu.';
    }

    if (_color == DecisionColor.green) {
      return '$header\n'
          '✅ Es ist finanziell machbar.\n'
          '• 1–2 Monate Testbudget\n'
          '• APR/Laufzeit/Anzahlung optimieren\n'
          '• Puffer 10–20%';
    }

    if (_color == DecisionColor.yellow) {
      final neededForGreen = max(0.0, _currentMonthlyCompare() - (_restAfterBuffer * 0.80));
      return '$header\n'
          '⚠️ Knapp.\n'
          'Für GRÜN ca. ${_euro(neededForGreen)} Entlastung/Monat.\n'
          '• Kosten senken\n'
          '• Fix/Flex reduzieren\n'
          '• Zusatzeinnahmen/Zuschüsse';
    }

    final greenLimit = _restAfterBuffer * 0.80;
    final missingPerMonth = max(0.0, _currentMonthlyCompare() - greenLimit);

    return '$header\n'
        '❌ Zu riskant.\n'
        'Für GRÜN fehlen grob ${_euro(missingPerMonth)} / Monat.\n'
        '• Preis/Rate runter\n'
        '• Fix/Flex runter\n'
        '• Einnahmen rauf / Umschuldung';
  }

  // =========================
  // PDF Export
  // =========================
  Future<void> _exportPdf() async {
    if (!_hasPdf) {
      _toast('PDF ist Pro (1€ / Monat).');
      return;
    }
    if (!_calculated) {
      _toast('Bitte erst berechnen.');
      return;
    }

    final doc = pw.Document();

    pw.Widget rowKV(String k, String v) {
      return pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(child: pw.Text(k)),
          pw.Text(v, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        ],
      );
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text('Entscheidungs-App – Ergebnis', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Text('Datum: ${DateTime.now()}'),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(width: 1),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Ampel: $_ampel', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 6),
                pw.Text('Entscheidung: $_decision', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 6),
                if (_why.isNotEmpty) pw.Text(_why),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Text('Budget', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          rowKV('Einnahmen', _euro(_incomeSum)),
          rowKV('Fixe Ausgaben', _euro(_fixedSum)),
          rowKV('Flex (inkl. Urlaub)', _euro(_flexSum)),
          rowKV('Urlaub/Monat', _euro(_vacMonthly)),
          pw.Divider(),
          rowKV('Rest', _euro(_rest)),
          rowKV('Puffer', _euro(_bufferAmount)),
          rowKV('Rest nach Puffer', _euro(_restAfterBuffer)),
          pw.Divider(),
          rowKV('Aktuelle Kosten/Monat (Modus)', _euro(_currentMonthlyCompare())),
          pw.SizedBox(height: 14),
          pw.Text('Finanzierung (falls ausgewählt)', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          rowKV('Typ', _finTypeLabel(_finType)),
          rowKV('Kreditsumme (Preis - Anzahlung)', _euro(_finPrincipal)),
          rowKV('Rate/Monat (Annuität)', _euro(_finRateM)),
          rowKV('Extras/Monat', _euro(_finExtrasM)),
          rowKV('Gesamt/Monat', _euro(_finTotalM)),
          rowKV('Zinsen gesamt', _euro(_finTotalInterest)),
          rowKV('Endpreis (gesamt)', _euro(_finTotalPaid)),
          pw.SizedBox(height: 14),
          pw.Text('Nächste Schritte', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          if (_nextSteps.isEmpty) pw.Text('—') else pw.Column(children: _nextSteps.map((e) => pw.Bullet(text: e)).toList()),
          pw.SizedBox(height: 14),
          pw.Text('Plan', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.Text(_isPro ? _planLabel(ProPlan.pro1) : _planLabel(ProPlan.free)),
        ],
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => doc.save());
  }

  // =========================
  // UI Helpers
  // =========================
  void _markDirtyAndSave() {
    setState(() {
      _calculated = false;
      _aiAdvice = '';
    });
    _saveAllData();
  }

  Widget _moneyField(TextEditingController ctrl, String label, {String? hint}) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, hintText: hint),
      onChanged: (_) => _markDirtyAndSave(),
    );
  }

  Widget _intField(TextEditingController ctrl, String label, {String? hint}) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: false),
      decoration: InputDecoration(labelText: label, hintText: hint),
      onChanged: (_) => _markDirtyAndSave(),
    );
  }

  Widget _lineEditorList(String title, List<LineItem> items, String addLabel) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        ...List.generate(items.length, (i) {
          final it = items[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: it.nameCtrl,
                    decoration: const InputDecoration(labelText: 'Name'),
                    onChanged: (_) => _markDirtyAndSave(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: it.amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: '€ / Monat'),
                    onChanged: (_) => _markDirtyAndSave(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () {
                    setState(() {
                      final removed = items.removeAt(i);
                      removed.dispose();
                      _calculated = false;
                      _aiAdvice = '';
                    });
                    _saveAllData(force: true);
                  },
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () {
            setState(() {
              items.add(_makeLine('Weitere (frei)', ''));
              _calculated = false;
              _aiAdvice = '';
            });
            _saveAllData(force: true);
          },
          icon: const Icon(Icons.add),
          label: Text(addLabel),
        ),
      ],
    );
  }

  // =========================
  // Top Tabs (Pills)
  // =========================
  Widget _topTabs() {
    Widget pill(TopTab t, String label, IconData icon) {
      final active = _tab == t;
      return ChoiceChip(
        selected: active,
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 6),
            Text(label),
          ],
        ),
        onSelected: (_) {
          setState(() => _tab = t);
          _saveAllData();
        },
        showCheckmark: false,
        selectedColor: Theme.of(context).colorScheme.primaryContainer,
        backgroundColor: Colors.white,
        labelStyle: TextStyle(
          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
          color: active ? Theme.of(context).colorScheme.onPrimaryContainer : Colors.black87,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          pill(TopTab.income, 'Einnahmen', Icons.payments_outlined),
          pill(TopTab.fixed, 'Ausgaben', Icons.receipt_long_outlined),
          pill(TopTab.flex, 'Flex', Icons.tune),
          pill(TopTab.finance, 'Finanzierung', Icons.account_balance_outlined),
          pill(TopTab.compare, 'Vergleich', Icons.compare_arrows),
          pill(TopTab.scan, 'Beleg', Icons.document_scanner_outlined),
          pill(TopTab.result, 'Ergebnis', Icons.verified_outlined),
          pill(TopTab.pro, 'Pro', Icons.workspace_premium_outlined),
        ],
      ),
    );
  }

  // =========================
  // Screens
  // =========================
  Widget _screenIncome() => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: _lineEditorList('Einnahmen (Monat)', _incomeItems, 'Einnahme hinzufügen'),
  );

  Widget _screenFixed() => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: _lineEditorList('Fixe Ausgaben (Monat)', _fixedExpenseItems, 'Ausgabe hinzufügen'),
  );

  Widget _screenFlex() => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _lineEditorList('Flexible Kosten (Monat)', _flexExpenseItems, 'Flex hinzufügen'),
        const SizedBox(height: 20),
        Text('Urlaub (wird mitgerechnet)', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _intField(_vacCountY, 'Urlaube/Jahr')),
            const SizedBox(width: 10),
            Expanded(child: _moneyField(_vacCostTrip, 'Kosten/Urlaub (€)')),
          ],
        ),
        const SizedBox(height: 8),
        Text('(Urlaube/Jahr × Kosten) / 12 = Monatswert', style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );

  // ✅ Finanzierung Screen
  Widget _screenFinance() => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Finanzierung', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('Preis, Anzahlung, Monate, APR% → Annuität (Rate/Monat) + Endpreis.', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        DropdownButtonFormField<FinancingType>(
          value: _finType,
          decoration: const InputDecoration(labelText: 'Was willst du finanzieren?'),
          items: FinancingType.values.map((t) => DropdownMenuItem(value: t, child: Text(_finTypeLabel(t)))).toList(),
          onChanged: (v) {
            if (v == null) return;
            setState(() {
              _finType = v;
              _calculated = false;
              _aiAdvice = '';
            });
            _saveAllData();
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _moneyField(_finPriceCtrl, 'Preis (€)', hint: 'z.B. 15000')),
            const SizedBox(width: 10),
            Expanded(child: _moneyField(_finDownCtrl, 'Anzahlung (€)', hint: 'z.B. 2000')),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _intField(_finMonthsCtrl, 'Monate', hint: 'z.B. 60')),
            const SizedBox(width: 10),
            Expanded(child: _moneyField(_finAprCtrl, 'APR %', hint: 'z.B. 6,9')),
          ],
        ),
        const SizedBox(height: 18),
        Text('Zusatzkosten (optional)', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _moneyField(_finExtraM, 'Zusatzkosten/Monat (€)', hint: 'z.B. 50')),
            const SizedBox(width: 10),
            Expanded(child: _moneyField(_finExtraY, 'Zusatzkosten/Jahr (€)', hint: 'z.B. 300')),
          ],
        ),
      ],
    ),
  );

  Widget _screenCompare() {
    final c = _compareFinanceVsLease();
    final fin = c['fin'] ?? 0;
    final lease = c['lease'] ?? 0;
    final diff = c['diff'] ?? 0;

    String recommendation;
    if (fin == 0 && lease == 0) {
      recommendation = 'Bitte Finanzierung oder Leasing ausfüllen.';
    } else if (fin == 0) {
      recommendation = 'Finanzierung fehlt – Leasing ist aktuell die einzige berechenbare Option.';
    } else if (lease == 0) {
      recommendation = 'Leasing fehlt – Finanzierung ist aktuell die einzige berechenbare Option.';
    } else if (diff <= 0) {
      recommendation = 'Finanzierung ist günstiger/gleich (monatlich).';
    } else {
      recommendation = 'Leasing ist günstiger (monatlich).';
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Vergleich: Finanzierung vs Leasing', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          _niceCard(
            child: Column(
              children: [
                _kv('Finanzierung/Monat', _euro(fin)),
                _kv('Leasing/Monat', _euro(lease)),
                const Divider(),
                _kv('Differenz (Fin - Leasing)', _euro(diff)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _niceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Empfehlung', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                Text(recommendation, style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              setState(() {
                _mode = DecisionMode.financing;
                _tab = TopTab.result;
              });
              _saveAllData();
            },
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Zur Entscheidung (Ergebnis)'),
          ),
        ],
      ),
    );
  }

  Widget _screenScan() {
    final proLock = !_isPro;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Beleg / Rechnung', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'PRO (1€): Du kannst Belege (inkl. Foto-Notiz) ins Budget übernehmen.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (proLock)
            _niceCard(
              child: Row(
                children: [
                  const Icon(Icons.lock_outline),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_proFeatureHint)),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () => setState(() => _tab = TopTab.pro),
                    child: const Text('Pro ansehen'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          _niceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Beleg einfügen', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _scanCategory,
                  decoration: const InputDecoration(labelText: 'Kategorie'),
                  items: _scanCategories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) {
                    setState(() => _scanCategory = v ?? _scanCategory);
                    _saveAllData();
                  },
                ),
                const SizedBox(height: 10),
                _moneyField(_scanAmountCtrl, 'Betrag (€)'),
                const SizedBox(height: 10),
                TextField(
                  controller: _scanPhotoNoteCtrl,
                  decoration: const InputDecoration(labelText: 'Foto-Notiz (optional)'),
                  onChanged: (_) => _saveAllData(),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _applyScannedExpense,
                  icon: const Icon(Icons.add),
                  label: const Text('In Budget einfügen'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _screenResult() {
    final compare = _currentMonthlyCompare();
    final rateQuote = (_incomeSum > 0 && compare > 0) ? (compare / _incomeSum) * 100.0 : 0.0;
    final restQuote = (_incomeSum > 0) ? (_restAfterBuffer / _incomeSum) * 100.0 : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Entscheidung auswählen', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          DropdownButtonFormField<DecisionMode>(
            value: _mode,
            decoration: const InputDecoration(),
            items: DecisionMode.values.map((m) => DropdownMenuItem(value: m, child: Text(_modeLabel(m)))).toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _mode = v;
                _calculated = false;
                _aiAdvice = '';
              });
              _saveAllData();
            },
          ),
          const SizedBox(height: 14),
          _modeExtraUi(),
          Text('Puffer', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text('Puffer = Sicherheitsreserve (% von Einnahmen).', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Slider(
                  value: _bufferPercent,
                  min: 0,
                  max: 30,
                  divisions: 30,
                  label: '${_bufferPercent.toStringAsFixed(0)}%',
                  onChanged: (v) {
                    setState(() {
                      _bufferPercent = v;
                      _calculated = false;
                      _aiAdvice = '';
                    });
                    _saveAllData();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Text('${_bufferPercent.toStringAsFixed(0)}% (${_euro(_incomeSum * (_bufferPercent / 100.0))})'),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _calculate,
                icon: const Icon(Icons.calculate),
                label: const Text('Ergebnis berechnen'),
              ),
              OutlinedButton.icon(
                onPressed: _hasPdf ? _exportPdf : null,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: Text(_hasPdf ? 'PDF drucken' : 'PDF (Pro 1€)'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('Ampel', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(width: 10),
              Chip(
                backgroundColor: _chipColor(_color).withOpacity(0.15),
                side: BorderSide(color: _chipColor(_color)),
                label: Text(
                  _ampel,
                  style: TextStyle(fontWeight: FontWeight.w900, color: _chipColor(_color)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _niceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Empfehlung', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                Text(_decision, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                if (_why.isNotEmpty) Text(_why),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ✅ Finanzierung Details (wenn Modus Finanzierung)
          if (_mode == DecisionMode.financing) ...[
            _niceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Finanzierung – Details', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  _kv('Typ', _finTypeLabel(_finType)),
                  _kv('Kreditsumme (Preis - Anzahlung)', _euro(_finPrincipal)),
                  _kv('Rate/Monat (Annuität)', _euro(_finRateM)),
                  _kv('Extras/Monat', _euro(_finExtrasM)),
                  const Divider(),
                  _kv('Gesamt/Monat', _euro(_finTotalM)),
                  _kv('Zinsen gesamt', _euro(_finTotalInterest)),
                  _kv('Endpreis (gesamt)', _euro(_finTotalPaid)),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // ✅ KI-Auswertung sichtbar (funktioniert nur in PRO)
          _niceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.psychology_alt_outlined),
                    const SizedBox(width: 8),
                    Text('Auswertung / KI', style: Theme.of(context).textTheme.titleSmall),
                    const Spacer(),
                    if (_isPro)
                      Chip(label: Text('$_evalUsesLeft übrig'))
                    else
                      const Chip(label: Text('Pro')),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _isPro ? _planLabel(_plan) : 'FREE: sichtbar, aber KI/PDF/Beleg nur mit PRO (1€).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: _requestAiAdvice,
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(_isPro ? 'KI-Auswertung' : 'Pro nötig'),
                    ),
                    if (!_isPro)
                      OutlinedButton(
                        onPressed: () => setState(() => _tab = TopTab.pro),
                        child: const Text('Zu Pro'),
                      ),
                  ],
                ),
                if (_aiAdvice.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    ),
                    child: Text(_aiAdvice),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12),

          _niceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Budget-Übersicht', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                _kv('Einnahmen', _euro(_incomeSum)),
                _kv('Fixe Ausgaben', _euro(_fixedSum)),
                _kv('Flexible Kosten (inkl. Urlaub)', _euro(_flexSum)),
                _kv('Urlaub/Monat', _euro(_vacMonthly)),
                const Divider(),
                _kv('Rest', _euro(_rest)),
                _kv('Puffer', _euro(_bufferAmount)),
                _kv('Rest nach Puffer', _euro(_restAfterBuffer)),
                const Divider(),
                _kv('Aktuelle Kosten/Monat (Entscheidung)', _euro(compare)),
              ],
            ),
          ),

          const SizedBox(height: 12),
          _niceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bank/Händler Info (Richtwert)', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                _kv('Kosten-Quote (Kosten/Einkommen)', '${rateQuote.toStringAsFixed(1)}%'),
                _kv('Rest-Quote (Rest nach Puffer/Einkommen)', '${restQuote.toStringAsFixed(1)}%'),
                const SizedBox(height: 6),
                Text(
                  'Grob: Viele schauen auf ausreichend Rest + Reserve. '
                      'Wenn die Rate/Kosten dauerhaft zu hoch sind, wird es oft schwierig.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          if (_nextSteps.isNotEmpty) ...[
            Text('Möglichkeiten / Nächste Schritte', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _niceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _nextSteps
                    .map((s) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• '),
                      Expanded(child: Text(s)),
                    ],
                  ),
                ))
                    .toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // =========================
  // ✅ PRO Screen (nur 1€) – ohne 3/10/20 Blöcke
  // =========================
  Widget _screenPro() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pro (1€ / Monat)', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),

          _niceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Status', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                Text(_isPro ? 'PRO aktiv (Demo)' : 'FREE Demo', style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Text('Product ID (Play Console): $_productId'),
                const SizedBox(height: 6),
                Text(_proFeatureHint, style: Theme.of(context).textTheme.bodySmall),

                const SizedBox(height: 12),

                // ✅ Buttons (Billing kommt später rein)
                FilledButton.icon(
                  onPressed: _startPurchasePro1,
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Abo 1€ / Monat aktivieren'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _restorePurchases,
                  icon: const Icon(Icons.restore),
                  label: const Text('Käufe wiederherstellen'),
                ),

                const SizedBox(height: 10),

                // ✅ Demo-Schalter (nur für Test)
                OutlinedButton(
                  onPressed: () => _setPlan(ProPlan.free, proEnabled: false),
                  child: const Text('Demo: PRO zurücksetzen'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          _niceCard(
            child: Row(
              children: [
                const Icon(Icons.assessment_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Kontingent aktuell: ${_isPro ? '$_evalUsesLeft' : '0'} / Monat'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ✅ Platzhalter: Billing (nur einfügen/ersetzen – hier NICHTS am UI ändern)
  Future<void> _startPurchasePro1() async {
    // TODO: BillingService.purchaseSubscription(productId: _productId)
    // Sobald Billing drin ist: Setze _isPro=true und _plan=ProPlan.pro1
    _toast('Billing noch nicht integriert (Platzhalter).');
    // Demo-Quick:
    await _setPlan(ProPlan.pro1, proEnabled: true);
  }

  Future<void> _restorePurchases() async {
    // TODO: BillingService.restore()
    _toast('Restore (Platzhalter).');
  }

  Widget _modeExtraUi() {
    switch (_mode) {
      case DecisionMode.financing:
        return _niceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Schnellzugriff', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Text('Die Finanzierung gibst du im Tab „Finanzierung“ ein. Hier wählst du nur den Modus.',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () {
                  setState(() => _tab = TopTab.finance);
                  _saveAllData();
                },
                icon: const Icon(Icons.account_balance_outlined),
                label: const Text('Zur Finanzierung'),
              ),
            ],
          ),
        );

      case DecisionMode.leasing:
        return _niceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Leasing (Eingabe)', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _moneyField(_leaseRateM, 'Leasingrate/Monat (€)')),
                  const SizedBox(width: 10),
                  Expanded(child: _moneyField(_leaseInsM, 'Versicherung/Monat (€)')),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _moneyField(_leaseFuelM, 'Sprit/Strom/Monat (€)')),
                  const SizedBox(width: 10),
                  Expanded(child: _moneyField(_leaseServiceM, 'Service/Monat (€)', hint: 'optional')),
                ],
              ),
            ],
          ),
        );

      case DecisionMode.vacation:
        return _niceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Urlaub (Eingabe)', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _intField(_vacCountY, 'Urlaube/Jahr')),
                  const SizedBox(width: 10),
                  Expanded(child: _moneyField(_vacCostTrip, 'Kosten/Urlaub (€)')),
                ],
              ),
            ],
          ),
        );

      case DecisionMode.rentChange:
        return _niceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Miete wechseln', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _moneyField(_rentNow, 'Aktuelle Warmmiete (€)')),
                  const SizedBox(width: 10),
                  Expanded(child: _moneyField(_rentNew, 'Neue Warmmiete (€)')),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _moneyField(_moveOnce, 'Umzug einmalig (€)')),
                  const SizedBox(width: 10),
                  Expanded(child: _intField(_moveMonths, 'Umzug auf Monate')),
                ],
              ),
            ],
          ),
        );

      case DecisionMode.incomeBoost:
        return _niceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Mehr Geld schaffen', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 10),
              _moneyField(_targetFree, 'Ziel: frei pro Monat (€)', hint: 'z.B. 300'),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _intField(_hoursMonth, 'Stunden/Monat')),
                  const SizedBox(width: 10),
                  Expanded(child: _moneyField(_netPerHour, 'Netto €/h')),
                ],
              ),
            ],
          ),
        );
    }
  }

  double _currentMonthlyCompare() {
    switch (_mode) {
      case DecisionMode.financing:
        return _finTotalM;
      case DecisionMode.leasing:
        return _leaseTotalM;
      case DecisionMode.vacation:
        return _vacMonthly;
      case DecisionMode.rentChange:
        return max(0.0, _rentChangeM);
      case DecisionMode.incomeBoost:
        return _boostNeed;
    }
  }

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Expanded(child: Text(k)),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );

  Widget _niceCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7E8EE)),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    switch (_tab) {
      case TopTab.income:
        body = _screenIncome();
        break;
      case TopTab.fixed:
        body = _screenFixed();
        break;
      case TopTab.flex:
        body = _screenFlex();
        break;
      case TopTab.finance:
        body = _screenFinance();
        break;
      case TopTab.compare:
        body = _screenCompare();
        break;
      case TopTab.scan:
        body = _screenScan();
        break;
      case TopTab.result:
        body = _screenResult();
        break;
      case TopTab.pro:
        body = _screenPro();
        break;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Entscheidungs-App${_isPro ? " PRO" : ""}'),
        actions: [
          IconButton(
            tooltip: 'Speichern',
            onPressed: () => _saveAllData(force: true),
            icon: const Icon(Icons.save_outlined),
          ),
          IconButton(
            tooltip: 'Berechnen',
            onPressed: _calculate,
            icon: const Icon(Icons.calculate),
          ),
        ],
      ),
      body: Column(
        children: [
          _topTabs(),
          const Divider(height: 1),
          Expanded(child: body),
        ],
      ),
    );
  }
}
