// Cloud account wrappers use startup and auth subscriptions.
import 'dart:async';

// Keep Flutter SDK Material while it supports the target toolchain.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'cloud_sync.dart';
import 'office_scene.dart';
import 'office_store.dart';
import 'supabase_tasks.dart';
import 'task_engine.dart';

const _storageKey = 'office.jobs.v1';
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const _playLocalOnly = bool.fromEnvironment('PLAY_LOCAL_ONLY');
const _localPolicy = 'https://thanoon12k.github.io/app-privacy-policies/agents-local/';
const _syncPolicy = 'https://thanoon12k.github.io/app-privacy-policies/agents-sync/';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = SharedPreferencesAsync();
  String? raw;
  var loadFailed = false;
  try {
    raw = await preferences.getString(_storageKey);
  } on Object {
    loadFailed = true;
  }
  final store = OfficeStore(
    initial: OfficeStore.decode(raw),
    save: (value) => preferences.setString(_storageKey, value),
  )..saveFailed = loadFailed;
  SupabaseClient? client;
  final address = Uri.tryParse(_supabaseUrl);
  final configured = !_playLocalOnly && (_supabaseUrl.isNotEmpty || _supabaseKey.isNotEmpty);
  if (!_playLocalOnly && address?.scheme == 'https' &&
      address!.host.isNotEmpty &&
      address.userInfo.isEmpty &&
      !address.hasQuery &&
      !address.hasFragment &&
      _supabaseKey.startsWith('sb_publishable_')) {
    try {
      final supabase = await Supabase.initialize(
        url: _supabaseUrl,
        publishableKey: _supabaseKey,
      );
      client = supabase.client;
    } on Object {
      // Invalid/unavailable cloud configuration must not break the local demo.
    }
  }
  runApp(
    OfficeApp(
      store: store,
      client: client,
      invalidCloudSetup: configured && client == null,
    ),
  );
}

class OfficeApp extends StatelessWidget {
  const OfficeApp({
    super.key,
    required this.store,
    this.client,
    this.invalidCloudSetup = false,
  });
  final OfficeStore store;
  final SupabaseClient? client;
  final bool invalidCloudSetup;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'مقر الوكلاء',
    locale: const Locale('ar', 'IQ'),
    supportedLocales: const [Locale('ar', 'IQ')],
    // ignore: deprecated_member_use
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: aqua,
        brightness: Brightness.dark,
        surface: panel,
        onSurface: pale,
        primary: aqua,
        onPrimary: const Color(0xFF0D3633),
      ),
      scaffoldBackgroundColor: ink,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: aqua,
        selectionHandleColor: aqua,
        selectionColor: aqua.withValues(alpha: .28),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF121D2E),
        indicatorColor: aqua.withValues(alpha: .18),
        labelTextStyle: const WidgetStatePropertyAll(
          TextStyle(color: pale, fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF182539),
        hintStyle: const TextStyle(color: muted),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: line),
        ),
      ),
    ),
    home: client == null || _playLocalOnly
        ? _Home(store: store, invalidCloudSetup: invalidCloudSetup, localPolicy: _playLocalOnly)
        : _AccountHome(local: store, client: client!),
  );
}

class _Home extends StatefulWidget {
  const _Home({
    required this.store,
    this.sync,
    this.account,
    this.invalidCloudSetup = false,
    this.localPolicy = false,
  });
  final OfficeStore store;
  final CloudSync? sync;
  final Widget? account;
  final bool invalidCloudSetup;
  final bool localPolicy;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  int tab = 0;

