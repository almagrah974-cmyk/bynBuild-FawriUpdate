import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'ui.dart';
import 'flows.dart';
import 'ops.dart';
import 'updater.dart';

const kViolet = Color(0xFF8B1A45), kAmber = Color(0xFFD4AF37), kNavy = Color(0xFF1A0610);
final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);
final hideBal = ValueNotifier<bool>(false);
final appLock = ValueNotifier<bool>(false);
final locked = ValueNotifier<bool>(false);
final navKey = GlobalKey<NavigatorState>();
final _la = LocalAuthentication();
bool authing = false;

Future<bool> deviceSupported() async {
  try {
    return await _la.isDeviceSupported();
  } catch (_) {
    return false;
  }
}

Future<bool> deviceAuth(String reason) async {
  authing = true;
  try {
    if (!await _la.isDeviceSupported()) return false;
    return await _la.authenticate(localizedReason: reason, options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true));
  } catch (_) {
    return false;
  } finally {
    authing = false;
  }
}

Future<bool> ask(BuildContext c, String t, String b, {String yes = 'تأكيد'}) async =>
    await showDialog<bool>(
        context: c,
        builder: (x) => AlertDialog(title: Text(t), content: Text(b), actions: [
              TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('إلغاء')),
              FilledButton(onPressed: () => Navigator.pop(x, true), child: Text(yes)),
            ])) ==
    true;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.load();
  final p = await SharedPreferences.getInstance();
  themeMode.value = ThemeMode.values[(p.getInt('tm') ?? 0).clamp(0, 2)];
  hideBal.value = p.getBool('hb') ?? false;
  appLock.value = p.getBool('lock') ?? false;
  await Ops.load();
  themeMode.addListener(() => p.setInt('tm', themeMode.value.index));
  hideBal.addListener(() => p.setBool('hb', hideBal.value));
  appLock.addListener(() => p.setBool('lock', appLock.value));
  if (Api.token.isEmpty && Api.remember && Api.auto && Api.user.isNotEmpty) {
    try {
      await Api.login(Api.server, Api.user, Api.pass, '');
    } catch (_) {}
  }
  locked.value = appLock.value && Api.token.isNotEmpty;
  runApp(const App());
}

ThemeData _theme(Brightness b) {
  final dark = b == Brightness.dark;
  final cs = ColorScheme.fromSeed(seedColor: kViolet, brightness: b).copyWith(secondary: kAmber);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: dark ? const Color(0xFF0E0A0C) : const Color(0xFFF8F5F2),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)))),
    dialogTheme: DialogTheme(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
    bottomSheetTheme: const BottomSheetThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32)))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: ZoomPageTransitionsBuilder()}),
    appBarTheme: const AppBarTheme(centerTitle: false, backgroundColor: Colors.transparent, surfaceTintColor: Colors.transparent),
    navigationBarTheme: NavigationBarThemeData(indicatorColor: kAmber.withOpacity(.25), height: 68),
    inputDecorationTheme: InputDecorationTheme(filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
  );
}

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppS();
}

class _AppS extends State<App> with WidgetsBindingObserver {
  DateTime? paused;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => Updater.checkOnStart());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      if (!authing) paused = DateTime.now();
    } else if (s == AppLifecycleState.resumed) {
      if (appLock.value && Api.token.isNotEmpty && !authing && paused != null && DateTime.now().difference(paused!).inSeconds > 20) locked.value = true;
      paused = null;
    }
  }

  @override
  Widget build(BuildContext c) => ValueListenableBuilder<ThemeMode>(
        valueListenable: themeMode,
        builder: (_, m, __) => MaterialApp(
          navigatorKey: navKey,
          debugShowCheckedModeBanner: false,
          title: 'فوري | Fawri',
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
          themeMode: m,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          builder: (ctx, child) => Stack(fit: StackFit.expand, children: [child!, ValueListenableBuilder<bool>(valueListenable: locked, builder: (_, l, __) => l ? const LockScreen() : const SizedBox.shrink())]),
          home: Api.token.isEmpty ? const Login() : const Home(),
        ),
      );
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockS();
}

