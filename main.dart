import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DictionaryApp());
}

class DictionaryApp extends StatelessWidget {
  const DictionaryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Simple Dictionary',
      theme: ThemeData(
        scaffoldBackgroundColor: const Color(0xFFFFF5F8),
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

class WordItem {
  final int id;
  final String word;
  final String meaning;

  const WordItem({
    required this.id,
    required this.word,
    required this.meaning,
  });

  factory WordItem.fromJson(Map<String, dynamic> json) {
    final word = (json['word'] ?? '').toString();
    String meaning = 'No definition found';

    final meanings = json['meanings'];
    if (meanings is List && meanings.isNotEmpty) {
      final firstMeaning = meanings.first;
      if (firstMeaning is Map<String, dynamic>) {
        final definitions = firstMeaning['definitions'];
        if (definitions is List && definitions.isNotEmpty) {
          final firstDef = definitions.first;
          if (firstDef is Map<String, dynamic>) {
            meaning = (firstDef['definition'] ?? meaning).toString();
          }
        }
      }
    }

    return WordItem(id: 0, word: word, meaning: meaning);
  }

  factory WordItem.fromMap(Map<String, dynamic> map) {
    return WordItem(
      id: (map['id'] as num?)?.toInt() ?? 0,
      word: (map['word'] ?? '').toString(),
      meaning: (map['meaning'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'word': word,
      'meaning': meaning,
    };
  }
}

class DictionaryService {
  Future<WordItem> fetchWord(String word) async {
    final clean = word.trim().toLowerCase();
    final uri = Uri.parse('https://api.dictionaryapi.dev/api/v2/entries/en/$clean');
    final res = await http.get(uri);

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      if (decoded is List && decoded.isNotEmpty) {
        return WordItem.fromJson(decoded.first as Map<String, dynamic>);
      }
      throw Exception('Invalid response');
    }
    if (res.statusCode == 404) {
      throw Exception('Word not found');
    }
    throw Exception('Request failed (${res.statusCode})');
  }
}

class LocalStorage {
  static const _key = 'saved_words_v1';

  Future<List<WordItem>> loadWords() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_key) ?? <String>[];
    return list.map((s) {
      final map = jsonDecode(s) as Map<String, dynamic>;
      return WordItem.fromMap(map);
    }).toList();
  }

  Future<void> saveWord(WordItem item) async {
    final prefs = await SharedPreferences.getInstance();
    final items = await loadWords();
    items.removeWhere((e) => e.word.toLowerCase() == item.word.toLowerCase());
    items.insert(
      0,
      WordItem(
        id: DateTime.now().millisecondsSinceEpoch,
        word: item.word,
        meaning: item.meaning,
      ),
    );
    await prefs.setStringList(
      _key,
      items.map((e) => jsonEncode(e.toMap())).toList(),
    );
  }

  Future<void> deleteWord(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final items = await loadWords();
    items.removeWhere((e) => e.id == id);
    await prefs.setStringList(
      _key,
      items.map((e) => jsonEncode(e.toMap())).toList(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _controller = TextEditingController();
  final _service = DictionaryService();
  final _storage = LocalStorage();

  WordItem? _result;
  List<WordItem> _saved = <WordItem>[];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final data = await _storage.loadWords();
    if (!mounted) return;
    setState(() => _saved = data);
  }

  Future<void> _search() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final word = await _service.fetchWord(text);
      if (!mounted) return;
      setState(() => _result = word);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _result = null;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_result == null) return;
    await _storage.saveWord(_result!);
    await _loadSaved();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Saved')),
    );
  }

  Future<void> _delete(int id) async {
    await _storage.deleteWord(id);
    await _loadSaved();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Simple Dictionary'),
        backgroundColor: const Color(0xFFDBEAFE),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      hintText: 'Enter an English word',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _search,
                  child: const Text('Search'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading) const CircularProgressIndicator(),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
            if (_result != null)
              Card(
                child: ListTile(
                  title: Text(_result!.word),
                  subtitle: Text(_result!.meaning),
                  trailing: IconButton(
                    icon: const Icon(Icons.bookmark_add),
                    onPressed: _save,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Saved Words',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _saved.isEmpty
                  ? const Center(child: Text('No saved words'))
                  : ListView.builder(
                itemCount: _saved.length,
                itemBuilder: (context, i) {
                  final item = _saved[i];
                  return Card(
                    child: ListTile(
                      title: Text(item.word),
                      subtitle: Text(item.meaning),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete),
                        onPressed: () => _delete(item.id),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}