  OfficeStore get store => widget.store;
  CloudSync? get sync => widget.sync;

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _privacy() async {
    final local = widget.localPolicy;
    final link = Uri.parse(local ? _localPolicy : _syncPolicy);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('سياسة الخصوصية'),
        content: Text(local
          ? 'تُعالج المهام والنصوص والنتائج محلياً. لا حساب مستخدم، ولا مزامنة أو إرسال بيانات.'
          : 'تُعالج النصوص محلياً. عند تسجيل الدخول تُزامن مهام الحساب ونصوصها ونتائجها إلى Supabase.'),
        actions: [
          TextButton(
            onPressed: () async { await launchUrl(link, mode: LaunchMode.externalApplication); },
            child: const Text('قراءة السياسة كاملة'),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  Future<void> _clearLocalTasks() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف كل المهام المحلية؟'),
        content: const Text('يحذف هذا الإجراء النصوص والنتائج المحفوظة على هذا الجهاز نهائياً.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await store.clearLocal();
    if (mounted) _notice(store.saveFailed ? 'تعذر الحذف من التخزين؛ حاول مرة أخرى.' : 'حُذفت المهام المحلية.');
  }

  Future<void> _assign([Skill? skill]) async {
    if (sync != null && !sync!.ready) {
      _notice('انتظر جلب مهام الحساب أو اضغط «حدّث الآن».');
      return;
    }
    if (store.jobs.length >= OfficeStore.maxJobs) {
      _notice('وصلت حد المهام. احذف مهمة قديمة قبل الإضافة.');
      return;
    }
    final draft = await showModalBottomSheet<_Draft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _CreateSheet(initial: skill),
    );
    if (draft == null || !mounted) return;
    if (store.add(draft.title, draft.input, draft.skill) == null) {
      _notice('ما نكدر نضيف المهمة. راجع النص أو احذف مهمة قديمة.');
      return;
    }
    _notice(
      'استلم ${agentFor(draft.skill).name} المهمة. تگدر تتابعها بالمقر أو بسجل المهام.',
    );
  }

  Future<void> _view(String id) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => AnimatedBuilder(
        animation: store,
        builder: (_, _) {
          final job = store.jobs.where((item) => item.id == id).firstOrNull;
          if (job == null) return const SizedBox.shrink();
          final member = agentFor(job.skill);
          final result = job.result;
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * .77,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          job.title,
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusPill(job.status),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${member.name} · ${member.role}',
                    style: TextStyle(color: member.color),
                  ),
                  const SizedBox(height: 18),
                  if (result == null) ...[
                    Text(
                      job.status == JobStatus.queued
                          ? store.ownsProcessing(job)
                                ? 'المهمة بالدور عند الوكيل.'
                                : 'المهمة بالدور بالجهاز اللي أنشأها.'
                          : store.ownsProcessing(job)
                          ? 'المهمة قيد التنفيذ على هذا الجهاز.'
                          : 'المهمة قيد التنفيذ بالجهاز اللي أنشأها.',
                      style: const TextStyle(color: muted),
                    ),
                    if (job.status == JobStatus.running) ...[
                      const SizedBox(height: 8),
                      _Progress(job.progress(store.clock()), member.color),
                    ],
                  ] else ...[
                    const Text(
                      'النتيجة',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    _Surface(
                      padding: const EdgeInsets.all(14),
                      child: SelectableText(
                        result,
                        key: const Key('task-output'),
                        style: const TextStyle(height: 1.7),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: result));
                        _notice('نسخت النتيجة.');
                      },
                      icon: const Icon(Icons.copy_all_rounded),
                      label: const Text('نسخ النتيجة'),
                    ),
                  ],
                  if (sync != null &&
                      result == null &&
                      !store.ownsProcessing(job))
                    TextButton.icon(
                      onPressed: () async {
                        final resumed = await sync!.resume(id);
                        _notice(
                          resumed
                              ? 'استلم هذا الجهاز تنفيذ المهمة.'
                              : 'التنفيذ لسه نشط، أو الاتصال غير متاح. جرّب بعد دقيقة.',
                        );
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('استلم مهمة متوقفة'),
                    ),
                  const SizedBox(height: 18),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 12),
                    title: const Text(
                      'النص الأصلي',
                      style: TextStyle(fontSize: 14),
                    ),
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: SelectableText(
                          job.input,
                          style: const TextStyle(color: muted),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TextButton.icon(
                    onPressed: () async {
                      final delete = await showDialog<bool>(
                        context: sheetContext,
                        useRootNavigator: false,
                        builder: (context) => AlertDialog(
                          title: const Text('نحذف المهمة؟'),
                          content: Text(
                            sync == null
                                ? 'راح تنحذف المهمة ونصّها ونتيجتها من هذا الجهاز.'
                                : 'راح تنحذف المهمة ونصّها ونتيجتها من الحساب على أجهزتك بعد المزامنة.',
                          ),

                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('رجوع'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('حذف'),
                            ),
                          ],
                        ),
                      );
                      if (delete == true && sheetContext.mounted) {
                        Navigator.pop(sheetContext);
                        store.remove(id);
                        _notice(
                          sync == null
                              ? 'انحذفت المهمة.'
                              : 'إرسال طلب الحذف للحساب.',
                        );
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('حذف المهمة'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFFFACAE),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final jobs = store.jobs;
      final assigned = [for (final member in team) store.current(member.skill)];
      return Scaffold(
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (value) => setState(() => tab = value),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.apartment_rounded),
              label: 'المقر',
            ),
            NavigationDestination(
              icon: Icon(Icons.layers_outlined),
              label: 'المهام',
            ),
            NavigationDestination(
              icon: Icon(Icons.people_outline_rounded),
              label: 'الفريق',
            ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: SizedBox.expand(
                child: ListView(
                  key: PageStorageKey<int>(tab),
                  padding: const EdgeInsets.fromLTRB(17, 11, 17, 22),
                  children: [
                    _header(),
                    if (widget.account != null) widget.account!,
                    if (widget.account == null)
                      _ModeHint(
                        widget.invalidCloudSetup
                            ? 'إعداد المزامنة غير مكتمل. المعاينة تشتغل محلياً.'
                            : 'المزامنة غير مفعّلة بهاي النسخة. المهام تبقى على هذا الجهاز.',
                      ),
                    if (widget.localPolicy || widget.account != null)
                      Wrap(children: [
                        TextButton.icon(onPressed: _privacy,
                          icon: const Icon(Icons.privacy_tip_outlined), label: const Text('سياسة الخصوصية')),
                        if (widget.sync == null)
                          TextButton.icon(onPressed: _clearLocalTasks,
                            icon: const Icon(Icons.delete_sweep_outlined), label: const Text('حذف المهام المحلية')),
                      ]),
                    if (store.saveFailed)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 9),
                        child: Text(
                          'الحفظ المحلي ما اشتغل. انسخ النتائج المهمة قبل غلق التطبيق.',
                          style: TextStyle(color: Color(0xFFFFC27C)),
                        ),
                      ),
                    switch (tab) {
                      0 => _office(jobs, assigned),
                      1 => _taskList(jobs),
                      _ => _team(assigned),
                    },
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _header() => Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: Row(
      children: [
        const _BadgeIcon(Icons.hub_rounded, aqua, size: 42),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'مقر الوكلاء',
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                ),
              ),
              Text(
                [
                  'مكتبك الرقمي',
                  'تابع الشغل والنتائج',
                  'اختار الوكيل حسب الشغلة',
                ][tab],
                style: const TextStyle(color: muted, fontSize: 13, height: 1.6),
              ),
            ],
          ),
        ),
        _Pill(
          label: sync == null ? 'محلي' : 'حساب',
          color: aqua,
          icon: sync == null
              ? Icons.offline_bolt_outlined
              : Icons.cloud_outlined,
        ),
      ],
    ),
  );