class _LockS extends State<LockScreen> {
  bool busy = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unlock());
  }

  Future<void> unlock() async {
    if (busy) return;
    setState(() => busy = true);
    if (!await deviceSupported()) {
      appLock.value = false;
      locked.value = false;
      return;
    }
    final ok = await deviceAuth('أكّد هويتك لفتح فوري');
    if (!mounted) return;
    if (ok) {
      locked.value = false;
    } else {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF0B0709), Color(0xFF3A0A1E), kViolet], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Image.asset('assets/logo.png', width: 150, height: 150),
                const SizedBox(height: 8),
                const SizedBox(height: 6),
                const Text('التطبيق مقفل لحماية حسابك', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 36),
                GradBtn(label: 'فتح بالبصمة / رمز الهاتف', icon: Icons.fingerprint_rounded, busy: busy, onTap: busy ? null : unlock, colors: const [Color(0xFFB8860B), kAmber]),
                const SizedBox(height: 10),
                TextButton(
                    onPressed: () async {
                      await Api.signOut();
                      locked.value = false;
                      navKey.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const Login()), (_) => false);
                    },
                    child: const Text('تسجيل الخروج', style: TextStyle(color: Colors.white70))),
              ]),
            ),
          ),
        ),
      );
}

// ---------- helpers ----------
Map<String, dynamic> me = {};
bool isAdmin = false;
Map get client => me['client'] is Map ? me['client'] as Map : me;

dynamic findKey(dynamic m, List<String> keys) {
  if (m is Map) {
    for (final k in keys) {
      if (m[k] != null && m[k] is! Map && m[k] is! List) return m[k];
    }
    for (final v in m.values) {
      final r = findKey(v, keys);
      if (r != null) return r;
    }
  }
  return null;
}

Map? holder(dynamic m, String k) {
  if (m is Map) {
    if (m.containsKey(k)) return m;
    for (final v in m.values) {
      final r = holder(v, k);
      if (r != null) return r;
    }
  }
  return null;
}

void prms(dynamic m, List<dynamic> out) {
  if (m is Map) {
    m.forEach((k, v) {
      if ('$k'.startsWith('prm_') && v is! Map && v is! List) out.add(v);
      prms(v, out);
    });
  }
}

Future<void> loadMe() async {
  me = await Api.req('auth', post: false);
  final h = holder(me, 'parent_id');
  final top = h != null && ['', 'null', '0'].contains('${h['parent_id']}');
  final p = <dynamic>[];
  prms(me, p);
  final full = p.every((v) => !['0', 'false', ''].contains('$v'));
  isAdmin = (top && full) || '${findKey(me, ['username'])}'.toLowerCase() == 'admin';
}

String norm(String s) {
  const a = '٠١٢٣٤٥٦٧٨٩';
  var r = s.trim();
  for (var i = 0; i < 10; i++) {
    r = r.replaceAll(a[i], '$i');
  }
  return r;
}

String tt(Map m) => '${m['username'] ?? m['name'] ?? m['series'] ?? m['pin'] ?? m['serialnumber'] ?? m['id'] ?? '-'}';
String st(Map m) => ['profile_name', 'serialnumber', 'value', 'expiration', 'parent_username', 'created_at', 'status']
    .where((k) => m[k] != null && m[k] is! Map)
    .map((k) => '${m[k]}')
    .join(' • ');

List<Map<String, dynamic>> rows(dynamic d) =>
    d is List ? d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : (d is Map ? [Map<String, dynamic>.from(d)] : []);

void snack(BuildContext c, String t) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

Future<void> logout(BuildContext c) async {
  await Api.signOut();
  if (c.mounted) Navigator.pushAndRemoveUntil(c, MaterialPageRoute(builder: (_) => const Login()), (_) => false);
}

Future<void> doActivate(BuildContext c, Map m) => Navigator.push(c, MaterialPageRoute(builder: (_) => ActivatePage(m: m)));

// ---------- login ----------
class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginS();
}

class _LoginS extends State<Login> {
  final u = TextEditingController(text: Api.remember ? Api.user : ''), p = TextEditingController(text: Api.remember ? Api.pass : '');
  bool busy = false, hide = true, rem = Api.remember;
  String? err;
  bool get bio => appLock.value && Api.remember && Api.user.isNotEmpty;

