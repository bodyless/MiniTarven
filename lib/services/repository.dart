import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/app_settings.dart';
import '../models/character_card.dart';
import '../models/chat_session.dart';
import '../models/world_book.dart';

class LibrarySnapshot {
  const LibrarySnapshot({
    required this.settings,
    required this.characters,
    required this.worlds,
    required this.chats,
    required this.warnings,
  });

  final AppSettings settings;
  final List<CharacterCard> characters;
  final List<WorldBook> worlds;
  final List<ChatSession> chats;
  final List<String> warnings;
}

class Repository {
  Repository(this.root);

  final Directory root;
  final _json = const JsonEncoder.withIndent('  ');

  static Future<Repository> open() async {
    final docs = await getApplicationDocumentsDirectory();
    return Repository(Directory(p.join(docs.path, 'mini_tarven')));
  }

  Future<void> ensure() async {
    for (final name in ['characters', 'worlds', 'chats']) {
      await Directory(p.join(root.path, name)).create(recursive: true);
    }
  }

  Future<LibrarySnapshot> loadAll() async {
    await ensure();
    final warnings = <String>[];
    return LibrarySnapshot(
      settings: await _loadSettings(warnings),
      characters: await _loadDir('characters', CharacterCard.fromStored, warnings),
      worlds: await _loadDir('worlds', WorldBook.fromStored, warnings),
      chats: await _loadDir('chats', ChatSession.fromJson, warnings),
      warnings: warnings,
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    await ensure();
    await _write(File(p.join(root.path, 'settings.json')), settings.toJson());
  }

  Future<void> saveCharacter(CharacterCard card) async {
    await ensure();
    await _write(File(p.join(root.path, 'characters', '${card.id}.json')), card.toStored());
  }

  Future<void> saveWorld(WorldBook book) async {
    await ensure();
    await _write(File(p.join(root.path, 'worlds', '${book.id}.json')), book.toStored());
  }

  Future<void> saveChat(ChatSession chat) async {
    await ensure();
    await _write(File(p.join(root.path, 'chats', '${chat.id}.json')), chat.toJson());
  }

  File characterPortrait(String id) => File(p.join(root.path, 'characters', '$id.png'));

  Future<void> saveCharacterPortrait(String id, Uint8List bytes) async {
    await ensure();
    await characterPortrait(id).writeAsBytes(bytes, flush: true);
  }

  Future<void> deleteCharacter(String id) async {
    await _delete(p.join(root.path, 'characters', '$id.json'));
    await _delete(p.join(root.path, 'characters', '$id.png'));
  }

  Future<void> deleteWorld(String id) => _delete(p.join(root.path, 'worlds', '$id.json'));

  Future<void> deleteChat(String id) => _delete(p.join(root.path, 'chats', '$id.json'));

  Future<AppSettings> _loadSettings(List<String> warnings) async {
    final file = File(p.join(root.path, 'settings.json'));
    if (!await file.exists()) return AppSettings();
    try {
      return AppSettings.fromJson(_readMap(await file.readAsString()));
    } catch (error) {
      warnings.add('设置文件无法读取，已使用默认设置');
      return AppSettings();
    }
  }

  Future<List<T>> _loadDir<T>(
    String folder,
    T Function(Map raw) decode,
    List<String> warnings,
  ) async {
    final dir = Directory(p.join(root.path, folder));
    if (!await dir.exists()) return [];
    final items = <T>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        items.add(decode(_readMap(await entity.readAsString())));
      } catch (_) {
        warnings.add('跳过无法读取的文件 ${p.basename(entity.path)}');
      }
    }
    return items;
  }

  Map<String, dynamic> _readMap(String text) {
    final json = jsonDecode(text.replaceFirst('\uFEFF', ''));
    if (json is Map<String, dynamic>) return json;
    if (json is Map) return json.map((key, value) => MapEntry(key.toString(), value));
    throw const FormatException('JSON 根节点不是对象');
  }

  Future<void> _write(File file, Map<String, dynamic> json) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(_json.convert(json));
  }

  Future<void> _delete(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }
}