  Widget _office(List<OfficeJob> jobs, List<OfficeJob?> assigned) {
    final working = assigned.nonNulls.length;
    final queued = jobs.where((job) => job.status == JobStatus.queued).length;
    final done = jobs.where((job) => job.status == JobStatus.done).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Surface(
          padding: EdgeInsets.zero,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF22384F),
                  Color(0xFF101A2B),
                  Color(0xFF132033),
                ],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(13, 13, 13, 0),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'الطابق ٠١',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: pale,
                          ),
                        ),
                      ),
                      _Pill(
                        label: working == 0 ? 'المقر مفتوح' : '$working يشتغل',
                        color: aqua,
                        icon: Icons.circle,
                        iconSize: 7,
                      ),
                    ],
                  ),
                ),
                OfficeScene(jobs: assigned, clock: store.clock),
                const Padding(
                  padding: EdgeInsets.fromLTRB(14, 0, 14, 13),
                  child: Text(
                    'غرف الفريق · حركة توضيحية مرتبطة بحالة الشغل',
                    style: TextStyle(color: muted, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _Metric(label: 'قيد الشغل', value: working, color: aqua),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: _Metric(
                label: 'بالدور',
                value: queued,
                color: const Color(0xFFFFC27C),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: _Metric(
                label: 'مكتملة',
                value: done,
                color: const Color(0xFFBFACFF),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _assignButton(),
        const SizedBox(height: 17),
        _section('الفريق بالمقر', 'اختار وكيل حتى تسندله شغلة'),
        const SizedBox(height: 8),
        for (var i = 0; i < team.length; i++) ...[
          _agentRow(team[i], assigned[i]),
          const SizedBox(height: 7),
        ],
        if (jobs.isNotEmpty) ...[
          const SizedBox(height: 10),
          _section('آخر مهمة', 'دوس عليها حتى تشوف النتيجة أو حالة الشغل'),
          const SizedBox(height: 8),
          _jobCard(jobs.first),
        ],
      ],
    );
  }

  Widget _taskList(List<OfficeJob> jobs) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _assignButton(),
      const SizedBox(height: 15),
      _section(
        'سجل المهام',
        sync == null
            ? 'النص والنتيجة يبقون على هذا الجهاز.'
            : 'المهام الجديدة ونصوصها ونتائجها تتزامن على نفس الحساب.',
      ),
      const SizedBox(height: 8),
      if (jobs.isEmpty)
        const _Surface(
          padding: EdgeInsets.symmetric(vertical: 27, horizontal: 12),
          child: Column(
            children: [
              Icon(Icons.inbox_outlined, color: aqua, size: 37),
              SizedBox(height: 9),
              Text(
                'بعد ماكو مهام.',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              SizedBox(height: 4),
              Text(
                'اضغط «مهمة جديدة» وجرّب نص جاهز.',
                style: TextStyle(color: muted),
              ),
            ],
          ),
        ),
      for (final job in jobs) ...[_jobCard(job), const SizedBox(height: 7)],
    ],
  );

  Widget _team(List<OfficeJob?> assigned) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _section(
        'ثلاثة وكلاء، كل واحد لشغلة',
        'يعالجون النص بقواعد واضحة داخل التطبيق.',
      ),
      const SizedBox(height: 10),
      for (var i = 0; i < team.length; i++) ...[
        _agentRow(team[i], assigned[i], large: true),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 10),
      const _Surface(
        padding: EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, color: aqua),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'المهام تنعالج بقواعد محلية. ماكو إرسال لنموذج ذكاء خارجي ولا وصول للواتساب أو الإيميل.',
                style: TextStyle(color: muted, height: 1.6),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _assignButton() => FilledButton.icon(
    key: const Key('new-task'),
    onPressed: _assign,
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(50),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    ),
    icon: const Icon(Icons.add_rounded),
    label: const Text(
      'مهمة جديدة',
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
    ),
  );

  Widget _jobCard(OfficeJob job) {
    final member = agentFor(job.skill);
    return _Surface(
      padding: EdgeInsets.zero,
      child: InkWell(
        key: ValueKey('job-${job.id}'),
        onTap: () => _view(job.id),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _BadgeIcon(member.icon, member.color, size: 38),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          job.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${member.name} · ${member.role}',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  _StatusPill(job.status),
                ],
              ),
              if (job.status == JobStatus.running) ...[
                const SizedBox(height: 9),
                _Progress(job.progress(store.clock()), member.color),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _agentRow(
    AgentInfo member,
    OfficeJob? current, {
    bool large = false,
  }) => _Surface(
    padding: EdgeInsets.zero,
    child: InkWell(
      onTap: () => _assign(member.skill),
      child: Padding(
        padding: EdgeInsets.all(large ? 14 : 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _BadgeIcon(member.icon, member.color, size: large ? 47 : 36),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.name,
                        style: TextStyle(
                          fontSize: large ? 17 : 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        current?.title ?? member.role,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 5),
                _Pill(
                  label: current == null ? 'جاهز' : 'يشتغل',
                  color: current == null ? muted : member.color,
                  icon: Icons.circle,
                  iconSize: 6,
                ),
              ],
            ),
            if (large) ...[
              const SizedBox(height: 8),
              Text(member.detail, style: const TextStyle(color: muted)),
            ],
            if (current != null) ...[
              const SizedBox(height: 8),
              _Progress(current.progress(store.clock()), member.color),
            ],
          ],
        ),
      ),
    ),
  );
}