  void _enter() => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const Home()));

  Future<void> _offerLock() async {
    final sp = await SharedPreferences.getInstance();
    if (appLock.value || (sp.getBool('lockAsked') ?? false) || !await deviceSupported() || !mounted) return;
    await sp.setBool('lockAsked', true);
    if (!mounted) return;
    final yes = await ask(context, 'حماية حسابك', 'هل تريد تفعيل الدخول بالبصمة أو رمز الهاتف لحماية حسابك وتسهيل الدخول؟', yes: 'تفعيل');
    if (yes && await deviceAuth('أكّد هويتك لتفعيل الحماية')) {
      appLock.value = true;
      await Api.saveCreds(u.text.trim(), p.text, true);
    }
  }

  Future<void> go() async {
    setState(() { busy = true; err = null; });
    try {
      await Api.login(Api.server, u.text.trim(), p.text, '');
      await Api.saveCreds(u.text.trim(), p.text, rem);
      await _offerLock();
      if (mounted) _enter();
    } catch (e) {
      if (mounted) setState(() => err = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> bioLogin() async {
    if (!await deviceAuth('أكّد هويتك لتسجيل الدخول')) return;
    setState(() { busy = true; err = null; });
    try {
      await Api.login(Api.server, Api.user, Api.pass, '');
      if (mounted) _enter();
    } catch (e) {
      if (mounted) setState(() => err = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF0B0709), Color(0xFF3A0A1E), kViolet], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                const SizedBox(height: 28),
                Container(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(40), boxShadow: [BoxShadow(color: kAmber.withOpacity(.3), blurRadius: 30, offset: const Offset(0, 12))]),
                  child: Image.asset('assets/logo.png', width: 160, height: 160),
                ),
                const SizedBox(height: 8),
                const Text('بوابة نقاط البيع المعتمدة', style: TextStyle(color: kAmber, fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 30),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(color: Theme.of(c).colorScheme.surface, borderRadius: BorderRadius.circular(30), border: Border.all(color: kAmber.withOpacity(.5)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.3), blurRadius: 30, offset: const Offset(0, 14))]),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('تسجيل دخول نقطة البيع', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                    Text('أدخل بيانات حسابك للمتابعة', style: TextStyle(color: Theme.of(c).hintColor)),
                    const SizedBox(height: 18),
                    TextField(controller: u, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixIcon: Icon(Icons.person_rounded))),
                    const SizedBox(height: 12),
                    TextField(controller: p, obscureText: hide, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'كلمة المرور', prefixIcon: const Icon(Icons.lock_rounded), suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => hide = !hide)))),
                    const SizedBox(height: 6),
                    SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('تذكّرني', style: TextStyle(fontWeight: FontWeight.w700)), subtitle: const Text('حفظ بيانات الحساب والدخول تلقائيًا', style: TextStyle(fontSize: 12)), value: rem, onChanged: (v) => setState(() => rem = v)),
                    if (err != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(err!, style: const TextStyle(color: kRed))),
                    GradBtn(label: 'دخول', icon: Icons.login_rounded, busy: busy, onTap: busy ? null : go),
                    if (bio) ...[
                      const SizedBox(height: 12),
                      SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: busy ? null : bioLogin, icon: const Icon(Icons.fingerprint_rounded), label: const Text('الدخول بالبصمة / رمز الهاتف'))),
                    ],
                  ]),
                ),
                const SizedBox(height: 18),
                const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.lock_rounded, color: Colors.white54, size: 15), SizedBox(width: 6), Text('اتصال آمن ومشفّر', style: TextStyle(color: Colors.white54, fontSize: 12))]),
              ]),
            ),
          ),
        ),
      );
}

// ---------- shell ----------
class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeS();
}

class _HomeS extends State<Home> {
  int i = 0;
  late Future<void> f = loadMe();

