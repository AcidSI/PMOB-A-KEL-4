/// Kelompok warna baku untuk field "Warna" laporan.
///
/// Yang disimpan adalah KELOMPOK, bukan nama warna persis: pemilik dan
/// penemu sering menyebut warna yang sama dengan kata berbeda ("biru tua"
/// vs "navy"), sedangkan pencocokan (Modul 3) memberi bonus hanya bila
/// warnanya sama persis. Nuansa spesifik ditulis di deskripsi.
///
/// Fungsi murni tanpa Flutter; warna contoh disimpan sebagai ARGB int.
class ItemColorOption {
  const ItemColorOption({
    required this.id,
    required this.name,
    required this.swatch,
    required this.keywords,
  });

  final String id;

  /// Nilai yang disimpan di `Item.color` dan ditampilkan.
  final String name;

  /// Warna contoh (ARGB) untuk lingkaran di chip.
  final int swatch;

  /// Kata yang dipetakan ke kelompok ini (huruf kecil, satu kata).
  final List<String> keywords;
}

class ItemColorOptions {
  ItemColorOptions._();

  static const List<ItemColorOption> all = [
    ItemColorOption(
      id: 'hitam',
      name: 'Hitam',
      swatch: 0xFF1F1F1F,
      keywords: ['hitam', 'black'],
    ),
    ItemColorOption(
      id: 'putih',
      name: 'Putih',
      swatch: 0xFFFFFFFF,
      keywords: ['putih', 'white', 'offwhite', 'tulang'],
    ),
    ItemColorOption(
      id: 'abu',
      name: 'Abu-abu / Perak',
      swatch: 0xFF9AA0A6,
      keywords: ['abu', 'abuabu', 'grey', 'gray', 'silver', 'perak',
        'metalik'],
    ),
    ItemColorOption(
      id: 'coklat',
      name: 'Coklat',
      swatch: 0xFF7B4A2A,
      keywords: ['coklat', 'cokelat', 'brown', 'kopi', 'tan', 'mocca',
        'moka', 'sawo'],
    ),
    ItemColorOption(
      id: 'krem',
      name: 'Krem / Beige',
      swatch: 0xFFE8D9BC,
      keywords: ['krem', 'cream', 'beige', 'nude', 'khaki', 'gading'],
    ),
    ItemColorOption(
      id: 'merah',
      name: 'Merah / Maroon',
      swatch: 0xFFC62828,
      keywords: ['merah', 'red', 'maroon', 'marun', 'burgundy', 'bata'],
    ),
    ItemColorOption(
      id: 'oranye',
      name: 'Oranye',
      swatch: 0xFFF57C00,
      keywords: ['oranye', 'orange', 'oren', 'jingga', 'peach'],
    ),
    ItemColorOption(
      id: 'kuning',
      name: 'Kuning / Emas',
      swatch: 0xFFF2C230,
      keywords: ['kuning', 'yellow', 'emas', 'gold', 'mustard'],
    ),
    ItemColorOption(
      id: 'hijau',
      name: 'Hijau',
      swatch: 0xFF2E7D32,
      keywords: ['hijau', 'green', 'army', 'sage', 'mint', 'olive', 'lumut'],
    ),
    ItemColorOption(
      id: 'biru',
      name: 'Biru / Navy',
      swatch: 0xFF1E4DB7,
      keywords: ['biru', 'blue', 'navy', 'dongker', 'benhur', 'tosca',
        'turquoise', 'cyan'],
    ),
    ItemColorOption(
      id: 'ungu',
      name: 'Ungu',
      swatch: 0xFF7B3FB5,
      keywords: ['ungu', 'purple', 'violet', 'lilac', 'lavender', 'lavendel'],
    ),
    ItemColorOption(
      id: 'pink',
      name: 'Pink',
      swatch: 0xFFE91E78,
      keywords: ['pink', 'merahmuda', 'salem', 'fuchsia', 'magenta', 'rose'],
    ),
    ItemColorOption(
      id: 'transparan',
      name: 'Transparan',
      swatch: 0x33B0BEC5,
      keywords: ['transparan', 'bening', 'clear', 'frosted'],
    ),
    ItemColorOption(
      id: 'motif',
      name: 'Motif / Campuran',
      swatch: 0x00000000,
      keywords: ['motif', 'campuran', 'belang', 'loreng', 'batik',
        'kotakkotak', 'polkadot', 'pelangi'],
    ),
  ];

  static ItemColorOption? byName(String? name) {
    if (name == null) return null;
    for (final option in all) {
      if (option.name == name) return option;
    }
    return null;
  }

  static List<String> _words(String text) => text
      .toLowerCase()
      // "abu-abu", "kotak-kotak", "merah muda", "off white" → satu kata.
      .replaceAll(RegExp(r'abu[\s-]*abu'), 'abuabu')
      .replaceAll(RegExp(r'kotak[\s-]*kotak'), 'kotakkotak')
      .replaceAll(RegExp(r'merah\s+muda'), 'merahmuda')
      .replaceAll(RegExp(r'off[\s-]*white'), 'offwhite')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .split(' ')
      .where((word) => word.isNotEmpty)
      .toList();

  /// Kelompok warna yang disebut di [text] (nama barang/deskripsi), atau
  /// null. Kata warna pertama yang dikenali menang.
  static ItemColorOption? suggestFor(String text) {
    for (final word in _words(text)) {
      for (final option in all) {
        if (option.keywords.contains(word)) return option;
      }
    }
    return null;
  }

  /// Memetakan warna lama berupa teks bebas ("Hitam doff", "navy") ke
  /// kelompok baku. Null bila tidak dikenali (teks lama dipertahankan).
  static ItemColorOption? fromLegacy(String? text) {
    if (text == null || text.trim().isEmpty) return null;
    return byName(text.trim()) ?? suggestFor(text);
  }
}
