import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'result_view.dart';

/// Scam Shield Action Card.
/// Risk levels: Danger, Suspicious, No warning signs found (grey, never "safe"),
/// and Could not check (AI failed / no internet / unclear answer).
enum Risk { danger, suspicious, noSigns, unknown }

const Map<String, Map<String, String>> _t = {
  "danger": {"en": "Danger", "te": "ప్రమాదం", "tel": "Danger (pramadam)", "hi": "खतरा"},
  "suspicious": {"en": "Suspicious", "te": "అనుమానాస్పదం", "tel": "Anumanam ga undi", "hi": "संदिग्ध"},
  "noSigns": {"en": "No warning signs found", "te": "హెచ్చరిక సంకేతాలు కనిపించలేదు", "tel": "Warning signs kanipinchaledu", "hi": "कोई चेतावनी संकेत नहीं मिला"},
  "unknown": {"en": "Could not check", "te": "చెక్ చేయలేకపోయాం", "tel": "Check cheyyalekapoyam", "hi": "जांच नहीं हो पाई"},
  "unknownSub": {"en": "Do not click or pay yet.", "te": "ఇప్పుడే క్లిక్ చేయకండి, డబ్బు కట్టకండి.", "tel": "Ippude click cheyyakandi, dabbu kattakandi.", "hi": "अभी क्लिक या भुगतान न करें।"},
  "noSignsSub": {"en": "This is not a guarantee. Stay careful.", "te": "ఇది గ్యారంటీ కాదు. జాగ్రత్తగా ఉండండి.", "tel": "Idi guarantee kaadu. Jagratta ga undandi.", "hi": "यह गारंटी नहीं है। सावधान रहें।"},
  "reason": {"en": "Why", "te": "కారణం", "tel": "Kaaranam", "hi": "कारण"},
  "steps": {"en": "Do these 3 things now", "te": "ఇప్పుడు ఈ 3 చేయండి", "tel": "Ippudu ee 3 cheyyandi", "hi": "अभी ये 3 काम करें"},
  "call": {"en": "Call 1930", "te": "1930 కి కాల్ చేయండి", "tel": "1930 ki call", "hi": "1930 पर कॉल करें"},
  "draft": {"en": "Make complaint draft", "te": "కంప్లయింట్ డ్రాఫ్ట్", "tel": "Complaint draft", "hi": "शिकायत ड्राफ्ट"},
  "share": {"en": "Share warning", "te": "హెచ్చరిక షేర్ చేయండి", "tel": "Warning share cheyyandi", "hi": "चेतावनी शेयर करें"},
  "retry": {"en": "Check again", "te": "మళ్ళీ చెక్ చేయండి", "tel": "Malli check cheyyandi", "hi": "फिर से जांचें"},
  "follow": {"en": "Ask a follow-up question", "te": "ఇంకో ప్రశ్న అడగండి", "tel": "Inko question adagandi", "hi": "और सवाल पूछें"},
  "copy": {"en": "Copy", "te": "కాపీ", "tel": "Copy", "hi": "कॉपी"},
  "portal": {"en": "Open cybercrime.gov.in", "te": "cybercrime.gov.in తెరవండి", "tel": "cybercrime.gov.in open", "hi": "cybercrime.gov.in खोलें"},
  "draftNote": {
    "en": "Fill the blanks yourself. Nothing was guessed. Keep screenshots and bank SMS ready.",
    "te": "ఖాళీలను మీరే నింపండి. ఏదీ ఊహించి రాయలేదు. స్క్రీన్‌షాట్లు, బ్యాంక్ SMS దగ్గర ఉంచుకోండి.",
    "tel": "Blanks meere fill cheyyandi. Emi guess chesi raayaledu. Screenshots, bank SMS ready ga pettukondi.",
    "hi": "खाली जगह खुद भरें। कुछ भी अनुमान से नहीं लिखा। स्क्रीनशॉट और बैंक SMS तैयार रखें।"
  },
  "callFail": {"en": "Could not open the dialer. Dial 1930 yourself.", "te": "డయలర్ తెరవలేదు. 1930 మీరే డయల్ చేయండి.", "tel": "Dialer open avvaledu. 1930 meere dial cheyyandi.", "hi": "डायलर नहीं खुला। 1930 खुद डायल करें।"},
};

String tr(String k, String lang) => _t[k]?[lang] ?? _t[k]?["en"] ?? k;