  @override
  Widget build(BuildContext c) => FutureBuilder<void>(
        future: f,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          if (s.hasError) {
            return Scaffold(
                body: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(padding: const EdgeInsets.all(24), child: Text('${s.error}', textAlign: TextAlign.center)),
              FilledButton(onPressed: () => setState(() => f = loadMe()), child: const Text('إعادة المحاولة')),
              TextButton(onPressed: () => logout(c), child: const Text('تسجيل الخروج')),
            ])));
          }
          final tabs = <(IconData, String, Widget)>[
            (Icons.home_rounded, 'الرئيسية', const Dash()),
            (Icons.people_rounded, 'المشتركون', const ListPage(title: 'المشتركون', path: 'index/user', user: true)),
            if (isAdmin) (Icons.wifi_rounded, 'المتصلون', const ListPage(title: 'المتصلون', path: 'index/online')),
            (Icons.grid_view_rounded, 'المزيد', const MorePage()),
          ];
          if (i >= tabs.length) i = 0;
          return Scaffold(
            body: IndexedStack(index: i, children: [for (final t in tabs) t.$3]),
            bottomNavigationBar: NavigationBar(selectedIndex: i, onDestinationSelected: (v) => setState(() => i = v), destinations: [for (final t in tabs) NavigationDestination(icon: Icon(t.$1), label: t.$2)]),
          );
        },
      );
}

// ---------- home dashboard ----------
const kDua = 'صلِّ على نبينا محمد صلى الله عليه وسلم   •   لا إله إلا الله وحده لا شريك له   •   اللهم اكفني بحلالك عن حرامك وأغنني بفضلك عمّن سواك   •   اللهم ارزقنا رزقًا حلالًا واسعًا مباركًا فيه   •   ';

class Dash extends StatefulWidget {
  const Dash({super.key});
  @override
  State<Dash> createState() => _DashS();
}

