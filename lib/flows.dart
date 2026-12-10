import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'ops.dart';
import 'main.dart' show kViolet, norm, ListPage, me, client, loadMe, ask;
import 'ui.dart';

Widget _card(BuildContext c, Widget child, {EdgeInsets? pad}) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: pad ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Theme.of(c).colorScheme.surface, borderRadius: BorderRadius.circular(22), boxShadow: [BoxShadow(color: kViolet.withOpacity(.06), blurRadius: 12, offset: const Offset(0, 4))]),
      child: child,
    );

Widget _row(String k, String v, {bool bold = false, Color? col}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Text(k, style: const TextStyle(fontSize: 13)),
        const Spacer(),
        Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: bold ? 17 : 14, color: col)),
      ]),
    );

// ---------- subscriber profile ----------
class UserPage extends StatefulWidget {
  final Map<String, dynamic> m;
  const UserPage({super.key, required this.m});
  @override
  State<UserPage> createState() => _UserS();
}

class _UserS extends State<UserPage> {
  late Map<String, dynamic> d = widget.m;
  bool loading = true, showPw = false;
  String? err;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<Map<String, dynamic>?> _g(String path, bool report) async {
    try {
      final j = await Api.req(path, post: false);
      final x = j['data'] ?? j['overViewData'] ?? j;
      return x is Map ? Map<String, dynamic>.from(x) : null;
    } catch (e) {
      if (report) err = '$e';
      return null;
    }
  }

  Future<void> load() async {
    final id = widget.m['id'];
    final r = await Future.wait([_g('user/overview/$id', true), _g('user/$id', false)]);
    d = {...widget.m, ...?r[1], ...?r[0]};
    if (r[0] != null) err = null;
    if (mounted) setState(() => loading = false);
  }

