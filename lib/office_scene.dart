import 'dart:math' as math;
import 'dart:ui' as ui;

// Keep Flutter SDK Material while it supports the target toolchain.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'office_store.dart';
import 'task_engine.dart';

const ink = Color(0xFF0B1422);
const panel = Color(0xFF151F31);
const line = Color(0xFF2A3850);
const pale = Color(0xFFEFF5FF);
const muted = Color(0xFFA9BAD2);
const aqua = Color(0xFF71F1DC);

@immutable
class AgentInfo {
  const AgentInfo(
    this.skill,
    this.name,
    this.role,
    this.detail,
    this.example,
    this.color,
    this.icon,
  );

  final Skill skill;
  final String name;
  final String role;
  final String detail;
  final String example;
  final Color color;
  final IconData icon;
}

const team = [
  AgentInfo(
    Skill.checklist,
    'نور',
    'تنظيم المهام',
    'تحوّل أسطرك إلى قائمة تنفيذ بدون تكرار.',
    'جهّز نسخة العرض\nتأكد من رابط المتجر\nدزّ النسخة للفريق\nتأكد من رابط المتجر',
    aqua,
    Icons.checklist_rounded,
  ),
  AgentInfo(
    Skill.summary,
    'ليان',
    'تلخيص النص',
    'تستخرج أول ثلاث نقاط مختلفة من نصك.',
    'اختبر الفريق نسخة التطبيق على أندرويد. انحلت مشكلة تسجيل الدخول. بقي فحص التنبيهات قبل النشر. النشر بعد موافقة صاحب المشروع.',
    Color(0xFFBFACFF),
    Icons.notes_rounded,
  ),
  AgentInfo(
    Skill.analysis,
    'سيف',
    'تحليل النص',
    'يعد الكلمات والأسطر ويطلع الكلمات المتكررة.',
    'النسخة جاهزة للاختبار. نحتاج الاختبار على جهازين. النسخة التالية تشمل تحسينات صغيرة.',
    Color(0xFFFFC27C),
    Icons.insights_rounded,
  ),
];

AgentInfo agentFor(Skill skill) =>
    team.firstWhere((member) => member.skill == skill);

class OfficeScene extends StatefulWidget {
  const OfficeScene({super.key, required this.jobs, required this.clock});
  final List<OfficeJob?> jobs;
  final DateTime Function() clock;

  @override
  State<OfficeScene> createState() => _OfficeSceneState();
}

class _OfficeSceneState extends State<OfficeScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  )..repeat();

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      image: true,
      label: 'خريطة المقر: مكاتب نور وليان وسيف وغرفة الاستراحة.',
      child: AspectRatio(
        aspectRatio: 360 / 225,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _OfficePainter(
              motion: motion,
              jobs: widget.jobs,
              clock: widget.clock,
              reduce: reduce,
            ),
          ),
        ),
      ),
    );
  }
}

class _OfficePainter extends CustomPainter {
  _OfficePainter({
    required this.motion,
    required this.jobs,
    required this.clock,
    required this.reduce,
  }) : super(repaint: reduce ? null : motion);

  final Animation<double> motion;
  final List<OfficeJob?> jobs;
  final DateTime Function() clock;
  final bool reduce;

  Offset project(double x, double y, [double height = 0]) =>
      Offset(157 + (x - y) * 14.1, 35 + (x + y) * 7.9 - height);

  Path polygon(List<Offset> points) => Path()
    ..moveTo(points.first.dx, points.first.dy)
    ..addPolygon(points, true);

  void fill(Canvas canvas, Path path, Color color) =>
      canvas.drawPath(path, Paint()..color = color);

  Path rectangle(
    double x,
    double y,
    double width,
    double depth, [
    double z = 0,
  ]) => polygon([
    project(x, y, z),
    project(x + width, y, z),
    project(x + width, y + depth, z),
    project(x, y + depth, z),
  ]);