class _Draft {
  const _Draft(this.title, this.input, this.skill);
  final String title;
  final String input;
  final Skill skill;
}

class _CreateSheet extends StatefulWidget {
  const _CreateSheet({this.initial});
  final Skill? initial;

  @override
  State<_CreateSheet> createState() => _CreateSheetState();
}

class _CreateSheetState extends State<_CreateSheet> {
  late Skill selected = widget.initial ?? Skill.checklist;
  final title = TextEditingController();
  final input = TextEditingController();
  final form = GlobalKey<FormState>();

  @override
  void dispose() {
    title.dispose();
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final member = agentFor(selected);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .89,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          19 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'مهمة جديدة',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              const Text(
                'اسند نصّك لوكيل. المعالجة تصير داخل التطبيق.',
                style: TextStyle(color: muted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 5,
                children: [
                  for (final person in team)
                    ChoiceChip(
                      key: ValueKey('choose-${person.skill.name}'),
                      label: Text(person.name),
                      avatar: Icon(person.icon, size: 16, color: person.color),
                      selected: selected == person.skill,
                      selectedColor: person.color.withValues(alpha: .18),
                      onSelected: (_) =>
                          setState(() => selected = person.skill),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(member.detail, style: TextStyle(color: member.color)),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('task-title'),
                controller: title,
                maxLength: 70,
                decoration: const InputDecoration(
                  labelText: 'عنوان اختياري',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const Key('task-text'),
                controller: input,
                minLines: 4,
                maxLines: 8,
                maxLength: taskInputLimit,
                decoration: const InputDecoration(
                  labelText: 'النص المطلوب',
                  alignLabelWithHint: true,
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'اكتب أو الصق النص حتى تبدي.'
                    : null,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('example-task'),
                  onPressed: () {
                    if (title.text.trim().isEmpty) {
                      title.text = 'تجربة ${member.role}';
                    }
                    input.text = member.example;
                  },
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('حط نص تجريبي'),
                ),
              ),
              FilledButton.icon(
                key: const Key('submit-task'),
                onPressed: () {
                  if (form.currentState!.validate()) {
                    Navigator.pop(
                      context,
                      _Draft(title.text, input.text, selected),
                    );
                  }
                },
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text(
                  'ابدأ المهمة',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _section(String heading, String subheading) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      heading,
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
    ),
    const SizedBox(height: 4),
    Text(subheading, style: const TextStyle(color: muted, fontSize: 13)),
  ],
);

class _Surface extends StatelessWidget {
  const _Surface({required this.padding, required this.child});
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: panel,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(15),
      side: const BorderSide(color: line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.color,
    this.icon,
    this.iconSize = 13,
  });
  final String label;
  final Color color;
  final IconData? icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: color.withValues(alpha: .24)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: iconSize, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  );
}

class _BadgeIcon extends StatelessWidget {
  const _BadgeIcon(this.icon, this.color, {required this.size});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.center,
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .13),
      border: Border.all(color: color.withValues(alpha: .23)),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, color: color, size: size * .55),
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);
  final JobStatus status;