class _DashS extends State<Dash> {
  late Future<List<Map<String, dynamic>>> f = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    await loadMe();
    Future<Map<String, dynamic>> t(String p) async {
      try {
        return await Api.req(p, body: {'page': 1, 'count': 1, 'sortBy': 'id', 'direction': 'desc'});
      } catch (_) {
        return <String, dynamic>{};
      }
    }
    return Future.wait([t('index/user'), if (isAdmin) t('index/online') else Future.value(<String, dynamic>{})]);
  }

  void _go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w)).then((_) {
        if (mounted) setState(() => f = _load());
      });

  Widget stat(IconData ic, String t, String v, Color col) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: col.withOpacity(.1), blurRadius: 12, offset: const Offset(0, 4))]),
        child: Row(children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(color: col.withOpacity(.14), borderRadius: BorderRadius.circular(14)), child: Icon(ic, color: col, size: 22)),
          const SizedBox(width: 10),
          Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(t, style: const TextStyle(fontSize: 11)),
          ])),
        ]),
      );

  @override
  Widget build(BuildContext c) => SafeArea(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: f,
          builder: (c, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) {
              return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(padding: const EdgeInsets.all(24), child: Text('${s.error}', textAlign: TextAlign.center)),
                FilledButton(onPressed: () => setState(() => f = _load()), child: const Text('إعادة المحاولة')),
              ]));
            }
            final d = s.data!;
            final cl = client;
            final bal = cl['balance'] ?? findKey(me, ['balance']) ?? 0;
            final pts = cl['reward_points'] ?? 0;
            final dark = Theme.of(c).brightness == Brightness.dark;
            final stats = <Widget>[
              if (d[0]['total'] != null) stat(Icons.people_rounded, 'المشتركون', fmt(d[0]['total']), kViolet),
              if (isAdmin && d[1]['total'] != null) stat(Icons.wifi_rounded, 'المتصلون الآن', fmt(d[1]['total']), kAmber),
              if (cl['debt_limit'] != null) stat(Icons.credit_score_rounded, 'حد الدين', money(cl['debt_limit']), kGreen),
            ];
            return RefreshIndicator(
              onRefresh: () async => setState(() => f = _load()),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Row(children: [
                  Image.asset('assets/logo.png', width: 46, height: 46),
                  const SizedBox(width: 10),
                  const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('فوري | Fawri', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)), Text('بوابة نقاط البيع', style: TextStyle(fontSize: 11))]),
                  const Spacer(),
                  IconButton.filledTonal(tooltip: dark ? 'الوضع النهاري' : 'الوضع الليلي', onPressed: () => themeMode.value = dark ? ThemeMode.light : ThemeMode.dark, icon: Icon(dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded)),
                  IconButton.filledTonal(
                      tooltip: 'تسجيل الخروج',
                      onPressed: () async {
                        if (await ask(c, 'تسجيل الخروج', 'هل تريد تسجيل الخروج من حسابك؟', yes: 'خروج') && c.mounted) logout(c);
                      },
                      icon: const Icon(Icons.logout_rounded)),
                ]),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF0B0709), Color(0xFF3A0A1E)]), border: Border.all(color: kAmber.withOpacity(.45)), borderRadius: BorderRadius.circular(16)),
                  child: const Row(children: [Icon(Icons.auto_awesome_rounded, color: kAmber, size: 16), SizedBox(width: 10), Expanded(child: DuaTicker(text: kDua))]),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 236,
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF0B0709), Color(0xFF3A0A1E), kViolet], begin: Alignment.topRight, end: Alignment.bottomLeft), border: Border.all(color: kAmber.withOpacity(.55)), borderRadius: BorderRadius.circular(32), boxShadow: [BoxShadow(color: kViolet.withOpacity(.45), blurRadius: 26, offset: const Offset(0, 12))]),
                    child: Stack(children: [
                      Positioned(top: -60, left: -40, child: Container(width: 190, height: 190, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withOpacity(.05)))),
                      Positioned(bottom: -80, right: -30, child: Container(width: 220, height: 220, decoration: BoxDecoration(shape: BoxShape.circle, color: kAmber.withOpacity(.12)))),
                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            const Icon(Icons.verified_rounded, color: kAmber, size: 20),
                            const SizedBox(width: 6),
                            Text(isAdmin ? 'مدير النظام' : 'نقطة بيع معتمدة', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                            const Spacer(),
                            Material(
                              color: Colors.transparent,
                              child: Ink(
                                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFF1D58A), kAmber]), borderRadius: BorderRadius.circular(20)),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => _go(const SelfChargePage()),
                                  child: const Padding(padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add_card_rounded, color: kNavy, size: 18), SizedBox(width: 6), Text('شحن الحساب', style: TextStyle(color: kNavy, fontWeight: FontWeight.w800, fontSize: 13))])),
                                ),
                              ),
                            ),
                          ]),
                          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Text('الرصيد المتاح', style: TextStyle(color: Colors.white70, fontSize: 13)),
                                ValueListenableBuilder<bool>(
                                  valueListenable: hideBal,
                                  builder: (_, h, __) => Row(children: [
                                    Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(h ? '••••••' : fmt(bal), style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800)))),
                                    const SizedBox(width: 6),
                                    const Text('ر.ي', style: TextStyle(color: kAmber, fontSize: 17, fontWeight: FontWeight.w800)),
                                    IconButton(visualDensity: VisualDensity.compact, tooltip: h ? 'إظهار الرصيد' : 'إخفاء الرصيد', onPressed: () => hideBal.value = !h, icon: Icon(h ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: Colors.white70, size: 20)),
                                  ]),
                                ),
                              ]),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(color: kAmber.withOpacity(.16), borderRadius: BorderRadius.circular(18), border: Border.all(color: kAmber.withOpacity(.5))),
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.stars_rounded, color: kAmber, size: 20),
                                Text(fmt(pts), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
                                const Text('نقاط المكافأة', style: TextStyle(color: Colors.white70, fontSize: 10)),
                              ]),
                            ),
                          ]),
                          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Text('نقطة البيع', style: TextStyle(color: Colors.white54, fontSize: 11)),
                              Text(nameOf(cl), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                              Text('${cl['username'] ?? ''}', textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                            ])),
                            if (cl['discount_rate'] != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                decoration: BoxDecoration(color: Colors.white.withOpacity(.1), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white24)),
                                child: Column(mainAxisSize: MainAxisSize.min, children: [
                                  const Text('نسبة الخصم', style: TextStyle(color: Colors.white70, fontSize: 10)),
                                  Text('${fmt(cl['discount_rate'])}%', style: const TextStyle(color: kAmber, fontWeight: FontWeight.w800, fontSize: 18)),
                                ]),
                              ),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(child: BigAction(icon: Icons.bolt_rounded, label: 'تفعيل / تجديد', sub: 'جدّد اشتراك مشترك', colors: const [Color(0xFF3A0A1E), Color(0xFFA32A56)], onTap: () => _go(const SearchPage(mode: 'activate')))),
                  const SizedBox(width: 12),
                  Expanded(child: BigAction(icon: Icons.add_card_rounded, label: 'شحن رصيد', sub: 'اشحن رصيد مشترك', colors: const [Color(0xFF0B0709), Color(0xFF3A2A30)], onTap: () => _go(const SearchPage(mode: 'deposit')))),
                ]),
                const SizedBox(height: 12),
                Material(
                  color: Theme.of(c).colorScheme.surface,
                  borderRadius: BorderRadius.circular(22),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => _go(const SearchPage()),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFF1D58A), kAmber]), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.manage_search_rounded, color: kNavy)),
                        const SizedBox(width: 12),
                        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('بحث عن كرت أو مشترك', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)), Text('بالاسم أو رقم الكرت مع كامل المعلومات', style: TextStyle(fontSize: 12))])),
                        const Icon(Icons.chevron_left_rounded),
                      ]),
                    ),
                  ),
                ),
                if (stats.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('ملخص الحساب', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 2.3, children: stats),
                ],
                const SizedBox(height: 18),
                Row(children: [
                  const Text('آخر العمليات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  TextButton(onPressed: () => _go(const OpsPage()), child: const Text('عرض الكل')),
                ]),
                ValueListenableBuilder<List<Map<String, dynamic>>>(
                  valueListenable: Ops.list,
                  builder: (_, l, __) => l.isEmpty
                      ? Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(color: Theme.of(c).colorScheme.surface, borderRadius: BorderRadius.circular(20)),
                          child: Column(children: [Icon(Icons.receipt_long_rounded, size: 40, color: kViolet.withOpacity(.4)), const SizedBox(height: 6), const Text('لا توجد عمليات بعد'), const Text('ستظهر هنا تفعيلاتك وعمليات الشحن بالتفصيل', style: TextStyle(fontSize: 12))]),
                        )
                      : Column(children: [for (final m in l.take(5)) OpTile(m: m, onTap: () => _go(OpPage(m: m)))]),
                ),
              ]),
            );
          },
        ),
      );
}

