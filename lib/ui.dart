import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'main.dart' show kViolet, kAmber, tt, st, me;

class FadeSlide extends StatelessWidget {
  final Widget child;
  final int i;
  const FadeSlide({super.key, required this.child, this.i = 0});
  @override
  Widget build(BuildContext c) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 350 + i.clamp(0, 8) * 60),
        curve: Curves.easeOutCubic,
        builder: (_, v, ch) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: ch)),
        child: child,
      );
}

class Pill extends StatelessWidget {
  final String t;
  final Color c;
  const Pill(this.t, this.c, {super.key});
  @override
  Widget build(BuildContext x) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: c.withOpacity(.14), borderRadius: BorderRadius.circular(20)),
        child: Text(t, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}

Widget? statusPill(Map m) {
  const red = Color(0xFFEF4444), green = Color(0xFF10B981);
  final en = '${m['enabled']}';
  if (en == '0' || en == 'false') return const Pill('معطّل', red);
  final d = DateTime.tryParse('${m['expiration']}');
  if (d != null) return d.isBefore(DateTime.now()) ? const Pill('منتهي', red) : const Pill('فعّال', green);
  return null;
}

class PersonCard extends StatelessWidget {
  final Map m;
  final bool user;
  final int i;
  final VoidCallback onTap;
  final VoidCallback? quick;
  const PersonCard({super.key, required this.m, required this.user, required this.i, required this.onTap, this.quick});
  @override
  Widget build(BuildContext c) {
    final cs = Theme.of(c).colorScheme;
    final ex = user ? expiryInfo(m) : null;
    final accent = ex?.$2 ?? kViolet;
    final card = !user && (m.containsKey('pin') || m.containsKey('serialnumber'));
    final used = m['used_at'] != null || m['user_id'] != null;
    final nm = card ? '${m['pin'] ?? m['serialnumber']}' : nameOf(m);
    final un = '${m['username'] ?? ''}';
    return FadeSlide(
      i: i,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: kViolet.withOpacity(.07), blurRadius: 14, offset: const Offset(0, 5))]),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: IntrinsicHeight(
              child: Row(children: [
                Container(width: 5, color: accent),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      CircleAvatar(
                        radius: 23,
                        backgroundColor: accent.withOpacity(.14),
                        child: user ? Text(nm.characters.first.toUpperCase(), style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 18)) : Icon(Icons.credit_card_rounded, color: accent),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(nm, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          if (user && un.isNotEmpty && un != nm) Text(un, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: Theme.of(c).hintColor)),
                          const SizedBox(height: 6),
                          if (user)
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              if (m['profile_name'] != null) Pill('${m['profile_name']}', kViolet),
                              if (m['profile_name'] != null) sysTag('${m['profile_name']}'),
                              if (ex != null) Pill(ex.$1, ex.$2),
                            ])
                          else
                            card ? Wrap(spacing: 6, children: [Pill(used ? 'مستخدم' : 'غير مستخدم', used ? kRed : kGreen), if (m['serialnumber'] != null) Pill('SN ${m['serialnumber']}', kViolet)]) : Text(st(m), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Theme.of(c).hintColor)),
                        ]),
                      ),
                      if (quick != null)
                        Material(
                          shape: const CircleBorder(),
                          color: kViolet,
                          child: IconButton(
                            icon: const Icon(Icons.bolt_rounded, color: Colors.white),
                            tooltip: 'تجديد سريع',
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              quick!();
                            },
                          ),
                        )
                      else
                        Icon(Icons.chevron_left_rounded, color: Theme.of(c).hintColor),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class BigAction extends StatelessWidget {
  final IconData icon;
  final String label, sub;
  final List<Color> colors;
  final VoidCallback onTap;
  const BigAction({super.key, required this.icon, required this.label, required this.sub, required this.colors, required this.onTap});
  @override
  Widget build(BuildContext c) => Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), boxShadow: [BoxShadow(color: colors.first.withOpacity(.35), blurRadius: 16, offset: const Offset(0, 8))]),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(26),
          child: Ink(
            decoration: BoxDecoration(gradient: LinearGradient(colors: colors, begin: Alignment.topRight, end: Alignment.bottomLeft), borderRadius: BorderRadius.circular(26)),
            child: InkWell(
              borderRadius: BorderRadius.circular(26),
              onTap: () {
                HapticFeedback.mediumImpact();
                onTap();
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white.withOpacity(.22), borderRadius: BorderRadius.circular(16)), child: Icon(icon, color: Colors.white, size: 26)),
                  const SizedBox(height: 16),
                  Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 11)),
                ]),
              ),
            ),
          ),
        ),
      );
}

class SheetBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const SheetBtn({super.key, required this.icon, required this.label, required this.color, required this.onTap});
  @override
  Widget build(BuildContext c) => Expanded(
        child: Material(
          color: color.withOpacity(.12),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              HapticFeedback.mediumImpact();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(children: [
                Icon(icon, color: color, size: 26),
                const SizedBox(height: 6),
                Text(label, textAlign: TextAlign.center, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      );
}

class MenuRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, sub;
  final VoidCallback onTap;
  const MenuRow({super.key, required this.icon, required this.color, required this.title, required this.sub, required this.onTap});
  @override
  Widget build(BuildContext c) => ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: color.withOpacity(.14), borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: color)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
        trailing: Icon(Icons.chevron_left_rounded, color: Theme.of(c).hintColor),
      );
}

const kAmberC = Color(0xFFF59E0B), kRed = Color(0xFFEF4444), kGreen = Color(0xFF10B981);

String nameOf(Map m) {
  final n = '${m['firstname'] ?? ''} ${m['lastname'] ?? ''}'.trim();
  return n.isEmpty ? tt(m) : n;
}

String fmt(dynamic v) {
  final n = num.tryParse('$v');
  if (n == null) return '${v ?? '-'}';
  final s = n.abs().toStringAsFixed(n % 1 == 0 ? 0 : 2).split('.');
  s[0] = s[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return (n < 0 ? '-' : '') + s.join('.');
}

String bytesTxt(dynamic v) {
  var n = num.tryParse('$v');
  if (n == null) return '${v ?? '-'}';
  const u = ['B', 'KB', 'MB', 'GB', 'TB'];
  var k = 0;
  while (n! >= 1024 && k < 4) {
    n /= 1024;
    k++;
  }
  return '${n.toStringAsFixed(k == 0 ? 0 : 1)} ${u[k]}';
}

(String, Color, int)? expiryInfo(Map m) {
  final e = DateTime.tryParse('${m['expiration']}');
  if (e == null) return null;
  final d = (e.difference(DateTime.now()).inHours / 24).ceil();
  if (d < 0) return ('منتهي منذ ${-d} يوم', kRed, d);
  if (d == 0) return ('ينتهي اليوم', kAmberC, 0);
  if (d <= 3) return ('ينتهي بعد $d يوم', kAmberC, d);
  return ('متبقي $d يوم', kGreen, d);
}

bool can(String p) {
  final x = me['permissions'];
  if (x is List) {
    final l = x.map((e) => '$e').toList();
    return !l.any((e) => e.contains('prm_')) || l.any((e) => e.contains(p));
  }
  if (x is Map) return !['0', 'false', '', 'null'].contains('${x[p]}');
  return true;
}

String money(dynamic v) => '${fmt(v)} ر.ي';

const _labels = {
  'balance': 'الرصيد', 'username': 'اسم المستخدم', 'firstname': 'الاسم', 'lastname': 'اللقب', 'phone': 'الهاتف', 'email': 'البريد',
  'address': 'العنوان', 'city': 'المدينة', 'company': 'الشركة', 'expiration': 'تاريخ الانتهاء', 'profile_name': 'الباقة',
  'created_at': 'تاريخ الإنشاء', 'updated_at': 'آخر تحديث', 'last_online': 'آخر اتصال', 'parent_username': 'نقطة البيع',
  'pin': 'رقم الكرت (PIN)', 'serialnumber': 'السيريال', 'used_at': 'تاريخ الاستخدام', 'password': 'كلمة المرور', 'status': 'الحالة',
  'enabled': 'مفعّل', 'notes': 'ملاحظات', 'contract_id': 'رقم العقد', 'id': 'المعرّف', 'service': 'الخدمة', 'user_type': 'نوع الحساب',
  'simultaneous_sessions': 'الجلسات المتزامنة', 'static_ip': 'IP ثابت', 'national_id': 'رقم الهوية', 'pin_tries': 'محاولات PIN',
  'user_id': 'معرّف المستخدم', 'created_by': 'أنشأه', 'next_profile_change': 'تغيير الباقة القادم',
};
String lbl(String k) => _labels[k] ?? k;

class GradBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool busy;
  final List<Color> colors;
  const GradBtn({super.key, required this.label, required this.icon, required this.onTap, this.busy = false, this.colors = const [Color(0xFF3A0A1E), kViolet]});
  @override
  Widget build(BuildContext c) => Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Container(
          height: 56,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: colors.last.withOpacity(.35), blurRadius: 14, offset: const Offset(0, 6))]),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            child: Ink(
              decoration: BoxDecoration(gradient: LinearGradient(colors: colors), borderRadius: BorderRadius.circular(18)),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: onTap == null ? null : () { HapticFeedback.mediumImpact(); onTap!(); },
                child: Center(
                  child: busy
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                      : Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, color: Colors.white), const SizedBox(width: 8), Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16))]),
                ),
              ),
            ),
          ),
        ),
      );
}

