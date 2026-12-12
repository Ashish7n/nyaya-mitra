/// Display title for a section. Some BNS headings are stored with the start of
/// the section text after a dash ("Punishments. —The punishments to which...").
/// This returns only the title part. Stored data is never modified.
String displaySectionHeading(String raw) {
  final h = raw.trim();
  final m = RegExp(r'[.\s]*[\u2014\u2013]').firstMatch(h);
  var t = (m == null ? h : h.substring(0, m.start)).trim();
  if (t.endsWith('.')) t = t.substring(0, t.length - 1).trimRight();
  return t.isEmpty ? h : t;
}
