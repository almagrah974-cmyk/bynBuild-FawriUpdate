import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'main.dart' show kViolet, kAmber, navKey;
import 'ui.dart';

/// Address of version.json. The build workflow injects it with --dart-define=UPDATE_URL=...
/// (GitHub "latest release" asset), so nothing has to be edited in the app to move or change updates.
const kUpdateUrl = String.fromEnvironment('UPDATE_URL');
const _ch = MethodChannel('fawri/update');

const _sigMsg =
    'لا يمكن تحديث التطبيق فوق النسخة المثبتة لأن توقيع الإصدار الجديد يختلف عن توقيع النسخة الحالية.\nيلزم مرة واحدة فقط: حذف النسخة القديمة ثم تثبيت الجديدة، وبعدها تعمل التحديثات القادمة تلقائيًا.';

class UpdateInfo {
  final int code, minCode, size;
  final String name, apkUrl, sha256, date, package;
  final bool mandatory;
  final List<String> notes;
  const UpdateInfo({required this.code, required this.minCode, required this.size, required this.name, required this.apkUrl, required this.sha256, required this.date, required this.package, required this.mandatory, required this.notes});

  static UpdateInfo? fromJson(Map j) {
    int i(dynamic v) => int.tryParse('$v') ?? 0;
    final code = i(j['versionCode']);
    final url = '${j['apkUrl'] ?? ''}'.trim();
    if (code <= 0 || url.isEmpty) return null;
    final n = j['releaseNotes'] ?? j['notes'];
    return UpdateInfo(
      code: code,
      minCode: i(j['minVersionCode']),
      size: i(j['size'] ?? j['sizeBytes']),
      name: '${j['versionName'] ?? code}',
      apkUrl: url,
      sha256: '${j['sha256'] ?? ''}'.toLowerCase().trim(),
      date: '${j['publishedAt'] ?? ''}',
      package: '${j['package'] ?? ''}',
      mandatory: j['mandatory'] == true || '${j['mandatory']}'.toLowerCase() == 'true',
      notes: n is List ? n.map((e) => '$e').where((e) => e.trim().isNotEmpty).toList() : (n is String && n.trim().isNotEmpty ? [n] : <String>[]),
    );
  }
}

class Updater {
  static bool _busy = false;

  static Future<({UpdateInfo u, bool mandatory})?> check() async {
    if (!kUpdateUrl.startsWith('https://')) return null;
    try {
      final own = Map<String, dynamic>.from(await _ch.invokeMethod('ownVersion') as Map);
      final r = await http.get(Uri.parse(kUpdateUrl), headers: const {'Cache-Control': 'no-cache'}).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (j is! Map) return null;
      final u = UpdateInfo.fromJson(j);
      if (u == null || !u.apkUrl.startsWith('https://')) return null;
      if (u.package.isNotEmpty && u.package != own['package']) return null;
      final cur = (own['versionCode'] as num).toInt();
      if (u.code <= cur) return null;
      return (u: u, mandatory: u.mandatory || cur < u.minCode);
    } catch (_) {
      return null; // offline / no release yet / any problem: stay silent, the app keeps working
    }
  }

  static Future<void> checkOnStart() async {
    if (_busy) return;
    _busy = true;
    try {
      await Future.delayed(const Duration(seconds: 2));
      final r = await check();
      if (r == null) return;
      BuildContext? ctx;
      for (var i = 0; i < 20 && ctx == null; i++) {
        ctx = navKey.currentContext;
        if (ctx == null) await Future.delayed(const Duration(milliseconds: 500));
      }
      if (ctx == null || !ctx.mounted) return;
      await showDialog(context: ctx, barrierDismissible: !r.mandatory, builder: (_) => UpdateDialog(u: r.u, mandatory: r.mandatory));
    } finally {
      _busy = false;
    }
  }
}

enum _St { idle, downloading, verifying, permission, installing, error }

class UpdateDialog extends StatefulWidget {
  final UpdateInfo u;
  final bool mandatory;
  const UpdateDialog({super.key, required this.u, required this.mandatory});
  @override
  State<UpdateDialog> createState() => _UpdS();
}

class _UpdS extends State<UpdateDialog> {
  _St st = _St.idle;
  double prog = 0;
  int got = 0, total = 0, _lastPct = -1;
  String? err;
  bool sigProblem = false, cancelled = false;
  File? apk;
  http.Client? client;

