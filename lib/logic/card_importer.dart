import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/character_card.dart';
import '../models/world_book.dart';

class ImportedCharacter {
  const ImportedCharacter({required this.card, this.world});

  final CharacterCard card;
  final WorldBook? world;
}

class CardImporter {
  const CardImporter();

  ImportedCharacter importCharacterBytes(Uint8List bytes, {String fallbackName = '导入的角色'}) {
    final text = _textFromBytes(bytes);
    final json = jsonDecode(text);
    if (json is List) {
      if (json.isEmpty || json.first is! Map) {
        throw const FormatException('角色文件里没有可用的卡片');
      }
      return importCharacterMap(json.first as Map, fallbackName: fallbackName);
    }
    if (json is Map) return importCharacterMap(json, fallbackName: fallbackName);
    throw const FormatException('无法识别的角色文件');
  }

  ImportedCharacter importCharacterMap(Map raw, {String fallbackName = '导入的角色'}) {
    final map = raw.map((key, value) => MapEntry(key.toString(), value));
    if (map['card'] is Map && map['data'] == null && map['spec'] == null) {
      final stored = CharacterCard.fromStored(map);
      return ImportedCharacter(card: stored);
    }
    final card = CharacterCard(
      id: '',
      linkedWorldIds: [],
      card: Map<String, dynamic>.from(map),
    );
    if (card.name.trim().isEmpty) card.name = fallbackName;
    WorldBook? world;
    final book = card.data['character_book'];
    if (book is Map) {
      world = importWorldMap(book, fallbackName: '${card.name} 的世界书');
      if (world.entries.isEmpty) world = null;
    }
    return ImportedCharacter(card: card, world: world);
  }

  WorldBook importWorldBytes(Uint8List bytes, {String fallbackName = '导入的世界书'}) {
    final text = utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', '');
    final json = jsonDecode(text);
    if (json is! Map) throw const FormatException('世界书必须是 JSON 对象');
    return importWorldMap(json, fallbackName: fallbackName);
  }

  WorldBook importWorldMap(Map raw, {String fallbackName = '导入的世界书'}) {
    final map = raw.map((key, value) => MapEntry(key.toString(), value));
    if (map['data'] is Map && (map['data'] as Map)['character_book'] is Map) {
      final cardName = ((map['data'] as Map)['name'] ?? map['name'] ?? fallbackName).toString();
      return importWorldMap(
        (map['data'] as Map)['character_book'] as Map,
        fallbackName: '$cardName 的世界书',
      );
    }
    if (map['kind'] == 'memory' && map['entries'] is List) {
      return WorldBook(
        id: '',
        name: (map['name'] ?? fallbackName).toString(),
        entries: WorldBook.fromStored({'entries': map['entries']}).entries,
      );
    }
    Object? entries = map['entries'];
    if (entries == null && _looksLikeEntries(map)) entries = map;
    if (entries == null) {
      throw const FormatException('文件里没有世界书条目（entries）');
    }
    final name = (map['name'] ?? fallbackName).toString();
    final book = WorldBook.fromStored({
      'id': (map['id'] ?? '').toString(),
      'name': name,
      'originCharacterId': map['originCharacterId'],
      'entries': entries,
    });
    if (book.name.trim().isEmpty) book.name = fallbackName;
    return book;
  }

  bool _looksLikeEntries(Map<String, dynamic> map) {
    if (map.isEmpty) return false;
    return map.values.every((value) {
      return value is Map &&
          (value.containsKey('content') || value.containsKey('key') || value.containsKey('keys'));
    });
  }

  String _textFromBytes(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 137 &&
        bytes[1] == 80 &&
        bytes[2] == 78 &&
        bytes[3] == 71) {
      final embedded = extractPngCharacter(bytes);
      if (embedded == null) {
        throw const FormatException('这张 PNG 里没有角色卡数据');
      }
      return embedded;
    }
    return utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', '');
  }
}

/// Reads a SillyTavern `chara` or `ccv3` text chunk out of a PNG card.
String? extractPngCharacter(Uint8List bytes) {
  if (bytes.length < 8) return null;
  const signature = [137, 80, 78, 71, 13, 10, 26, 10];
  for (var i = 0; i < signature.length; i++) {
    if (bytes[i] != signature[i]) return null;
  }
  final data = ByteData.sublistView(bytes);
  var offset = 8;
  String? chara;
  String? ccv3;
  while (offset + 12 <= bytes.length) {
    final length = data.getUint32(offset);
    final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
    final start = offset + 8;
    final end = start + length;
    if (end + 4 > bytes.length) break;
    final chunk = bytes.sublist(start, end);
    final text = _pngText(type, chunk);
    if (text != null) {
      if (text.$1 == 'ccv3') ccv3 = text.$2;
      if (text.$1 == 'chara') chara = text.$2;
    }
    offset = end + 4;
  }
  final payload = ccv3 ?? chara;
  if (payload == null) return null;
  final trimmed = payload.trim();
  if (trimmed.startsWith('{') || trimmed.startsWith('[')) return trimmed;
  try {
    final decoded = base64.decode(trimmed.replaceAll(RegExp(r'\s'), ''));
    return utf8.decode(decoded);
  } catch (_) {
    return null;
  }
}

