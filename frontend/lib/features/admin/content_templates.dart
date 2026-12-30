/// Marker generation is scoped to the previous parent, so each clause list
/// starts at (a), and each subclause list starts at (i).
String nextMarker(String kind, List<Map<String, dynamic>> blocks) {
  if (kind == 'heading' || kind == 'text') return '';
  const ranks = {'subsection': 0, 'clause': 1, 'subclause': 2};
  final rank = ranks[kind]!;
  var count = 0;
  for (final block in blocks.reversed) {
    final previousRank = ranks[block['kind']];
    if (previousRank != null && previousRank < rank) break;
    if (block['kind'] == kind) count++;
  }
  final number = count + 1;
  if (kind == 'subsection') return '($number)';
  if (kind == 'clause') {
    var n = number;
    var letters = '';
    while (n > 0) {
      n--;
      letters = String.fromCharCode(97 + n % 26) + letters;
      n ~/= 26;
    }
    return '($letters)';
  }
  var n = number;
  var roman = '';
  for (final pair in [
    (100, 'c'),
    (90, 'xc'),
    (50, 'l'),
    (40, 'xl'),
    (10, 'x'),
    (9, 'ix'),
    (5, 'v'),
    (4, 'iv'),
    (1, 'i'),
  ]) {
    while (n >= pair.$1) {
      roman += pair.$2;
      n -= pair.$1;
    }
  }
  return '($roman)';
}
