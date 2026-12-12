import 'dart:math';

import '../models/world_book.dart';
import 'macros.dart';

class LoreScanSettings {
  const LoreScanSettings({
    this.scanDepth = 4,
    this.recursive = true,
    this.maxRecursion = 3,
    this.budgetChars = 8000,
    this.strategy = 1,
    this.matchWholeWords = false,
    this.caseSensitive = false,
    this.useGroupScoring = false,
  });

  final int scanDepth;
  final bool recursive;
  final int maxRecursion;
  final int budgetChars;
  final int strategy;
  final bool matchWholeWords;
  final bool caseSensitive;
  final bool useGroupScoring;
}

class LoreContext {
  const LoreContext({
    this.persona = '',
    this.description = '',
    this.personality = '',
    this.depthPrompt = '',
    this.scenario = '',
    this.creatorNotes = '',
  });

  final String persona;
  final String description;
  final String personality;
  final String depthPrompt;
  final String scenario;
  final String creatorNotes;
}

class ActivatedLore {
  ActivatedLore({
    required this.worldId,
    required this.worldName,
    required this.uid,
    required this.comment,
    required this.keys,
    required this.content,
    required this.position,
    required this.depth,
    required this.role,
    required this.order,
    required this.priorityIndex,
    required this.group,
  });

  final String worldId;
  final String worldName;
  final int uid;
  final String comment;
  final List<String> keys;
  final String content;
  final int position;
  final int depth;
  final int role;
  final int order;
  final int priorityIndex;
  final String group;

  String get label {
    final title = comment.trim().isNotEmpty
        ? comment.trim()
        : (keys.isEmpty ? '条目 $uid' : keys.take(3).join('、'));
    return '$worldName · $title';
  }
}

class DepthInjection {
  const DepthInjection({
    required this.depth,
    required this.role,
    required this.content,
    this.label = '',
  });

  final int depth;
  final int role;
  final String content;
  final String label;
}

class LoreScanResult {
  LoreScanResult(this.entries);

  final List<ActivatedLore> entries;

  List<String> get labels => [for (final entry in entries) entry.label];

  String get before => _joinPositions({WiPosition.before, WiPosition.anTop, WiPosition.outlet});

  String get after => _joinPositions({WiPosition.after, WiPosition.anBottom});

  String get exampleBefore => _joinPositions({WiPosition.emTop});

  String get exampleAfter => _joinPositions({WiPosition.emBottom});

  List<DepthInjection> get depthInjections {
    final groups = <String, List<ActivatedLore>>{};
    for (final entry in entries.where((e) => e.position == WiPosition.atDepth)) {
      groups.putIfAbsent('${entry.depth}:${entry.role}', () => []).add(entry);
    }
    return [
      for (final group in groups.values)
        DepthInjection(
          depth: group.first.depth,
          role: group.first.role,
          content: _joinOrdered(group),
        ),
    ];
  }

  String _joinPositions(Set<int> positions) {
    return _joinOrdered(entries.where((e) => positions.contains(e.position)));
  }

  static String _joinOrdered(Iterable<ActivatedLore> items) {
    final list = items.toList()
      ..sort((a, b) {
        final byOrder = b.order.compareTo(a.order);
        if (byOrder != 0) return byOrder;
        return a.priorityIndex.compareTo(b.priorityIndex);
      });
    return list.reversed
        .map((e) => e.content.trim())
        .where((text) => text.isNotEmpty)
        .join('\n');
  }
}

class _Candidate {
  _Candidate(this.book, this.entry, this.fromCharacter, this.priorityIndex, this.score);

  final WorldBook book;
  final WorldEntry entry;
  final bool fromCharacter;
  final int priorityIndex;
  final int score;
  late final String content;
}

class WorldInfoEngine {
  const WorldInfoEngine();