// ---------- search (users + cards) ----------
class SearchPage extends StatefulWidget {
  final String? mode; // activate | deposit | null
  const SearchPage({super.key, this.mode});
  @override
  State<SearchPage> createState() => _SearchS();
}

class _SearchS extends State<SearchPage> {
  List<Map<String, dynamic>> users = [], cards = [];
  Timer? t;
  int seq = 0;
  bool busy = false, searched = false;

  Future<List<Map<String, dynamic>>> _try(String path, Map body) async {
    try {
      return rows((await Api.req(path, body: body))['data']);
    } catch (_) {
      return [];
    }
  }

  void onChange(String raw) {
    t?.cancel();
    t = Timer(const Duration(milliseconds: 450), () => go(raw));
  }

  Future<void> go(String raw) async {
    final q = norm(raw);
    final my = ++seq;
    if (q.length < 2) {
      setState(() { users = []; cards = []; searched = false; busy = false; });
      return;
    }
    setState(() => busy = true);
    final r = await Future.wait([
      _try('index/user', {'page': 1, 'count': 20, 'sortBy': 'id', 'direction': 'desc', 'search': q}),
      _try('cards/search', {'type': 'pin', 'pin': q, 'keyword': q}),
    ]);
    if (!mounted || my != seq) return;
    setState(() { users = r[0]; cards = r[1]; busy = false; searched = true; });
  }

  void open(Map<String, dynamic> m, bool isCard) {
    Map<String, dynamic> u = m;
    if (isCard) {
      if (m['user_id'] == null) {
        showInfo(context, m);
        return;
      }
      final ud = m['user_details'];
      u = {...m, 'id': m['user_id'], 'username': m['username'] ?? (ud is Map ? ud['username'] : null)};
    }
    switch (widget.mode) {
      case 'activate': doActivate(context, u);
      case 'deposit': moneyFlow(context, u, false);
      default: Navigator.push(context, MaterialPageRoute(builder: (_) => UserPage(m: u)));
    }
  }