const Map<String, List<String>> _defaultSteps = {
  "en": ["Do not click any link, pay money, or share OTP/PIN.", "Check directly with the official app, website or branch, not with the number in the message.", "If you lost money, call 1930 right away and report at cybercrime.gov.in."],
  "te": ["ఏ లింక్ క్లిక్ చేయకండి, డబ్బు పంపకండి, OTP/PIN చెప్పకండి.", "మెసేజ్‌లోని నంబర్‌కి కాకుండా, అధికారిక యాప్/వెబ్‌సైట్/బ్రాంచ్‌లో నేరుగా చెక్ చేయండి.", "డబ్బు పోతే వెంటనే 1930 కి కాల్ చేసి, cybercrime.gov.in లో కంప్లయింట్ ఇవ్వండి."],
  "tel": ["Link click cheyyakandi, dabbu pampakandi, OTP/PIN cheppakandi.", "Message lo number ki kaakunda, official app/website/branch lo direct ga check cheyyandi.", "Dabbu poyithe ventane 1930 ki call chesi, cybercrime.gov.in lo complaint ivvandi."],
  "hi": ["कोई लिंक न खोलें, पैसे न भेजें, OTP/PIN न बताएं।", "मैसेज वाले नंबर पर नहीं, आधिकारिक ऐप/वेबसाइट/ब्रांच से सीधे जांचें।", "पैसे गए हों तो तुरंत 1930 पर कॉल करें और cybercrime.gov.in पर शिकायत करें।"],
};

const _heads = ["RISK", "REASON", "NEXT STEPS", "VERDICT", "RISK SCORE", "WHAT THIS IS", "WHY", "WHAT TO DO NOW", "HOW TO DO IT", "IF YOU ALREADY PAID OR SHARED DETAILS"];

Risk parseRisk(String t) {
  final m = RegExp(r'^\s*(RISK|VERDICT)\s*:\s*(.+)$', caseSensitive: false, multiLine: true).firstMatch(t);
  if (m == null) return Risk.unknown;
  final v = m.group(2)!.toUpperCase();
  if (v.contains("NO WARNING")) return Risk.noSigns;
  if (v.contains("DANGER") || v.contains("HIGH")) return Risk.danger;
  if (v.contains("SUSPICIOUS") || v.contains("CAUTION")) return Risk.suspicious;
  if (v.contains("SAFE")) return Risk.noSigns;
  return Risk.unknown;
}

String _noGuarantee(String s) => s.replaceAll(
    RegExp(r'(100\s*%|completely|totally|definitely|guaranteed)\s*(safe|secure)', caseSensitive: false), "no warning signs found");

final List<String> _headsSorted = [..._heads]..sort((a, b) => b.length.compareTo(a.length));

/// Returns (heading, rest of line) when a line is a section heading. Tolerates "**NEXT STEPS (do now):**", "3. NEXT STEPS -" etc.
(String, String)? headOf(String line) {
  final clean = line.replaceAll('*', '').replaceFirst(RegExp(r'^[^A-Za-z]+'), '');
  final u = clean.toUpperCase();
  for (final h in _headsSorted) {
    if (!u.startsWith(h)) continue;
    final after = clean.substring(h.length).trimLeft();
    if (after.isEmpty) return (h, "");
    if (after.startsWith(':') || after.startsWith('-') || after.startsWith('(')) {
      final i = after.indexOf(':');
      return (h, i >= 0 ? after.substring(i + 1).trim() : "");
    }
  }
  return null;
}

List<String> section(String t, List<String> names) {
  final out = <String>[];
  var on = false;
  for (final raw in t.split('\n')) {
    final line = raw.trim();
    final h = headOf(line);
    if (h != null) {
      on = names.contains(h.$1);
      if (on && h.$2.isNotEmpty) out.add(h.$2.replaceFirst(RegExp(r'^(\d+[.)]|[-•*])\s*'), ''));
      continue;
    }
    if (on && line.isNotEmpty) out.add(line.replaceFirst(RegExp(r'^(\d+[.)]|[-•*])\s*'), ''));
  }
  return out.map(_noGuarantee).where((s) => s.isNotEmpty).toList();
}

/// Language of the AI's own words (not the app setting), so labels match the text.
String contentLang(String text) {
  if (RegExp(r'[\u0C00-\u0C7F]').hasMatch(text)) return "te";
  if (RegExp(r'[\u0900-\u097F]').hasMatch(text)) return "hi";
  final hits = RegExp(r'\b(cheyyandi|cheyandi|cheyyakandi|cheyyali|meeru|mee|idhi|idi|undi|ledu|ledhu|kaadu|kadu|ela|enti|kosam|chesi|vachina|chudandi|ivvandi|vaddu|ani|lo|ki|dabbu|ledha|leda)\b', caseSensitive: false).allMatches(text).length;
  return hits >= 3 ? "tel" : "en";
}

String riskKey(Risk r) => r == Risk.danger ? "danger" : (r == Risk.suspicious ? "suspicious" : (r == Risk.noSigns ? "noSigns" : "unknown"));