  @override
  void initState() {
    super.initState();
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'installResult' && mounted) {
        final a = Map<String, dynamic>.from(call.arguments as Map);
        final s = (a['status'] as num?)?.toInt() ?? 0;
        if (s == 3) {
          setState(() => st = _St.idle); // user cancelled the system installer
          return;
        }
        setState(() {
          st = _St.error;
          sigProblem = s == 7;
          err = s == 7 ? _sigMsg : (s == 6 ? 'لا توجد مساحة كافية لتثبيت التحديث.' : 'تعذّر تثبيت التحديث (${a['message']}).');
        });
      }
    });
  }

  @override
  void dispose() {
    cancelled = true;
    client?.close();
    _ch.setMethodCallHandler(null);
    super.dispose();
  }

  String _mb(num n) => (n / 1048576).toStringAsFixed(1);

  String _msg(Object e) {
    if (e is String) return e;
    if (e is SocketException) return 'تعذّر الاتصال بالإنترنت أثناء التنزيل.';
    if (e is TimeoutException) return 'انقطع الاتصال أثناء التنزيل، حاول مرة أخرى.';
    return 'حدث خطأ غير متوقع: $e';
  }

  Future<void> start() async {
    cancelled = false;
    setState(() { st = _St.downloading; err = null; sigProblem = false; prog = 0; got = 0; total = 0; _lastPct = -1; });
    File? f;
    try {
      if (!widget.u.apkUrl.startsWith('https://')) throw 'رابط التحديث غير آمن، لن يتم التنزيل.';
      final dir = await _ch.invokeMethod('cacheDir') as String;
      f = File('$dir/fawri_update_${widget.u.code}.apk');
      if (await f.exists()) await f.delete();
      client = http.Client();
      final resp = await client!.send(http.Request('GET', Uri.parse(widget.u.apkUrl))).timeout(const Duration(seconds: 30));
      if (resp.statusCode != 200) throw 'تعذّر تنزيل الملف (رمز ${resp.statusCode}).';
      final expected = resp.contentLength;
      total = expected ?? widget.u.size;
      final sink = f.openWrite();
      try {
        await for (final chunk in resp.stream.timeout(const Duration(seconds: 30))) {
          if (cancelled) throw 'cancel';
          sink.add(chunk);
          got += chunk.length;
          final pct = total > 0 ? (got * 100 ~/ total) : 0;
          if (mounted && pct != _lastPct) {
            _lastPct = pct;
            setState(() => prog = total > 0 ? (got / total).clamp(0.0, 1.0) : 0);
          }
        }
      } finally {
        await sink.close();
      }
      await _verify(f, expected);
    } catch (e) {
      try {
        if (f != null && st != _St.installing && st != _St.permission && await f.exists()) await f.delete();
      } catch (_) {}
      if (!mounted) return;
      if (cancelled) {
        setState(() => st = _St.idle);
      } else {
        setState(() { st = _St.error; err = _msg(e); });
      }
    } finally {
      client?.close();
      client = null;
    }
  }

  Future<void> _verify(File f, int? expected) async {
    if (mounted) setState(() => st = _St.verifying);
    final len = await f.length();
    if (expected != null && expected > 0 && len != expected) throw 'الملف المُنزَّل غير مكتمل، حاول مرة أخرى.';
    if (widget.u.sha256.isEmpty) throw 'ملف التحديث لا يحتوي على بصمة تحقق، لذلك لن يتم تثبيته.';
    final d = await sha256.bind(f.openRead()).first;
    if (d.toString() != widget.u.sha256) throw 'فشل التحقق من سلامة الملف (البصمة غير مطابقة)، لن يتم تثبيته.';
    final own = Map<String, dynamic>.from(await _ch.invokeMethod('ownVersion') as Map);
    final info = Map<String, dynamic>.from(await _ch.invokeMethod('apkInfo', {'path': f.path}) as Map);
    if (info['ok'] != true) throw 'ملف التحديث تالف أو غير صالح.';
    if (info['package'] != own['package']) throw 'ملف التحديث يخص تطبيقًا آخر، لن يتم تثبيته.';
    if ((info['versionCode'] as num).toInt() != widget.u.code) throw 'رقم إصدار الملف لا يطابق المعلن، لن يتم تثبيته.';
    final a = info['cert'], b = own['cert'];
    if (a != null && b != null && a != b) {
      sigProblem = true;
      throw _sigMsg;
    }
    apk = f;
    await _install();
  }

  Future<void> _install() async {
    final ok = await _ch.invokeMethod('canInstall') == true;
    if (!ok) {
      if (mounted) setState(() => st = _St.permission);
      return;
    }
    if (mounted) setState(() => st = _St.installing);
    await _ch.invokeMethod('install', {'path': apk!.path});
  }

  Future<void> _resume() async {
    try {
      await _install();
    } catch (e) {
      if (mounted) setState(() { st = _St.error; err = _msg(e); });
    }
  }

  @override
  Widget build(BuildContext c) {
    final u = widget.u;
    final busy = st == _St.downloading || st == _St.verifying;
    final hint = Theme.of(c).hintColor;
    Widget body;
    switch (st) {
      case _St.downloading:
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('جارٍ التنزيل... ${(prog * 100).floor()}%', style: const TextStyle(fontWeight: FontWeight.w800))),
            if (total > 0) Text('${_mb(got)} / ${_mb(total)} م.ب', style: TextStyle(fontSize: 12, color: hint)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: total > 0 ? prog : null, minHeight: 10, color: kViolet)),
          const SizedBox(height: 6),
          Text('لا تغلق التطبيق أثناء التنزيل.', style: TextStyle(fontSize: 12, color: hint)),
        ]);
      case _St.verifying:
        body = const Row(children: [SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)), SizedBox(width: 12), Expanded(child: Text('جارٍ التحقق من سلامة الملف...', style: TextStyle(fontWeight: FontWeight.w700)))]);
      case _St.permission:
        body = const Text('لتثبيت التحديث، اسمح لتطبيق فوري بتثبيت التطبيقات من الإعدادات، ثم ارجع واضغط «متابعة التثبيت».', style: TextStyle(height: 1.6));
      case _St.installing:
        body = const Text('اكتمل التنزيل والتحقق. ستظهر الآن شاشة التثبيت الرسمية من أندرويد، اضغط «تحديث» أو «تثبيت». بياناتك وإعداداتك ستبقى كما هي.', style: TextStyle(height: 1.6, fontWeight: FontWeight.w600));
      case _St.error:
        body = Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: kRed.withOpacity(.1), borderRadius: BorderRadius.circular(14)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.error_outline_rounded, color: kRed, size: 20), const SizedBox(width: 8), Expanded(child: Text(err ?? 'حدث خطأ', style: const TextStyle(color: kRed, height: 1.5)))]),
        );
      case _St.idle:
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('مميزات التحديث', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          if (u.notes.isEmpty) const Text('تحسينات وإصلاحات عامة.') else for (final n in u.notes) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.check_circle_rounded, color: kGreen, size: 18), const SizedBox(width: 8), Expanded(child: Text(n, style: const TextStyle(height: 1.5)))])),
        ]);
    }
    final actions = <Widget>[];
    switch (st) {
      case _St.idle:
        actions.add(GradBtn(label: 'تحديث الآن', icon: Icons.system_update_rounded, onTap: start));
        if (!widget.mandatory) actions.add(TextButton(onPressed: () => Navigator.pop(c), child: const Text('لاحقًا')));
      case _St.downloading:
        if (!widget.mandatory) actions.add(TextButton(onPressed: () { cancelled = true; client?.close(); }, child: const Text('إلغاء التنزيل')));
      case _St.permission:
        actions.add(GradBtn(label: 'فتح إعدادات السماح', icon: Icons.settings_rounded, onTap: () => _ch.invokeMethod('openInstallSettings')));
        actions.add(const SizedBox(height: 8));
        actions.add(OutlinedButton(onPressed: _resume, child: const Text('متابعة التثبيت')));
      case _St.installing:
        if (!widget.mandatory) actions.add(TextButton(onPressed: () => Navigator.pop(c), child: const Text('إغلاق')));
      case _St.error:
        if (!sigProblem) actions.add(GradBtn(label: 'إعادة المحاولة', icon: Icons.refresh_rounded, onTap: start));
        if (!widget.mandatory) actions.add(TextButton(onPressed: () => Navigator.pop(c), child: const Text('إغلاق')));
      case _St.verifying:
        break;
    }
    return PopScope(
      canPop: !widget.mandatory && !busy,
      child: Dialog(
        insetPadding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .86),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF0B0709), Color(0xFF3A0A1E), kViolet]), border: Border(bottom: BorderSide(color: kAmber.withOpacity(.5)))),
              child: Column(children: [
                Image.asset('assets/logo.png', width: 70, height: 70),
                const SizedBox(height: 8),
                const Text('تحديث جديد متاح', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('الإصدار ${u.name}', style: const TextStyle(color: kAmber, fontWeight: FontWeight.w700)),
              ]),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    Pill(widget.mandatory ? 'تحديث إلزامي' : 'تحديث اختياري', widget.mandatory ? kRed : kGreen),
                    if (u.size > 0) Pill('${_mb(u.size)} م.ب', kViolet),
                    if (u.date.isNotEmpty) Pill(u.date, const Color(0xFF607D8B)),
                  ]),
                  if (widget.mandatory && st == _St.idle) Padding(padding: const EdgeInsets.only(top: 10), child: Text('هذا التحديث مطلوب لمتابعة استخدام التطبيق.', style: TextStyle(fontSize: 12, color: hint))),
                  const SizedBox(height: 14),
                  body,
                ]),
              ),
            ),
            if (actions.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 14), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: actions)),
          ]),
        ),
      ),
    );
  }
}