  Widget _tile(IconData ic, String t, String v) => Expanded(
        child: Container(
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: kViolet.withOpacity(.08), borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(ic, color: kViolet, size: 20),
            const SizedBox(height: 8),
            Text(v, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text(t, style: const TextStyle(fontSize: 12)),
          ]),
        ),
      );

  Widget _info(IconData ic, String k, String v, {Widget? trailing}) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Container(width: 38, height: 38, decoration: BoxDecoration(color: kViolet.withOpacity(.1), borderRadius: BorderRadius.circular(12)), child: Icon(ic, color: kViolet, size: 19)),
        title: Text(k, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
        subtitle: Text(v, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        trailing: trailing,
      );

  @override
  Widget build(BuildContext c) {
    final ex = expiryInfo(d);
    final id = d['id'];
    final infos = <(IconData, String, String, String)>[
      (Icons.pin_rounded, 'رقم الكرت (PIN)', 'pin', ''),
      (Icons.confirmation_number_rounded, 'السيريال', 'serialnumber', ''),
      (Icons.event_available_rounded, 'تاريخ استخدام الكرت', 'used_at', ''),
      (Icons.phone_rounded, 'الهاتف', 'phone', ''),
      (Icons.location_on_rounded, 'العنوان', 'address', ''),
      (Icons.email_rounded, 'البريد', 'email', ''),
      (Icons.badge_rounded, 'رقم العقد', 'contract_id', ''),
      (Icons.storefront_rounded, 'نقطة البيع', 'parent_username', ''),
      (Icons.wifi_tethering_rounded, 'آخر اتصال', 'last_online', ''),
      (Icons.event_rounded, 'تاريخ الإنشاء', 'created_at', ''),
    ].where((e) => d[e.$3] != null && '${d[e.$3]}'.isNotEmpty).toList();
    final usage = <(IconData, String, String)>[
      if (d['remaining_rx'] != null) (Icons.south_rounded, 'تحميل متبقٍ', bytesTxt(d['remaining_rx'])),
      if (d['remaining_tx'] != null) (Icons.north_rounded, 'رفع متبقٍ', bytesTxt(d['remaining_tx'])),
      if (d['remaining_rxtx'] != null) (Icons.swap_vert_rounded, 'الإجمالي المتبقي', bytesTxt(d['remaining_rxtx'])),
      if (d['remaining_uptime'] != null) (Icons.timer_rounded, 'الوقت المتبقي', '${d['remaining_uptime']}'),
    ];
    return Scaffold(
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(flex: 3, child: GradBtn(label: 'تفعيل / تجديد', icon: Icons.bolt_rounded, onTap: can('prm_users_activate') ? () => Navigator.push(c, MaterialPageRoute(builder: (_) => ActivatePage(m: d))).then((_) => load()) : null)),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: GradBtn(label: 'شحن رصيد', icon: Icons.add_card_rounded, colors: const [Color(0xFF0B0709), Color(0xFF3A2A30)], onTap: () => moneyFlow(c, d, false))),
          ]),
        ),
      ),
      body: ListView(padding: EdgeInsets.zero, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF3A0A1E), kViolet, Color(0xFFA32A56)], begin: Alignment.topRight, end: Alignment.bottomLeft), borderRadius: BorderRadius.vertical(bottom: Radius.circular(36))),
          child: SafeArea(
            child: Column(children: [
              Row(children: [
                IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white)),
                const Spacer(),
                IconButton(onPressed: () { setState(() => loading = true); load(); }, icon: const Icon(Icons.refresh_rounded, color: Colors.white)),
              ]),
              CircleAvatar(radius: 40, backgroundColor: Colors.white24, child: Text(nameOf(d).characters.first.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800))),
              const SizedBox(height: 10),
              Text(nameOf(d), style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              Text('${d['username'] ?? ''}', textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                if (d['profile_name'] != null) Pill('${d['profile_name']}', Colors.white),
                if (d['profile_name'] != null) sysTag('${d['profile_name']}'),
                if (ex != null) Pill(ex.$1, ex.$3 < 0 ? const Color(0xFFFFB4B4) : Colors.white),
              ]),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white.withOpacity(.16), borderRadius: BorderRadius.circular(22)),
                child: Row(children: [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(ex == null ? '-' : '${ex.$3 < 0 ? 0 : ex.$3}', style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, height: 1)),
                    const Text('يوم متبقٍ', style: TextStyle(color: Colors.white70)),
                  ]),
                  const Spacer(),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    const Text('تاريخ الانتهاء', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    Text('${d['expiration'] ?? '-'}', textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    if (d['balance'] != null) ...[const SizedBox(height: 6), Text('الرصيد: ${money(d['balance'])}', style: const TextStyle(color: Colors.white))],
                  ]),
                ]),
              ),
            ]),
          ),
        ),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (err != null) _card(c, Text(err!, style: const TextStyle(color: kRed))),
            _card(c, Row(children: [
              Container(width: 52, height: 52, decoration: BoxDecoration(color: kGreen.withOpacity(.14), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.account_balance_wallet_rounded, color: kGreen, size: 28)),
              const SizedBox(width: 14),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('رصيد الحساب', style: TextStyle(fontSize: 13)),
                Text(money(d['balance'] ?? 0), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              ]),
            ])),
            if (can('prm_users_change_profile'))
              _card(c, ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: kViolet.withOpacity(.12), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.swap_horiz_rounded, color: kViolet)),
                title: const Text('تغيير الباقة', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(subActive(d) ? 'غير متاح: الاشتراك نشط وفعّال' : 'الباقة الحالية: ${d['profile_name'] ?? '-'}', style: TextStyle(fontSize: 12, color: subActive(d) ? kRed : null)),
                trailing: Icon(subActive(d) ? Icons.lock_rounded : Icons.chevron_left_rounded, color: subActive(d) ? kRed : null),
                onTap: () {
                  if (subActive(d)) {
                    showDialog(context: c, builder: (x) => AlertDialog(icon: const Icon(Icons.lock_rounded, color: kRed, size: 36), title: const Text('لا يمكن تغيير الباقة'), content: const Text('حساب المشترك نشط وفعّال، ولا يمكن تغيير الباقة أثناء فعالية الاشتراك.\nيمكن تغييرها بعد انتهاء الاشتراك.'), actions: [FilledButton(onPressed: () => Navigator.pop(x), child: const Text('حسنًا'))]));
                    return;
                  }
                  Navigator.push(c, MaterialPageRoute(builder: (_) => ChangeProfilePage(m: d))).then((_) => load());
                },
              ), pad: const EdgeInsets.symmetric(horizontal: 16)),
            if (usage.isNotEmpty) ...[
              const Text('الاستهلاك المتبقي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              for (var k = 0; k < usage.length; k += 2) Row(children: [_tile(usage[k].$1, usage[k].$2, usage[k].$3), if (k + 1 < usage.length) _tile(usage[k + 1].$1, usage[k + 1].$2, usage[k + 1].$3) else const Expanded(child: SizedBox())]),
              const SizedBox(height: 14),
            ],
            if (infos.isNotEmpty || d['password'] != null) ...[
              const Text('معلومات المشترك', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              _card(c, Column(children: [
                for (final e in infos) _info(e.$1, e.$2, '${d[e.$3]}'),
                if (d['password'] != null)
                  _info(Icons.key_rounded, 'كلمة المرور', showPw ? '${d['password']}' : '••••••••', trailing: IconButton(icon: Icon(showPw ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => showPw = !showPw))),
              ]), pad: const EdgeInsets.symmetric(horizontal: 16, vertical: 6)),
            ],
            _card(c, Theme(
              data: Theme.of(c).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                leading: const Icon(Icons.dataset_rounded, color: kViolet),
                title: const Text('جميع بيانات الحساب', style: TextStyle(fontWeight: FontWeight.w700)),
                children: [
                  for (final e in d.entries.where((e) => e.value != null && e.value is! Map && e.value is! List && '${e.value}'.isNotEmpty))
                    ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(lbl(e.key), style: TextStyle(fontSize: 12, color: Theme.of(c).hintColor)), subtitle: Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.w600))),
                ],
              ),
            ), pad: const EdgeInsets.symmetric(horizontal: 16)),
            _card(c, Column(children: [
              ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.wifi_find_rounded, color: kViolet), title: const Text('سجل الجلسات', style: TextStyle(fontWeight: FontWeight.w700)), trailing: const Icon(Icons.chevron_left_rounded), onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => ListPage(title: 'الجلسات', path: 'index/UserSessions/$id', back: true)))),
              const Divider(height: 1),
              ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.history_rounded, color: kViolet), title: const Text('سجل العمليات', style: TextStyle(fontWeight: FontWeight.w700)), trailing: const Icon(Icons.chevron_left_rounded), onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => ListPage(title: 'السجل', path: 'index/UserHistory/$id', back: true)))),
            ]), pad: const EdgeInsets.symmetric(horizontal: 16)),
          ]),
        ),
      ]),
    );
  }
}

// ---------- activation wizard ----------
class ActivatePage extends StatefulWidget {
  final Map m;
  const ActivatePage({super.key, required this.m});
  @override
  State<ActivatePage> createState() => _ActS();
}

class _ActS extends State<ActivatePage> {
  Map<String, dynamic>? d;
  String? err;
  bool busy = false, invoice = true;
  String method = 'credit';
  int qty = 1;
  final pin = TextEditingController(), com = TextEditingController(), got = TextEditingController();
  final all = const [
    ('credit', Icons.account_balance_wallet_rounded, 'prm_users_activate_credit'),
    ('user_balance', Icons.person_rounded, 'prm_users_activate_user_balance'),
    ('reward_points', Icons.stars_rounded, 'prm_users_reward_points'),
    ('card', Icons.credit_card_rounded, 'prm_users_activate_card'),
  ];

  List<(String, IconData, String)> get methods {
    final l = all.where((e) => can(e.$3)).toList();
    return l.isEmpty ? [all.first] : l;
  }

  num get rate => nv(client['discount_rate']);
  num get units => nv(d?['units']) > 0 ? nv(d?['units']) : 1;
  num get unit => nv(d?['unit_price']);
  num get reqPer {
    final r = nv(d?['n_required_amount']) > 0 ? nv(d?['n_required_amount']) : nv(d?['required_amount']);
    return r / units;
  }

