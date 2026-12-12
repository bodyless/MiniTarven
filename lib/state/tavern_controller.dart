import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../logic/card_importer.dart';
import '../logic/group_chat.dart';
import '../logic/macros.dart';
import '../models/app_settings.dart';
import '../models/character_card.dart';
import '../models/chat_session.dart';
import '../models/world_book.dart';
import '../services/repository.dart';

class TavernController extends ChangeNotifier {
  TavernController(this.repo);

  final Repository repo;
  final _uuid = const Uuid();
  final _importer = const CardImporter();

  AppSettings settings = AppSettings();
  List<CharacterCard> characters = [];
  List<WorldBook> worlds = [];
  List<ChatSession> chats = [];
  List<String> warnings = [];
  bool ready = false;

  Future<void> load() async {
    final library = await repo.loadAll();
    settings = library.settings;
    characters = library.characters..sort((a, b) => a.name.compareTo(b.name));
    worlds = library.worlds..sort((a, b) => a.name.compareTo(b.name));
    chats = library.chats..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    warnings = library.warnings;
    ready = true;
    notifyListeners();
  }

  CharacterCard? characterById(String id) {
    for (final card in characters) {
      if (card.id == id) return card;
    }
    return null;
  }

  WorldBook? worldById(String id) {
    for (final book in worlds) {
      if (book.id == id) return book;
    }
    return null;
  }

  ChatSession? chatById(String id) {
    for (final chat in chats) {
      if (chat.id == id) return chat;
    }
    return null;
  }

  Future<void> saveSettings(AppSettings next) async {
    settings = next.copy();
    await repo.saveSettings(settings);
    notifyListeners();
  }

  CharacterCard createCharacter() {
    final card = CharacterCard.create(id: _uuid.v4());
    characters.add(card);
    return card;
  }

  Future<void> saveCharacter(CharacterCard card) async {
    final index = characters.indexWhere((item) => item.id == card.id);
    if (index < 0) {
      characters.add(card);
    } else {
      characters[index] = card;
    }
    characters.sort((a, b) => a.name.compareTo(b.name));
    await repo.saveCharacter(card);
    notifyListeners();
  }

  Future<void> deleteCharacter(String id) async {
    final owned = worlds.where((book) => book.originCharacterId == id).map((book) => book.id).toSet();
    final stillUsed = characters
        .where((card) => card.id != id)
        .expand((card) => card.linkedWorldIds)
        .toSet();
    characters.removeWhere((card) => card.id == id);
    final removedChats = <ChatSession>[];
    final keptGroups = <ChatSession>[];
    for (final chat in chats) {
      if (!chat.isGroup) {
        if (chat.characterId == id) removedChats.add(chat);
        continue;
      }
      final involved = chat.memberIds.contains(id) || chat.characterId == id;
      chat.memberIds.remove(id);
      chat.disabledMemberIds.remove(id);
      if (chat.characterId == id) {
        chat.characterId = chat.memberIds.isEmpty ? '' : chat.memberIds.first;
      }
      if (chat.memberIds.isEmpty) {
        removedChats.add(chat);
      } else if (involved) {
        keptGroups.add(chat);
      }
    }
    chats.removeWhere((chat) => removedChats.any((item) => item.id == chat.id));
    for (final chat in removedChats) {
      await repo.deleteChat(chat.id);
    }
    for (final chat in keptGroups) {
      await repo.saveChat(chat);
    }
    for (final worldId in owned.difference(stillUsed)) {
      worlds.removeWhere((book) => book.id == worldId);
      settings.globalWorldIds.remove(worldId);
      await repo.deleteWorld(worldId);
    }
    await repo.deleteCharacter(id);
    await repo.saveSettings(settings);
    notifyListeners();
  }

  WorldBook createWorld() {
    final book = WorldBook.empty(id: _uuid.v4());
    worlds.add(book);
    return book;
  }

  Future<void> saveWorld(WorldBook book) async {
    final index = worlds.indexWhere((item) => item.id == book.id);
    if (index < 0) {
      worlds.add(book);
    } else {
      worlds[index] = book;
    }
    worlds.sort((a, b) => a.name.compareTo(b.name));
    await repo.saveWorld(book);
    notifyListeners();
  }

  Future<void> deleteWorld(String id) async {
    worlds.removeWhere((book) => book.id == id);
    settings.globalWorldIds.remove(id);
    for (final card in characters) {
      card.linkedWorldIds.remove(id);
      if (card.embeddedWorldId == id) card.embeddedWorldId = null;
      await repo.saveCharacter(card);
    }
    await repo.deleteWorld(id);
    await repo.saveSettings(settings);
    notifyListeners();
  }

