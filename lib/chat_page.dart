import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'extra_pages.dart';
import 'voice.dart';
import 'action_card.dart';

class ChatMsg {
  final bool user;
  final String text;
  final String? fileName;
  final List<Map<String, dynamic>> extraParts;
  ChatMsg(this.user, this.text, {this.fileName, this.extraParts = const []});
}

/// ChatGPT-style multi-turn chat (Ask Anything).
class ChatPage extends StatefulWidget {
  final String? initialText;
  final File? initialFile;
  final String? initialMime;
  final String? initialFileName;
  final Map<String, String>? restoreEntry; // reopen a saved chat from History
  final String? contextTitle, contextAnswer; // follow-up on a result
  const ChatPage({this.initialText, this.initialFile, this.initialMime, this.initialFileName, this.restoreEntry, this.contextTitle, this.contextAnswer, super.key});
  @override
  State<ChatPage> createState() => _ChatState();
}

class _ChatState extends State<ChatPage> {
  final List<ChatMsg> msgs = [];
  final ctrl = TextEditingController();
  final scroll = ScrollController();
  bool thinking = false, listening = false;
  File? file;
  String? fileName, mime;
  Map<String, String>? histEntry;

  @override
  void initState() {
    super.initState();
    final r = widget.restoreEntry;
    if (r != null) {
      histEntry = r;
      try {
        final list = jsonDecode(r["msgs"] ?? "[]") as List;
        for (final m in list) {
          msgs.add(ChatMsg(m["u"] == true, m["t"].toString(), fileName: m["f"]?.toString()));
        }
      } catch (_) {}
      if (msgs.isEmpty) { msgs.add(ChatMsg(true, r["title"] ?? "Earlier chat")); msgs.add(ChatMsg(false, r["content"] ?? "")); }
      WidgetsBinding.instance.addPostFrameCallback((_) => toBottom());
    }
    if (widget.contextAnswer != null) {
      msgs.add(ChatMsg(true, "Check this: ${widget.contextTitle ?? ""}"));
      final ca = widget.contextAnswer!;
      final isScamCtx = RegExp(r'^\s*RISK\s*:', caseSensitive: false, multiLine: true).hasMatch(ca);
      msgs.add(ChatMsg(false, isScamCtx ? ScamView.from(ca, true).plain() : ca));
    }
    if ((widget.initialText ?? "").trim().isNotEmpty || widget.initialFile != null) {
      file = widget.initialFile;
      mime = widget.initialMime;
      fileName = widget.initialFileName;
      ctrl.text = widget.initialText ?? "";
      WidgetsBinding.instance.addPostFrameCallback((_) => send());
    }
  }