  num get orig => (unit > 0 ? unit : reqPer) * qty;
  bool get serverDisc => unit > 0 && reqPer > 0 && reqPer < unit - 0.5;
  num get net => serverDisc ? reqPer * qty : (rate > 0 ? orig * (1 - rate / 100) : orig);
  num get disc => orig - net;
  num get retail {
    final u = nv(d?['user_price']);
    return u > 0 ? u / units * qty : orig;
  }

  num get mgr => d?['manager_balance'] != null ? nv(d?['manager_balance']) : nv(client['balance']);
  num get ubal => nv(d?['user_balance']);
  num get pts => d?['reward_points_balance'] != null ? nv(d?['reward_points_balance']) : nv(client['reward_points']);
  num get needPts => nv(d?['required_points']) / units * qty;

  ({String bal, String need, bool ok, num balN, num needN, bool pts}) info(String id) {
    switch (id) {
      case 'user_balance':
        return (bal: money(ubal), need: money(retail), ok: ubal >= retail - .01, balN: ubal, needN: retail, pts: false);
      case 'reward_points':
        return (bal: '${fmt(pts)} نقطة', need: '${fmt(needPts)} نقطة', ok: needPts > 0 && pts >= needPts, balN: pts, needN: needPts, pts: true);
      case 'card':
        return (bal: 'برقم كرت الشحن', need: money(net), ok: true, balN: 0, needN: net, pts: false);
      default:
        return (bal: money(mgr), need: money(net), ok: mgr >= net - .01, balN: mgr, needN: net, pts: false);
    }
  }

  @override
  void initState() {
    super.initState();
    method = methods.first.$1;
    load();
  }

  void _syncGot() => got.text = '${retail == retail.roundToDouble() ? retail.toInt() : retail}';

  Future<void> load() async {
    try {
      final j = await Api.req('user/activationData/${widget.m['id']}', post: false);
      d = Map<String, dynamic>.from((j['data'] ?? j) as Map);
      _syncGot();
    } catch (e) {
      err = '$e';
    }
    if (mounted) setState(() {});
  }

  void setQty(int v) {
    if (v < 1) return;
    setState(() { qty = v; _syncGot(); });
  }

