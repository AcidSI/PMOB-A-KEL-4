import 'dart:math' as math;

import 'package:find_it/core/models/item.dart';

/// Pencarian laporan di Beranda. Fungsi murni tanpa Flutter agar mudah diuji.
///
/// Aturan:
/// - Kata kunci dipecah per kata; SETIAP kata harus cocok di salah satu
///   kolom laporan (nama, warna, merek, kategori, lokasi, deskripsi).
/// - Toleran salah ketik ringan: "dompat" cocok dengan "dompet", "coklat"
///   cocok dengan "cokelat".
/// - Skor lebih tinggi bila kata cocok di kolom penting (nama > warna/merek >
///   kategori/lokasi > deskripsi), dan bila cocok persis.
class ReportSearch {
  ReportSearch._();

  /// Kata kunci yang dipakai untuk mencari (huruf kecil, tanpa tanda baca,
  /// minimal 2 huruf).
  static List<String> words(String query) => _tokens(query)
      .where((word) => word.length >= 2)
      .toList();

  /// Skor kecocokan [item] terhadap [words]. Null = tidak cocok. Tanpa kata
  /// kunci, semua laporan cocok dengan skor 0.
  static double? score(Item item, List<String> words) {
    if (words.isEmpty) return 0;
    final fields = <(String?, double)>[
      (item.nameItem, 3),
      (item.color, 2),
      (item.brand, 2),
      (item.category, 1.5),
      (item.category2, 1.5),
      (item.location, 1.5),
      (item.description, 1),
    ];
    var total = 0.0;
    for (final word in words) {
      var best = 0.0;
      for (final (text, weight) in fields) {
        if (text == null || text.trim().isEmpty) continue;
        final value = _wordMatch(word, _tokens(text)) * weight;
        if (value > best) best = value;
      }
      if (best == 0) return null;
      total += best;
    }
    return total;
  }

  static List<String> _tokens(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim()
      .split(' ')
      .where((token) => token.isNotEmpty)
      .toList();

  /// 1 = sama persis, 0.9 = awalan/bagian kata, 0.7 = salah ketik ringan.
  static double _wordMatch(String word, List<String> tokens) {
    var best = 0.0;
    for (final token in tokens) {
      if (token == word) return 1;
      if (token.startsWith(word) || (word.length >= 3 && token.contains(word))) {
        best = math.max(best, 0.9);
        continue;
      }
      final allowed = word.length >= 7 ? 2 : (word.length >= 4 ? 1 : 0);
      if (allowed > 0 && _editDistance(word, token, allowed) <= allowed) {
        best = math.max(best, 0.7);
      }
    }
    return best;
  }

  /// Jarak Levenshtein, berhenti lebih awal bila melebihi [limit].
  static int _editDistance(String a, String b, int limit) {
    if ((a.length - b.length).abs() > limit) return limit + 1;
    var previous = List<int>.generate(b.length + 1, (index) => index);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, 0);
      current[0] = i;
      var rowMin = current[0];
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        current[j] = math.min(
          math.min(current[j - 1] + 1, previous[j] + 1),
          previous[j - 1] + cost,
        );
        rowMin = math.min(rowMin, current[j]);
      }
      if (rowMin > limit) return limit + 1;
      previous = current;
    }
    return previous[b.length];
  }
}
