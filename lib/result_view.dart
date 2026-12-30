import 'package:flutter/material.dart';
import 'extra_pages.dart';
import 'action_card.dart';

/// Which language to show headings in: en, te (Telugu script), tel (Telugu in English letters), hi.
String detectLang(String text) {
  if (RegExp(r'[\u0C00-\u0C7F]').hasMatch(text)) return "te";
  if (RegExp(r'[\u0900-\u097F]').hasMatch(text)) return "hi";
  if (appLanguage == "Telugu (English letters)") return "tel";
  if (appLanguage == "Telugu") return "te";
  if (appLanguage == "Hindi") return "hi";
  final hits = RegExp(r'\b(cheyyandi|cheyandi|cheyyali|cheyali|meeru|mee|idhi|idi|undi|ledu|ledhu|kaadu|kadu|ela|enti|kosam|chesi|vachina|chudandi|ivvandi|vaddu|ani|lo|ki)\b', caseSensitive: false)
      .allMatches(text)
      .length;
  return hits >= 4 ? "tel" : "en";
}

const Map<String, Map<String, String>> _labels = {
  "VERDICT": {"en": "Verdict", "te": "తీర్పు", "tel": "Teerpu", "hi": "फैसला"},
  "RISK SCORE": {"en": "Risk score", "te": "రిస్క్ స్కోర్", "tel": "Risk score", "hi": "रिस्क स्कोर"},
  "WHAT THIS IS": {"en": "What this is", "te": "ఇది ఏమిటి", "tel": "Idhi enti", "hi": "यह क्या है"},
  "WHY": {"en": "Why", "te": "ఎందుకు", "tel": "Enduku", "hi": "क्यों"},
  "RED FLAGS": {"en": "Red flags", "te": "ప్రమాద సంకేతాలు", "tel": "Danger signs", "hi": "खतरे के संकेत"},
  "WHAT TO DO NOW": {"en": "What to do now", "te": "ఇప్పుడు ఏం చేయాలి", "tel": "Ippudu em cheyyali", "hi": "अब क्या करें"},
  "HOW TO DO IT": {"en": "How to do it", "te": "ఎలా చేయాలి", "tel": "Ela cheyyali", "hi": "कैसे करें"},
  "IF YOU ALREADY PAID OR SHARED DETAILS": {"en": "Already paid or shared details?", "te": "ఇప్పటికే డబ్బు కట్టినా / వివరాలు ఇచ్చినా", "tel": "Already dabbu kattina / details ichina", "hi": "पैसे दे दिए या जानकारी दे दी?"},
  "KEY POINTS": {"en": "Key points", "te": "ముఖ్యమైన పాయింట్లు", "tel": "Mukhya points", "hi": "मुख्य बातें"},
  "AMOUNTS & DATES": {"en": "Amounts & dates", "te": "డబ్బు & తేదీలు", "tel": "Dabbu & dates", "hi": "रकम और तारीखें"},
  "WATCH OUT": {"en": "Watch out", "te": "జాగ్రత్త", "tel": "Jagratta", "hi": "सावधान"},
  "SIMPLE EXPLANATION": {"en": "Simple explanation", "te": "సులభమైన వివరణ", "tel": "Simple ga explanation", "hi": "आसान समझ"},
  "STEP BY STEP": {"en": "Step by step", "te": "దశల వారీగా", "tel": "Step by step", "hi": "स्टेप बाय स्टेप"},
  "QUICK NOTES": {"en": "Quick notes", "te": "ముఖ్య నోట్స్", "tel": "Quick notes", "hi": "ज़रूरी नोट्स"},
  "QUIZ": {"en": "Quiz", "te": "క్విజ్", "tel": "Quiz", "hi": "क्विज़"},
  "ANSWERS": {"en": "Answers", "te": "జవాబులు", "tel": "Answers", "hi": "जवाब"},
  "NEXT STEP": {"en": "Next step", "te": "తర్వాత ఏం చేయాలి", "tel": "Next em cheyyali", "hi": "अगला कदम"},
  "RISK CHECK": {"en": "Risk check", "te": "రిస్క్ చెక్", "tel": "Risk check", "hi": "रिस्क चेक"},
};

