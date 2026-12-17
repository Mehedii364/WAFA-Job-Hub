import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

const eduRank = {'JSC': 0, 'SSC': 1, 'HSC': 2, 'Degree': 3, 'Masters': 4};
const eduBn = {
  'JSC': '৮ম শ্রেণি',
  'SSC': 'SSC',
  'HSC': 'HSC',
  'Degree': 'ডিগ্রি/স্নাতক',
  'Masters': 'মাস্টার্স',
};

String bnNum(Object v) {
  const d = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  return v.toString().replaceAllMapped(
      RegExp(r'[0-9]'), (m) => d[int.parse(m.group(0)!)]);
}

class Circular {
  Circular(this.j);
  final Map<String, dynamic> j;
  String get id => j['id'] as String;
  String org(bool bn) => (bn ? j['org_bn'] : j['org_en']) as String;
  String title(bool bn) => (bn ? j['title_bn'] : j['title_en']) as String;
  int get posts => (j['posts'] as num).toInt();
  String get minEducation => j['minEducation'] as String;
  String get educationBn => j['education_bn'] as String;
  int? get ageMax => (j['ageMax'] as num?)?.toInt();
  DateTime? get start =>
      j['start'] == null ? null : DateTime.parse(j['start'] as String);
  DateTime get deadline => DateTime.parse(j['deadline'] as String);
  String get feeBn => j['fee_bn'] as String;
  String? get applyUrl => j['applyUrl'] as String?;
  String get noteBn => j['note_bn'] as String;
  int get daysLeft {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dl = DateTime(deadline.year, deadline.month, deadline.day);
    return dl.difference(today).inDays;
  }

  bool get expired => deadline.isBefore(DateTime.now());
}

final notifications = FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
  await notifications.initialize(const InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  ));
}

Future<void> scheduleReminder(Circular c) async {
  await notifications
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
  final when = c.deadline.subtract(const Duration(days: 1));
  final at = DateTime(when.year, when.month, when.day, 9);
  if (at.isBefore(DateTime.now())) return;
  await notifications.zonedSchedule(
    c.id.hashCode & 0x7fffffff,
    'আবেদনের শেষ দিন আগামীকাল',
    '${c.org(true)} — ${c.title(true)}',
    tz.TZDateTime.from(at, tz.local),
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'deadline_reminders',
        'Deadline reminders',
        channelDescription: 'সরকারি চাকরির আবেদনের শেষ তারিখের reminder',
        importance: Importance.high,
        priority: Priority.high,
      ),
    ),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    uiLocalNotificationDateInterpretation:
        UILocalNotificationDateInterpretation.absoluteTime,
  );
}

Future<void> cancelReminder(Circular c) =>
    notifications.cancel(c.id.hashCode & 0x7fffffff);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNotifications();
  runApp(const JobHubApp());
}

class JobHubApp extends StatefulWidget {
  const JobHubApp({super.key});
  @override
  State<JobHubApp> createState() => _JobHubAppState();
}

class _JobHubAppState extends State<JobHubApp> {
  bool dark = false;
  bool bn = true;
  List<Circular> circulars = [];
  Set<String> saved = {};
  String updated = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = await rootBundle.loadString('assets/data/circulars.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final list = (data['circulars'] as List)
        .map((e) => Circular(e as Map<String, dynamic>))
        .toList()
      ..sort((a, b) {
        if (a.expired != b.expired) return a.expired ? 1 : -1;
        return a.deadline.compareTo(b.deadline);
      });
    setState(() {
      dark = prefs.getBool('dark') ?? false;
      bn = prefs.getBool('bn') ?? true;
      saved = (prefs.getStringList('saved') ?? []).toSet();
      circulars = list;
      updated = data['updated'] as String? ?? '';
    });
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark', dark);
    await prefs.setBool('bn', bn);
    await prefs.setStringList('saved', saved.toList());
  }

  void toggleSaved(Circular c) {
    setState(() {
      if (saved.contains(c.id)) {
        saved.remove(c.id);
        cancelReminder(c);
      } else {
        saved.add(c.id);
        scheduleReminder(c);
      }
    });
    _persist();
  }

