String substituteParams(
  String input, {
  required String charName,
  required String userName,
  String original = '',
  String? scenario,
  String? personality,
  bool inGroup = false,
  String group = '',
  String groupNotMuted = '',
  String notChar = '',
}) {
  if (input.isEmpty) return input;
  return input.replaceAllMapped(RegExp(r'\{\{\s*([^{}]+?)\s*\}\}'), (match) {
    switch (match.group(1)!.trim().toLowerCase()) {
      case 'char':
      case 'bot':
        return charName;
      case 'charifnotgroup':
        return inGroup ? group : charName;
      case 'group':
        return inGroup ? group : match.group(0)!;
      case 'groupnotmuted':
        return inGroup ? groupNotMuted : match.group(0)!;
      case 'notchar':
        return inGroup ? notChar : match.group(0)!;
      case 'user':
        return userName;
      case 'original':
        return original;
      case 'scenario':
        return scenario ?? match.group(0)!;
      case 'personality':
        return personality ?? match.group(0)!;
      default:
        return match.group(0)!;
    }
  });
}
