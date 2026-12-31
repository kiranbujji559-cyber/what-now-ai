import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'extra_pages.dart';
import 'settings_page.dart';
import 'chat_page.dart';
import 'voice.dart';
import 'dart:async';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

bool firebaseReady = false;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try { await Firebase.initializeApp(); firebaseReady = true; } catch (_) {}
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('what_now_history');
  if (raw != null) appHistory = (jsonDecode(raw) as List).map((e) => Map<String, String>.from(e)).toList();
  final savedLang = prefs.getString('app_lang_v2');
  appLanguage = (savedLang != null && languageOptions.contains(savedLang)) ? savedLang : "Auto";
  textScale.value = prefs.getDouble('text_scale') ?? 1.0;
  runApp(const WhatNowAI());
}

class WhatNowAI extends StatelessWidget {
  const WhatNowAI({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: textScale,
    builder: (_, scale, __) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'WHAT NOW AI',
      theme: ThemeData.dark(useMaterial3: true).copyWith(scaffoldBackgroundColor: const Color(0xFF0A102E)),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      home: const SplashScreen(),
    ),
  );
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashState();
}
class _SplashState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      User? user;
      if (firebaseReady) { try { user = FirebaseAuth.instance.currentUser; } catch (_) {} }
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => user != null ? MainScaffold(userName: user.displayName ?? user.email ?? "User") : const LoginScreen()));
    });
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0A102E),
    body: Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.asset('assets/icon.png', width: 120, height: 120, fit: BoxFit.cover)),
      const SizedBox(height: 20),
      const Text("WHAT NOW AI", style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
      const SizedBox(height: 6),
      const Text("Send anything. Get clear actions.", style: TextStyle(color: Colors.white54)),
      const SizedBox(height: 30),
      const CircularProgressIndicator(color: Color(0xFF00D4FF), strokeWidth: 3),
    ])),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}
class _LoginState extends State<LoginScreen> {
  bool loading = false;

  Future<void> googleSignIn() async {
    setState(() => loading = true);
    try {
      final g = GoogleSignIn();
      try { await g.signOut(); } catch (_) {} // always show the account list
      final gUser = await g.signIn();
      if (gUser == null) { setState(() => loading = false); return; }
      if (!mounted) return;
      final go = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1C2340),
        title: const Text("Continue with this account?"),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(gUser.displayName ?? "Google user", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 4),
          Text(gUser.email, style: const TextStyle(color: Colors.white70)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("Use another account")),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text("Continue")),
        ],
      ));
      if (go != true) {
        try { await g.signOut(); } catch (_) {}
        if (mounted) setState(() => loading = false);
        if (go == false) return googleSignIn();
        return;
      }
      if (firebaseReady) {
        final gAuth = await gUser.authentication;
        await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(accessToken: gAuth.accessToken, idToken: gAuth.idToken));
      }
      if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MainScaffold(userName: gUser.displayName ?? "Google User")));
    } catch (e) {
      final msg = e.toString();
      final friendly = msg.contains("10:") || msg.contains("DEVELOPER_ERROR")
          ? "Google sign-in setup isn't finished yet (app fingerprint not added in Firebase). Use Email or Guest for now."
          : (msg.contains("7:") || msg.contains("network") ? "No internet. Check your connection and try again." : "Google sign-in failed. Please try again.");
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendly), duration: const Duration(seconds: 5)));
    }
    if (mounted) setState(() => loading = false);
  }

  void showEmailDialog() {
    final emailC = TextEditingController();
    final passC = TextEditingController();
    showDialog(context: context, builder: (_) => AlertDialog(
      backgroundColor: const Color(0xFF1C2340),
      title: const Text("Email Sign In"),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: emailC, decoration: const InputDecoration(hintText: "Email")),
        TextField(controller: passC, obscureText: true, decoration: const InputDecoration(hintText: "Password")),
      ]),
      actions: [
        ElevatedButton(onPressed: () async {
          final email = emailC.text.trim(), pass = passC.text;
          if (email.isEmpty || pass.length < 6) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Enter email and a password of 6+ characters")));
            return;
          }
          Navigator.pop(context);
          String name = email.split('@')[0];
          if (firebaseReady) {
            try {
              try {
                await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: pass);
              } on FirebaseAuthException catch (e) {
                if (e.code == 'user-not-found' || e.code == 'invalid-credential') {
                  await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: pass);
                } else { rethrow; }
              }
            } on FirebaseAuthException catch (e) {
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Email Sign-In: ${e.message}")));
              return;
            }
          }
          if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MainScaffold(userName: name)));
        }, child: const Text("Continue")),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0A102E),
    body: SafeArea(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [
      const SizedBox(height: 10),
      ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.asset('assets/icon.png', width: 80, height: 80, fit: BoxFit.cover)),
      const SizedBox(height: 12),
      const Text("WHAT NOW AI", style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
      const Text("Send anything.\nGet clear actions.", textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 13)),
      const Spacer(),
      const Align(alignment: Alignment.centerLeft, child: Text("Welcome Back!", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold))),
      const Align(alignment: Alignment.centerLeft, child: Text("Sign in to continue", style: TextStyle(color: Colors.white54))),
      const SizedBox(height: 18),
      if (loading) const CircularProgressIndicator(color: Color(0xFF00D4FF)) else ...[
        _btn(true, "Continue with Google", googleSignIn),
        const SizedBox(height: 10),
        _btn(false, "Continue with Email", showEmailDialog),
        const SizedBox(height: 10),
        _btn(false, "Continue as Guest", () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MainScaffold(userName: "Guest")))),
      ],
    ]))),
  );
  Widget _btn(bool w, String t, VoidCallback tap) => SizedBox(width: double.infinity, height: 50, child: ElevatedButton(onPressed: tap, style: ElevatedButton.styleFrom(backgroundColor: w ? Colors.white : const Color(0xFF1C2340), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))), child: Text(t, style: TextStyle(color: w ? Colors.black : Colors.white, fontWeight: FontWeight.w600))));
}

