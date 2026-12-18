import 'dart:convert';
import 'dart:io';

/// A small stand-in for Quranpedia's Al-Sa'di file, in the shape its API
/// gives each verse: the book, then the passages that explain the verse, each
/// with its markup, page and running verse numbers.
///
/// Verses are explained two at a time (1-2, 3-4, …), so every passage is
/// listed under both of its verses, as in the real file. The heading before
/// Al-Baqara is filed under Al-Fatiha's verses, as the real file does, and
/// the passage for verses 1-2 carries an editor's footnote.
List<int> saadiBookBytes({int verses = 6236, bool gzipped = true}) {
  String passage(int first) {
    final last = first + 1;
    var text = 'تفسير الآيتين $first و$last<br />\r\n<span class="book-ayah text-primary">{نص}</span> شرح';
    if (first == 1) {
      text = 'بسم الله (١) شرح الفاتحة<br />\r\n<div class="foot-notes">(١) في ب: زيادة</div>';
    }
    return text;
  }

  final records = [
    for (var v = 1; v <= verses; v++)
      {
        'book': {'id': 3, 'short_name': 'تفسير السعدي'},
        'content': [
          {
            'text': passage(v.isOdd ? v : v - 1),
            'part': '1',
            'page': (v ~/ 10) + 1,
            'ayahs': v.isOdd ? '$v,${v + 1}' : '${v - 1},$v',
          },
          if (v <= 7) {'text': 'تفسير سورة البقرة<br />وهي مدنية', 'part': '1', 'page': 40, 'ayahs': '1,2,3,4,5,6,7'},
        ],
      },
  ];
  final bytes = utf8.encode(jsonEncode(records));
  return gzipped ? gzip.encode(bytes) : bytes;
}