const Map<String, IconData> _icons = {
  "WHAT THIS IS": Icons.info_rounded,
  "WHY": Icons.search_rounded,
  "RED FLAGS": Icons.flag_rounded,
  "WHAT TO DO NOW": Icons.checklist_rounded,
  "HOW TO DO IT": Icons.touch_app_rounded,
  "IF YOU ALREADY PAID OR SHARED DETAILS": Icons.emergency_rounded,
  "KEY POINTS": Icons.list_alt_rounded,
  "AMOUNTS & DATES": Icons.event_note_rounded,
  "WATCH OUT": Icons.warning_amber_rounded,
  "SIMPLE EXPLANATION": Icons.lightbulb_rounded,
  "STEP BY STEP": Icons.stairs_rounded,
  "QUICK NOTES": Icons.sticky_note_2_rounded,
  "QUIZ": Icons.quiz_rounded,
  "ANSWERS": Icons.task_alt_rounded,
  "NEXT STEP": Icons.arrow_forward_rounded,
  "RISK CHECK": Icons.shield_rounded,
};

const Map<String, Color> _colors = {
  "WHAT TO DO NOW": Color(0xFF00D4FF),
  "HOW TO DO IT": Color(0xFF3DDC97),
  "IF YOU ALREADY PAID OR SHARED DETAILS": Color(0xFFFF4D6D),
  "WATCH OUT": Color(0xFFFFC145),
  "RED FLAGS": Color(0xFFFF8A3D),
  "WHY": Color(0xFFB388FF),
};

String label(String key, String lang) => _labels[key]?[lang] ?? _labels[key]?["en"] ?? key;

class Section {
  final String key; // "" = intro text
  final String body;
  Section(this.key, this.body);
}

List<Section> parseSections(String text) {
  final keys = _labels.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  final out = <Section>[];
  String curKey = "";
  final buf = StringBuffer();
  void flush() {
    final b = buf.toString().trim();
    if (b.isNotEmpty || curKey.isNotEmpty) out.add(Section(curKey, b));
    buf.clear();
  }

  for (final raw in text.split('\n')) {
    final line = raw.trim();
    String? found;
    for (final k in keys) {
      if (line.toUpperCase().startsWith("$k:") || line.toUpperCase() == k) { found = k; break; }
    }
    if (found != null) {
      flush();
      curKey = found;
      final rest = line.length > found.length ? line.substring(found.length).replaceFirst(RegExp(r'^\s*:\s*'), '') : "";
      if (rest.isNotEmpty) buf.writeln(rest);
    } else {
      buf.writeln(raw);
    }
  }
  flush();
  return out.where((s) => s.body.isNotEmpty).toList();
}

String verdictKind(String v) {
  final t = v.toUpperCase();
  if (t.contains("HIGH")) return "HIGH";
  if (t.contains("CAUTION")) return "CAUTION";
  if (t.contains("SAFE")) return "SAFE";
  return "";
}

String verdictText(String kind, String lang, bool scam) {
  const m = {
    "SAFE": {"en": "Looks safe", "te": "సురక్షితంగా ఉంది", "tel": "Safe ga undi", "hi": "सुरक्षित लगता है"},
    "CAUTION": {"en": "Be careful", "te": "జాగ్రత్తగా ఉండండి", "tel": "Jagratta ga undandi", "hi": "सावधान रहें"},
    "HIGH": {"en": "High risk", "te": "ప్రమాదం", "tel": "Danger, high risk", "hi": "खतरा"},
  };
  var s = m[kind]?[lang] ?? kind;
  if (kind == "HIGH" && scam) s = {"en": "High risk scam", "te": "ప్రమాదం: మోసం", "tel": "Danger: scam", "hi": "खतरा: धोखा"}[lang] ?? s;
  return s;
}

