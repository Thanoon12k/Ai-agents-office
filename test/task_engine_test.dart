import 'package:ai_agent_office/task_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('checklist separates lines, cleans prefixes, drops duplicate units', () {
    expect(
      performTask(
        Skill.checklist,
        '1. جهّز العرض\n- جرّب التطبيق\nجهّز العرض؛ أدخل الرابط',
      ),
      '☐  جهّز العرض\n☐  جرّب التطبيق\n☐  أدخل الرابط',
    );
  });

  test(
    'summary extracts three distinct sentences, with no generated facts',
    () {
      expect(
        performTask(Skill.summary, 'الأول. الثاني؟ الأول. الثالث. الرابع.'),
        '•  الأول.\n•  الثاني؟\n•  الثالث.',
      );
    },
  );

  test('analysis counts Arabic and Latin words and matches Latin case', () {
    expect(
      performTask(Skill.analysis, 'مقر مقر\nDesk desk'),
      'الكلمات: 4\nالكلمات المختلفة: 2\nالأسطر المحتوية على نص: 2\nأكثر الكلمات تكراراً: desk × 2، مقر × 2',
    );
  });

  test('empty payload rejected', () {
    expect(() => performTask(Skill.summary, ' \n '), throwsArgumentError);
  });
}
