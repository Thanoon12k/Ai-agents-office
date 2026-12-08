enum Skill { checklist, summary, analysis }

const taskInputLimit = 6000;

/// Fast, deterministic rules. This does not use an LLM or a server.
String performTask(Skill skill, String content) {
  final input = content.trim();
  if (input.isEmpty) {
    throw ArgumentError('النص فارغ');
  }
  return switch (skill) {
    Skill.checklist => _checklist(input),
    Skill.summary => _summary(input),
    Skill.analysis => _analysis(input),
  };
}

List<String> _units(String input) {
  final unique = <String, String>{};
  for (final piece in input.split(RegExp(r'\n+|[؛;]+|(?<=[.!؟?])\s+'))) {
    final cleaned = piece
        .trim()
        .replaceFirst(RegExp(r'^(?:[☐☑✓-]+|[0-9٠-٩]+[.)-]|[•*]+)\s*'), '')
        .trim();
    if (cleaned.isNotEmpty) {
      final key = cleaned.toLowerCase().replaceFirst(RegExp(r'[.!؟?]+$'), '');
      if (key.isNotEmpty) unique.putIfAbsent(key, () => cleaned);
    }
  }
  return unique.values.toList();
}

String _checklist(String input) {
  final items = _units(input);
  if (items.isEmpty) return 'ما لكيت بنود نصية أحوّلها لقائمة.';
  final selected = items.take(20).map((line) => '☐  $line').join('\n');
  if (items.length <= 20) return selected;
  return '$selected\n\nعرضت أول ٢٠ بند من أصل ${items.length}.';
}

String _summary(String input) {
  final units = _units(input);
  if (units.isEmpty) return 'ما لكيت جمل واضحة بالنص.';
  return units.take(3).map((line) => '•  $line').join('\n');
}

String _analysis(String input) {
  final words = RegExp(
    r'(?:\p{L}|\p{N})(?:\p{L}|\p{M}|\p{N})*',
    unicode: true,
  ).allMatches(input).map((match) => match.group(0)!.toLowerCase()).toList();
  final counts = <String, int>{};
  for (final word in words) {
    counts.update(word, (count) => count + 1, ifAbsent: () => 1);
  }
  final sorted = counts.entries.toList()
    ..sort((a, b) {
      final frequency = b.value.compareTo(a.value);
      return frequency == 0 ? a.key.compareTo(b.key) : frequency;
    });
  final frequent = sorted
      .where((entry) => entry.value > 1)
      .take(5)
      .map((entry) => '${entry.key} × ${entry.value}')
      .join('، ');
  final lineCount = input.split('\n').where((l) => l.trim().isNotEmpty).length;
  return [
    'الكلمات: ${words.length}',
    'الكلمات المختلفة: ${counts.length}',
    'الأسطر المحتوية على نص: $lineCount',
    'أكثر الكلمات تكراراً: ${frequent.isEmpty ? "ماكو كلمة مكررة" : frequent}',
  ].join('\n');
}
