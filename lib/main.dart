import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

final db = FirebaseFirestore.instance;
String get me => FirebaseAuth.instance.currentUser!.uid;
typedef Doc = Map<String, dynamic>;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
      options: const FirebaseOptions(
    apiKey: 'AIzaSyAf7H16vmFRUzx7n3Tg_PlWoPu4polZrTQ',
    appId: '1:324472437478:android:1affa01cc5068740345927',
    messagingSenderId: '324472437478',
    projectId: 'chat-app-6403e',
    storageBucket: 'chat-app-6403e.firebasestorage.app',
  ));
  runApp(MaterialApp(
    title: 'نبض',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, colorSchemeSeed: const Color(0xffff3d71)),
    builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
    home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (c, s) => s.hasData ? const Home() : const Login()),
  ));
}

void toast(BuildContext c, String t) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));
void open(BuildContext c, Widget w) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => w));
Widget field(TextEditingController c, String hint, {bool hide = false, int lines = 1}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextField(
        controller: c,
        obscureText: hide,
        maxLines: lines,
        decoration: InputDecoration(labelText: hint, border: const OutlineInputBorder())));
Widget avatar(Doc? u, [double r = 22]) {
  final p = u?['photo'] as String? ?? '';
  return CircleAvatar(
      radius: r,
      backgroundImage: p.isEmpty ? null : MemoryImage(base64Decode(p)),
      child: p.isEmpty ? Icon(Icons.person, size: r) : null);
}

Widget userTile(String id, {String? sub, VoidCallback? onTap}) =>
    StreamBuilder<DocumentSnapshot<Doc>>(
        stream: db.doc('users/$id').snapshots(),
        builder: (c, s) {
          final u = s.data?.data();
          return ListTile(
              leading: avatar(u),
              title: Text(u?['name'] ?? 'مستخدم'),
              subtitle: Text(sub ?? '@${u?['user'] ?? ''}', maxLines: 1),
              onTap: onTap ?? () => open(c, Profile(id)));
        });

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _Login();
}

class _Login extends State<Login> {
  final mail = TextEditingController(), pass = TextEditingController();
  Future<void> go(bool create) async {
    try {
      final a = FirebaseAuth.instance;
      create
          ? await a.createUserWithEmailAndPassword(email: mail.text.trim(), password: pass.text)
          : await a.signInWithEmailAndPassword(email: mail.text.trim(), password: pass.text);
    } on FirebaseAuthException catch (e) {
      if (mounted) toast(context, e.message ?? e.code);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
          body: Center(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(24), children: [
          const Text('نبض 💓', textAlign: TextAlign.center, style: TextStyle(fontSize: 42)),
          field(mail, 'الإيميل'),
          field(pass, 'كلمة السر', hide: true),
          FilledButton(onPressed: () => go(false), child: const Text('دخول')),
          TextButton(onPressed: () => go(true), child: const Text('إنشاء حساب جديد')),
        ]),
      ));
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _Home();
}

class _Home extends State<Home> {
  int i = 0;
  @override
  Widget build(BuildContext c) => Scaffold(
        body: SafeArea(child: [const Feed(), const Search(), const Upload(), const Inbox(), Profile(me)][i]),
        bottomNavigationBar: NavigationBar(
            selectedIndex: i,
            onDestinationSelected: (v) => setState(() => i = v),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home), label: 'الرئيسية'),
              NavigationDestination(icon: Icon(Icons.search), label: 'بحث'),
              NavigationDestination(icon: Icon(Icons.add_box), label: 'نشر'),
              NavigationDestination(icon: Icon(Icons.chat), label: 'رسائل'),
              NavigationDestination(icon: Icon(Icons.person), label: 'حسابي'),
            ]),
      );
}

class Feed extends StatelessWidget {
  const Feed({super.key});
  @override
  Widget build(BuildContext c) => StreamBuilder<QuerySnapshot<Doc>>(
      stream: db.collection('posts').orderBy('at', descending: true).limit(50).snapshots(),
      builder: (c, s) {
        final d = s.data?.docs ?? [];
        if (d.isEmpty) return const Center(child: Text('ماكو منشورات بعد ✨'));
        return PageView.builder(
            scrollDirection: Axis.vertical,
            itemCount: d.length,
            itemBuilder: (c, i) {
              final p = d[i].data();
              final likes = List<String>.from(p['likes'] ?? []);
              final liked = likes.contains(me);
              return Column(key: ValueKey(d[i].id), children: [
                userTile(p['by']),
                Expanded(child: (p['video'] ?? '') == '' ? const SizedBox() : Video(p['video'])),
                Padding(padding: const EdgeInsets.all(8), child: Text(p['text'] ?? '', style: const TextStyle(fontSize: 20))),
                TextButton.icon(
                    icon: Icon(liked ? Icons.favorite : Icons.favorite_border),
                    label: Text('${likes.length}'),
                    onPressed: () => d[i].reference.update({
                          'likes': liked ? FieldValue.arrayRemove([me]) : FieldValue.arrayUnion([me])
                        })),
              ]);
            });
      });
}

