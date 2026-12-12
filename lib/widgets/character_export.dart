import 'dart:convert';

import 'package:flutter/material.dart';

import '../logic/card_importer.dart';
import '../models/character_card.dart';
import '../platform/host.dart';
import '../services/raster_png.dart';
import '../state/tavern_controller.dart';
import 'io.dart';

Future<void> exportCharacterJson(BuildContext context, TavernController controller, CharacterCard card) async {
  final saved = await saveJsonFile('${safeFileName(card.name)}.json', controller.exportCharacter(card));
  if (!context.mounted || !saved) return;
  showNotice(context, '已导出 JSON');
}

Future<void> exportCharacterPng(BuildContext context, TavernController controller, CharacterCard card) async {
  final portrait = await controller.portraitBytes(card.id);
  if (portrait == null) {
    if (context.mounted) showNotice(context, missingPortraitNotice(currentHost()));
    return;
  }
  final png = writeCharacterCardPng(await rasterToPng(portrait), jsonEncode(controller.exportCharacter(card)));
  final saved = await saveBytesFile('${safeFileName(card.name)}.png', png, extensions: const ['png']);
  if (!context.mounted || !saved) return;
  showNotice(context, '已导出 PNG 角色卡');
}

Future<void> pickCharacterPortrait(BuildContext context, TavernController controller, CharacterCard card) async {
  final picked = await pickImageFile();
  if (picked == null || !context.mounted) return;
  final png = await rasterToPng(picked.bytes);
  await controller.savePortrait(card, png);
  await FileImage(controller.repo.characterPortrait(card.id)).evict();
  if (!context.mounted) return;
  showNotice(context, '已设为角色卡背景');
}
