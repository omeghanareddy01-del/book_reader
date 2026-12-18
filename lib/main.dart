import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart'; // `flutterfire configure` tho generate avtundi

const maxPdfBytes = 50 * 1024 * 1024; // 50 MB per PDF
const maxBooksPerUser = 5; // admin ki limit ledu

final books = FirebaseFirestore.instance.collection('books');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const BookApp());
}

class BookApp extends StatelessWidget {
  const BookApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Book Reader',
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        home: StreamBuilder<User?>(
          stream: FirebaseAuth.instance.authStateChanges(),
          builder: (c, s) {
            if (s.connectionState == ConnectionState.waiting) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            return s.data == null ? const LoginPage() : const HomePage();
          },
        ),
      );
}

// ---------------------------------------------------------------- LOGIN

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), pass = TextEditingController();
  final phone = TextEditingController(), code = TextEditingController();
  bool usePhone = false, busy = false;
  String? verificationId, error;
  ConfirmationResult? webConfirm;

  Future<void> run(Future<void> Function() f) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await f();
    } on FirebaseAuthException catch (e) {
      error = e.message;
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> sendOtp() => run(() async {
        final auth = FirebaseAuth.instance;
        final number = phone.text.trim(); // e.g. +919876543210
        if (kIsWeb) {
          webConfirm = await auth.signInWithPhoneNumber(number);
          setState(() => verificationId = 'web');
        } else {
          await auth.verifyPhoneNumber(
            phoneNumber: number,
            verificationCompleted: (c) => auth.signInWithCredential(c),
            verificationFailed: (e) => setState(() => error = e.message),
            codeSent: (id, _) => setState(() => verificationId = id),
            codeAutoRetrievalTimeout: (id) => verificationId = id,
          );
        }
      });

  Future<void> verifyOtp() => run(() async {
        final c = code.text.trim();
        if (kIsWeb) {
          await webConfirm!.confirm(c);
        } else {
          await FirebaseAuth.instance.signInWithCredential(
              PhoneAuthProvider.credential(verificationId: verificationId!, smsCode: c));
        }
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              const Icon(Icons.menu_book, size: 64),
              const SizedBox(height: 8),
              const Text('Book Reader',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
              const SizedBox(height: 24),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Email')),
                  ButtonSegment(value: true, label: Text('Phone')),
                ],
                selected: {usePhone},
                onSelectionChanged: (s) => setState(() => usePhone = s.first),
              ),
              const SizedBox(height: 16),
              if (!usePhone) ...[
                TextField(controller: email, decoration: const InputDecoration(labelText: 'Email')),
                TextField(
                    controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => run(() => FirebaseAuth.instance
                          .signInWithEmailAndPassword(email: email.text.trim(), password: pass.text)),
                  child: const Text('Login'),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => run(() => FirebaseAuth.instance
                          .createUserWithEmailAndPassword(email: email.text.trim(), password: pass.text)),
                  child: const Text('Create new account'),
                ),
              ] else ...[
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone (with country code)', hintText: '+919876543210'),
                ),
                if (verificationId != null)
                  TextField(
                    controller: code,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'OTP'),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : (verificationId == null ? sendOtp : verifyOtp),
                  child: Text(verificationId == null ? 'Send OTP' : 'Verify & Login'),
                ),
              ],
              if (busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- HOME

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser!;
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.doc('admins/${user.uid}').snapshots(),
      builder: (context, snap) {
        final isAdmin = snap.data?.exists ?? false;
        final tabs = ['All Books', 'My Books', if (isAdmin) 'Pending', if (isAdmin) 'Reports'];
        return DefaultTabController(
          key: ValueKey(isAdmin),
          length: tabs.length,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Book Reader'),
              actions: [
                IconButton(
                    icon: const Icon(Icons.logout),
                    tooltip: 'Logout',
                    onPressed: () => FirebaseAuth.instance.signOut()),
              ],
              bottom: TabBar(isScrollable: true, tabs: [for (final t in tabs) Tab(text: t)]),
            ),
            floatingActionButton: FloatingActionButton.extended(
              icon: const Icon(Icons.upload_file),
              label: const Text('Upload'),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => UploadPage(isAdmin: isAdmin))),
            ),
            body: TabBarView(children: [
              BookList(query: books.where('status', isEqualTo: 'approved'), isAdmin: isAdmin),
              BookList(query: books.where('ownerId', isEqualTo: user.uid), isAdmin: isAdmin),
              if (isAdmin) BookList(query: books.where('status', isEqualTo: 'pending'), isAdmin: true),
              if (isAdmin) const ReportList(),
            ]),
          ),
        );
      },
    );
  }
}

Future<void> deleteBook(DocumentSnapshot d) async {
  try {
    await FirebaseStorage.instance.ref(d['storagePath']).delete();
  } catch (_) {}
  await d.reference.delete();
}

class BookList extends StatelessWidget {
  final Query query;
  final bool isAdmin;
  const BookList({super.key, required this.query, required this.isAdmin});