void showInfo(BuildContext c, Map<String, dynamic> m) {
  showModalBottomSheet(
    context: c,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      builder: (x, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        Text('معلومات الكرت', style: Theme.of(x).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        for (final e in m.entries.where((e) => e.value != null && e.value is! Map && e.value is! List))
          ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(lbl(e.key), style: TextStyle(fontSize: 12, color: Theme.of(x).hintColor)), subtitle: Text('${e.value}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              onLongPress: () => Clipboard.setData(ClipboardData(text: '${e.value}'))),
      ]),
    ),
  );
}

num nv(dynamic v) {
  if (v is num) return v;
  final s = '$v'.replaceAll(RegExp(r'[^0-9.\-]'), '');
  return num.tryParse(s) ?? 0;
}

class DuaTicker extends StatefulWidget {
  final String text;
  const DuaTicker({super.key, required this.text});
  @override
  State<DuaTicker> createState() => _DuaS();
}

class _DuaS extends State<DuaTicker> with SingleTickerProviderStateMixin {
  late final AnimationController ac = AnimationController(vsync: this, duration: Duration(seconds: (widget.text.length * 0.2).ceil().clamp(14, 90)))..repeat();
  static const style = TextStyle(color: Color(0xFFF1D58A), fontSize: 13, fontWeight: FontWeight.w700);

  @override
  void dispose() {
    ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => LayoutBuilder(builder: (c, cons) {
        final tp = TextPainter(text: TextSpan(text: widget.text, style: style), textDirection: TextDirection.rtl, maxLines: 1)..layout();
        final tw = tp.width + 6, w = cons.maxWidth;
        return ClipRect(
          child: SizedBox(
            height: 22,
            child: AnimatedBuilder(
              animation: ac,
              builder: (_, __) => Stack(children: [Positioned(left: -tw + ac.value * (w + tw), top: 1, width: tw, child: Text(widget.text, maxLines: 1, softWrap: false, style: style))]),
            ),
          ),
        );
      });
}

bool isBroadband(String? n) => (n ?? '').trim().toLowerCase().startsWith('home');

Widget sysTag(String n) => isBroadband(n) ? const Pill('برودباند', Color(0xFFB8860B)) : const Pill('هوتسبوت', Color(0xFF607D8B));

bool subActive(Map m) {
  final e = DateTime.tryParse('${m['expiration']}');
  return e != null && e.isAfter(DateTime.now());
}