class Video extends StatefulWidget {
  final String url;
  const Video(this.url, {super.key});
  @override
  State<Video> createState() => _Video();
}

class _Video extends State<Video> {
  late final v = VideoPlayerController.networkUrl(Uri.parse(widget.url));
  @override
  void initState() {
    super.initState();
    v.initialize().then((_) {
      if (!mounted) return;
      v.setLooping(true);
      v.play();
      setState(() {});
    });
  }

  @override
  void dispose() {
    v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => !v.value.isInitialized
      ? const Center(child: CircularProgressIndicator())
      : GestureDetector(
          onTap: () => v.value.isPlaying ? v.pause() : v.play(),
          child: Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v))));
}

class Upload extends StatefulWidget {
  const Upload({super.key});
  @override
  State<Upload> createState() => _Upload();
}

class _Upload extends State<Upload> {
  final text = TextEditingController();
  XFile? file;
  bool busy = false;
  Future<void> send() async {
    if (text.text.trim().isEmpty && file == null) return;
    setState(() => busy = true);
    try {
      var url = '';
      if (file != null) {
        final ref = FirebaseStorage.instance.ref('videos/$me/${DateTime.now().millisecondsSinceEpoch}.mp4');
        await ref.putFile(File(file!.path), SettableMetadata(contentType: 'video/mp4'));
        url = await ref.getDownloadURL();
      }
      await db.collection('posts').add({
        'by': me, 'text': text.text.trim(), 'video': url, 'likes': [], 'at': FieldValue.serverTimestamp()
      });
      text.clear();
      file = null;
      if (mounted) toast(context, 'تم النشر ✓');
    } catch (e) {
      if (mounted) toast(context, 'ما انرفع: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext c) => ListView(padding: const EdgeInsets.all(16), children: [
        field(text, 'شنو ببالك؟', lines: 4),
        OutlinedButton.icon(
            icon: const Icon(Icons.video_library),
            label: Text(file == null ? 'اختار فيديو' : 'تم اختيار الفيديو ✓'),
            onPressed: () async {
              final f = await ImagePicker().pickVideo(source: ImageSource.gallery);
              if (mounted) setState(() => file = f);
            }),
        FilledButton(onPressed: busy ? null : send, child: Text(busy ? 'جاري الرفع…' : 'نشر 🚀')),
      ]);
}

class Search extends StatefulWidget {
  const Search({super.key});
  @override
  State<Search> createState() => _Search();
}

class _Search extends State<Search> {
  String q = '';
  late final users = db.collection('users').limit(200).snapshots();
  @override
  Widget build(BuildContext c) => Column(children: [
        Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'اسم أو يوزر'),
                onChanged: (v) => setState(() => q = v.toLowerCase().replaceAll('@', '')))),
        Expanded(
            child: StreamBuilder<QuerySnapshot<Doc>>(
                stream: users,
                builder: (c, s) => ListView(children: [
                      for (final d in s.data?.docs ?? <QueryDocumentSnapshot<Doc>>[])
                        if (d.id != me && '${d['name']} ${d['user']}'.toLowerCase().contains(q))
                          userTile(d.id)
                    ]))),
      ]);
}

class Profile extends StatelessWidget {
  final String id;
  const Profile(this.id, {super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: const Text('الملف الشخصي'), actions: [
        if (id == me) IconButton(icon: const Icon(Icons.logout), onPressed: FirebaseAuth.instance.signOut)
      ]),
      body: StreamBuilder<DocumentSnapshot<Doc>>(
          stream: db.doc('users/$id').snapshots(),
          builder: (c, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final u = s.data!.data();
            return ListView(padding: const EdgeInsets.all(20), children: [
              Center(child: avatar(u, 55)),
              Text(u?['name'] ?? 'كمّل ملفك الشخصي', textAlign: TextAlign.center, style: const TextStyle(fontSize: 24)),
              Text('@${u?['user'] ?? ''}', textAlign: TextAlign.center, textDirection: TextDirection.ltr),
              Text(u?['bio'] ?? '', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                  onPressed: () => open(c, id == me ? Edit(u) : Chat(id)),
                  child: Text(id == me ? 'تعديل الملف' : 'مراسلة 💬')),
              StreamBuilder<QuerySnapshot<Doc>>(
                  stream: db.collection('posts').where('by', isEqualTo: id).snapshots(),
                  builder: (c, p) => Column(children: [
                        Text('المنشورات: ${p.data?.docs.length ?? 0}'),
                        for (final d in p.data?.docs ?? <QueryDocumentSnapshot<Doc>>[])
                          Card(
                              child: ListTile(
                                  leading: Icon(d['video'] == '' ? Icons.notes : Icons.play_circle),
                                  title: Text(d['text']))),
                      ])),
            ]);
          }));
}