class MainScaffold extends StatefulWidget {
  final String userName;
  const MainScaffold({required this.userName, super.key});
  @override
  State<MainScaffold> createState() => _MainState();
}
class _MainState extends State<MainScaffold> {
  int idx = 0;
  StreamSubscription? _shareSub;

  @override
  void initState() {
    super.initState();
    try {
      _shareSub = ReceiveSharingIntent.instance.getMediaStream().listen(_handleShare, onError: (_) {});
      ReceiveSharingIntent.instance.getInitialMedia().then((f) { _handleShare(f); ReceiveSharingIntent.instance.reset(); });
    } catch (_) {}
  }

  @override
  void dispose() { _shareSub?.cancel(); super.dispose(); }

  /// Something shared from WhatsApp / SMS / Gallery -> instant Scam Shield check.
  void _handleShare(List<SharedMediaFile> files) {
    if (files.isEmpty || !mounted) return;
    final f = files.first;
    if (f.type == SharedMediaType.text || f.type == SharedMediaType.url) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ResultPage(input: f.path, category: "Scam Shield")));
    } else {
      final isPdf = f.path.toLowerCase().endsWith(".pdf");
      Navigator.push(context, MaterialPageRoute(builder: (_) => ResultPage(
        input: isPdf ? "Explain this document" : "Check this screenshot for scams",
        category: isPdf ? "Doc Explainer" : "Scam Shield",
        file: File(f.path), mimeType: isPdf ? "application/pdf" : "image/jpeg")));
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0A102E),
    body: [HomePage(userName: widget.userName), const HistoryPage(), SettingsPage(userName: widget.userName)][idx],
    bottomNavigationBar: BottomNavigationBar(currentIndex: idx, onTap: (i) => setState(() => idx = i), backgroundColor: const Color(0xFF111940), selectedItemColor: const Color(0xFF00D4FF), unselectedItemColor: Colors.white38, items: const [
      BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: "Home"),
      BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: "History"),
      BottomNavigationBarItem(icon: Icon(Icons.settings_rounded), label: "Settings")
    ]),
  );
}

class HomePage extends StatefulWidget {
  final String userName;
  const HomePage({required this.userName, super.key});
  @override
  State<HomePage> createState() => _HomeState();
}
class _HomeState extends State<HomePage> {
  final ctrl = TextEditingController();
  File? file;
  String? fileName, mime, cat = "Scam Shield";
  bool listening = false;