  Future<void> confirm() async {
    final inf = info(method);
    final collected = num.tryParse(norm(got.text)) ?? 0;
    final aft = inf.balN - inf.needN;
    final ask1 = 'المشترك: ${nameOf(widget.m)}\nالباقة: ${d?['profile_name'] ?? '-'} × $qty\nطريقة الدفع: ${methodNames[method] ?? method}\nالمطلوب: ${inf.need}${method != 'card' ? '\nالرصيد بعد العملية: ${inf.pts ? '${fmt(aft)} نقطة' : money(aft)}' : ''}${method == 'credit' && collected > net ? '\nربحك من العملية: ${money(collected - net)}' : ''}';
    if (!await ask(context, 'تأكيد التفعيل', 'هل تريد تفعيل الاشتراك التالي؟\n\n$ask1', yes: 'تأكيد التفعيل') || !mounted) return;
    setState(() { busy = true; err = null; });
    try {
      final before = mgr;
      final body = {
        'method': method,
        'user_id': widget.m['id'],
        'comments': com.text,
        'issue_invoice': invoice,
        'reward_points': method == 'reward_points' ? needPts : 0,
        'money_collected': num.tryParse(norm(got.text)) ?? 0,
        'activation_units': qty,
        'user_price': d?['user_price'] ?? retail,
        'transaction_id': '${DateTime.now().millisecondsSinceEpoch}',
        if (method == 'card') 'pin': norm(pin.text),
      };
      final j = await Api.req('user/activate', body: body);
      num? after;
      try {
        await loadMe();
        after = nv(client['balance']);
      } catch (_) {}
      final deducted = method == 'credit' && after != null ? before - after : null;
      final profitA = method == 'credit' ? collected - (deducted ?? net) : 0;
      final name = nameOf(widget.m);
      await Ops.add({
        'type': 'activate', 'name': name, 'username': '${widget.m['username'] ?? ''}', 'profile': '${d?['profile_name'] ?? ''}', 'qty': qty,
        'method': method, 'orig': orig, 'rate': rate, 'discount': disc, 'net': net, 'retail': retail, 'points': method == 'reward_points' ? needPts : null,
        'deducted': deducted, 'profit': profitA > 0 ? profitA : null, 'before': method == 'credit' ? before : null, 'after': method == 'credit' ? after : null,
      });
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ReceiptPage(title: 'تم التفعيل بنجاح', sub: '${j['message'] ?? ''}', rows: [
            ('المشترك', name),
            ('الباقة', '${d?['profile_name'] ?? '-'}'),
            ('عدد الفترات', '$qty'),
            ('طريقة الدفع', methodNames[method] ?? method),
            if (method == 'credit') ...[
              ('السعر الأصلي', money(orig)),
              if (rate > 0) ('خصم نقطة البيع ${fmt(rate)}%', '- ${money(disc)}'),
              ('المخصوم من رصيدك', money(deducted ?? net)),
              if (profitA > 0) ('ربحك من العملية', money(profitA)),
              if (after != null) ('رصيدك الآن', money(after)),
            ] else
              ('المبلغ', inf.need),
            ('الوقت', DateTime.now().toString().substring(0, 16)),
          ])));
    } catch (e) {
      if (mounted) setState(() => err = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _method(String id, IconData ic) {
    final i = info(id), sel = method == id;
    final col = id == 'card' || i.ok ? kGreen : kRed;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: sel ? kViolet.withOpacity(.1) : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() => method = id),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: sel ? const Color(0xFFD4AF37) : Colors.transparent, width: 1.6)),
            child: Row(children: [
              Container(width: 44, height: 44, decoration: BoxDecoration(color: kViolet.withOpacity(.12), borderRadius: BorderRadius.circular(14)), child: Icon(ic, color: kViolet)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(methodNames[id] ?? id, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(id == 'card' ? i.bal : 'الرصيد: ${i.bal}', style: const TextStyle(fontSize: 12)),
              ])),
              if (id != 'card') Pill(i.ok ? 'كافٍ' : 'غير كافٍ', col),
              const SizedBox(width: 6),
              Icon(sel ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: sel ? kViolet : Theme.of(context).hintColor),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final inf = info(method);
    final isCredit = method == 'credit' || method == 'card';
    final after = inf.balN - inf.needN;
    final btn = inf.pts ? inf.need : (method == 'user_balance' ? money(retail) : money(net));
    return Scaffold(
      appBar: AppBar(title: const Text('تفعيل / تجديد', style: TextStyle(fontWeight: FontWeight.w800))),
      bottomNavigationBar: d == null ? null : SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: GradBtn(label: 'تأكيد التفعيل • $btn', icon: Icons.check_circle_rounded, busy: busy, onTap: busy ? null : confirm),
        ),
      ),
      body: d == null
          ? Center(child: err == null ? const CircularProgressIndicator() : Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(err!, textAlign: TextAlign.center), const SizedBox(height: 12), FilledButton(onPressed: () { setState(() => err = null); load(); }, child: const Text('إعادة المحاولة'))])))
          : ListView(padding: const EdgeInsets.all(16), children: [
              _card(c, Row(children: [
                CircleAvatar(radius: 24, backgroundColor: kViolet.withOpacity(.14), child: Text(nameOf(widget.m).characters.first.toUpperCase(), style: const TextStyle(color: kViolet, fontWeight: FontWeight.w800, fontSize: 18))),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nameOf(widget.m), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text('ينتهي حاليًا: ${d?['user_expiration'] ?? widget.m['expiration'] ?? '-'}', style: const TextStyle(fontSize: 12)),
                ])),
              ])),
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF0B0709), Color(0xFF3A0A1E), kViolet]), border: Border.all(color: const Color(0xFFD4AF37).withOpacity(.5)), borderRadius: BorderRadius.circular(24)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('الباقة', style: TextStyle(color: Colors.white70)),
                  Text('${d?['profile_name'] ?? '-'}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                  if ('${d?['profile_description'] ?? ''}'.isNotEmpty) Text('${d?['profile_description']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, children: [
                    if (d?['profile_duration'] != null) Pill('المدة: ${d?['profile_duration']}', Colors.white),
                    if (d?['profile_traffic'] != null) Pill('الاستهلاك: ${bytesTxt(d?['profile_traffic'])}', Colors.white),
                  ]),
                ]),
              ),
              _card(c, Row(children: [
                const Text('عدد الفترات', style: TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton.filledTonal(onPressed: () => setQty(qty - 1), icon: const Icon(Icons.remove_rounded)),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text('$qty', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
                IconButton.filledTonal(onPressed: () => setQty(qty + 1), icon: const Icon(Icons.add_rounded)),
              ])),
              const Text('اختر طريقة الدفع', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final e in methods) _method(e.$1, e.$2),
              if (method == 'card') ...[const SizedBox(height: 4), TextField(controller: pin, keyboardType: TextInputType.number, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رقم الكرت (PIN)', prefixIcon: Icon(Icons.pin_rounded))), const SizedBox(height: 8)],
              const SizedBox(height: 4),
              _card(c, Column(children: [
                if (isCredit) ...[
                  _row('السعر الأصلي', money(orig)),
                  _row('نسبة خصم نقطة البيع', '${fmt(rate)}%', col: rate > 0 ? kGreen : null),
                  if (rate > 0 || disc > 0.5) _row('قيمة الخصم', '- ${money(disc)}', col: kGreen),
                  if (nv(d?['vat']) > 0) _row('الضريبة', money(d?['vat'])),
                ] else
                  _row(inf.pts ? 'النقاط المطلوبة' : 'سعر الاشتراك للمشترك', inf.need),
                const Divider(),
                _row(isCredit ? 'المطلوب من رصيدك' : 'المطلوب', inf.need, bold: true, col: kViolet),
                if (method == 'credit' && (num.tryParse(norm(got.text)) ?? 0) > net) _row('ربحك من العملية', money((num.tryParse(norm(got.text)) ?? 0) - net), col: kGreen),
                if (method != 'card') ...[
                  _row('الرصيد المتاح', inf.bal),
                  _row('الرصيد بعد العملية', inf.pts ? '${fmt(after)} نقطة' : money(after), col: after < -0.01 ? kRed : kGreen),
                ],
              ])),
              if (method == 'credit' && !serverDisc && rate > 0) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('تم احتساب خصم نقطة البيع تلقائيًا، وسيظهر المبلغ الفعلي المخصوم في الإيصال.', style: TextStyle(fontSize: 12, color: Theme.of(c).hintColor))),
              if (method != 'card' && !inf.ok) _card(c, const Row(children: [Icon(Icons.warning_amber_rounded, color: kRed), SizedBox(width: 8), Expanded(child: Text('الرصيد غير كافٍ بهذه الطريقة، اختر طريقة أخرى.', style: TextStyle(color: kRed)))])),
              TextField(controller: got, onChanged: (_) => setState(() {}), keyboardType: TextInputType.number, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'المبلغ المستلم من المشترك', prefixIcon: Icon(Icons.payments_rounded))),
              const SizedBox(height: 12),
              TextField(controller: com, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', prefixIcon: Icon(Icons.notes_rounded))),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('إصدار فاتورة'), value: invoice, onChanged: (v) => setState(() => invoice = v)),
              if (err != null) Text(err!, style: const TextStyle(color: kRed)),
              const SizedBox(height: 20),
            ]),
    );
  }
}

// ---------- deposit to a subscriber ----------
Future<void> moneyFlow(BuildContext c, Map m, bool debt) => Navigator.push(c, MaterialPageRoute(builder: (_) => DepositPage(m: m)));

class DepositPage extends StatefulWidget {
  final Map m;
  const DepositPage({super.key, required this.m});
  @override
  State<DepositPage> createState() => _DepS();
}