Color riskColor(Risk r) => switch (r) {
      Risk.danger => const Color(0xFFFF4D6D),
      Risk.suspicious => const Color(0xFFFF9F43),
      Risk.noSigns => const Color(0xFF9AA3B2), // grey on purpose: not a "safe" badge
      Risk.unknown => const Color(0xFF7C8DB5),
    };

IconData riskIcon(Risk r) => switch (r) {
      Risk.danger => Icons.gpp_bad_rounded,
      Risk.suspicious => Icons.warning_rounded,
      Risk.noSigns => Icons.help_outline_rounded,
      Risk.unknown => Icons.cloud_off_rounded,
    };

class ScamView {
  final Risk risk;
  final List<String> reason, steps;
  final String lang;
  ScamView(this.risk, this.reason, this.steps, this.lang);

  factory ScamView.from(String text, bool ok, {String langHint = ""}) {
    final risk = ok ? parseRisk(text) : Risk.unknown;
    var reason = ok ? section(text, ["REASON", "WHAT THIS IS", "WHY"]) : <String>[];
    var steps = ok ? section(text, ["NEXT STEPS", "WHAT TO DO NOW"]) : <String>[];
    if (risk == Risk.unknown) steps = <String>[];
    final body = [...reason, ...steps].join(" ");
    final lang = langHint.isNotEmpty ? langHint : (body.trim().isEmpty ? detectLang(text) : contentLang(body));
    final defs = _defaultSteps[lang] ?? _defaultSteps["en"]!;
    if (steps.length < 3) steps = [...steps, ...defs.skip(steps.length)];
    if (reason.length > 2) reason = reason.sublist(0, 2);
    return ScamView(risk, reason, steps.take(3).toList(), lang);
  }

  String get title => tr(riskKey(risk), lang);
  String? get sub => risk == Risk.unknown ? tr("unknownSub", lang) : (risk == Risk.noSigns ? tr("noSignsSub", lang) : null);

  String plain() {
    final b = StringBuffer("$title${sub != null ? " - $sub" : ""}\n");
    if (reason.isNotEmpty) b.writeln("\n${tr("reason", lang)}:\n${reason.join("\n")}");
    b.writeln("\n${tr("steps", lang)}:");
    for (var i = 0; i < steps.length; i++) { b.writeln("${i + 1}. ${steps[i]}"); }
    return b.toString().trim();
  }
}

String _stripLinks(String s) => s.replaceAll(RegExp(r'(https?://\S+|www\.\S+)'), '[link removed]');

String warningText(ScamView v, String input) {
  final quote = _stripLinks(input.trim());
  final q = quote.isEmpty ? "" : "\n\"${quote.length > 200 ? "${quote.substring(0, 200)}..." : quote}\"\n";
  final head = {
    "en": "⚠️ Be careful! If you get a message like this, do not click links, share OTP/PIN or send money.",
    "te": "⚠️ జాగ్రత్త! ఇలాంటి మెసేజ్ వస్తే లింక్ క్లిక్ చేయకండి, OTP/PIN చెప్పకండి, డబ్బు పంపకండి.",
    "tel": "⚠️ Jagratta! Ilanti message vasthe link click cheyyakandi, OTP/PIN cheppakandi, dabbu pampakandi.",
    "hi": "⚠️ सावधान! ऐसा मैसेज आए तो लिंक न खोलें, OTP/PIN न बताएं, पैसे न भेजें।",
  }[v.lang] ?? "";
  final help = {
    "en": "Lost money? Call 1930 at once or report at cybercrime.gov.in",
    "te": "డబ్బు పోతే వెంటనే 1930 కి కాల్ చేయండి లేదా cybercrime.gov.in లో కంప్లయింట్ ఇవ్వండి",
    "tel": "Dabbu poyithe ventane 1930 ki call cheyyandi leda cybercrime.gov.in lo complaint ivvandi",
    "hi": "पैसे गए? तुरंत 1930 पर कॉल करें या cybercrime.gov.in पर शिकायत करें",
  }[v.lang] ?? "";
  final why = v.reason.isNotEmpty ? "\n${v.reason.first}" : "";
  return "$head\n$q\nWHAT NOW AI: ${v.title}$why\n\n$help";
}