  @override
  Widget build(BuildContext context) {
    final seed = const Color(0xFF006A4E);
    ThemeData theme(Brightness b) => ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: b),
          fontFamily: 'NotoSansBengali',
          useMaterial3: true,
        );
    return MaterialApp(
      title: 'WAFA Job Hub',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: HomePage(
        bn: bn,
        dark: dark,
        circulars: circulars,
        saved: saved,
        updated: updated,
        onToggleSaved: toggleSaved,
        onToggleLang: () => setState(() {
          bn = !bn;
          _persist();
        }),
        onToggleDark: () => setState(() {
          dark = !dark;
          _persist();
        }),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.bn,
    required this.dark,
    required this.circulars,
    required this.saved,
    required this.updated,
    required this.onToggleSaved,
    required this.onToggleLang,
    required this.onToggleDark,
  });
  final bool bn;
  final bool dark;
  final List<Circular> circulars;
  final Set<String> saved;
  final String updated;
  final void Function(Circular) onToggleSaved;
  final VoidCallback onToggleLang;
  final VoidCallback onToggleDark;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  String query = '';
  String filter = 'ALL';
  String myEdu = 'HSC';
  final ageCtrl = TextEditingController(text: '22');

  String t(String bnText, String enText) => widget.bn ? bnText : enText;

  List<Circular> get filtered => widget.circulars.where((c) {
        if (filter != 'ALL' &&
            (eduRank[c.minEducation] ?? 9) > (eduRank[filter] ?? 9)) {
          return false;
        }
        if (query.isEmpty) return true;
        final q = query.toLowerCase();
        return c.org(true).toLowerCase().contains(q) ||
            c.org(false).toLowerCase().contains(q) ||
            c.title(true).toLowerCase().contains(q) ||
            c.title(false).toLowerCase().contains(q);
      }).toList();

  List<Circular> get eligible {
    final age = int.tryParse(ageCtrl.text) ?? 0;
    return widget.circulars.where((c) {
      if (c.expired) return false;
      if ((eduRank[myEdu] ?? 0) < (eduRank[c.minEducation] ?? 9)) {
        return false;
      }
      return age >= 18 && age <= (c.ageMax ?? 32);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final savedList =
        widget.circulars.where((c) => widget.saved.contains(c.id)).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(t('WAFA Job Hub — সরকারি চাকরি', 'WAFA Job Hub')),
        actions: [
          IconButton(
            icon: const Icon(Icons.language),
            tooltip: t('English', 'বাংলা'),
            onPressed: widget.onToggleLang,
          ),
          IconButton(
            icon: Icon(widget.dark ? Icons.light_mode : Icons.dark_mode),
            onPressed: widget.onToggleDark,
          ),
        ],
      ),
      body: switch (tab) {
        0 => _listTab(filtered, showTools: true),
        1 => savedList.isEmpty
            ? _empty(t('কোনো পোস্ট সংরক্ষিত নেই। পোস্টে bookmark চাপলে এখানে আসবে, deadline-এর আগের দিন reminder যাবে।',
                'No saved posts yet. Bookmark a post to see it here and get a deadline reminder.'))
            : _listTab(savedList, showTools: false),
        _ => _eligibilityTab(),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.work),
              label: t('সার্কুলার', 'Circulars')),
          NavigationDestination(
              icon: const Icon(Icons.bookmark),
              label: t('সংরক্ষিত', 'Saved')),
          NavigationDestination(
              icon: const Icon(Icons.fact_check),
              label: t('যোগ্যতা যাচাই', 'Eligibility')),
        ],
      ),
    );
  }

  Widget _empty(String msg) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(msg, textAlign: TextAlign.center),
        ),
      );

  Widget _listTab(List<Circular> items, {required bool showTools}) {
    return Column(
      children: [
        if (showTools) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: t('প্রতিষ্ঠান বা পদের নাম খুঁজুন', 'Search organisation or post'),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => query = v.trim()),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                for (final f in ['ALL', 'SSC', 'HSC', 'Degree'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f == 'ALL'
                          ? t('সব', 'All')
                          : '${eduBn[f]} ${t('পর্যন্ত', 'or below')}'),
                      selected: filter == f,
                      onSelected: (_) => setState(() => filter = f),
                    ),
                  ),
              ],
            ),
          ),
        ],
        Expanded(
          child: items.isEmpty
              ? _empty(t('কিছু পাওয়া যায়নি।', 'Nothing found.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _card(items[i]),
                ),
        ),
        if (showTools && widget.updated.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              t('তথ্য হালনাগাদ: ${bnNum(widget.updated)} • আবেদনের আগে অফিসিয়াল বিজ্ঞপ্তি যাচাই করুন',
                  'Data updated: ${widget.updated} • Verify the official circular before applying'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  Widget _card(Circular c) {
    final days = c.daysLeft;
    final urgent = !c.expired && days <= 7;
    final dlText = c.expired
        ? t('মেয়াদ শেষ', 'Expired')
        : days == 0
            ? t('আজই শেষ দিন!', 'Last day today!')
            : t('আর ${bnNum(days)} দিন বাকি', '$days days left');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        title: Text(c.org(widget.bn),
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(c.title(widget.bn)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.people, size: 16),
                label: Text(widget.bn
                    ? '${bnNum(c.posts)} পদ'
                    : '${c.posts} posts'),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.school, size: 16),
                label: Text(eduBn[c.minEducation] ?? c.minEducation),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                backgroundColor: urgent
                    ? Colors.red.withValues(alpha: 0.15)
                    : null,
                avatar: Icon(Icons.timer,
                    size: 16, color: urgent ? Colors.red : null),
                label: Text(dlText,
                    style: TextStyle(
                        color: urgent ? Colors.red : null,
                        fontWeight:
                            urgent ? FontWeight.bold : FontWeight.normal)),
              ),
            ]),
          ],
        ),
        trailing: IconButton(
          icon: Icon(widget.saved.contains(c.id)
              ? Icons.bookmark
              : Icons.bookmark_border),
          onPressed: () => widget.onToggleSaved(c),
        ),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DetailPage(
              c: c,
              bn: widget.bn,
              saved: widget.saved.contains(c.id),
              onToggleSaved: () => widget.onToggleSaved(c),
            ),
          ),
        ),
      ),
    );
  }

  Widget _eligibilityTab() {
    final results = eligible;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(t('আপনার শিক্ষা ও বয়স দিন — কোন পদে আবেদন করতে পারবেন দেখুন',
            'Enter your education and age to see matching posts')),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: myEdu,
          decoration: InputDecoration(
              labelText: t('শিক্ষাগত যোগ্যতা', 'Education'),
              border: const OutlineInputBorder()),
          items: [
            for (final e in eduRank.keys)
              DropdownMenuItem(value: e, child: Text(eduBn[e]!)),
          ],
          onChanged: (v) => setState(() => myEdu = v ?? 'HSC'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: ageCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
              labelText: t('বয়স (বছর)', 'Age (years)'),
              border: const OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Text(
          t('সাধারণ বয়সসীমা ১৮–৩২ ধরা হয়েছে; যেখানে বিজ্ঞপ্তিতে আলাদা সীমা আছে সেটি ব্যবহার হয়েছে। টাইপিং/অভিজ্ঞতার শর্ত বিস্তারিত পেজে দেখুন।',
              'Age limit 18–32 assumed unless the circular states otherwise. Check typing/experience conditions on the detail page.'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        Text(
            t('মিলেছে ${bnNum(results.length)}টি সার্কুলার',
                '${results.length} matching circulars'),
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (results.isEmpty)
          _empty(t('এই শিক্ষা/বয়সে চলমান কোনো সার্কুলার মেলেনি।',
              'No running circular matches this education/age.'))
        else
          for (final c in results) _card(c),
      ],
    );
  }
}

class DetailPage extends StatelessWidget {
  const DetailPage({
    super.key,
    required this.c,
    required this.bn,
    required this.saved,
    required this.onToggleSaved,
  });
  final Circular c;
  final bool bn;
  final bool saved;
  final VoidCallback onToggleSaved;

  String t(String b, String e) => bn ? b : e;

  String _date(DateTime d) {
    final s =
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    return bn ? bnNum(s) : s;
  }

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      (t('প্রতিষ্ঠান', 'Organisation'), c.org(bn)),
      (t('পদ', 'Posts'), c.title(bn)),
      (t('মোট পদ', 'Vacancies'), bn ? bnNum(c.posts) : '${c.posts}'),
      (t('শিক্ষাগত যোগ্যতা', 'Education'), c.educationBn),
      (
        t('বয়সসীমা', 'Age limit'),
        c.ageMax == null
            ? t('যাচাই বাকি (সাধারণত ১৮–৩২)', 'To verify (usually 18–32)')
            : (bn ? '১৮–${bnNum(c.ageMax!)} বছর' : '18–${c.ageMax} years')
      ),
      if (c.start != null)
        (t('আবেদন শুরু', 'Application start'), _date(c.start!)),
      (t('আবেদনের শেষ তারিখ', 'Deadline'), _date(c.deadline)),
      (
        t('বাকি সময়', 'Time left'),
        c.expired
            ? t('মেয়াদ শেষ', 'Expired')
            : (bn
                ? '${bnNum(c.daysLeft)} দিন'
                : '${c.daysLeft} days')
      ),
      (t('আবেদন ফি', 'Application fee'), c.feeBn),
      (t('বিশেষ নোট', 'Note'), c.noteBn),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(c.org(bn)),
        actions: [
          IconButton(
            icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
            onPressed: () {
              onToggleSaved();
              Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(c.title(bn),
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          for (final (k, v) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 130,
                    child: Text(k,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  Expanded(child: Text(v)),
                ],
              ),
            ),
          const SizedBox(height: 12),
          if (c.applyUrl != null)
            FilledButton.icon(
              icon: const Icon(Icons.open_in_browser),
              label: Text(t('অফিসিয়াল পোর্টালে আবেদন করুন',
                  'Apply on the official portal')),
              onPressed: () => launchUrl(Uri.parse(c.applyUrl!),
                  mode: LaunchMode.externalApplication),
            )
          else
            OutlinedButton.icon(
              icon: const Icon(Icons.info_outline),
              label: Text(t('আবেদনের লিংক যাচাই বাকি — অফিসিয়াল বিজ্ঞপ্তি দেখুন',
                  'Apply link to verify — see official circular')),
              onPressed: null,
            ),
          const SizedBox(height: 16),
          Text(
            t('সংরক্ষণ করলে deadline-এর আগের দিন সকাল ৯টায় reminder যাবে। আবেদনের আগে অফিসিয়াল বিজ্ঞপ্তির শর্ত নিজে যাচাই করুন।',
                'Bookmark to get a reminder at 9 AM the day before the deadline. Always verify conditions in the official circular.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          const Divider(),
          const Text(
            'WAFA Job Hub\nMD. MEHEDI HASAN • Mehedi364 • WAFA ZONE',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