  int _time(DocumentSnapshot d) => (d['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return StreamBuilder<QuerySnapshot>(
      stream: query.snapshots(),
      builder: (c, s) {
        if (s.hasError) return Center(child: Text('${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final docs = s.data!.docs.toList()..sort((a, b) => _time(b).compareTo(_time(a)));
        if (docs.isEmpty) return const Center(child: Text('Books ledu'));
        return ListView.builder(
          itemCount: docs.length,
          itemBuilder: (c, i) {
            final d = docs[i];
            final mine = d['ownerId'] == uid;
            final pending = d['status'] == 'pending';
            return ListTile(
              leading: const Icon(Icons.menu_book),
              title: Text(d['title']),
              subtitle: Text('by ${d['ownerName']}${pending ? '  •  approval kosam waiting' : ''}'),
              onTap: () => Navigator.push(
                  c,
                  MaterialPageRoute(
                      builder: (_) => ReaderPage(id: d.id, title: d['title'], url: d['fileUrl']))),
              trailing: PopupMenuButton<String>(
                onSelected: (v) async {
                  final messenger = ScaffoldMessenger.of(c);
                  if (v == 'approve') {
                    await d.reference.update({'status': 'approved'});
                  } else if (v == 'report') {
                    await FirebaseFirestore.instance.collection('reports').add({
                      'bookId': d.id,
                      'title': d['title'],
                      'reporterId': uid,
                      'createdAt': FieldValue.serverTimestamp(),
                    });
                    messenger.showSnackBar(const SnackBar(content: Text('Report pampamu. Thanks!')));
                  } else if (v == 'delete') {
                    await deleteBook(d);
                  }
                },
                itemBuilder: (_) => [
                  if (isAdmin && pending) const PopupMenuItem(value: 'approve', child: Text('Approve')),
                  const PopupMenuItem(value: 'report', child: Text('Report')),
                  if (mine || isAdmin) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class ReportList extends StatelessWidget {
  const ReportList({super.key});
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('reports').snapshots(),
      builder: (c, s) {
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final docs = s.data!.docs;
        if (docs.isEmpty) return const Center(child: Text('Reports ledu'));
        return ListView(
          children: [
            for (final r in docs)
              ListTile(
                leading: const Icon(Icons.flag),
                title: Text(r['title']),
                subtitle: const Text('Reported'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  TextButton(
                    child: const Text('Dismiss'),
                    onPressed: () => r.reference.delete(),
                  ),
                  TextButton(
                    child: const Text('Delete book'),
                    onPressed: () async {
                      final b = await books.doc(r['bookId']).get();
                      if (b.exists) await deleteBook(b);
                      await r.reference.delete();
                    },
                  ),
                ]),
              ),
          ],
        );
      },
    );
  }
}

// --------------------------------------------------------------- UPLOAD

class UploadPage extends StatefulWidget {
  final bool isAdmin;
  const UploadPage({super.key, required this.isAdmin});
  @override
  State<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<UploadPage> {
  final title = TextEditingController();
  PlatformFile? file;
  bool rights = false, busy = false;
  double progress = 0;
  String? error;

  Future<void> pick() async {
    final r = await FilePicker.platform
        .pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
    if (r == null) return;
    setState(() {
      file = r.files.single;
      if (title.text.isEmpty) title.text = file!.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
    });
  }

  Future<void> upload() async {
    final user = FirebaseAuth.instance.currentUser!;
    if (file == null || file!.bytes == null || title.text.trim().isEmpty) {
      setState(() => error = 'Title raasi, PDF select cheyandi.');
      return;
    }
    if (file!.size > maxPdfBytes) {
      setState(() => error = 'PDF 50 MB kanna takkuva undali.');
      return;
    }
    if (!rights) {
      setState(() => error = 'Rights checkbox tick cheyandi.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!widget.isAdmin) {
        final n = (await books.where('ownerId', isEqualTo: user.uid).count().get()).count ?? 0;
        if (n >= maxBooksPerUser) throw 'Meeru max $maxBooksPerUser books matrame upload cheyochu.';
      }
      final doc = books.doc();
      final path = 'books/${user.uid}/${doc.id}.pdf';
      final ref = FirebaseStorage.instance.ref(path);
      final task = ref.putData(file!.bytes!, SettableMetadata(contentType: 'application/pdf'));
      task.snapshotEvents.listen((e) {
        if (e.totalBytes > 0 && mounted) setState(() => progress = e.bytesTransferred / e.totalBytes);
      });
      await task;
      await doc.set({
        'title': title.text.trim(),
        'fileUrl': await ref.getDownloadURL(),
        'storagePath': path,
        'ownerId': user.uid,
        'ownerName': user.displayName ?? user.email ?? user.phoneNumber ?? 'User',
        'status': widget.isAdmin ? 'approved' : 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(widget.isAdmin ? 'Upload ayyindi!' : 'Upload ayyindi. Admin approve chesaka andariki kanipistundi.')));
      Navigator.pop(context);
    } catch (e) {
      setState(() => error = '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Upload Book')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Book title')),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.picture_as_pdf),
            label: Text(file?.name ?? 'PDF select cheyandi'),
            onPressed: busy ? null : pick,
          ),
          CheckboxListTile(
            value: rights,
            onChanged: busy ? null : (v) => setState(() => rights = v ?? false),
            title: const Text('Idi naa own book / naaku upload cheyadaniki hakkulu unnayi'),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          if (busy) LinearProgressIndicator(value: progress),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 16),
          FilledButton(onPressed: busy ? null : upload, child: const Text('Upload')),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- READER

class ReaderPage extends StatefulWidget {
  final String id, title, url;
  const ReaderPage({super.key, required this.id, required this.title, required this.url});
  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  SharedPreferences? prefs;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() => prefs = p));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: prefs == null
          ? const Center(child: CircularProgressIndicator())
          : PdfViewer.uri(
              Uri.parse(widget.url),
              initialPageNumber: prefs!.getInt('page_${widget.id}') ?? 1,
              params: PdfViewerParams(
                onPageChanged: (p) {
                  if (p != null) prefs!.setInt('page_${widget.id}', p);
                },
              ),
            ),
    );
  }
}