class _DepS extends State<DepositPage> {
  num? subBal;
  bool loadingBal = true, busy = false;
  String? err;
  final amt = TextEditingController(), note = TextEditingController();

  num get amount => nv(norm(amt.text));
  num get rate => nv(client['discount_rate']);
  num get fee => 0;
  num get collect => amount;

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    amt.addListener(_r);
    loadBal();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<num?> _bal() async {
    try {
      final j = await Api.req('user/overview/${widget.m['id']}', post: false);
      final x = j['data'] ?? j['overViewData'] ?? j;
      return x is Map && x['balance'] != null ? nv(x['balance']) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> loadBal() async {
    subBal = await _bal() ?? (widget.m['balance'] != null ? nv(widget.m['balance']) : null);
    if (mounted) setState(() => loadingBal = false);
  }

  Future<void> go() async {
    if (amount <= 0) {
      setState(() => err = 'أدخل مبلغًا صحيحًا');
      return;
    }
    final txt = 'شحن ${money(amount)} لحساب ${nameOf(widget.m)}\n\nرصيد المشترك الآن: ${subBal == null ? '-' : money(subBal)}${subBal != null ? '\nرصيده بعد الشحن: ${money(subBal! + amount)}' : ''}\n\nاستلم من العميل: ${money(amount)}${fee > 0 ? '\nعمولتك المستحقة: ${money(fee)} (نسبة الإدارة ${fmt(rate)}%)' : ''}';
    if (!await ask(context, 'تأكيد الشحن', txt, yes: 'شحن') || !mounted) return;
    setState(() { busy = true; err = null; });
    try {
      final mBefore = nv(client['balance']);
      final sBefore = subBal;
      final body = {'user_id': widget.m['id'], 'user_username': widget.m['username'], 'username': widget.m['username'], 'amount': amount, 'comment': note.text, 'transaction_id': '${DateTime.now().millisecondsSinceEpoch}'};
      final j = await Api.req('user/deposit', body: body);
      final sAfter = await _bal() ?? (sBefore != null ? sBefore + amount : null);
      num? mAfter;
      try {
        await loadMe();
        mAfter = nv(client['balance']);
      } catch (_) {}
      final name = nameOf(widget.m);
      final f = fee, col = collect;
      await Ops.add({'type': 'deposit', 'name': name, 'username': '${widget.m['username'] ?? ''}', 'amount': amount, 'fee': f > 0 ? f : null, 'collect': col, 'subBefore': sBefore, 'subAfter': sAfter, 'before': mBefore, 'after': mAfter, 'note': note.text.isEmpty ? null : note.text});
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ReceiptPage(title: 'تم شحن الرصيد', sub: '${j['message'] ?? ''}', rows: [
            ('المشترك', name),
            ('المبلغ المشحون', money(amount)),
            ('المستلم من العميل', money(col)),
            if (f > 0) ('عمولتك المستحقة', money(f)),
            if (sBefore != null) ('رصيد المشترك قبل', money(sBefore)),
            if (sAfter != null) ('رصيد المشترك الآن', money(sAfter)),
            if (mAfter != null) ('رصيدك الآن', money(mAfter)),
            ('الوقت', DateTime.now().toString().substring(0, 16)),
          ])));
    } catch (e) {
      if (mounted) setState(() => err = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _bt(IconData ic, String t, Widget v, Color col) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: col.withOpacity(.1), borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(ic, color: col), const SizedBox(height: 8), Text(t, style: const TextStyle(fontSize: 12)), const SizedBox(height: 2), v]),
        ),
      );

  @override
  Widget build(BuildContext c) {
    final ex = expiryInfo(widget.m);
    return Scaffold(
      appBar: AppBar(title: const Text('شحن رصيد مشترك', style: TextStyle(fontWeight: FontWeight.w800))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: GradBtn(label: amount > 0 ? 'شحن ${money(amount)}' : 'شحن الرصيد', icon: Icons.add_card_rounded, busy: busy, colors: const [Color(0xFF0B0709), Color(0xFF3A2A30)], onTap: busy ? null : go),
        ),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _card(c, Row(children: [
          CircleAvatar(radius: 26, backgroundColor: kViolet.withOpacity(.14), child: Text(nameOf(widget.m).characters.first.toUpperCase(), style: const TextStyle(color: kViolet, fontWeight: FontWeight.w800, fontSize: 20))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nameOf(widget.m), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text('${widget.m['username'] ?? ''}', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: Theme.of(c).hintColor)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [if (widget.m['profile_name'] != null) Pill('${widget.m['profile_name']}', kViolet), if (ex != null) Pill(ex.$1, ex.$2)]),
          ])),
        ])),
        Row(children: [
          _bt(Icons.person_rounded, 'رصيد المشترك الحالي', loadingBal ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text(subBal == null ? '-' : money(subBal), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), kViolet),
          _bt(Icons.account_balance_wallet_rounded, 'رصيدك', Text(money(client['balance'] ?? 0), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), const Color(0xFFB8860B)),
        ]),
        const SizedBox(height: 16),
        TextField(controller: amt, autofocus: true, keyboardType: TextInputType.number, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800), decoration: const InputDecoration(labelText: 'المبلغ المراد شحنه (ر.ي)', hintText: '0')),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final v in [1000, 2000, 5000, 10000, 20000, 50000]) ActionChip(label: Text(fmt(v)), onPressed: () => amt.text = '$v')]),
        const SizedBox(height: 14),
        if (amount > 0) ...[
          _card(c, Column(children: [
            if (subBal != null) _row('رصيد المشترك الحالي', money(subBal)),
            _row('المبلغ المشحون', '+ ${money(amount)}', col: kGreen),
            if (subBal != null) ...[const Divider(), _row('رصيد المشترك بعد الشحن', money(subBal! + amount), bold: true, col: kViolet)],
          ])),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF0B0709), Color(0xFF3A0A1E), kViolet]), border: Border.all(color: const Color(0xFFD4AF37).withOpacity(.55)), borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              const Icon(Icons.payments_rounded, color: Color(0xFFD4AF37), size: 30),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('استلم من العميل', style: TextStyle(color: Colors.white70, fontSize: 12)),
                Text(money(collect), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              ])),
              if (fee > 0) Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('عمولتك ${fmt(rate)}%', style: const TextStyle(color: Colors.white70, fontSize: 11)), Text('+ ${money(fee)}', style: const TextStyle(color: Color(0xFFD4AF37), fontWeight: FontWeight.w800))]),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', prefixIcon: Icon(Icons.notes_rounded))),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err!, style: const TextStyle(color: kRed))),
      ]),
    );
  }
}