Color verdictColor(String kind) => kind == "HIGH" ? const Color(0xFFFF4D6D) : (kind == "CAUTION" ? const Color(0xFFFFC145) : const Color(0xFF3DDC97));

/// Plain text with headings in the reply language, for copy / share.
String localizedPlain(String text, {String? langHint}) {
  final lang = langHint ?? detectLang(text);
  final secs = parseSections(text);
  return secs.map((s) => s.key.isEmpty ? s.body : "${label(s.key, lang)}:\n${s.key == "VERDICT" ? verdictText(verdictKind(s.body), lang, true) : s.body}").join("\n\n");
}

/// Premium card view of an AI result.
class ResultBody extends StatelessWidget {
  final String text;
  final String category;
  const ResultBody({required this.text, required this.category, super.key});

  @override
  Widget build(BuildContext context) {
    if (category == "Scam Shield") return ActionCard(text: text, input: "", ok: true);
    final lang = detectLang(text);
    final secs = parseSections(text);
    final verdict = secs.where((s) => s.key == "VERDICT" || s.key == "RISK CHECK").map((s) => s.body).firstOrNull ?? "";
    final kind = verdictKind(verdict);
    final scoreStr = secs.where((s) => s.key == "RISK SCORE").map((s) => s.body).firstOrNull ?? "";
    final score = int.tryParse(RegExp(r'\d+').firstMatch(scoreStr)?.group(0) ?? "");
    final rest = secs.where((s) => s.key != "VERDICT" && s.key != "RISK SCORE" && s.key != "RISK CHECK").toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (kind.isNotEmpty) _hero(kind, lang, score),
      ...rest.map((s) => _card(s, lang)),
    ]);
  }

  Widget _hero(String kind, String lang, int? score) {
    final c = verdictColor(kind);
    final icon = kind == "HIGH" ? Icons.gpp_bad_rounded : (kind == "CAUTION" ? Icons.warning_rounded : Icons.verified_user_rounded);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [c.withOpacity(0.30), c.withOpacity(0.08)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: c.withOpacity(0.8), width: 1.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: c.withOpacity(0.2), shape: BoxShape.circle), child: Icon(icon, color: c, size: 30)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label("VERDICT", lang).toUpperCase(), style: const TextStyle(fontSize: 11, letterSpacing: 1.2, color: Colors.white60)),
            const SizedBox(height: 2),
            Text(verdictText(kind, lang, category == "Scam Shield"), style: TextStyle(color: c, fontSize: 22, fontWeight: FontWeight.w900)),
          ])),
          if (score != null) Text("$score", style: TextStyle(color: c, fontSize: 30, fontWeight: FontWeight.w900)),
        ]),
        if (score != null) ...[
          const SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: (score.clamp(0, 100)) / 100, minHeight: 8, color: c, backgroundColor: Colors.white12)),
          const SizedBox(height: 6),
          Text("${label("RISK SCORE", lang)}: $score / 100", style: const TextStyle(fontSize: 12, color: Colors.white60)),
        ],
      ]),
    );
  }

  Widget _card(Section s, String lang) {
    final c = _colors[s.key] ?? const Color(0xFF8FA3FF);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF161D3A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (s.key.isNotEmpty) ...[
          Row(children: [
            Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: c.withOpacity(0.15), borderRadius: BorderRadius.circular(8)), child: Icon(_icons[s.key] ?? Icons.label_rounded, color: c, size: 18)),
            const SizedBox(width: 10),
            Expanded(child: Text(label(s.key, lang), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c))),
          ]),
          const SizedBox(height: 10),
        ],
        SelectableText(s.body.trim(), style: const TextStyle(fontSize: 15, height: 1.55, color: Colors.white)),
      ]),
    );
  }
}
