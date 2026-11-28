import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'extra_pages.dart';
import 'settings_page.dart';

bool firebaseReady = false;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try { await Firebase.initializeApp(); firebaseReady = true; } catch (_) {}
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('what_now_history');
  if (raw != null) appHistory = (jsonDecode(raw) as List).map((e) => Map<String, String>.from(e)).toList();
  appLanguage = prefs.getString('app_lang') ?? "English";
  runApp(const WhatNowAI());
}

class WhatNowAI extends StatelessWidget {
  const WhatNowAI({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'WHAT NOW AI',
    theme: ThemeData.dark(useMaterial3: true).copyWith(scaffoldBackgroundColor: const Color(0xFF0A102E)),
    home: const SplashScreen(),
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
      final gUser = await GoogleSignIn().signIn();
      if (gUser == null) { setState(() => loading = false); return; }
      if (firebaseReady) {
        final gAuth = await gUser.authentication;
        await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(accessToken: gAuth.accessToken, idToken: gAuth.idToken));
      }
      if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MainScaffold(userName: gUser.displayName ?? "Google User")));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Google Sign-In: $e")));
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
          if (emailC.text.trim().isEmpty) return;
          Navigator.pop(context);
          if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MainScaffold(userName: emailC.text.trim().split('@')[0])));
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
  String? fileName, mime, cat = "General";
  bool listening = false;
  final stt.SpeechToText speech = stt.SpeechToText();

  Future<void> doPaste() async {
    final d = await Clipboard.getData('text/plain');
    if (d?.text != null && d!.text!.isNotEmpty) {
      setState(() => ctrl.text = d.text!);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Pasted! Now tap WHAT NOW"), duration: Duration(seconds: 1)));
    } else {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Clipboard is empty! Copy something first.")));
    }
  }

    Future<void> pickPhoto() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 50, maxWidth: 1024);
    if (img != null) setState(() { file = File(img.path); fileName = img.name; mime = "image/jpeg"; });
    }

  Future<void> pickDoc() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'txt', 'jpg', 'png']);
    if (res != null && res.files.single.path != null) {
      final ext = res.files.single.extension?.toLowerCase() ?? 'pdf';
      setState(() { file = File(res.files.single.path!); fileName = res.files.single.name; mime = ext == 'pdf' ? 'application/pdf' : 'image/jpeg'; });
    }
  }

  Future<void> toggleVoice() async {
    if (!listening) {
      var status = await Permission.microphone.request();
      if (!status.isGranted) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please allow Microphone permission in Settings")));
        return;
      }
      bool ok = await speech.initialize(onError: (e) {
        setState(() => listening = false);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Voice error: ${e.errorMsg}")));
      });
      if (ok) {
        setState(() => listening = true);
        speech.listen(onResult: (v) => setState(() => ctrl.text = v.recognizedWords));
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Speech recognition not available on this device")));
      }
    } else {
setState(() => listening = false);
speech.stop();
}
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
await pickPhoto();
}),
const Spacer(),
ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1EC8FF), foregroundColor: Colors.black), onPressed: () {
if (sheetCtrl.text.trim().isEmpty) return;
Navigator.pop(ctx);
Navigator.push(context, MaterialPageRoute(builder: (_) => ResultPage(input: sheetCtrl.text.trim(), category: title, file: file, mimeType: mime)));
}, child: const Text("Analyze Now", style: TextStyle(fontWeight: FontWeight.bold)))
])
]),
),
);
}
void whatNow() {
if (ctrl.text.trim().isEmpty && file == null) {
ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Paste text, speak, or attach a photo/file first!")));
return;
}
Navigator.push(context, MaterialPageRoute(builder: (_) => ResultPage(input: ctrl.text.trim().isEmpty ? "Analyze $fileName" : ctrl.text.trim(), category: cat!, file: file, mimeType: mime)));
}
@override
Widget build(BuildContext context) => SafeArea(child: Padding(padding: const EdgeInsets.all(14), child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
Row(children: [
ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/icon.png', width: 36, height: 36, fit: BoxFit.cover)),
const SizedBox(width: 8),
const Text("WHAT NOW AI", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
const Spacer(),
if (cat != "General") Chip(label: Text(cat!, style: const TextStyle(fontSize: 11)), onDeleted: () => setState(() => cat = "General"))
]),
const SizedBox(height: 14),
const Text("Anything confusing?\nSend a message, screenshot,\ndocument, link or photo.", style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.3)),
const SizedBox(height: 12),
Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFF1C2340), borderRadius: BorderRadius.circular(16)), child: Column(children: [
TextField(controller: ctrl, maxLines: 4, decoration: const InputDecoration(hintText: "Paste or type here...", hintStyle: TextStyle(color: Colors.white38), border: InputBorder.none)),
if (fileName != null) Row(children: [const Icon(Icons.attach_file, size: 16, color: Color(0xFF00D4FF)), const SizedBox(width: 6), Expanded(child: Text(fileName!, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))), GestureDetector(onTap: () => setState(() { file = null; fileName = null; }), child: const Icon(Icons.close, size: 16, color: Colors.red))]),
Align(alignment: Alignment.centerRight, child: IconButton(icon: const Icon(Icons.send_rounded, color: Colors.white70), onPressed: whatNow))
])),
const SizedBox(height: 12),
Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
_sBtn(Icons.content_paste_rounded, "Paste", doPaste),
_sBtn(Icons.photo_outlined, "Photo", pickPhoto),
_sBtn(Icons.folder_outlined, "File", pickDoc),
_sBtn(Icons.link_rounded, "Link", () { setState(() => cat = "Link Check"); doPaste(); }),
_sBtn(listening ? Icons.mic : Icons.mic_none_rounded, listening ? "Stop" : "Voice", toggleVoice, act: listening),
]),
const SizedBox(height: 12),
SizedBox(width: double.infinity, height: 48, child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1EC8FF), foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))), icon: const Icon(Icons.auto_awesome, size: 20), label: const Text("WHAT NOW", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)), onPressed: whatNow)),
const SizedBox(height: 14),
_card(Icons.warning_amber_rounded, Colors.red, "Suspicious message", "Is this a scam? (Scam Shield)", () => openCategorySheet("Scam Shield", "Paste suspicious SMS, WhatsApp message, or link here...")),
_card(Icons.receipt_long_rounded, Colors.green, "Payment / Bill", "What should I do?", () => openCategorySheet("Payment / Bill", "Paste bill details, UPI message, or upload bill photo...")),
_card(Icons.work_rounded, Colors.orange, "Job offer", "Is it genuine?", () => openCategorySheet("Job offer", "Paste job offer email, message, or company details...")),
_card(Icons.description_rounded, Colors.blue, "Agreement", "Key points & risks", () => openCategorySheet("Agreement", "Paste agreement text or upload PDF document...")),
_card(Icons.flight_takeoff_rounded, Colors.purpleAccent, "Flight / Ticket / Other", "Check status & rules", () => openCategorySheet("Ticket / General", "Paste PNR, flight details, or any confusing text...")),
]))));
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