  LoreScanResult scan({
    required List<WorldBook> characterBooks,
    required List<WorldBook> globalBooks,
    required List<String> messages,
    required String charName,
    required String userName,
    LoreContext context = const LoreContext(),
    LoreScanSettings settings = const LoreScanSettings(),
    Random? random,
  }) {
    final rng = random ?? Random();
    final characterIds = characterBooks.map((book) => book.id).toSet();
    final globals = globalBooks.where((book) => !characterIds.contains(book.id)).toList();
    final ordered = _orderBooks(characterBooks, globals, settings.strategy);
    final pool = <_Candidate>[];
    for (var i = 0; i < ordered.length; i++) {
      final item = ordered[i];
      pool.add(_Candidate(item.$1, item.$2, item.$3, i, 0));
    }

    final activated = <ActivatedLore>[];
    final activatedKeys = <String>{};
    final failed = <String>{};
    final recurse = <String>[];
    var overflowed = false;
    var usedChars = 0;
    var passes = 0;

    while (true) {
      if (settings.maxRecursion > 0 && passes >= settings.maxRecursion) break;
      final recursionPass = passes > 0;
      passes++;
      final matched = <_Candidate>[];

      for (final candidate in pool) {
        final entry = candidate.entry;
        final key = '${candidate.book.id}:${entry.uid}';
        if (activatedKeys.contains(key) || failed.contains(key) || !entry.enabled) {
          continue;
        }
        if (!recursionPass && entry.delayUntilRecursion > 0) continue;
        if (recursionPass && entry.excludeRecursion) continue;

        if (entry.constant) {
          matched.add(_Candidate(candidate.book, entry, candidate.fromCharacter, candidate.priorityIndex, 0));
          continue;
        }
        if (entry.keys.isEmpty) continue;

        final haystack = _haystack(
          entry: entry,
          messages: messages,
          settings: settings,
          context: context,
          recurse: recursionPass ? recurse : const [],
          charName: charName,
          userName: userName,
        );
        final score = _score(entry, haystack, settings, charName, userName);
        if (score < 0) continue;
        matched.add(_Candidate(candidate.book, entry, candidate.fromCharacter, candidate.priorityIndex, score));
      }

      if (matched.isEmpty) break;
      matched.sort((a, b) => a.priorityIndex.compareTo(b.priorityIndex));
      _applyGroups(matched, activated, settings, rng);

      final accepted = <_Candidate>[];
      var passOverflow = false;
      for (final candidate in matched) {
        final entry = candidate.entry;
        final key = '${candidate.book.id}:${entry.uid}';
        if (!_roll(entry, rng)) {
          failed.add(key);
          continue;
        }
        final content = substituteParams(entry.content, charName: charName, userName: userName).trim();
        final addition = content.length + 1;
        final tooLarge = settings.budgetChars > 0 && usedChars + addition > settings.budgetChars;
        if (!entry.ignoreBudget && (overflowed || tooLarge)) {
          overflowed = true;
          passOverflow = true;
          continue;
        }
        usedChars += addition;
        candidate.content = content;
        accepted.add(candidate);
        activatedKeys.add(key);
        activated.add(
          ActivatedLore(
            worldId: candidate.book.id,
            worldName: candidate.book.name,
            uid: entry.uid,
            comment: entry.comment,
            keys: entry.keys,
            content: content,
            position: entry.position,
            depth: entry.depth,
            role: entry.role,
            order: entry.order,
            priorityIndex: candidate.priorityIndex,
            group: entry.group,
          ),
        );
      }

      final recursiveContent = accepted
          .where((candidate) => !candidate.entry.preventRecursion && candidate.content.isNotEmpty)
          .map((candidate) => candidate.content)
          .toList();
      if (!settings.recursive || overflowed || passOverflow || recursiveContent.isEmpty) {
        break;
      }
      recurse.addAll(recursiveContent);
    }

    return LoreScanResult(activated);
  }

  List<(WorldBook, WorldEntry, bool)> _orderBooks(
    List<WorldBook> characterBooks,
    List<WorldBook> globalBooks,
    int strategy,
  ) {
    List<(WorldBook, WorldEntry, bool)> flatten(List<WorldBook> books, bool fromCharacter) {
      final items = <(WorldBook, WorldEntry, bool)>[];
      for (final book in books) {
        final entries = [...book.entries]..sort((a, b) => b.order.compareTo(a.order));
        for (final entry in entries) {
          items.add((book, entry, fromCharacter));
        }
      }
      items.sort((a, b) => b.$2.order.compareTo(a.$2.order));
      return items;
    }

    final character = flatten(characterBooks, true);
    final global = flatten(globalBooks, false);
    switch (strategy) {
      case 2:
        return [...global, ...character];
      case 0:
        final all = [...character, ...global]..sort((a, b) => b.$2.order.compareTo(a.$2.order));
        return all;
      case 1:
      default:
        return [...character, ...global];
    }
  }

  String _haystack({
    required WorldEntry entry,
    required List<String> messages,
    required LoreScanSettings settings,
    required LoreContext context,
    required List<String> recurse,
    required String charName,
    required String userName,
  }) {
    String sub(String text) => substituteParams(text, charName: charName, userName: userName);
    final depth = entry.scanDepth ?? settings.scanDepth;
    final recent = <String>[];
    if (depth > 0 && messages.isNotEmpty) {
      final start = messages.length - depth;
      recent.addAll(messages.sublist(start < 0 ? 0 : start));
    }
    final chunks = <String>[
      ...recent.reversed,
      if (entry.matchPersonaDescription) sub(context.persona),
      if (entry.matchCharacterDescription) sub(context.description),
      if (entry.matchCharacterPersonality) sub(context.personality),
      if (entry.matchCharacterDepthPrompt) sub(context.depthPrompt),
      if (entry.matchScenario) sub(context.scenario),
      if (entry.matchCreatorNotes) sub(context.creatorNotes),
      ...recurse,
    ].where((text) => text.trim().isNotEmpty);
    return '\x01${chunks.join('\n\x01')}';
  }