  Widget head(String t) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)));

  @override
  Widget build(BuildContext c) {
    final titles = {'activate': 'تفعيل / تجديد', 'deposit': 'شحن رصيد'};
    return Scaffold(
      appBar: AppBar(title: Text(titles[widget.mode] ?? 'بحث عن كرت أو مشترك', style: const TextStyle(fontWeight: FontWeight.w800))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            autofocus: true,
            onChanged: onChange,
            onSubmitted: go,
            decoration: InputDecoration(
              hintText: 'اسم المشترك أو رقم الكرت',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: busy ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))) : null,
            ),
          ),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            if (!searched && !busy) Padding(padding: const EdgeInsets.only(top: 60), child: Column(children: [Icon(Icons.manage_search_rounded, size: 72, color: kViolet.withOpacity(.4)), const SizedBox(height: 10), const Text('اكتب اسم المشترك أو رقم الكرت'), const Text('وستظهر لك المعلومات كاملة', style: TextStyle(fontSize: 12))])),
            if (searched && users.isEmpty && cards.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('لا توجد نتائج'))),
            if (users.isNotEmpty) ...[head('المشتركون'), for (final e in users.asMap().entries) PersonCard(m: e.value, user: true, i: e.key, onTap: () => open(e.value, false))],
            if (cards.isNotEmpty) ...[head('الكروت'), for (final e in cards.asMap().entries) PersonCard(m: e.value, user: false, i: e.key, onTap: () => open(e.value, true))],
          ]),
        ),
      ]),
    );
  }
}

// ---------- generic list ----------
class ListPage extends StatefulWidget {
  final String title, path;
  final bool user, back;
  const ListPage({super.key, required this.title, required this.path, this.user = false, this.back = false});
  @override
  State<ListPage> createState() => _ListS();
}

class _ListS extends State<ListPage> {
  final items = <Map<String, dynamic>>[];
  final sc = ScrollController();
  int page = 1, last = 1;
  bool loading = false;
  String q = '';
  String? err;
  Timer? t;

  @override
  void initState() {
    super.initState();
    sc.addListener(() {
      if (sc.position.pixels > sc.position.maxScrollExtent - 300) load();
    });
    load();
  }

  Future<void> load({bool reset = false}) async {
    if (reset) { items.clear(); page = 1; last = 1; err = null; loading = false; }
    if (loading || page > last) return;
    setState(() => loading = true);
    try {
      final j = await Api.req(widget.path, body: {'page': page, 'count': 20, 'sortBy': 'id', 'direction': 'desc', 'search': q});
      items.addAll(rows(j['data']));
      last = int.tryParse('${j['last_page']}') ?? page;
      page++;
    } catch (e) {
      err = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800)), automaticallyImplyLeading: widget.back),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(hintText: 'بحث...', prefixIcon: Icon(Icons.search_rounded)),
              onChanged: (v) {
                t?.cancel();
                t = Timer(const Duration(milliseconds: 500), () { q = norm(v); load(reset: true); });
              },
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => load(reset: true),
              child: items.isEmpty
                  ? ListView(children: [Padding(padding: const EdgeInsets.all(40), child: Center(child: loading ? const CircularProgressIndicator() : Text(err ?? 'لا توجد بيانات', textAlign: TextAlign.center)))])
                  : ListView.builder(
                      controller: sc,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                      itemCount: items.length + (loading ? 1 : 0),
                      itemBuilder: (c, k) {
                        if (k >= items.length) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
                        final m = items[k];
                        return PersonCard(
                          m: m,
                          user: widget.user,
                          i: k,
                          quick: widget.user && can('prm_users_activate') ? () => doActivate(c, m) : null,
                          onTap: () => widget.user ? Navigator.push(c, MaterialPageRoute(builder: (_) => UserPage(m: m))) : showInfo(c, m),
                        );
                      }),
            ),
          ),
        ]),
      );
}