  @override
  Widget build(BuildContext context) => switch (status) {
    JobStatus.queued => const _Pill(label: 'بالدور', color: Color(0xFFFFC27C)),
    JobStatus.running => const _Pill(label: 'قيد الشغل', color: aqua),
    JobStatus.done => const _Pill(label: 'مكتملة', color: Color(0xFFBFACFF)),
  };
}

class _Progress extends StatelessWidget {
  const _Progress(this.value, this.color);
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(9),
    child: LinearProgressIndicator(
      value: value,
      minHeight: 5,
      color: color,
      backgroundColor: const Color(0xFF233551),
    ),
  );
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => _Surface(
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 7),
    child: Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: muted),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

// The Navigator is account-scoped. A sign-out/account switch disposes all
// sheets and dialogs displaying the old account, not just its home screen.
class _AccountHome extends StatefulWidget {
  const _AccountHome({required this.local, required this.client});
  final OfficeStore local;
  final SupabaseClient client;

  @override
  State<_AccountHome> createState() => _AccountHomeState();
}

class _AccountHomeState extends State<_AccountHome>
    with WidgetsBindingObserver {
  late final StreamSubscription<AuthState> _auth;
  CloudSync? _sync;
  User? _user;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _switchUser(widget.client.auth.currentUser, redraw: false);
    _auth = widget.client.auth.onAuthStateChange.listen(
      (_) => _switchUser(widget.client.auth.currentUser),
      onError: (Object _) {
        if (mounted) _switchUser(widget.client.auth.currentUser);
      },
    );
  }

  void _switchUser(User? user, {bool redraw = true}) {
    if (!mounted || _user?.id == user?.id) return;
    final oldSync = _sync;
    _user = user;
    _sync = user == null
        ? null
        : CloudSync(transport: SupabaseTasks(widget.client, user.id));
    if (redraw) {
      setState(() {});
      // Dispose after the widgets from the previous Navigator are removed.
      WidgetsBinding.instance.addPostFrameCallback((_) => oldSync?.dispose());
    } else {
      oldSync?.dispose();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_sync?.refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_auth.cancel());
    _sync?.dispose();
    super.dispose();
  }

  Future<void> _deleteAccount(String userId) async {
    final auth = widget.client.auth;
    if (auth.currentUser?.id != userId) throw StateError('Account changed');
    final result = await widget.client.functions.invoke(
      'delete-agent-office-account',
      body: {'confirm': true},
    );
    if (result.status != 200 ||
        result.data is! Map ||
        (result.data as Map)['deleted'] != true) {
      throw StateError('Account deletion was not confirmed');
    }
    // Only sign out this device if it still belongs to the deleted account.
    // The server-side account deletion cascades through this account's data.
    if (auth.currentUser?.id == userId) {
      await auth.signOut(scope: SignOutScope.local);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    final sync = _sync;
    return Navigator(
      key: ValueKey(user?.id ?? 'local-demo'),
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (routeContext) => _Home(
          store: sync?.store ?? widget.local,
          sync: sync,
          account: sync == null
              ? _Surface(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'المعاينة محلية. سجّل الدخول حتى تزامن المهام الجديدة بين الموقع والتطبيق.',
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.login_rounded),
                        label: const Text('دخول أو إنشاء حساب'),
                        onPressed: () => showModalBottomSheet<void>(
                          context: routeContext,
                          isScrollControlled: true,
                          useSafeArea: true,
                          showDragHandle: true,
                          builder: (_) => _SignIn(client: widget.client),
                        ),
                      ),
                    ],
                  ),
                )
              : _SyncPanel(
                  sync: sync,
                  email: user?.email ?? 'حسابك',
                  signOut: () =>
                      widget.client.auth.signOut(scope: SignOutScope.local),
                  deleteAccount: () => _deleteAccount(user!.id),
                ),
        ),
      ),
    );
  }
}