  void toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  Future<void> send() async {
    final text = ctrl.text.trim();
    if ((text.isEmpty && file == null) || thinking) return;
    final (extraText, parts, err) = await fileToParts(file, mime);
    if (err != null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    final shown = text.isEmpty ? "Please check this file and tell me what to do." : text;
    setState(() {
      msgs.add(ChatMsg(true, shown + extraText, fileName: fileName, extraParts: parts));
      ctrl.clear();
      file = null; fileName = null; mime = null;
      thinking = true;
    });
    toBottom();

    final contents = msgs.map((m) => <String, dynamic>{
          "role": m.user ? "user" : "model",
          "parts": [{"text": m.text}, ...m.extraParts],
        }).toList();
    final hasLink = RegExp(r'https?://\S+').hasMatch(shown);
    final res = await askGemini(contents, system: chatSystemPrompt(), useUrlTool: hasLink);
    if (!mounted) return;
    setState(() {
      thinking = false;
      if (res.ok) {
        msgs.add(ChatMsg(false, res.text));
      } else {
        msgs.removeLast(); // let the user retry the same message
        ctrl.text = shown == "Please check this file and tell me what to do." ? "" : shown;
      }
    });
    if (!res.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.text)));
      return;
    }
    toBottom();
    await saveChat();
  }

  String get transcript => msgs.map((m) => "${m.user ? 'You' : 'WHAT NOW AI'}: ${m.text}").join("\n\n");

  Future<void> saveChat() async {
    final first = msgs.firstWhere((m) => m.user).text;
    final entry = histEntry ?? <String, String>{};
    entry["title"] = first.length > 40 ? "${first.substring(0, 40)}..." : first;
    entry["type"] = "Chat";
    entry["time"] = DateTime.now().toString().substring(0, 16);
    entry["content"] = transcript;
    entry["msgs"] = jsonEncode(msgs.map((m) => {"u": m.user, "t": m.text, if (m.fileName != null) "f": m.fileName}).toList());
    appHistory.remove(entry);
    appHistory.insert(0, entry);
    histEntry = entry;
    await saveHist();
  }

  Future<void> attach() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF1C2340),
      builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_camera_rounded), title: const Text("Camera"), onTap: () => Navigator.pop(c, "camera")),
        ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text("Gallery / Screenshot"), onTap: () => Navigator.pop(c, "gallery")),
        ListTile(leading: const Icon(Icons.folder_rounded), title: const Text("File (PDF, TXT, image)"), onTap: () => Navigator.pop(c, "file")),
        ListTile(leading: const Icon(Icons.content_paste_rounded), title: const Text("Paste text / link"), onTap: () => Navigator.pop(c, "paste")),
      ])),
    );
    if (choice == null) return;
    if (choice == "camera" || choice == "gallery") {
      final img = await ImagePicker().pickImage(source: choice == "camera" ? ImageSource.camera : ImageSource.gallery, imageQuality: 70, maxWidth: 1600);
      if (img != null) setState(() { file = File(img.path); fileName = img.name; mime = "image/jpeg"; });
    } else if (choice == "file") {
      final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'txt', 'jpg', 'jpeg', 'png']);
      if (res != null && res.files.single.path != null) {
        final ext = res.files.single.extension?.toLowerCase() ?? 'pdf';
        final m = {'pdf': 'application/pdf', 'txt': 'text/plain', 'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg'}[ext] ?? 'application/pdf';
        setState(() { file = File(res.files.single.path!); fileName = res.files.single.name; mime = m; });
      }
    } else {
      final d = await Clipboard.getData('text/plain');
      if (d?.text != null && d!.text!.isNotEmpty) {
        setState(() => ctrl.text = ctrl.text.isEmpty ? d.text! : "${ctrl.text}\n${d.text!}");
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Clipboard is empty. Copy something first.")));
      }
    }
  }

  Future<void> voice() async {
    if (listening) {
      setState(() => listening = false);
      await Voice.stop();
      return;
    }
    setState(() => listening = true);
    final ok = await Voice.start(
      context: context,
      onText: (t) { if (mounted) setState(() => ctrl.text = t); },
      onFinal: (_) { if (mounted) send(); },
      onStop: () { if (mounted) setState(() => listening = false); },
    );
    if (!ok && mounted) setState(() => listening = false);
  }

  void newChat() => setState(() { msgs.clear(); histEntry = null; ctrl.clear(); file = null; fileName = null; mime = null; });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A102E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A102E),
        title: const Text("Ask Anything", style: TextStyle(fontSize: 16)),
        actions: [
          if (msgs.isNotEmpty) IconButton(tooltip: "Share chat", icon: const Icon(Icons.share_rounded), onPressed: () => Share.share("$transcript\n\nChat with WHAT NOW AI")),
          IconButton(tooltip: "New chat", icon: const Icon(Icons.add_comment_rounded), onPressed: newChat),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: msgs.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text("Ask me anything, in any language.\nMessages, photos, documents, links, study, money, jobs, scams...\nI'll give a clear answer and what to do next.",
                          textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, height: 1.5)),
                    ),
                  )
                : ListView.builder(
                    controller: scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: msgs.length + (thinking ? 1 : 0),
                    itemBuilder: (c, i) {
                      if (i == msgs.length) {
                        return const Align(alignment: Alignment.centerLeft, child: Padding(padding: EdgeInsets.all(10), child: Text("WHAT NOW AI is thinking...", style: TextStyle(color: Colors.white54))));
                      }
                      final m = msgs[i];
                      final bubble = Align(
                        alignment: m.user ? Alignment.centerRight : Alignment.centerLeft,
                        child: GestureDetector(
                          onLongPress: () {
                            Clipboard.setData(ClipboardData(text: m.text));
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copied"), duration: Duration(seconds: 1)));
                          },
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
                            decoration: BoxDecoration(
                              gradient: m.user ? const LinearGradient(colors: [Color(0xFF1E88E5), Color(0xFF00B4D8)]) : null,
                              color: m.user ? null : const Color(0xFF161D3A),
                              border: m.user ? null : Border.all(color: Colors.white.withOpacity(0.06)),
                              borderRadius: BorderRadius.only(topLeft: const Radius.circular(18), topRight: const Radius.circular(18), bottomLeft: Radius.circular(m.user ? 18 : 4), bottomRight: Radius.circular(m.user ? 4 : 18)),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              if (m.fileName != null)
                                Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.attach_file, size: 14, color: Color(0xFF00D4FF)),
                                  const SizedBox(width: 4),
                                  Flexible(child: Text(m.fileName!, style: const TextStyle(fontSize: 12, color: Colors.white70), overflow: TextOverflow.ellipsis)),
                                ])),
                              SelectableText(m.text, style: const TextStyle(fontSize: 15, height: 1.5)),
                            ]),
                          ),
                        ),
                      );
                      if (m.user) return bubble;
                      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Padding(padding: const EdgeInsets.only(right: 8, top: 4), child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/icon.png', width: 26, height: 26))),
                        Expanded(child: bubble),
                      ]);
                    },
                  ),
          ),
          if (fileName != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                const Icon(Icons.attach_file, size: 16, color: Color(0xFF00D4FF)),
                const SizedBox(width: 6),
                Expanded(child: Text(fileName!, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
                GestureDetector(onTap: () => setState(() { file = null; fileName = null; mime = null; }), child: const Icon(Icons.close, size: 16, color: Colors.red)),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
            child: Row(children: [
              IconButton(icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.white70), onPressed: attach),
              Expanded(
                child: TextField(
                  controller: ctrl,
                  minLines: 1,
                  maxLines: 5,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText: listening ? "Listening..." : "Message WHAT NOW AI",
                    filled: true,
                    fillColor: const Color(0xFF1C2340),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  ),
                ),
              ),
              IconButton(icon: Icon(listening ? Icons.mic : Icons.mic_none_rounded, color: listening ? Colors.red : Colors.white70), onPressed: voice),
              IconButton(icon: Icon(Icons.send_rounded, color: thinking ? Colors.white24 : const Color(0xFF00D4FF)), onPressed: thinking ? null : send),
            ]),
          ),
        ]),
      ),
    );
  }
}