// ---------- more: account + security ----------
class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext c) {
    final cs = Theme.of(c).colorScheme;
    final cl = client;
    Widget group(List<Widget> ch) => Material(color: cs.surface, borderRadius: BorderRadius.circular(24), clipBehavior: Clip.antiAlias, child: Column(children: ch));
    Widget head(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8), child: Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)));
    const div = Divider(height: 1, indent: 70);
    Widget info(IconData ic, String k, String v) => ListTile(
          dense: true,
          leading: Container(width: 38, height: 38, decoration: BoxDecoration(color: kAmber.withOpacity(.18), borderRadius: BorderRadius.circular(12)), child: Icon(ic, color: kViolet, size: 19)),
          title: Text(k, style: TextStyle(fontSize: 12, color: Theme.of(c).hintColor)),
          subtitle: Text(v, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          onTap: () { Clipboard.setData(ClipboardData(text: v)); snack(c, 'تم نسخ: $k'); },
        );
    final rowsInfo = <(IconData, String, String?)>[
      (Icons.badge_rounded, 'رقم الحساب', cl['username']?.toString()),
      (Icons.account_balance_wallet_rounded, 'الرصيد', cl['balance'] == null ? null : money(cl['balance'])),
      (Icons.credit_score_rounded, 'حد الدين', cl['debt_limit'] == null ? null : money(cl['debt_limit'])),
      (Icons.percent_rounded, 'نسبة الخصم', cl['discount_rate'] == null ? null : '${cl['discount_rate']}%'),
      (Icons.phone_rounded, 'الهاتف', cl['phone']?.toString()),
      (Icons.email_rounded, 'البريد', cl['email']?.toString()),
      (Icons.business_rounded, 'الشركة', cl['company']?.toString()),
      (Icons.location_city_rounded, 'المدينة', cl['city']?.toString()),
      (Icons.location_on_rounded, 'العنوان', cl['address']?.toString()),
      (Icons.event_rounded, 'تاريخ الإنشاء', cl['created_at']?.toString()),
      (Icons.workspace_premium_rounded, 'الترخيص', me['license_status'] == null ? null : '${me['license_status']}${me['license_expiration'] != null ? ' • ${me['license_expiration']}' : ''}'),
    ].where((e) => e.$3 != null && e.$3!.isNotEmpty && e.$3 != 'null').toList();
    final name = nameOf(cl);
    return Scaffold(
      appBar: AppBar(title: const Text('المزيد', style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF0B0709), Color(0xFF3A0A1E), kViolet]), border: Border.all(color: kAmber.withOpacity(.5)), borderRadius: BorderRadius.circular(28)),
          child: Row(children: [
            CircleAvatar(radius: 30, backgroundColor: kAmber, child: Text(name.characters.first.toUpperCase(), style: const TextStyle(color: kNavy, fontSize: 24, fontWeight: FontWeight.w800))),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Wrap(children: [Pill(isAdmin ? 'مدير النظام' : 'نقطة بيع معتمدة', kAmber)]),
            ])),
          ]),
        ),
        head('معلومات حساب نقطة البيع'),
        group([for (var k = 0; k < rowsInfo.length; k++) ...[info(rowsInfo[k].$1, rowsInfo[k].$2, rowsInfo[k].$3!), if (k < rowsInfo.length - 1) div]]),
        head('الأمان والحماية'),
        group([
          ValueListenableBuilder<bool>(
            valueListenable: appLock,
            builder: (_, on, __) => SwitchListTile(
              secondary: const Icon(Icons.fingerprint_rounded, color: kViolet),
              title: const Text('قفل التطبيق', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('بالبصمة أو رمز الهاتف عند فتح التطبيق', style: TextStyle(fontSize: 12)),
              value: on,
              onChanged: (v) async {
                if (v) {
                  if (!await deviceSupported()) {
                    if (c.mounted) snack(c, 'فعّل قفل الشاشة (بصمة أو رمز) في إعدادات الهاتف أولًا');
                    return;
                  }
                  if (!await deviceAuth('أكّد هويتك لتفعيل الحماية')) return;
                }
                appLock.value = v;
              },
            ),
          ),
        ]),
        head('أدوات'),
        group([
          MenuRow(icon: Icons.copy_all_rounded, color: kViolet, title: 'نسخ ملخص الحساب', sub: 'انسخ بيانات حسابك للمشاركة', onTap: () { Clipboard.setData(ClipboardData(text: rowsInfo.map((e) => '${e.$2}: ${e.$3}').join('\n'))); snack(c, 'تم نسخ ملخص الحساب'); }),
          div,
          MenuRow(icon: Icons.info_rounded, color: kViolet, title: 'عن التطبيق', sub: 'فوري | Fawri — الإصدار 1.9.0', onTap: () => showAboutDialog(context: c, applicationIcon: Image.asset('assets/logo.png', width: 56), applicationName: 'فوري | Fawri', applicationVersion: '1.9.0', children: const [Text('تطبيق نقاط البيع المعتمدة: تفعيل وتجديد الاشتراكات، شحن الرصيد، والبحث عن المشتركين والكروت.')])),
        ]),
      ]),
    );
  }
}
