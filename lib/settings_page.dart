import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'extra_pages.dart';
import 'main.dart';

class SettingsPage extends StatefulWidget {
  final String userName;
  const SettingsPage({required this.userName, super.key});
  @override
  State<SettingsPage> createState() => _SetState();
}

class _SetState extends State<SettingsPage> {
  static const bg = Color(0xFF0A102E);
  static const card = Color(0xFF1C2340);

  String get langLabel => appLanguage == "Auto" ? "Auto (same as my message)" : appLanguage;
  String get sizeLabel => textScale.value < 0.95 ? "Small" : (textScale.value > 1.05 ? "Large" : "Normal");

  void page(String title, List<Widget> children) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(16), children: children),
    )));
  }

  Widget para(String t, {bool bold = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(t, style: TextStyle(fontSize: bold ? 16 : 14, height: 1.5, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: bold ? Colors.white : Colors.white70)),
  );

  Future<void> pickLanguage() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: card,
      isScrollControlled: true,
      builder: (c) => SafeArea(child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.75),
        child: ListView(shrinkWrap: true, children: [
          const Padding(padding: EdgeInsets.all(16), child: Text("AI reply language", style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
          ...languageOptions.map((l) => ListTile(
            title: Text(l == "Auto" ? "Auto (same as my message)" : l),
            subtitle: l == "Auto" ? const Text("Type in Telugu, Hindi or English: AI replies the same way", style: TextStyle(fontSize: 12, color: Colors.white54)) : null,
            trailing: appLanguage == l ? const Icon(Icons.check_circle, color: Color(0xFF00D4FF)) : null,
            onTap: () => Navigator.pop(c, l),
          )),
        ]),
      )),
    );
    if (chosen == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_lang_v2', chosen);
    setState(() => appLanguage = chosen);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Language: ${chosen == "Auto" ? "Auto" : chosen}"), duration: const Duration(seconds: 1)));
  }

  Future<void> pickTextSize() async {
    final chosen = await showModalBottomSheet<double>(
      context: context,
      backgroundColor: card,
      builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.all(16), child: Text("Text size", style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
        for (final e in const [["Small", 0.9], ["Normal", 1.0], ["Large", 1.15]])
          ListTile(
            title: Text(e[0] as String),
            trailing: (textScale.value - (e[1] as double)).abs() < 0.01 ? const Icon(Icons.check_circle, color: Color(0xFF00D4FF)) : null,
            onTap: () => Navigator.pop(c, e[1] as double),
          ),
      ])),
    );
    if (chosen == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('text_scale', chosen);
    textScale.value = chosen;
    setState(() {});
  }

  Future<void> signOut() async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      backgroundColor: card,
      title: const Text("Sign out?"),
      content: const Text("Your history stays on this phone."),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text("Cancel")),
        ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text("Sign out")),
      ],
    ));
    if (ok != true) return;
    try { await GoogleSignIn().signOut(); } catch (_) {}
    try { if (firebaseReady) await FirebaseAuth.instance.signOut(); } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  Future<void> clearHistory() async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      backgroundColor: card,
      title: const Text("Delete all history?"),
      content: const Text("All saved results and chats on this phone will be deleted."),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text("Cancel")),
        ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text("Delete")),
      ],
    ));
    if (ok != true) return;
    appHistory.clear();
    await saveHist();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("History deleted")));
  }

  void openAccount() {
    String email = "", provider = widget.userName == "Guest" ? "Guest" : "Signed in";
    try {
      final u = firebaseReady ? FirebaseAuth.instance.currentUser : null;
      if (u != null) {
        email = u.email ?? "";
        provider = u.providerData.any((p) => p.providerId == "google.com") ? "Google" : "Email";
      }
    } catch (_) {}
    page("Account", [
      para(widget.userName, bold: true),
      if (email.isNotEmpty) para(email),
      para("Sign-in: $provider"),
      const SizedBox(height: 12),
      SizedBox(width: double.infinity, height: 48, child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
        icon: const Icon(Icons.logout_rounded),
        label: Text(widget.userName == "Guest" ? "Sign in with an account" : "Sign out"),
        onPressed: () { Navigator.pop(context); signOut(); },
      )),
    ]);
  }

  void openPrivacy() {
    page("Privacy & Security", [
      para("What happens to your data", bold: true),
      para("1. Your text, photos and files are sent securely (HTTPS) to Google Gemini AI only to get your answer."),
      para("2. History is saved only on this phone, not on our servers."),
      para("3. Never type your OTP, PIN, CVV or full card number into any app, including this one."),
      const SizedBox(height: 8),
      SizedBox(width: double.infinity, height: 48, child: OutlinedButton.icon(
        icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
        label: const Text("Delete all history", style: TextStyle(color: Colors.redAccent)),
        onPressed: clearHistory,
      )),
    ]);
  }

  void openHelp() {
    page("Help & How to use", [
      para("How to use", bold: true),
      para("Scam Shield: paste a message or link, or add a screenshot. You get SAFE / CAUTION / HIGH RISK, the reasons, what to do and how to do it."),
      para("Doc Explainer: add a photo or PDF of a bill, agreement or letter. You get key points, amounts, dates, risks and next steps."),
      para("Study Buddy: send a lesson or question. You get a simple explanation, notes and a quiz."),
      para("Ask Anything: full chat like ChatGPT. Ask follow-up questions in any language."),
      para("Buttons: Paste = paste copied text. Photo = camera or screenshot. File = PDF/TXT. Link = paste a link. Voice = speak instead of typing."),
      const SizedBox(height: 8),
      para("Scammed or lost money? Act fast", bold: true),
      para("1. Call 1930 (National Cyber Crime Helpline, India) right away."),
      para("2. Report at cybercrime.gov.in."),
      para("3. Call your bank's official number to block your card / UPI."),
      const SizedBox(height: 8),
      SizedBox(width: double.infinity, height: 48, child: OutlinedButton.icon(
        icon: const Icon(Icons.share_rounded),
        label: const Text("Share WHAT NOW AI with friends"),
        onPressed: () => Share.share("WHAT NOW AI: check any message, link or document for scams and get clear next steps."),
      )),
    ]);
  }

  void openAbout() {
    page("About", [
      para("WHAT NOW AI", bold: true),
      para("Version 1.1"),
      para("Send anything. Get clear actions."),
      para("AI answers can be wrong sometimes. For money, legal or health decisions, confirm with an official source or a professional."),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text("Settings", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.asset('assets/icon.png', width: 44, height: 44)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.userName, style: const TextStyle(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                const Text("WHAT NOW AI v1.1", style: TextStyle(color: Colors.white54, fontSize: 12)),
              ])),
            ]),
          ),
          const SizedBox(height: 12),
          _tile(Icons.person_rounded, "Account", "Profile and sign out", openAccount),
          _tile(Icons.language_rounded, "AI reply language", langLabel, pickLanguage),
          _tile(Icons.format_size_rounded, "Text size", sizeLabel, pickTextSize),
          _tile(Icons.shield_rounded, "Privacy & Security", "Your data and delete history", openPrivacy),
          _tile(Icons.help_rounded, "Help & How to use", "Guide and scam helpline", openHelp),
          _tile(Icons.info_outline_rounded, "About", "Version and disclaimer", openAbout),
        ],
      ),
    );
  }

  Widget _tile(IconData ic, String t, String sub, VoidCallback tap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: tap,
        tileColor: card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Icon(ic, color: Colors.white70),
        title: Text(t, style: const TextStyle(fontSize: 14)),
        subtitle: Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        trailing: const Icon(Icons.chevron_right, color: Colors.white38),
      ),
    );
  }
}