  Future<void> doPaste() async {
    final d = await Clipboard.getData('text/plain');
    if (d?.text != null && d!.text!.isNotEmpty) {
      setState(() => ctrl.text = d.text!);
      whatNow(); // paste chesina ventane analyze
    } else {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Clipboard is empty! Copy something first.")));
    }
  }

  Future<void> pickPhoto() async {
    final src = await showModalBottomSheet<ImageSource>(context: context, backgroundColor: const Color(0xFF1C2340), builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(leading: const Icon(Icons.photo_camera_rounded), title: const Text("Camera"), onTap: () => Navigator.pop(c, ImageSource.camera)),
      ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text("Gallery / Screenshot"), onTap: () => Navigator.pop(c, ImageSource.gallery)),
    ])));
    if (src == null) return;
    final img = await ImagePicker().pickImage(source: src, imageQuality: 70, maxWidth: 1600);
    if (img == null) return;
    setState(() { file = File(img.path); fileName = img.name; mime = "image/jpeg"; });
    whatNow(); // photo pick chesina ventane analyze
  }

  Future<void> pickDoc() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'txt', 'jpg', 'jpeg', 'png']);
    if (res != null && res.files.single.path != null) {
      final ext = res.files.single.extension?.toLowerCase() ?? 'pdf';
      final m = {'pdf': 'application/pdf', 'txt': 'text/plain', 'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg'}[ext] ?? 'application/pdf';
      setState(() { file = File(res.files.single.path!); fileName = res.files.single.name; mime = m; });
      whatNow(); // file pick chesina ventane analyze
    }
  }

  Future<void> toggleVoice() async {
    if (listening) {
      setState(() => listening = false);
      await Voice.stop();
      return;
    }
    setState(() => listening = true);
    final ok = await Voice.start(
      context: context,
      onText: (t) { if (mounted) setState(() => ctrl.text = t); },
      onFinal: (_) { if (mounted) whatNow(); },
      onStop: () { if (mounted) setState(() => listening = false); },
    );
    if (!ok && mounted) setState(() => listening = false);
  }
void openCategorySheet(String title, String hint) {
final sheetCtrl = TextEditingController(text: ctrl.text);
showModalBottomSheet(
context: context,
isScrollControlled: true,
backgroundColor: const Color(0xFF1C2340),
shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
builder: (ctx) => Padding(
padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + 16, left: 16, right: 16, top: 16),
child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF00D4FF))),
const SizedBox(height: 8),
TextField(controller: sheetCtrl, maxLines: 4, autofocus: true, decoration: InputDecoration(hintText: hint, filled: true, fillColor: const Color(0xFF0A102E), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none))),
const SizedBox(height: 12),
Row(children: [
OutlinedButton.icon(icon: const Icon(Icons.content_paste, size: 16), label: const Text("Paste"), onPressed: () async {
final d = await Clipboard.getData('text/plain');
if (d?.text != null) sheetCtrl.text = d!.text!;
}),
const SizedBox(width: 8),
OutlinedButton.icon(icon: const Icon(Icons.photo, size: 16), label: const Text("Photo"), onPressed: () async {
Navigator.pop(ctx);
setState(() => cat = title);
await pickPhoto(); // pickPhoto ippudu auto ga analyze chesthundi
}),
const Spacer(),
ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1EC8FF), foregroundColor: Colors.black), onPressed: () {
if (sheetCtrl.text.trim().isEmpty) return;
Navigator.pop(ctx);
openResult(sheetCtrl.text.trim(), title, file, mime, fileName);
}, child: const Text("Analyze Now", style: TextStyle(fontWeight: FontWeight.bold)))
])
]),
),
);
}
void openResult(String input, String category, File? f, String? m, String? fn) {
if (category == "Ask Anything") {
Navigator.push(context, MaterialPageRoute(builder: (_) => ChatPage(initialText: input, initialFile: f, initialMime: m, initialFileName: fn)));
} else {
Navigator.push(context, MaterialPageRoute(builder: (_) => ResultPage(input: input.isEmpty ? "Analyze this file: $fn" : input, category: category, file: f, mimeType: m)));
}
}
void whatNow() {
if (cat == "Ask Anything" && ctrl.text.trim().isEmpty && file == null) {
Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatPage()));
return;
}
if (ctrl.text.trim().isEmpty && file == null) {
ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Paste text, speak, or attach a photo/file first!")));
return;
}
final f = file, m = mime, fn = fileName;
openResult(ctrl.text.trim(), cat!, f, m, fn);
setState(() { file = null; fileName = null; mime = null; if (cat == "Ask Anything") ctrl.clear(); });
}
static const modes = [
  {"name": "Scam Shield", "icon": Icons.shield_rounded, "color": Color(0xFFFF4D6D), "head": "Is this a scam?", "sub": "Check any SMS, WhatsApp, call, email, link, UPI or job offer in seconds."},
  {"name": "Doc Explainer", "icon": Icons.description_rounded, "color": Color(0xFF4DA3FF), "head": "Don't understand a document?", "sub": "Bill, agreement, govt letter, medical report, policy: get it in simple words."},
  {"name": "Study Buddy", "icon": Icons.school_rounded, "color": Color(0xFF3DDC97), "head": "Stuck on a lesson?", "sub": "Snap a textbook page or question: get explanation, notes and a quiz."},
  {"name": "Ask Anything", "icon": Icons.auto_awesome, "color": Color(0xFFFFC145), "head": "Ask me anything", "sub": "Full chat in your language: any question, photo, document or link. Get a clear answer and what to do."},
];
Map<String, Object> get curMode => modes.firstWhere((m) => m["name"] == cat, orElse: () => modes[0]);