class _ModeHint extends StatelessWidget {
  const _ModeHint(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Text(message, style: const TextStyle(color: muted, height: 1.5)),
  );
}

class _SyncPanel extends StatefulWidget {
  const _SyncPanel({
    required this.sync,
    required this.email,
    required this.signOut,
    required this.deleteAccount,
  });
  final CloudSync sync;
  final String email;
  final Future<void> Function() signOut;
  final Future<void> Function() deleteAccount;

  @override
  State<_SyncPanel> createState() => _SyncPanelState();
}

class _SyncPanelState extends State<_SyncPanel> {
  bool signingOut = false;
  bool logoutFailed = false;
  bool deleting = false;
  bool deleteFailed = false;

  Future<void> _delete() async {
    if (signingOut || deleting) return;
    final confirm = await showDialog<bool>(context: context, useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('حذف الحساب نهائياً؟'),
        content: const Text('يحذف حسابك السحابي وجميع مهامه ونصوصه ونتائجه. المهام المحلية المستقلة لا تتأثر.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف الحساب')),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() {deleting = true; deleteFailed = false;});
    try { await widget.deleteAccount(); } on Object {
      if (mounted) setState(() => deleteFailed = true);
    } finally { if (mounted) setState(() => deleting = false); }
  }

  Future<void> _logout() async {
    if (signingOut) return;
    if (widget.sync.hasPending || widget.sync.busy) {
      final allowed = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (context) => AlertDialog(
          title: const Text('تسجيل الخروج؟'),
          content: const Text(
            'إذا أكو تغييرات ما وصلت للسحابة، ممكن تنفقد. انتظر اكتمال المزامنة أو سجّل الخروج.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('انتظر'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('خروج'),
            ),
          ],
        ),
      );
      if (allowed != true || !mounted) return;
    }
    setState(() {
      signingOut = true;
      logoutFailed = false;
    });
    try {
      await widget.signOut();
    } on Object {
      if (mounted) setState(() => logoutFailed = true);
    } finally {
      if (mounted) setState(() => signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.sync,
    builder: (context, _) {
      final sync = widget.sync;
      final message = deleteFailed ? 'ما قدرنا نؤكد الحذف. حاول مرة ثانية أو تواصل مع الدعم.' : logoutFailed
          ? 'ما صار تسجيل الخروج. جرّب مرة ثانية.'
          : sync.failed
          ? (sync.hasPending
                ? 'المزامنة تعذّرت. عندك تغييرات ما وصلت؛ لا تغلق التطبيق قبل إعادة المحاولة.'
                : 'ما قدرنا نجلب بيانات الحساب. تأكد من الإنترنت أو إعداد السيرفر.')
          : !sync.ready
          ? 'جاري جلب مهام حسابك…'
          : sync.hasPending
          ? 'جاري رفع التغييرات…'
          : 'متزامن مع الحساب. المهام القديمة المحلية ما تنرفع.';
      return Padding(
        padding: const EdgeInsets.only(bottom: 11),
        child: _Surface(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.email,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 5),
              Text(
                message,
                style: TextStyle(
                  color: sync.failed || logoutFailed
                      ? const Color(0xFFFFC27C)
                      : muted,
                  height: 1.4,
                ),
              ),
              Wrap(
                spacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: sync.busy || signingOut || deleting ? null : sync.refresh,
                    icon: const Icon(Icons.sync_rounded),
                    label: const Text('حدّث الآن'),
                  ),
                  TextButton.icon(
                    onPressed: signingOut || deleting ? null : _logout,
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('تسجيل خروج'),
                  ),
                  TextButton.icon(onPressed: signingOut || deleting ? null : _delete,
                    icon: const Icon(Icons.delete_forever_outlined), label: const Text('حذف الحساب والبيانات')),

                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _SignIn extends StatefulWidget {
  const _SignIn({required this.client});
  final SupabaseClient client;

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String? notice;

  @override
  void dispose() {
    password.clear();
    password.dispose();
    email.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool create}) async {
    final address = email.text.trim();
    final pass = password.text;
    if (!address.contains('@') || pass.isEmpty || (create && pass.length < 8)) {
      setState(
        () => notice =
            'اكتب بريد وكلمة مرور صحيحة. للحساب الجديد اختر ٨ أحرف على الأقل.',
      );
      return;
    }
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      final result = create
          ? await widget.client.auth.signUp(email: address, password: pass)
          : await widget.client.auth.signInWithPassword(
              email: address,
              password: pass,
            );
      if (!mounted) return;
      if (result.session != null) {
        Navigator.of(context).pop();
      } else {
        password.clear();
        setState(
          () => notice =
              'افتح رسالة تأكيد البريد، وبعدها سجّل الدخول بنفس الحساب بالموقع والتطبيق.',
        );
      }
    } on Object {
      if (mounted) {
        setState(
          () => notice = create
              ? 'تعذّر إنشاء الحساب. تحقق من الاتصال، أو سجّل الدخول إذا مسجل من قبل.'
              : 'تعذّر الدخول. تحقق من البريد وكلمة المرور وتأكيد الحساب أو الاتصال.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      MediaQuery.viewInsetsOf(context).bottom + 20,
    ),
    child: AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'حساب مقر الوكلاء',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const _ModeHint(
            'المهام الجديدة ونصوصها ونتائجها تنحفظ بسحابة الحساب. المهام المحلية القديمة تظل على هذا الجهاز. لا تدخل كلمات سر أو بيانات حساسة بمهامك.',
          ),
          TextField(
            controller: email,
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
          ),
          const SizedBox(height: 9),
          TextField(
            controller: password,
            enabled: !busy,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'كلمة المرور'),
          ),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                notice!,
                style: const TextStyle(color: Color(0xFFFFC27C)),
              ),
            ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: busy ? null : () => _submit(create: false),
            child: const Text('دخول'),
          ),
          OutlinedButton(
            onPressed: busy ? null : () => _submit(create: true),
            child: const Text('إنشاء حساب'),
          ),
        ],
      ),
    ),
  );
}
