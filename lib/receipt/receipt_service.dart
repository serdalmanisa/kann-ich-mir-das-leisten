import 'dart:convert';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ReceiptItem {
  ReceiptItem({
    required this.id,
    required this.category,
    required this.amount,
    required this.createdAt,
    this.imagePath,
  });

  final String id;
  final String category;
  final double amount;
  final DateTime createdAt;
  final String? imagePath;

  Map<String, dynamic> toJson() => {
    "id": id,
    "category": category,
    "amount": amount,
    "createdAt": createdAt.toIso8601String(),
    "imagePath": imagePath,
  };

  static ReceiptItem fromJson(Map<String, dynamic> j) => ReceiptItem(
    id: (j["id"] ?? "").toString(),
    category: (j["category"] ?? "").toString(),
    amount: (j["amount"] is num) ? (j["amount"] as num).toDouble() : 0.0,
    createdAt: DateTime.tryParse((j["createdAt"] ?? "").toString()) ?? DateTime.now(),
    imagePath: (j["imagePath"] as String?),
  );
}

class ReceiptService {
  static const _kReceipts = "receipts_v1";

  static Future<List<ReceiptItem>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kReceipts);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => ReceiptItem.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<ReceiptItem> items) async {
    final p = await SharedPreferences.getInstance();
    final raw = jsonEncode(items.map((e) => e.toJson()).toList());
    await p.setString(_kReceipts, raw);
  }

  /// Foto aufnehmen/aus Galerie wählen + im App-Ordner speichern
  static Future<String?> pickAndSaveImage({required bool fromCamera}) async {
    final picker = ImagePicker();
    final x = await picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 80,
    );
    if (x == null) return null;

    final dir = await getApplicationDocumentsDirectory();
    final receiptDir = Directory("${dir.path}/receipts");
    if (!await receiptDir.exists()) {
      await receiptDir.create(recursive: true);
    }

    final fileName = "receipt_${DateTime.now().millisecondsSinceEpoch}.jpg";
    final target = File("${receiptDir.path}/$fileName");
    await File(x.path).copy(target.path);

    return target.path;
  }
}