// ---------- receipt ----------
class ReceiptPage extends StatelessWidget {
  final String title, sub;
  final List<(String, String)> rows;
  const ReceiptPage({super.key, required this.title, required this.sub, required this.rows});
  @override
  Widget build(BuildContext c) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              const Spacer(),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: Curves.elasticOut,
                builder: (_, v, ch) => Transform.scale(scale: v, child: ch),
                child: Container(width: 96, height: 96, decoration: const BoxDecoration(color: kGreen, shape: BoxShape.circle), child: const Icon(Icons.check_rounded, color: Colors.white, size: 60)),
              ),
              const SizedBox(height: 18),
              Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              if (sub.isNotEmpty) Text(sub, style: TextStyle(color: Theme.of(c).hintColor)),
              const SizedBox(height: 22),
              _card(c, Column(children: [for (final r in rows) _row(r.$1, r.$2)])),
              const Spacer(),
              Row(children: [
                Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.copy_rounded), label: const Text('نسخ الإيصال'), onPressed: () { Clipboard.setData(ClipboardData(text: rows.map((r) => '${r.$1}: ${r.$2}').join('\n'))); ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('تم النسخ'))); })),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(onPressed: () => Navigator.pop(c), child: const Text('تم'))),
              ]),
            ]),
          ),
        ),
      );
}

// ---------- charge my own account with a recharge card ----------
class SelfChargePage extends StatefulWidget {
  const SelfChargePage({super.key});
  @override
  State<SelfChargePage> createState() => _SelfS();
}

class _SelfS extends State<SelfChargePage> {
  List<Map<String, dynamic>> ms = [];
  Map<String, dynamic>? sel;
  bool loading = true, busy = false;
  String? err;
  final pin = TextEditingController(), amt = TextEditingController();