/// Complaint draft: only the user's own message plus blanks. Nothing invented.
String complaintDraft(String input) {
  input = input.trim().replaceAll(RegExp(r'^["“”]+|["“”]+$'), '');
  final msg = input.trim().isEmpty ? "(screenshot attached)" : (input.trim().length > 600 ? "${input.trim().substring(0, 600)}..." : input.trim());
  return """To: National Cyber Crime Reporting Portal (cybercrime.gov.in) / Helpline 1930

Subject: Complaint about a suspected online fraud

I received the following suspicious message / call:
"$msg"

Details:
- Date and time it happened: ________
- Amount lost (if any): Rs. ________
- Scammer's phone number / UPI ID / link: ________
- Transaction ID / UTR number (if paid): ________
- My bank name and account (last 4 digits): ________

What happened, in my own words: ________

I request you to take action and help stop / reverse the transaction.

My name: ________
My mobile number: ________""";
}

Future<void> call1930(BuildContext context, String lang) async {
  try {
    final ok = await launchUrl(Uri(scheme: "tel", path: "1930"));
    if (!ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr("callFail", lang))));
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr("callFail", lang))));
  }
}

void showComplaintDraft(BuildContext context, String input, String lang) {
  final draft = complaintDraft(input);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF111833),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (ctx, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)))),
        const SizedBox(height: 14),
        Text(tr("draft", lang), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(tr("draftNote", lang), style: const TextStyle(color: Color(0xFFFFC145), fontSize: 13, height: 1.4)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFF161D3A), borderRadius: BorderRadius.circular(14)),
          child: SelectableText(draft, style: const TextStyle(fontSize: 14, height: 1.5)),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: const Icon(Icons.copy_rounded, size: 18), label: Text(tr("copy", lang)),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: draft));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copied"), duration: Duration(seconds: 1)));
            })),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: const Icon(Icons.share_rounded, size: 18), label: const Text("Share"),
            onPressed: () => Share.share(draft))),
        ]),
        const SizedBox(height: 10),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: const Color(0xFF1EC8FF), foregroundColor: Colors.black),
          icon: const Icon(Icons.open_in_new_rounded),
          label: Text(tr("portal", lang), style: const TextStyle(fontWeight: FontWeight.bold)),
          onPressed: () async {
            try { await launchUrl(Uri.parse("https://cybercrime.gov.in"), mode: LaunchMode.externalApplication); } catch (_) {}
          },
        ),
      ]),
    ),
  );
}

class ActionCard extends StatelessWidget {
  final String text;
  final String input;
  final bool ok;
  final VoidCallback? onRetry;
  const ActionCard({required this.text, required this.input, required this.ok, this.onRetry, super.key});

  @override
  Widget build(BuildContext context) {
    final v = ScamView.from(text, ok, langHint: ok ? "" : detectLang(input));
    final c = riskColor(v.risk);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [c.withOpacity(0.28), c.withOpacity(0.06)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border.all(color: c.withOpacity(0.85), width: 1.3),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: c.withOpacity(0.2), shape: BoxShape.circle), child: Icon(riskIcon(v.risk), color: c, size: 30)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v.title, style: TextStyle(color: c, fontSize: 22, fontWeight: FontWeight.w900)),
              if (v.sub != null) ...[
                const SizedBox(height: 4),
                Text(v.sub!, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
              ],
            ])),
          ]),
          if (v.reason.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(tr("reason", v.lang), style: const TextStyle(fontSize: 12, letterSpacing: 1, color: Colors.white60)),
            const SizedBox(height: 4),
            ...v.reason.map((r) => Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(r, style: const TextStyle(fontSize: 15, height: 1.45)))),
          ],
          if (!ok && text.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(text, style: const TextStyle(fontSize: 12, color: Colors.white54)),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xFF161D3A), borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr("steps", v.lang), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF00D4FF))),
          const SizedBox(height: 10),
          for (var i = 0; i < v.steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(radius: 12, backgroundColor: const Color(0xFF00D4FF), child: Text("${i + 1}", style: const TextStyle(color: Colors.black, fontSize: 12, fontWeight: FontWeight.bold))),
                const SizedBox(width: 10),
                Expanded(child: Text(v.steps[i], style: const TextStyle(fontSize: 15, height: 1.45))),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 14),
      if (!ok && onRetry != null) ...[
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          icon: const Icon(Icons.refresh_rounded), label: Text(tr("retry", v.lang)), onPressed: onRetry),
        const SizedBox(height: 10),
      ],
      ElevatedButton.icon(
        style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: const Color(0xFFFF4D6D), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        icon: const Icon(Icons.call_rounded),
        label: Text(tr("call", v.lang), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        onPressed: () => call1930(context, v.lang),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          icon: const Icon(Icons.edit_note_rounded), label: Text(tr("draft", v.lang), textAlign: TextAlign.center),
          onPressed: () => showComplaintDraft(context, input, v.lang))),
        const SizedBox(width: 10),
        Expanded(child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          icon: const Icon(Icons.share_rounded), label: Text(tr("share", v.lang), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
          onPressed: () => Share.share(warningText(v, input)))),
      ]),
    ]);
  }
}
