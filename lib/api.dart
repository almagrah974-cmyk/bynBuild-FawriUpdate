import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const _pass = 'abcdefghijuklmno0123456789012345';

// CryptoJS-compatible AES (OpenSSL "Salted__", MD5 key derivation)
String _payload(Map m) {
  final r = Random.secure();
  final salt = Uint8List.fromList(List.generate(8, (_) => r.nextInt(256)));
  final pw = utf8.encode(_pass);
  final d = <int>[];
  var prev = <int>[];
  while (d.length < 48) {
    prev = md5.convert([...prev, ...pw, ...salt]).bytes;
    d.addAll(prev);
  }
  final key = enc.Key(Uint8List.fromList(d.sublist(0, 32)));
  final iv = enc.IV(Uint8List.fromList(d.sublist(32, 48)));
  final ct = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc)).encrypt(jsonEncode(m), iv: iv).bytes;
  return base64.encode([...utf8.encode('Salted__'), ...salt, ...ct]);
}

class Api {
  static String server = 'http://13.140.186.44';
  static String token = '', user = '', pass = '';
  static bool remember = false, auto = true;
  static const _ss = FlutterSecureStorage();

  static Future<String> _r(String k) async {
    try {
      return await _ss.read(key: k) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> _w(String k, String v) async {
    try {
      await _ss.write(key: k, value: v);
    } catch (_) {}
  }

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    user = p.getString('ru') ?? '';
    remember = p.getBool('rm') ?? false;
    auto = p.getBool('al') ?? true;
    token = await _r('t');
    pass = await _r('rp');
  }

  static Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('al', auto);
    await _w('t', token);
  }

  static Future<void> saveCreds(String u, String pw, bool r) async {
    remember = r;
    user = r ? u : '';
    pass = r ? pw : '';
    final p = await SharedPreferences.getInstance();
    await p.setBool('rm', r);
    await p.setString('ru', user);
    await _w('rp', pass);
  }

  static Future<void> logout() async {
    token = '';
    await _save();
  }

  static Future<void> signOut() async {
    auto = false;
    await logout();
  }

  static Uri _u(String path) => Uri.parse('${server.replaceAll(RegExp(r'/+$'), '')}/admin/api/index.php/api/$path');

  static Map<String, String> get _h => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  static Future<Map<String, dynamic>> req(String path, {Map? body, bool post = true, bool retry = true}) async {
    http.Response r;
    try {
      final f = post
          ? http.post(_u(path), headers: _h, body: jsonEncode({'payload': _payload(body ?? {})}))
          : http.get(_u(path), headers: _h);
      r = await f.timeout(const Duration(seconds: 30));
    } catch (_) {
      throw 'تعذّر الاتصال بالسيرفر، تحقق من الإنترنت ومن الرابط';
    }
    dynamic j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      throw 'رد غير صالح من السيرفر (${r.statusCode})';
    }
    if (r.statusCode == 401 && token.isNotEmpty) {
      if (retry && remember && user.isNotEmpty) {
        try {
          await login(server, user, pass, '');
          return req(path, body: body, post: post, retry: false);
        } catch (_) {}
      }
      await logout();
      throw 'انتهت الجلسة، سجّل الدخول من جديد';
    }
    final bad = r.statusCode >= 400 || (j is Map && j['status'] is int && j['status'] >= 400);
    if (bad) {
      throw (j is Map ? (j['message'] ?? j['error'] ?? 'خطأ ${r.statusCode}') : 'خطأ ${r.statusCode}').toString();
    }
    return j is Map<String, dynamic> ? j : {'data': j};
  }

  static Future<void> login(String url, String u, String p, String otp) async {
    var s = url.trim();
    if (s.isEmpty) throw 'أدخل رابط السيرفر';
    if (!s.startsWith('http')) s = 'http://$s';
    server = s;
    token = '';
    final j = await req('login', body: {'username': u, 'password': p, 'otp': otp, 'language': 'en'});
    final t = j['token'] ?? (j['data'] is Map ? j['data']['token'] : null);
    if (t == null) throw 'فشل تسجيل الدخول';
    token = '$t';
    auto = true;
    await _save();
  }
}