@override
Widget build(BuildContext context) {
final m = curMode;
final col = m["color"] as Color;
return SafeArea(child: Padding(padding: const EdgeInsets.all(14), child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
Row(children: [
ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/icon.png', width: 36, height: 36, fit: BoxFit.cover)),
const SizedBox(width: 8),
const Text("WHAT NOW AI", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
const Spacer(),
Text("Hi, ${widget.userName.split(' ')[0]}", style: const TextStyle(color: Colors.white54, fontSize: 12)),
]),
const SizedBox(height: 12),
SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, children: modes.map((x) {
final sel = x["name"] == cat;
final c = x["color"] as Color;
return Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
selected: sel,
onSelected: (_) => setState(() => cat = x["name"] as String),
avatar: Icon(x["icon"] as IconData, size: 16, color: sel ? Colors.black : c),
label: Text(x["name"] as String, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: sel ? Colors.black : Colors.white)),
selectedColor: c, backgroundColor: const Color(0xFF1C2340), showCheckmark: false,
shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
));
}).toList())),
const SizedBox(height: 14),
Container(width: double.infinity, padding: const EdgeInsets.all(16), decoration: BoxDecoration(gradient: LinearGradient(colors: [col.withOpacity(0.30), const Color(0xFF1C2340)]), borderRadius: BorderRadius.circular(18)), child: Row(children: [
Icon(m["icon"] as IconData, color: col, size: 40),
const SizedBox(width: 12),
Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
Text(m["head"] as String, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
const SizedBox(height: 4),
Text(m["sub"] as String, style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.3)),
])),
])),
const SizedBox(height: 12),
Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFF1C2340), borderRadius: BorderRadius.circular(16)), child: Column(children: [
TextField(controller: ctrl, maxLines: 4, decoration: const InputDecoration(hintText: "Paste or type here...", hintStyle: TextStyle(color: Colors.white38), border: InputBorder.none)),
if (fileName != null) Row(children: [const Icon(Icons.attach_file, size: 16, color: Color(0xFF00D4FF)), const SizedBox(width: 6), Expanded(child: Text(fileName!, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))), GestureDetector(onTap: () => setState(() { file = null; fileName = null; }), child: const Icon(Icons.close, size: 16, color: Colors.red))]),
Align(alignment: Alignment.centerRight, child: IconButton(icon: const Icon(Icons.send_rounded, color: Colors.white70), onPressed: whatNow))
])),
const SizedBox(height: 12),
Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
_sBtn(Icons.content_paste_rounded, "Paste", doPaste),
_sBtn(Icons.photo_camera_outlined, "Photo", pickPhoto),
_sBtn(Icons.folder_outlined, "File", pickDoc),
_sBtn(Icons.link_rounded, "Link", doPaste),
_sBtn(listening ? Icons.mic : Icons.mic_none_rounded, listening ? "Stop" : "Voice", toggleVoice, act: listening),
]),
const SizedBox(height: 12),
SizedBox(width: double.infinity, height: 50, child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: col, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))), icon: Icon(m["icon"] as IconData, size: 20), label: Text(cat == "Scam Shield" ? "CHECK NOW" : (cat == "Doc Explainer" ? "EXPLAIN" : (cat == "Study Buddy" ? "TEACH ME" : "START CHAT")), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)), onPressed: whatNow)),
const SizedBox(height: 16),
const Text("Quick checks", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white70)),
const SizedBox(height: 8),
if (cat == "Scam Shield") ...[
_card(Icons.sms_failed_rounded, Colors.red, "SMS / WhatsApp message", "KYC, prize, parcel, bank alerts", () => openCategorySheet("Scam Shield", "Paste the suspicious message here...")),
_card(Icons.link_off_rounded, Colors.deepOrange, "Suspicious link / website", "Fake shopping, login, payment pages", () => openCategorySheet("Scam Shield", "Paste the link here...")),
_card(Icons.currency_rupee_rounded, Colors.green, "UPI / payment request", "Collect request, refund, QR scams", () => openCategorySheet("Scam Shield", "Paste the UPI message or upload a screenshot...")),
_card(Icons.work_rounded, Colors.orange, "Job / loan offer", "Work from home, task, instant loan", () => openCategorySheet("Scam Shield", "Paste the job or loan offer...")),
] else if (cat == "Doc Explainer") ...[
_card(Icons.receipt_long_rounded, Colors.green, "Bill / invoice", "Amount, due date, hidden charges", () => openCategorySheet("Doc Explainer", "Paste bill details or upload a photo...")),
_card(Icons.gavel_rounded, Colors.blue, "Agreement / contract", "Key points & risks before you sign", () => openCategorySheet("Doc Explainer", "Paste agreement text or upload a PDF...")),
_card(Icons.local_hospital_rounded, Colors.pinkAccent, "Medical report", "What the numbers mean (not a diagnosis)", () => openCategorySheet("Doc Explainer", "Paste report text or upload a photo...")),
_card(Icons.account_balance_rounded, Colors.purpleAccent, "Govt / bank letter", "What they want and by when", () => openCategorySheet("Doc Explainer", "Paste the letter or upload a photo...")),
] else if (cat == "Study Buddy") ...[
_card(Icons.menu_book_rounded, Colors.teal, "Explain a lesson", "Simple explanation + notes", () => openCategorySheet("Study Buddy", "Paste the lesson or upload a textbook photo...")),
_card(Icons.calculate_rounded, Colors.lightBlue, "Solve a question", "Step by step answer", () => openCategorySheet("Study Buddy", "Type the question or upload a photo...")),
_card(Icons.quiz_rounded, Colors.amber, "Make a quiz", "Practice questions with answers", () => openCategorySheet("Study Buddy", "Paste the topic or chapter text...")),
] else ...[
_card(Icons.flight_takeoff_rounded, Colors.purpleAccent, "Ticket / travel", "Rules, status, what to do", () => openCategorySheet("Ask Anything", "Paste PNR, ticket or travel details...")),
_card(Icons.chat_rounded, Colors.amber, "Open full chat", "Talk like ChatGPT, any topic, any language", () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatPage()))),
],
]))));
}
Widget _sBtn(IconData ic, String lb, VoidCallback t, {bool act = false}) => Column(children: [
InkWell(onTap: t, borderRadius: BorderRadius.circular(14), child: Container(width: 52, height: 52, decoration: BoxDecoration(color: act ? Colors.red.withOpacity(0.3) : const Color(0xFF1C2340), borderRadius: BorderRadius.circular(14)), child: Icon(ic, color: act ? Colors.red : Colors.white70))),
const SizedBox(height: 4),
Text(lb, style: const TextStyle(fontSize: 11, color: Colors.white70))
]);
Widget _card(IconData ic, Color c, String t, String sub, VoidCallback tap) => Padding(padding: const EdgeInsets.only(bottom: 10), child: InkWell(onTap: tap, borderRadius: BorderRadius.circular(14), child: Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFF1C2340), borderRadius: BorderRadius.circular(14)), child: Row(children: [
Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: c.withOpacity(0.15), borderRadius: BorderRadius.circular(10)), child: Icon(ic, color: c, size: 22)),
const SizedBox(width: 14),
Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 12))])
]))));
}
