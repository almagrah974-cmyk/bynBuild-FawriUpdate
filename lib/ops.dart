import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'main.dart' show kViolet, kAmber, ListPage;
import 'ui.dart';

class Ops {
  static final list = ValueNotifier<List<Map<String, dynamic>>>([]);

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final s = p.getString('ops');
      if (s != null) list.value = (jsonDecode(s) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {}
  }

  static Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('ops', jsonEncode(list.value));
  }

  static Future<void> add(Map<String, dynamic> m) async {
    final now = DateTime.now();
    list.value = [{...m, 'id': '${now.millisecondsSinceEpoch}', 'ts': now.toIso8601String()}, ...list.value].take(200).toList();
    await _save();
  }

  static Future<void> remove(String id) async {
    list.value = list.value.where((e) => e['id'] != id).toList();
    await _save();
  }

  static Future<void> clear() async {
    list.value = [];
    await _save();
  }
}


const methodNames = {'credit': 'من رصيدي', 'card': 'بكرت', 'user_balance': 'رصيد المشترك', 'reward_points': 'نقاط المكافآت'};

(IconData, Color, String) opMeta(String t) {
  switch (t) {
    case 'activate':
      return (Icons.bolt_rounded, kViolet, 'تفعيل باقة');
    case 'deposit':
      return (Icons.add_card_rounded, kGreen, 'شحن رصيد مشترك');
    case 'change':
      return (Icons.swap_horiz_rounded, const Color(0xFF607D8B), 'تغيير باقة');
    default:
      return (Icons.account_balance_wallet_rounded, kAmberC, 'شحن حسابي بكرت');
  }
}

String opTime(Map m) => '${m['ts']}'.length >= 16 ? '${m['ts']}'.substring(0, 16).replaceFirst('T', '  ') : '';

(String, Color) opAmount(Map m) {
  switch ('${m['type']}') {
    case 'activate':
      if (m['method'] == 'credit') return ('- ${money(m['deducted'] ?? m['net'])}', kRed);
      if (m['method'] == 'reward_points') return ('${fmt(m['points'])} نقطة', kAmberC);
      return (money(m['retail'] ?? m['net']), kViolet);
    case 'deposit':
      return ('+ ${money(m['amount'])}', kGreen);
    case 'change':
      return ('${m['profile'] ?? ''}', kViolet);
    default:
      return ('+ ${money(m['added'] ?? m['amount'])}', kGreen);
  }
}

List<(String, String)> opRows(Map m) {
  String? mo(String k) => m[k] == null ? null : money(m[k]);
  final r = <(String, String?)>[
    ('نوع العملية', opMeta('${m['type']}').$3),
    ('المشترك', m['name']?.toString()),
    ('اسم المستخدم', m['username']?.toString()),
    ('من باقة', m['from'] == null || '${m['from']}'.isEmpty ? null : '${m['from']}'),
    (m['type'] == 'change' ? 'إلى باقة' : 'الباقة', m['profile']?.toString()),
    ('عدد الفترات', m['qty']?.toString()),
    ('طريقة الدفع', m['method'] == null ? null : (methodNames['${m['method']}'] ?? '${m['method']}')),
    ('السعر الأصلي', mo('orig')),
    ('نسبة الخصم', m['rate'] == null || nv(m['rate']) == 0 ? null : '${fmt(m['rate'])}%'),
    ('قيمة الخصم', m['discount'] == null || nv(m['discount']) <= 0.5 ? null : mo('discount')),
    ('المطلوب بعد الخصم', mo('net')),
    ('المبلغ المخصوم فعليًا', mo('deducted')),
    ('المبلغ', mo('amount')),
    ('المستلم من العميل', mo('collect')),
    ('ربحك من العملية', mo('profit')),
    ('المبلغ المضاف لرصيدك', mo('added')),
    ('رصيد المشترك قبل', mo('subBefore')),
    ('رصيد المشترك بعد', mo('subAfter')),
    ('رصيدك قبل', mo('before')),
    ('رصيدك بعد', mo('after')),
    ('رقم الكرت', m['pin']?.toString()),
    ('ملاحظة', m['note']?.toString()),
    ('الوقت', opTime(m)),
    ('رقم العملية', m['id']?.toString()),
  ];
  return [for (final e in r) if (e.$2 != null && e.$2!.isNotEmpty) (e.$1, e.$2!)];
}