  bool get isV {
    final n = '${sel?['internal_name']} ${sel?['name']}'.toLowerCase();
    return n.contains('voucher') || n.contains('card') || n.contains('كرت');
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final j = await Api.req('paymentgateway/list/acp', post: false);
      final d = j['data'];
      ms = d is List ? d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
      if (ms.isNotEmpty) {
        sel = ms.firstWhere((e) => '${e['internal_name']} ${e['name']}'.toLowerCase().contains(RegExp('voucher|card|كرت')), orElse: () => ms.first);
      }
    } catch (e) {
      err = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  String _h(String p) => sha256.convert(utf8.encode(p.trim())).toString();

  Future<Map<String, String>> _hist() async {
    final sp = await SharedPreferences.getInstance();
    final r = <String, String>{};
    for (final e in sp.getStringList('cc') ?? <String>[]) {
      final i = e.indexOf('|');
      if (i > 0) r[e.substring(0, i)] = e.substring(i + 1);
    }
    return r;
  }

  Future<void> _remember(String p, num added) async {
    final sp = await SharedPreferences.getInstance();
    final l = sp.getStringList('cc') ?? <String>[];
    l.add('${_h(p)}|${DateTime.now().toIso8601String()}|$added');
    await sp.setStringList('cc', l);
  }

  Future<String> _why(String p, String raw) async {
    try {
      final j = await Api.req('cards/search', body: {'type': 'pin', 'pin': p, 'keyword': p});
      final d = j['data'];
      final m = d is List && d.isNotEmpty && d.first is Map ? Map<String, dynamic>.from(d.first) : (d is Map && d.isNotEmpty ? Map<String, dynamic>.from(d) : null);
      if (m != null) {
        final used = m['used_at'] ?? m['user_id'];
        if (used != null && '$used'.isNotEmpty) return 'هذا الكرت مستخدم مسبقًا${m['used_at'] != null ? ' بتاريخ ${m['used_at']}' : ''} ولا يمكن شحنه مرة أخرى.';
      }
    } catch (_) {}
    if (raw.contains('invalid_voucher')) return 'تعذّر قبول الكرت: إما أن رقمه غير صحيح أو أنه مستخدم مسبقًا. تأكد من الرقم، وإن كنت متأكدًا منه فالكرت مستخدم.';
    return raw;
  }

  Future<void> go() async {
    final p = norm(pin.text);
    if (p.isEmpty) {
      setState(() => err = 'أدخل رقم كرت الشحن');
      return;
    }
    final h = (await _hist())[_h(p)];
    if (h != null) {
      final x = h.split('|');
      final when = x[0].length >= 16 ? x[0].substring(0, 16).replaceFirst('T', ' ') : x[0];
      final old = x.length > 1 ? nv(x[1]) : 0;
      setState(() => err = old > 0 ? 'هذا الكرت تم شحنه مسبقًا بتاريخ $when بمبلغ ${money(old)}، ولا يمكن شحنه مرة أخرى.' : 'هذا الكرت سبق إدخاله بتاريخ $when ولم يضف أي رصيد، أي أنه مستخدم مسبقًا.');
      return;
    }
    final mask = p.length > 4 ? '••••${p.substring(p.length - 4)}' : p;
    if (!await ask(context, 'تأكيد الشحن', 'هل تريد شحن حسابك بالكرت $mask؟', yes: 'شحن') || !mounted) return;
    setState(() { busy = true; err = null; });
    try {
      try {
        await loadMe();
      } catch (_) {}
      final before = nv(client['balance']);
      final body = {'amount': num.tryParse(norm(amt.text)) ?? 0, 'pin': p, 'method': sel?['id'], 'method_name': sel?['internal_name'] ?? sel?['name']};
      final j = await Api.req('paymentgateway/requestSelfDeposit', body: body);
      num? after;
      for (var i = 0; i < 3; i++) {
        try {
          await loadMe();
          after = nv(client['balance']);
        } catch (_) {}
        if (after != null && after - before > 0) break;
        await Future.delayed(const Duration(milliseconds: 1200));
      }
      if (after == null) {
        setState(() => err = 'أُرسل الطلب لكن تعذّر التحقق من رصيدك. افتح الرئيسية وتأكد من رصيدك قبل إعادة المحاولة.');
        return;
      }
      final added = after - before;
      if (added <= 0) {
        await _remember(p, 0);
        setState(() => err = 'لم تتم إضافة أي رصيد إلى حسابك. الكرت مستخدم مسبقًا أو غير صالح، ولم يتم الشحن.');
        return;
      }
      await _remember(p, added);
      await Ops.add({'type': 'selfcharge', 'name': 'شحن حسابي', 'pin': mask, 'added': added, 'amount': added, 'before': before, 'after': after});
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ReceiptPage(title: 'تم شحن حسابك', sub: '${j['message'] ?? ''}', rows: [
            ('رقم الكرت', mask),
            ('طريقة الشحن', '${sel?['name'] ?? '-'}'),
            ('المبلغ المضاف', money(added)),
            ('رصيدك قبل', money(before)),
            ('رصيدك الآن', money(after)),
            ('الوقت', DateTime.now().toString().substring(0, 16)),
          ])));
    } catch (e) {
      final m = await _why(p, '$e');
      if (mounted) setState(() => err = m);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('شحن حسابي', style: TextStyle(fontWeight: FontWeight.w800))),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF0B0709), Color(0xFF3A0A1E), kViolet]), border: Border.all(color: const Color(0xFFD4AF37).withOpacity(.55)), borderRadius: BorderRadius.circular(26)),
                  child: Row(children: [
                    const Icon(Icons.account_balance_wallet_rounded, color: Color(0xFFD4AF37), size: 34),
                    const SizedBox(width: 14),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('رصيدك الحالي', style: TextStyle(color: Colors.white70)),
                      Text(money(client['balance'] ?? 0), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                    ]),
                  ]),
                ),
                const SizedBox(height: 16),
                if (ms.isEmpty)
                  _card(c, Text(err ?? 'لا توجد طرق شحن متاحة لحسابك، تواصل مع الإدارة.', style: const TextStyle(color: kRed)))
                else ...[
                  if (ms.length > 1) ...[
                    const Text('طريقة الشحن', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [for (final m in ms) ChoiceChip(label: Text('${m['name']}'), selected: sel == m, onSelected: (_) => setState(() => sel = m))]),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: pin,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 2),
                    decoration: InputDecoration(
                      labelText: 'رقم كرت الشحن',
                      prefixIcon: const Icon(Icons.pin_rounded),
                      suffixIcon: IconButton(tooltip: 'لصق', icon: const Icon(Icons.content_paste_rounded), onPressed: () async { final d = await Clipboard.getData('text/plain'); if (d?.text != null) setState(() => pin.text = norm(d!.text!)); }),
                    ),
                  ),
                  if (!isV) ...[const SizedBox(height: 12), TextField(controller: amt, keyboardType: TextInputType.number, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'المبلغ', prefixIcon: Icon(Icons.payments_rounded)))],
                  if (err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: kRed.withOpacity(.1), borderRadius: BorderRadius.circular(14)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.error_outline_rounded, color: kRed, size: 20), const SizedBox(width: 8), Expanded(child: Text(err!, style: const TextStyle(color: kRed)))]))),
                  const SizedBox(height: 18),
                  GradBtn(label: 'شحن الرصيد', icon: Icons.bolt_rounded, busy: busy, onTap: busy ? null : go),
                ],
              ]),
      );
}

// ---------- change subscriber package ----------
class ChangeProfilePage extends StatefulWidget {
  final Map m;
  const ChangeProfilePage({super.key, required this.m});
  @override
  State<ChangeProfilePage> createState() => _ChgS();
}

class _ChgS extends State<ChangeProfilePage> {
  List<Map<String, dynamic>> ps = [];
  Map<String, dynamic> u = {};
  String? sel, err;
  bool loading = true, busy = false, bb = false;

  String get curName => '${u['profile_name'] ?? widget.m['profile_name'] ?? ''}'.replaceAll('null', '');
  String get curId => '${u['profile_id'] ?? widget.m['profile_id'] ?? ''}';
  Map<String, dynamic> get cur => {...widget.m, ...u};
  bool get active => subActive(cur);
  bool get curIsBb => isBroadband(curName);
  bool isCur(Map p) => (curId.isNotEmpty && curId != 'null' && '${p['id']}' == curId) || (curName.isNotEmpty && '${p['name']}' == curName);

