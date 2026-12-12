import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../platform/host.dart';

class FileAccessException implements Exception {
  const FileAccessException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 安卓申请读文件权限；选图片时再申请相册。Windows 的系统对话框不走这里。
Future<void> ensureLocalReadAccess({bool images = false}) async {
  if (!requestsStoragePermission(currentHost())) return;
  final permissions = <Permission>[
    Permission.storage,
    if (images) Permission.photos,
  ];
  await permissions.request();
}

/// HyperOS 的系统选择器会停在安全访问模式。拿到所有文件权限后改由应用自己列目录。
Future<bool> preferFolderBrowser(BuildContext context) async {
  if (!offersInAppFolderBrowser(currentHost())) return false;
  final current = await Permission.manageExternalStorage.status;
  if (current.isGranted && readableStorageRoot() != null) return true;
  if (!context.mounted) return false;
  final openSettings = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('用文件夹导入'),
      content: const Text(
        '红米打开系统选择器时会停在安全访问模式，JSON 经常不在里面。开启「所有文件访问权限」后，迷你酒馆直接列出手机里的文件夹，点文件即可导入。',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('仍用系统选择器')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('去开启')),
      ],
    ),
  );
  if (openSettings != true) return false;
  final status = await Permission.manageExternalStorage.request();
  if (status.isGranted && readableStorageRoot() != null) return true;
  if (context.mounted) {
    showNotice(context, '还没有所有文件访问权限，继续使用系统选择器。');
  }
  return false;
}

Directory? readableStorageRoot() {
  for (final path in const ['/storage/emulated/0', '/sdcard']) {
    final dir = Directory(path);
    try {
      if (!dir.existsSync()) continue;
      dir.listSync(followLinks: false);
      return dir;
    } on FileSystemException {
      continue;
    }
  }
  return null;
}

Future<void> showNotice(BuildContext context, String message) async {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirmDelete(BuildContext context, String title) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: const Text('删除后不能恢复。'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除')),
      ],
    ),
  );
  return ok == true;
}

class PickedFile {
  const PickedFile(this.name, this.bytes);

  final String name;
  final Uint8List bytes;

  String get stem {
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return name;
    return name.substring(0, dot);
  }
}

Future<PickedFile?> pickLocalFile({required bool allowPng}) async {
  await ensureLocalReadAccess(images: allowPng);
  final host = currentHost();
  final result = await FilePicker.platform.pickFiles(
    dialogTitle: lockFileDialogToWindow(host) ? '选择要导入的文件' : null,
    type: FileType.custom,
    allowedExtensions: allowPng ? const ['json', 'png'] : const ['json'],
    withData: true,
    lockParentWindow: lockFileDialogToWindow(host),
  );
  if (result == null || result.files.isEmpty) return null;
  return _picked(result.files.single);
}

Future<PickedFile?> pickImageFile() async {
  await ensureLocalReadAccess(images: true);
  final host = currentHost();
  final result = await FilePicker.platform.pickFiles(
    dialogTitle: lockFileDialogToWindow(host) ? '选择图片' : null,
    type: FileType.image,
    allowCompression: false,
    withData: true,
    lockParentWindow: lockFileDialogToWindow(host),
  );
  if (result == null || result.files.isEmpty) return null;
  return _picked(result.files.single);
}

Future<PickedFile> _picked(PlatformFile file) async {
  Uint8List? bytes = file.bytes;
  if ((bytes == null || bytes.isEmpty) && file.path != null) {
    try {
      bytes = await File(file.path!).readAsBytes();
    } on FileSystemException {
      bytes = null;
    }
  }
  if (bytes == null || bytes.isEmpty) {
    throw FileAccessException(unreadableFileNotice(currentHost()));
  }
  final name = file.name.trim().isEmpty ? 'file' : file.name;
  return PickedFile(name, bytes);
}

Future<bool> saveBytesFile(String fileName, Uint8List bytes, {required List<String> extensions}) async {
  final host = currentHost();
  final saved = await FilePicker.platform.saveFile(
    dialogTitle: lockFileDialogToWindow(host) ? '选择保存位置' : null,
    fileName: fileName,
    bytes: bytes,
    type: FileType.custom,
    allowedExtensions: extensions,
    lockParentWindow: lockFileDialogToWindow(host),
  );
  if (saved == null) return false;
  if (!callerOverwritesSavedFile(host)) {
    try {
      final file = File(saved);
      if (!await file.exists() || await file.length() == 0) {
        await file.writeAsBytes(bytes);
      }
    } catch (_) {
      // Android 的选择器会自己把 bytes 写进用户选的位置。
    }
    return true;
  }
  try {
    await File(saved).writeAsBytes(bytes);
  } on FileSystemException {
    return false;
  }
  return true;
}

Future<bool> saveJsonFile(String fileName, Object json) {
  final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(json)));
  return saveBytesFile(fileName, bytes, extensions: const ['json']);
}

String safeFileName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_').trim();
  return cleaned.isEmpty ? 'export' : cleaned;
}