class OpTile extends StatelessWidget {
  final Map<String, dynamic> m;
  final VoidCallback onTap;
  const OpTile({super.key, required this.m, required this.onTap});
  @override
  Widget build(BuildContext c) {
    final meta = opMeta('${m['type']}');
    final a = opAmount(m);
    final sub = [if ('${m['profile'] ?? ''}'.isNotEmpty) '${m['profile']}', opTime(m)].join(' • ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: Theme.of(c).colorScheme.surface, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: meta.$2.withOpacity(.08), blurRadius: 12, offset: const Offset(0, 4))]),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(width: 46, height: 46, decoration: BoxDecoration(color: meta.$2.withOpacity(.14), borderRadius: BorderRadius.circular(16)), child: Icon(meta.$1, color: meta.$2)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(meta.$3, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  if ('${m['name'] ?? ''}'.isNotEmpty) Text('${m['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Theme.of(c).hintColor)),
                ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(a.$1, style: TextStyle(color: a.$2, fontWeight: FontWeight.w800, fontSize: 14)),
                const SizedBox(height: 4),
                const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.check_circle_rounded, color: kGreen, size: 13), SizedBox(width: 3), Text('ناجحة', style: TextStyle(fontSize: 11, color: kGreen))]),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class OpPage extends StatelessWidget {
  final Map<String, dynamic> m;
  const OpPage({super.key, required this.m});
  @override
  Widget build(BuildContext c) {
    final meta = opMeta('${m['type']}');
    final a = opAmount(m);
    final rows = opRows(m);
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل العملية', style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF0B0709), Color(0xFF3A0A1E), kViolet]), border: Border.all(color: kAmber.withOpacity(.5)), borderRadius: BorderRadius.circular(28)),
          child: Column(children: [
            CircleAvatar(radius: 30, backgroundColor: kAmber, child: Icon(meta.$1, color: const Color(0xFF1A0610), size: 30)),
            const SizedBox(height: 12),
            Text(meta.$3, style: const TextStyle(color: Colors.white70, fontSize: 14)),
            const SizedBox(height: 4),
            Text(a.$1, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            const Pill('تمت بنجاح', kGreen),
          ]),
        ),
        const SizedBox(height: 14),
        Material(
          color: Theme.of(c).colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Column(children: [
              for (var i = 0; i < rows.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(rows[i].$1, style: TextStyle(fontSize: 13, color: Theme.of(c).hintColor)),
                    const SizedBox(width: 16),
                    Expanded(child: Text(rows[i].$2, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                  ]),
                ),
                if (i < rows.length - 1) const Divider(height: 1),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.copy_rounded), label: const Text('نسخ الإيصال'), onPressed: () { Clipboard.setData(ClipboardData(text: rows.map((r) => '${r.$1}: ${r.$2}').join('\n'))); ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('تم نسخ الإيصال'))); })),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.delete_outline_rounded, color: kRed),
              label: const Text('حذف', style: TextStyle(color: kRed)),
              onPressed: () async {
                final ok = await showDialog<bool>(context: c, builder: (x) => AlertDialog(title: const Text('حذف العملية'), content: const Text('سيتم حذفها من سجل التطبيق فقط ولن تتأثر العملية في النظام.'), actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('حذف'))]));
                if (ok == true) {
                  await Ops.remove('${m['id']}');
                  if (c.mounted) Navigator.pop(c);
                }
              },
            ),
          ),
        ]),
      ]),
    );
  }
}

class OpsPage extends StatefulWidget {
  const OpsPage({super.key});
  @override
  State<OpsPage> createState() => _OpsS();
}

class _OpsS extends State<OpsPage> {
  String f = 'all';

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(
          title: const Text('سجل العمليات', style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(tooltip: 'سجل النظام', icon: const Icon(Icons.history_rounded), onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const ListPage(title: 'سجل النظام', path: 'index/activations', back: true)))),
            IconButton(
              tooltip: 'مسح الكل',
              icon: const Icon(Icons.delete_sweep_rounded),
              onPressed: () async {
                final ok = await showDialog<bool>(context: c, builder: (x) => AlertDialog(title: const Text('مسح السجل'), content: const Text('سيتم مسح كل العمليات من سجل التطبيق فقط ولن تتأثر العمليات في النظام.'), actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('مسح'))]));
                if (ok == true) await Ops.clear();
              },
            ),
          ],
        ),
        body: ValueListenableBuilder<List<Map<String, dynamic>>>(
          valueListenable: Ops.list,
          builder: (_, all, __) {
            final l = f == 'all' ? all : all.where((e) => e['type'] == f).toList();
            return Column(children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  for (final e in const [('all', 'الكل'), ('activate', 'التفعيلات'), ('deposit', 'شحن المشتركين'), ('change', 'الباقات'), ('selfcharge', 'شحن حسابي')])
                    Padding(padding: const EdgeInsets.only(left: 8), child: ChoiceChip(label: Text(e.$2), selected: f == e.$1, onSelected: (_) => setState(() => f = e.$1))),
                ]),
              ),
              Expanded(
                child: l.isEmpty
                    ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.receipt_long_rounded, size: 64, color: kViolet.withOpacity(.35)), const SizedBox(height: 8), const Text('لا توجد عمليات'), const Text('ستظهر هنا العمليات التي تنفذها من التطبيق', style: TextStyle(fontSize: 12))]))
                    : ListView(padding: const EdgeInsets.all(16), children: [
                        for (final m in l)
                          Dismissible(
                            key: ValueKey(m['id']),
                            onDismissed: (_) => Ops.remove('${m['id']}'),
                            background: Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.symmetric(horizontal: 20), alignment: Alignment.centerRight, decoration: BoxDecoration(color: kRed.withOpacity(.15), borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.delete_rounded, color: kRed)),
                            secondaryBackground: Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.symmetric(horizontal: 20), alignment: Alignment.centerLeft, decoration: BoxDecoration(color: kRed.withOpacity(.15), borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.delete_rounded, color: kRed)),
                            child: OpTile(m: m, onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => OpPage(m: m)))),
                          ),
                      ]),
              ),
            ]);
          },
        ),
      );
}