  /// Returns a match score, or -1 when the entry must not activate.
  int _score(
    WorldEntry entry,
    String haystack,
    LoreScanSettings settings,
    String charName,
    String userName,
  ) {
    var primary = 0;
    for (final key in entry.keys) {
      final needle = substituteParams(key, charName: charName, userName: userName).trim();
      if (needle.isEmpty) continue;
      if (_matches(haystack, needle, entry, settings)) primary++;
    }
    if (primary == 0) return -1;

    final secondary = entry.secondaryKeys
        .map((key) => substituteParams(key, charName: charName, userName: userName).trim())
        .where((key) => key.isNotEmpty)
        .toList();
    if (!entry.selective || secondary.isEmpty) return primary;

    var secondaryHits = 0;
    var all = true;
    for (final key in secondary) {
      final hit = _matches(haystack, key, entry, settings);
      if (hit) {
        secondaryHits++;
      } else {
        all = false;
      }
      if (entry.selectiveLogic == WiLogic.andAny && hit) return primary + secondaryHits;
      if (entry.selectiveLogic == WiLogic.notAll && !hit) return primary;
    }
    switch (entry.selectiveLogic) {
      case WiLogic.notAny:
        return secondaryHits == 0 ? primary : -1;
      case WiLogic.andAll:
        return all ? primary + secondaryHits : -1;
      case WiLogic.notAll:
        return -1;
      case WiLogic.andAny:
      default:
        return -1;
    }
  }

  bool _matches(String haystack, String needle, WorldEntry entry, LoreScanSettings settings) {
    final regex = _delimitedRegex(needle);
    if (regex != null) return regex.hasMatch(haystack);

    final caseSensitive = entry.caseSensitive ?? settings.caseSensitive;
    final source = caseSensitive ? haystack : haystack.toLowerCase();
    final query = caseSensitive ? needle : needle.toLowerCase();
    final whole = entry.matchWholeWords ?? settings.matchWholeWords;
    if (!whole) return source.contains(query);
    if (query.split(RegExp(r'\s+')).where((part) => part.isNotEmpty).length > 1) {
      return source.contains(query);
    }
    return RegExp('(?:^|\\W)${RegExp.escape(query)}(?:\$|\\W)').hasMatch(source);
  }

  RegExp? _delimitedRegex(String input) {
    final match = RegExp(r'^/([\w\W]+)/([gimsuy]*)$').firstMatch(input.trim());
    if (match == null) return null;
    var pattern = match.group(1)!;
    if (RegExp(r'(^|[^\\])/').hasMatch(pattern)) return null;
    pattern = pattern.replaceAll(r'\/', '/');
    final flags = match.group(2)!;
    try {
      return RegExp(
        pattern,
        caseSensitive: !flags.contains('i'),
        multiLine: flags.contains('m'),
        dotAll: flags.contains('s'),
        unicode: flags.contains('u'),
      );
    } catch (_) {
      return null;
    }
  }

  bool _roll(WorldEntry entry, Random random) {
    if (!entry.useProbability || entry.probability >= 100) return true;
    if (entry.probability <= 0) return false;
    return random.nextDouble() * 100 <= entry.probability;
  }

  void _applyGroups(
    List<_Candidate> matched,
    List<ActivatedLore> activated,
    LoreScanSettings settings,
    Random random,
  ) {
    final grouped = <String, List<_Candidate>>{};
    for (final candidate in matched) {
      final name = candidate.entry.group.trim();
      if (name.isEmpty) continue;
      for (final key in name.split(RegExp(r',\s*')).where((part) => part.isNotEmpty)) {
        grouped.putIfAbsent(key, () => []).add(candidate);
      }
    }
    final removed = <_Candidate>{};
    for (final entry in grouped.entries) {
      if (activated.any((item) => item.group == entry.key)) {
        removed.addAll(entry.value);
        continue;
      }
      final group = entry.value.where((candidate) => !removed.contains(candidate)).toList();
      if (group.length <= 1) continue;

      var working = group;
      final scores = working.map((candidate) => candidate.score).toList();
      final maxScore = scores.reduce(max);
      working = [
        for (var i = 0; i < working.length; i++)
          if (!((working[i].entry.useGroupScoring ?? settings.useGroupScoring) && scores[i] < maxScore))
            working[i],
      ];
      if (working.length <= 1) {
        removed.addAll(group.where((candidate) => !working.contains(candidate)));
        continue;
      }

      final overrides = working.where((candidate) => candidate.entry.groupOverride).toList()
        ..sort((a, b) => b.entry.order.compareTo(a.entry.order));
      var winner = working.last;
      if (overrides.isNotEmpty) {
        winner = overrides.first;
      } else {
        final total = working.fold<int>(0, (sum, candidate) => sum + candidate.entry.groupWeight);
        if (total > 0) {
          var roll = random.nextDouble() * total;
          for (final candidate in working) {
            roll -= candidate.entry.groupWeight;
            if (roll <= 0) {
              winner = candidate;
              break;
            }
          }
        }
      }
      removed.addAll(working.where((candidate) => !identical(candidate, winner)));
    }
    matched.removeWhere(removed.contains);
  }
}