  Map<String, dynamic>? get chosen {
    if (sel == null) return null;
    for (final p in ps) {
      if ('${p['id']}' == sel) return p;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    bb = isBroadband('${widget.m['profile_name']}');
    load();
  }

  Future<Map<String, dynamic>?> _ov() async {
    try {
      final j = await Api.req('user/overview/${widget.m['id']}', post: false);
      final x = j['data'] ?? j['overViewData'] ?? j;
      return x is Map ? Map<String, dynamic>.from(x) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> load() async {
    try {
      u = await _ov() ?? {};
      bb = curIsBb;
      final j = await Api.req('list/profile/0', post: false);
      final d = j['data'];
      ps = d is List ? d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
    } catch (e) {
      err = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> go() async {
    final ch = chosen;
    if (ch == null) return;
    if (active) {
      setState(() => err = 'لا يمكن تغيير الباقة لأن حساب المشترك نشط وفعّال.');
      return;
    }
    final price = nv(ch['price']);
    final cross = isBroadband('${ch['name']}') != curIsBb;
    final ok = await ask(context, 'تأكيد تغيير الباقة', '${cross ? '⚠ تنبيه: نقل بين النظامين (${curIsBb ? 'برودباند' : 'هوتسبوت'} ← ${curIsBb ? 'هوتسبوت' : 'برودباند'})\n\n' : ''}المشترك: ${nameOf(widget.m)}\nمن: ${curName.isEmpty ? '-' : curName}\nإلى: ${ch['name']}${price > 0 ? '\nسعر الباقة: ${money(price)}' : ''}', yes: 'تغيير الباقة');
    if (!ok || !mounted) return;
    setState(() { busy = true; err = null; });
    try {
      final fresh = await _ov();
      if (fresh != null && subActive({...cur, ...fresh})) {
        setState(() { u = fresh; err = 'لا يمكن تغيير الباقة لأن حساب المشترك نشط وفعّال.'; });
        return;
      }
      final j = await Api.req('user/changeProfile', body: {'user_id': widget.m['id'], 'profile_id': ch['id'], 'change_type': 'change', 'immediate': true});
      final after = await _ov();
      if (after != null && '${after['profile_name']}' != '${ch['name']}' && '${after['profile_id']}' != '${ch['id']}') {
        setState(() => err = 'لم يطبّق النظام تغيير الباقة، فالباقة ما زالت ${after['profile_name'] ?? curName}. غالبًا الحساب ما زال فعّالًا أو لا تسمح صلاحياتك.');
        return;
      }
      final name = nameOf(widget.m);
      await Ops.add({'type': 'change', 'name': name, 'username': '${widget.m['username'] ?? ''}', 'profile': '${ch['name']}', 'from': curName});
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ReceiptPage(title: 'تم تغيير الباقة', sub: '${j['message'] ?? ''}', rows: [
            ('المشترك', name),
            ('الباقة السابقة', curName.isEmpty ? '-' : curName),
            ('الباقة الجديدة', '${ch['name']}'),
            ('النظام', isBroadband('${ch['name']}') ? 'برودباند' : 'هوتسبوت'),
            ('الوقت', DateTime.now().toString().substring(0, 16)),
          ])));
    } catch (e) {
      if (mounted) setState(() => err = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _tile(Map<String, dynamic> p) {
    final c0 = isCur(p), on = sel == '${p['id']}';
    final price = nv(p['price']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: on ? kViolet.withOpacity(.1) : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: c0 ? null : () => setState(() => sel = '${p['id']}'),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: on ? const Color(0xFFD4AF37) : Colors.transparent, width: 1.6)),
            child: Row(children: [
              Icon(c0 ? Icons.check_circle_rounded : (on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded), color: c0 ? kGreen : (on ? kViolet : Theme.of(context).hintColor)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if (price > 0) Text('السعر: ${money(price)}', style: const TextStyle(fontSize: 12)),
              ])),
              if (c0) const Pill('الحالية', kGreen),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final hs = ps.where((p) => !isBroadband('${p['name']}')).toList(), bs = ps.where((p) => isBroadband('${p['name']}')).toList();
    final shown = bb ? bs : hs;
    final e = DateTime.tryParse('${cur['expiration']}');
    final left = e == null ? 0 : (e.difference(DateTime.now()).inHours / 24).ceil();
    return Scaffold(
      appBar: AppBar(title: const Text('تغيير الباقة', style: TextStyle(fontWeight: FontWeight.w800))),
      bottomNavigationBar: active ? null : SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: GradBtn(label: chosen != null ? 'تغيير إلى ${chosen!['name']}' : 'اختر الباقة الجديدة', icon: Icons.swap_horiz_rounded, busy: busy, onTap: (chosen == null || busy) ? null : go),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              _card(c, Row(children: [
                CircleAvatar(radius: 24, backgroundColor: kViolet.withOpacity(.14), child: Text(nameOf(widget.m).characters.first.toUpperCase(), style: const TextStyle(color: kViolet, fontWeight: FontWeight.w800, fontSize: 18))),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nameOf(widget.m), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, children: [if (curName.isNotEmpty) Pill(curName, kViolet), if (curName.isNotEmpty) sysTag(curName)]),
                ])),
              ])),
              if (active)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: kRed.withOpacity(.1), border: Border.all(color: kRed.withOpacity(.4)), borderRadius: BorderRadius.circular(20)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.lock_rounded, color: kRed),
                    const SizedBox(width: 10),
                    Expanded(child: Text('لا يمكن تغيير الباقة لأن حساب المشترك نشط وفعّال${left > 0 ? ' (متبقي $left يوم)' : ''}.\nيمكن تغيير الباقة بعد انتهاء الاشتراك.', style: const TextStyle(color: kRed, fontWeight: FontWeight.w700, height: 1.5))),
                  ]),
                )
              else if (ps.isEmpty)
                _card(c, Text(err ?? 'لا توجد باقات متاحة لحسابك.', style: const TextStyle(color: kRed)))
              else ...[
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(value: false, icon: const Icon(Icons.wifi_rounded), label: Text('هوتسبوت (${hs.length})')),
                      ButtonSegment(value: true, icon: const Icon(Icons.router_rounded), label: Text('برودباند (${bs.length})')),
                    ],
                    selected: {bb},
                    onSelectionChanged: (s) => setState(() { bb = s.first; sel = null; }),
                  ),
                ),
                const SizedBox(height: 10),
                if (bb != curIsBb && curName.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: kAmberC.withOpacity(.14), border: Border.all(color: kAmberC.withOpacity(.5)), borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [const Icon(Icons.warning_amber_rounded, color: kAmberC), const SizedBox(width: 8), Expanded(child: Text('تنبيه: المشترك حاليًا على نظام ${curIsBb ? 'البرودباند' : 'الهوتسبوت'}، وأنت تعرض باقات ${bb ? 'البرودباند' : 'الهوتسبوت'}.', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)))]),
                  ),
                if (shown.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('لا توجد باقات في هذا النظام'))),
                for (final p in shown) _tile(p),
                if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: kRed, fontWeight: FontWeight.w700))),
              ],
              const SizedBox(height: 20),
            ]),
    );
  }
}