(String, String)? _pngText(String type, Uint8List chunk) {
  if (type == 'tEXt') {
    final split = chunk.indexOf(0);
    if (split <= 0) return null;
    final keyword = latin1.decode(chunk.sublist(0, split));
    final text = latin1.decode(chunk.sublist(split + 1));
    return (keyword, text);
  }
  if (type == 'iTXt') {
    final split = chunk.indexOf(0);
    if (split <= 0 || split + 5 >= chunk.length) return null;
    final keyword = latin1.decode(chunk.sublist(0, split));
    final compressed = chunk[split + 1] == 1;
    if (compressed) return null;
    var cursor = split + 3;
    for (var field = 0; field < 2; field++) {
      final next = chunk.indexOf(0, cursor);
      if (next < 0) return null;
      cursor = next + 1;
    }
    return (keyword, utf8.decode(chunk.sublist(cursor), allowMalformed: true));
  }
  if (type == 'zTXt') {
    final split = chunk.indexOf(0);
    if (split <= 0 || split + 2 >= chunk.length) return null;
    final keyword = latin1.decode(chunk.sublist(0, split));
    try {
      final text = utf8.decode(zlib.decode(chunk.sublist(split + 2)));
      return (keyword, text);
    } catch (_) {
      return null;
    }
  }
  return null;
}

/// Writes a SillyTavern card into a PNG, same as the tavern `chara` / `ccv3` chunks.
Uint8List writeCharacterCardPng(Uint8List png, String jsonText) {
  if (!_isPngSignature(png)) {
    throw const FormatException('角色卡图片必须是 PNG');
  }
  final chunks = _readPngChunks(png).where((chunk) => !_isCharacterMetadata(chunk)).toList();
  final iend = chunks.lastIndexWhere((chunk) => chunk.type == 'IEND');
  if (iend < 0) throw const FormatException('PNG 不完整');
  final encoded = base64Encode(utf8.encode(jsonText));
  final inserted = <_PngChunk>[_textChunk('chara', encoded)];
  final decoded = jsonDecode(jsonText);
  if (decoded is Map) {
    final v3 = Map<String, dynamic>.from(decoded);
    v3['spec'] = 'chara_card_v3';
    v3['spec_version'] = '3.0';
    inserted.add(_textChunk('ccv3', base64Encode(utf8.encode(jsonEncode(v3)))));
  }
  chunks.insertAll(iend, inserted);
  return _encodePng(chunks);
}

bool _isPngSignature(Uint8List bytes) {
  const signature = [137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < signature.length) return false;
  for (var i = 0; i < signature.length; i++) {
    if (bytes[i] != signature[i]) return false;
  }
  return true;
}

class _PngChunk {
  const _PngChunk(this.type, this.data);

  final String type;
  final Uint8List data;
}

List<_PngChunk> _readPngChunks(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);
  final chunks = <_PngChunk>[];
  var offset = 8;
  while (offset + 12 <= bytes.length) {
    final length = view.getUint32(offset);
    final type = latin1.decode(bytes.sublist(offset + 4, offset + 8));
    final start = offset + 8;
    final end = start + length;
    if (end + 4 > bytes.length) break;
    chunks.add(_PngChunk(type, Uint8List.fromList(bytes.sublist(start, end))));
    offset = end + 4;
    if (type == 'IEND') break;
  }
  return chunks;
}

bool _isCharacterMetadata(_PngChunk chunk) {
  final text = _pngText(chunk.type, chunk.data);
  if (text == null) return false;
  final keyword = text.$1.toLowerCase();
  return keyword == 'chara' || keyword == 'ccv3';
}

_PngChunk _textChunk(String keyword, String text) {
  final data = Uint8List.fromList([...latin1.encode(keyword), 0, ...latin1.encode(text)]);
  return _PngChunk('tEXt', data);
}

Uint8List _encodePng(List<_PngChunk> chunks) {
  final builder = BytesBuilder();
  builder.add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  for (final chunk in chunks) {
    final type = latin1.encode(chunk.type);
    final length = ByteData(4)..setUint32(0, chunk.data.length);
    builder.add(length.buffer.asUint8List());
    builder.add(type);
    builder.add(chunk.data);
    final crc = ByteData(4)..setUint32(0, _crc32([...type, ...chunk.data]));
    builder.add(crc.buffer.asUint8List());
  }
  return builder.toBytes();
}

int _crc32(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final byte in data) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      final mask = -(crc & 1);
      crc = (crc >> 1) ^ (0xEDB88320 & mask);
    }
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
