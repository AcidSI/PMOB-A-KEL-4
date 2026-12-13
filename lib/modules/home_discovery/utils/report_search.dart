import 'dart:math' as math;

import 'package:find_it/core/models/item.dart';

class ReportSearch {
  ReportSearch._();

  static const List<Set<String>> synonymGroups = [
    {'hp', 'handphone', 'ponsel', 'hape', 'smartphone', 'telepon', 'iphone'},
    {'laptop', 'notebook', 'macbook', 'chromebook'},
    {'charger', 'casan', 'cas', 'adaptor', 'adapter'},
    {'earphone', 'headset', 'earbuds', 'tws', 'airpods', 'headphone'},
    {'dompet', 'wallet'},
    {'kunci', 'key'},
    {'botol', 'tumbler', 'termos'},
    {'tas', 'ransel', 'backpack', 'totebag', 'sling'},
    {'jaket', 'hoodie', 'sweater', 'switer'},
    {'jam', 'arloji', 'smartwatch'},
    {'kacamata', 'glasses'},
    {'flashdisk', 'fd', 'usb'},
    {'ktp', 'identitas', 'sim'},
    {'payung', 'umbrella'},
    {'buku', 'catatan', 'notes'},
    {'motor', 'stnk', 'helm'},
  ];

  static final Map<String, Set<String>> _synonyms = () {
    final map = <String, Set<String>>{};
    for (final group in synonymGroups) {
      for (final word in group) {
        (map[word] ??= <String>{}).addAll(group.where((w) => w != word));
      }
    }
    return map;
  }();

  static Set<String> synonymsOf(String word) => _synonyms[word] ?? const {};

  static const double _synonymFactor = 0.85;

  static List<String> words(String query) => _tokens(query)
      .where((word) => word.length >= 2)
      .toList();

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
    final tokenized = [
      for (final (text, weight) in fields)
        if (text != null && text.trim().isNotEmpty) (_tokens(text), weight),
    ];
    var total = 0.0;
    for (final word in words) {
      var best = 0.0;
      for (final (tokens, weight) in tokenized) {
        var value = _wordMatch(word, tokens);
        if (value < 1) {
          if (synonymsOf(word).any(tokens.contains) &&
              _synonymFactor > value) {
            value = _synonymFactor;
          }
        }
        value *= weight;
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