class Edit extends StatefulWidget {
  final Doc? u;
  const Edit(this.u, {super.key});
  @override
  State<Edit> createState() => _Edit();
}

class _Edit extends State<Edit> {
  late final name = TextEditingController(text: widget.u?['name']);
  late final user = TextEditingController(text: widget.u?['user']);
  late final bio = TextEditingController(text: widget.u?['bio']);
  late String photo = widget.u?['photo'] ?? '';

  Future<void> pick() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 256, maxHeight: 256, imageQuality: 70);
    if (f == null) return;
    final b = await f.readAsBytes();
    if (mounted) setState(() => photo = base64Encode(b));
  }

  Future<void> save() async {
    final n = user.text.trim().toLowerCase();
    if (name.text.trim().isEmpty || !RegExp(r'^[a-z0-9_.]{3,20}$').hasMatch(n) || n.startsWith('.')) {
      return toast(context, 'اكتب الاسم، ويوزر انكليزي من 3 أحرف أو أكثر');
    }
    try {
      await db.runTransaction((t) async {
        final claim = db.doc('usernames/$n');
        final taken = await t.get(claim);
        if (taken.exists && taken['uid'] != me) throw 'اليوزر محجوز';
        final old = widget.u?['user'];
        if (old != null && old != n) t.delete(db.doc('usernames/$old'));
        t.set(claim, {'uid': me});
        t.set(db.doc('users/$me'), {'name': name.text.trim(), 'user': n, 'bio': bio.text.trim(), 'photo': photo});
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: const Text('تعديل الملف')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        GestureDetector(onTap: pick, child: Center(child: avatar({'photo': photo}, 55))),
        const Text('اضغط على الصورة لتغييرها', textAlign: TextAlign.center),
        field(name, 'الاسم'),
        field(user, 'اليوزر'),
        field(bio, 'البايو', lines: 3),
        FilledButton(onPressed: save, child: const Text('حفظ')),
      ]));
}

class Inbox extends StatelessWidget {
  const Inbox({super.key});
  @override
  Widget build(BuildContext c) => StreamBuilder<QuerySnapshot<Doc>>(
      stream: db.collection('chats').where('members', arrayContains: me).snapshots(),
      builder: (c, s) {
        final d = [...?s.data?.docs];
        d.sort((a, b) => (b['at'] as int).compareTo(a['at'] as int));
        if (d.isEmpty) return const Center(child: Text('ماكو رسائل بعد'));
        return ListView(children: [
          for (final x in d)
            Builder(builder: (c) {
              final other = (x['members'] as List).firstWhere((m) => m != me, orElse: () => me) as String;
              return userTile(other, sub: x['last'], onTap: () => open(c, Chat(other)));
            })
        ]);
      });
}

class Chat extends StatefulWidget {
  final String other;
  const Chat(this.other, {super.key});
  @override
  State<Chat> createState() => _Chat();
}

class _Chat extends State<Chat> {
  final text = TextEditingController();
  late final ids = [me, widget.other]..sort();
  late final chat = db.doc('chats/${ids.join('_')}');
  late final messages = chat.collection('messages').orderBy('at', descending: true).limit(100).snapshots();

  Future<void> send() async {
    final t = text.text.trim();
    if (t.isEmpty) return;
    text.clear();
    final at = DateTime.now().millisecondsSinceEpoch;
    try {
      final batch = db.batch()
        ..set(chat, {'members': ids, 'last': t, 'at': at})
        ..set(chat.collection('messages').doc(), {'from': me, 'text': t, 'at': at});
      await batch.commit();
    } catch (e) {
      if (mounted) toast(context, 'ما اندزت: $e');
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(titleSpacing: 0, title: userTile(widget.other)),
      body: SafeArea(
          child: Column(children: [
        Expanded(
            child: StreamBuilder<QuerySnapshot<Doc>>(
                stream: messages,
                builder: (c, s) => ListView(reverse: true, padding: const EdgeInsets.all(12), children: [
                      for (final m in s.data?.docs ?? <QueryDocumentSnapshot<Doc>>[])
                        Align(
                            alignment: m['from'] == me ? Alignment.centerRight : Alignment.centerLeft,
                            child: Card(
                                color: m['from'] == me ? const Color(0xff7c4dff) : null,
                                child: Padding(padding: const EdgeInsets.all(12), child: Text(m['text']))))
                    ]))),
        Row(children: [
          Expanded(child: Padding(padding: const EdgeInsets.all(8), child: field(text, 'اكتب رسالة…'))),
          IconButton(icon: const Icon(Icons.send), onPressed: send),
        ]),
      ])));
}