  void block(
    Canvas c,
    double x,
    double y,
    double w,
    double d,
    double z,
    Color top,
    Color left,
    Color right, {
    double lift = 0,
  }) {
    final h = z + lift;
    fill(
      c,
      polygon([
        project(x, y + d, lift),
        project(x + w, y + d, lift),
        project(x + w, y + d, h),
        project(x, y + d, h),
      ]),
      left,
    );
    fill(
      c,
      polygon([
        project(x + w, y, lift),
        project(x + w, y + d, lift),
        project(x + w, y + d, h),
        project(x + w, y, h),
      ]),
      right,
    );
    fill(c, rectangle(x, y, w, d, h), top);
  }

  void wall(Canvas c, double x, double y, double a, double b, Color color) {
    final face = polygon([
      project(x, y),
      project(a, b),
      project(a, b, 17),
      project(x, y, 17),
    ]);
    fill(c, face, color.withValues(alpha: .27));
    c.drawLine(
      project(x, y, 17),
      project(a, b, 17),
      Paint()
        ..color = color.withValues(alpha: .6)
        ..strokeWidth = 1,
    );
  }

  void room(
    Canvas c,
    double x,
    double y,
    double width,
    double depth,
    Color tint,
    String label,
  ) {
    final p = rectangle(x, y, width, depth);
    fill(c, p, Color.lerp(const Color(0xFF192B43), tint, .13)!);
    c.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..color = tint.withValues(alpha: .4),
    );
    for (var a = x + 1; a < x + width; a++) {
      c.drawLine(
        project(a, y),
        project(a, y + depth),
        Paint()
          ..color = tint.withValues(alpha: .09)
          ..strokeWidth = .5,
      );
    }
    for (var b = y + 1; b < y + depth; b++) {
      c.drawLine(
        project(x, b),
        project(x + width, b),
        Paint()
          ..color = tint.withValues(alpha: .09)
          ..strokeWidth = .5,
      );
    }
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: tint.withValues(alpha: .9),
          fontSize: 8.3,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    final at = project(x + width * .58, y + depth * .78);
    painter.paint(c, at - Offset(painter.width / 2, painter.height / 2));
    painter.dispose();
  }

  void desk(Canvas c, double x, double y, Color glow, bool active) {
    final shadow = rectangle(x - .16, y - .06, 2.1, 1.0);
    fill(c, shadow, const Color(0x4305101E));
    for (final (double a, double b) in <(double, double)>[
      (x + .1, y + .1),
      (x + 1.6, y + .1),
      (x + .1, y + .65),
      (x + 1.6, y + .65),
    ]) {
      block(
        c,
        a,
        b,
        .14,
        .12,
        8.5,
        const Color(0xFF7E98AB),
        const Color(0xFF3C546A),
        const Color(0xFF314458),
      );
    }
    block(
      c,
      x,
      y,
      1.85,
      .9,
      2.8,
      const Color(0xFF7795AD),
      const Color(0xFF47657F),
      const Color(0xFF324C65),
      lift: 7.8,
    );
    block(
      c,
      x + .62,
      y + .22,
      .52,
      .2,
      1.2,
      const Color(0xFF253B55),
      const Color(0xFF13283C),
      const Color(0xFF182B40),
      lift: 10.6,
    );
    block(
      c,
      x + .33,
      y + .2,
      1.05,
      .15,
      6.4,
      const Color(0xFF384D63),
      glow.withValues(alpha: active ? .92 : .54),
      const Color(0xFF263D53),
      lift: 12,
    );
    c.drawLine(
      project(x + .48, y + .351, 16),
      project(x + 1.16, y + .351, 16),
      Paint()
        ..color = Colors.white.withValues(alpha: active ? .8 : .35)
        ..strokeWidth = .7,
    );
    fill(
      c,
      rectangle(x + .51, y + .55, .78, .21, 10.7),
      const Color(0xFF253B52),
    );
    block(
      c,
      x + 1.04,
      y + 1.12,
      .53,
      .47,
      6.0,
      const Color(0xFF60778E),
      const Color(0xFF32445C),
      const Color(0xFF2A3C52),
    );
  }

  void plant(Canvas c, double x, double y) {
    block(
      c,
      x,
      y,
      .43,
      .43,
      4,
      const Color(0xFF8C91AE),
      const Color(0xFF4E5971),
      const Color(0xFF38455E),
    );
    final at = project(x + .22, y + .2, 5);
    c.drawLine(
      at,
      at - const Offset(0, 8),
      Paint()
        ..color = const Color(0xFF54CBA8)
        ..strokeWidth = 1.3,
    );
    for (final (Offset shift, Color shade) in const [
      (Offset(-2.7, -5), Color(0xFF63D9AD)),
      (Offset(2.9, -6.6), Color(0xFF39A88B)),
      (Offset(.5, -9.5), Color(0xFF86EDBD)),
    ]) {
      c.drawOval(
        Rect.fromCenter(center: at + shift, width: 5, height: 4),
        Paint()..color = shade,
      );
    }
  }

  Offset walk(List<Offset> route, double value) {
    final point = (value % 1) * (route.length - 1);
    final start = point.floor().clamp(0, route.length - 2);
    return Offset.lerp(route[start], route[start + 1], point - start)!;
  }

  void worker(
    Canvas c,
    Offset cell,
    Color color,
    double phase,
    bool active,
    String badge,
  ) {
    final at = project(cell.dx, cell.dy);
    final stride = reduce ? 0.0 : math.sin(phase * math.pi * 2);
    final height = stride.abs() * 1.2;
    c.drawOval(
      Rect.fromCenter(center: at, width: 13, height: 5),
      Paint()..color = const Color(0x8C08111F),
    );
    if (active) {
      c.drawOval(
        Rect.fromCenter(center: at, width: 17, height: 7),
        Paint()
          ..color = color.withValues(alpha: .65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    final shadow = Paint()
      ..color = const Color(0xFF17243A)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.1;
    for (final sign in [-1.0, 1.0]) {
      c.drawLine(
        at + Offset(sign * 1.3, -4),
        at + Offset(sign * (1.7 + stride.abs() * .6), sign * stride - .2),
        shadow,
      );
    }
    final center = at - Offset(0, 8 + height);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: 9, height: 8),
        const Radius.circular(3.5),
      ),
      Paint()..color = color,
    );
    c.drawCircle(
      center - const Offset(0, 6),
      5,
      Paint()..color = const Color(0xFF171F32),
    );
    c.drawCircle(
      center - const Offset(0, 5),
      4,
      Paint()..color = const Color(0xFFF1C6AA),
    );
    c.drawCircle(
      center + const Offset(2, -1),
      .75,
      Paint()..color = Colors.white,
    );
    final badgePainter = TextPainter(
      text: TextSpan(
        text: badge,
        style: TextStyle(
          color: color,
          fontSize: 7.8,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    final labelAt = at - Offset(badgePainter.width / 2, 31 + height);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          labelAt.dx - 4,
          labelAt.dy - 1,
          badgePainter.width + 8,
          badgePainter.height + 2,
        ),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xEA0B1525),
    );
    badgePainter.paint(c, labelAt);
    badgePainter.dispose();
  }

  @override
  void paint(Canvas c, Size size) {
    final scale = math.min(size.width / 360, size.height / 225);
    c.save();
    c.translate(
      (size.width - 360 * scale) / 2,
      (size.height - 225 * scale) / 2,
    );
    c.scale(scale);
    final glow = Paint()
      ..shader = ui.Gradient.radial(const Offset(175, 113), 155, [
        const Color(0xFF1E3B56),
        const Color(0x001E3B56),
      ]);
    c.drawOval(const Rect.fromLTWH(9, 0, 342, 217), glow);
    for (var i = 0; i < 48; i++) {
      final x = ((i * 79 + 11) % 343 + 8).toDouble();
      final y = ((i * 39 + 2) % 204 + 7).toDouble();
      c.drawCircle(
        Offset(x, y),
        i % 8 == 0 ? .85 : .43,
        Paint()
          ..color = const Color(
            0xFF9ED0DA,
          ).withValues(alpha: i % 8 == 0 ? .28 : .13),
      );
    }
    final base = polygon([
      project(-.42, -.42, -12),
      project(12.42, -.42, -12),
      project(12.42, 9.42, -12),
      project(-.42, 9.42, -12),
    ]);
    c.drawShadow(base, const Color(0xFF020710), 11, false);
    block(
      c,
      -.35,
      -.35,
      12.7,
      9.7,
      11,
      const Color(0xFF233650),
      const Color(0xFF15253A),
      const Color(0xFF102036),
      lift: -11,
    );
    for (var x = 0; x <= 12; x++) {
      c.drawLine(
        project(x.toDouble(), 0),
        project(x.toDouble(), 9),
        Paint()
          ..color = const Color(0xFF31465D)
          ..strokeWidth = .55,
      );
    }
    for (var y = 0; y <= 9; y++) {
      c.drawLine(
        project(0, y.toDouble()),
        project(12, y.toDouble()),
        Paint()
          ..color = const Color(0xFF31465D)
          ..strokeWidth = .55,
      );
    }
    room(c, .15, .15, 4.95, 3.65, team[0].color, 'تنظيم');
    room(c, 6.25, .15, 5.6, 3.65, team[1].color, 'تحرير');
    room(c, .15, 5.1, 4.95, 3.72, team[2].color, 'تحليل');
    room(c, 6.25, 5.1, 5.6, 3.72, const Color(0xFF8CB2DB), 'استراحة');
    wall(c, .15, .15, 5.1, .15, team[0].color);
    wall(c, .15, .15, .15, 3.8, team[0].color);
    wall(c, 6.25, .15, 11.85, .15, team[1].color);
    wall(c, .15, 5.1, .15, 8.82, team[2].color);
    for (var n = 0; n < 11; n++) {
      final x = .8 + n;
      c.drawLine(
        project(x, 4.52),
        project(x + .24, 4.52),
        Paint()
          ..color = aqua.withValues(alpha: .36)
          ..strokeWidth = 1.15
          ..strokeCap = StrokeCap.round,
      );
    }
    plant(c, .35, .37);
    plant(c, 10.9, .55);
    plant(c, .4, 7.45);
    plant(c, 11, 5.35);
    desk(c, 1.25, .69, team[0].color, jobs[0] != null);
    desk(c, 7.55, .8, team[1].color, jobs[1] != null);
    desk(c, 1.25, 5.65, team[2].color, jobs[2] != null);
    block(
      c,
      7.3,
      5.35,
      2,
      .7,
      6.4,
      const Color(0xFF6F79A6),
      const Color(0xFF454F78),
      const Color(0xFF333E64),
    );
    block(
      c,
      7.3,
      5.35,
      2,
      .25,
      4.1,
      const Color(0xFF8994BD),
      const Color(0xFF58648D),
      const Color(0xFF4A567F),
      lift: 6.4,
    );
    block(
      c,
      8.13,
      6.43,
      1.13,
      .66,
      4,
      const Color(0xFF90A4BF),
      const Color(0xFF495C74),
      const Color(0xFF41536D),
    );
    const idles = [
      [
        Offset(2.8, 2.25),
        Offset(3.24, 4.44),
        Offset(5.38, 4.45),
        Offset(2.8, 2.25),
      ],
      [
        Offset(9, 2.18),
        Offset(9.51, 4.34),
        Offset(7.07, 4.44),
        Offset(9, 2.18),
      ],
      [
        Offset(3.09, 7.07),
        Offset(4.55, 7.31),
        Offset(5.49, 5.45),
        Offset(3.09, 7.07),
      ],
    ];
    const desks = [Offset(2.33, 1.91), Offset(8.63, 1.98), Offset(2.35, 6.8)];
    final visible = <(Offset, int, bool)>[];
    for (var i = 0; i < team.length; i++) {
      final job = jobs[i];
      final cell = job == null
          ? walk(idles[i], reduce ? 0 : motion.value + i * .27)
          : Offset.lerp(
              idles[i].first,
              desks[i],
              reduce
                  ? 1
                  : Curves.easeInOut.transform(
                      (job.progress(clock()) * 2.2).clamp(0, 1),
                    ),
            )!;
      visible.add((cell, i, job != null));
    }
    visible.sort((a, b) => (a.$1.dx + a.$1.dy).compareTo(b.$1.dx + b.$1.dy));
    for (final (cell, index, active) in visible) {
      worker(
        c,
        cell,
        team[index].color,
        motion.value * 16 + index,
        active,
        team[index].name,
      );
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _OfficePainter oldDelegate) =>
      oldDelegate.jobs.toString() != jobs.toString() ||
      oldDelegate.reduce != reduce;
}