  Future<CharacterCard> importCharacterBytes(Uint8List bytes, {String fallbackName = '导入的角色'}) async {
    final imported = _importer.importCharacterBytes(bytes, fallbackName: fallbackName);
    imported.card.id = _uuid.v4();
    if (imported.world != null && imported.world!.entries.isNotEmpty) {
      imported.world!.id = _uuid.v4();
      imported.world!.originCharacterId = imported.card.id;
      imported.card.embeddedWorldId = imported.world!.id;
      imported.card.linkedWorldIds = [imported.world!.id];
      await saveWorld(imported.world!);
    }
    await saveCharacter(imported.card);
    if (_isPng(bytes)) await repo.saveCharacterPortrait(imported.card.id, bytes);
    return imported.card;
  }

  Future<void> savePortrait(CharacterCard card, Uint8List pngBytes) async {
    await repo.saveCharacterPortrait(card.id, pngBytes);
    notifyListeners();
  }

  Future<Uint8List?> portraitBytes(String id) async {
    final file = repo.characterPortrait(id);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  Future<WorldBook> importWorldBytes(Uint8List bytes, {String fallbackName = '导入的世界书'}) async {
    final book = _importer.importWorldBytes(bytes, fallbackName: fallbackName);
    book.id = _uuid.v4();
    book.originCharacterId = null;
    await saveWorld(book);
    return book;
  }

  Map<String, dynamic> exportCharacter(CharacterCard card) {
    final copy = card.copy();
    final embedded = copy.embeddedWorldId == null ? null : worldById(copy.embeddedWorldId!);
    if (embedded != null) {
      copy.data['character_book'] = embedded.toCharacterBook();
    }
    return copy.card;
  }

  Future<ChatSession> startChat(CharacterCard card) async {
    final userName = settings.userName.trim().isEmpty ? '你' : settings.userName.trim();
    final greetings = [
      for (final greeting in card.greetings)
        substituteParams(greeting, charName: card.name, userName: userName),
    ];
    final messages = <ChatMessage>[];
    if (greetings.isNotEmpty) {
      messages.add(
        ChatMessage.assistant(
          _uuid.v4(),
          greetings.first,
          swipes: greetings,
        ),
      );
    }
    final now = DateTime.now();
    final chat = ChatSession(
      id: _uuid.v4(),
      characterId: card.id,
      title: card.name.trim().isEmpty ? '聊天' : card.name.trim(),
      userName: userName,
      messages: messages,
      createdAt: now,
      updatedAt: now,
    );
    chats.insert(0, chat);
    await repo.saveChat(chat);
    notifyListeners();
    return chat;
  }

  Future<ChatSession> startGroupChat(List<CharacterCard> members, {String name = ''}) async {
    if (members.isEmpty) {
      throw ArgumentError('群聊至少要有一位角色');
    }
    final userName = settings.userName.trim().isEmpty ? '你' : settings.userName.trim();
    final memberNames = [
      for (final card in members) card.name.trim().isEmpty ? '未命名角色' : card.name.trim(),
    ].join(', ');
    final base = name.trim().isEmpty ? '群聊: $memberNames' : name.trim();
    final now = DateTime.now();
    final chat = ChatSession(
      id: _uuid.v4(),
      characterId: members.first.id,
      title: uniqueGroupTitle(base, chats.map((item) => item.title)),
      userName: userName,
      messages: const <ChatMessage>[],
      createdAt: now,
      updatedAt: now,
      isGroup: true,
      memberIds: [for (final card in members) card.id],
    );
    chats.insert(0, chat);
    await repo.saveChat(chat);
    notifyListeners();
    return chat;
  }

  /// 就地把这场一对一转成群。原来的消息留在同一条聊天里。
  Future<void> convertChatToGroup(ChatSession chat) async {
    if (chat.isGroup) return;
    final character = characterById(chat.characterId);
    final speaker = character == null || character.name.trim().isEmpty
        ? (chat.title.trim().isEmpty ? '角色' : chat.title.trim())
        : character.name.trim();
    applyGroupConversion(
      chat,
      speakerName: speaker,
      takenTitles: [for (final item in chats) if (item.id != chat.id) item.title],
    );
    await saveChat(chat);
  }

  Future<void> saveChat(ChatSession chat) async {
    chat.updatedAt = DateTime.now();
    final index = chats.indexWhere((item) => item.id == chat.id);
    if (index < 0) {
      chats.insert(0, chat);
    } else {
      chats[index] = chat;
    }
    chats.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    await repo.saveChat(chat);
    notifyListeners();
  }

  Future<void> deleteChat(String id) async {
    chats.removeWhere((chat) => chat.id == id);
    await repo.deleteChat(id);
    notifyListeners();
  }

  String newId() => _uuid.v4();
}

bool _isPng(Uint8List bytes) {
  return bytes.length >= 8 &&
      bytes[0] == 137 &&
      bytes[1] == 80 &&
      bytes[2] == 78 &&
      bytes[3] == 71;
}
