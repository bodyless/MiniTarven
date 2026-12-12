import 'dart:io';

import 'package:flutter/material.dart';

import '../widgets/io.dart';

Future<PickedFile?> pickImportFile(BuildContext context, {required bool allowPng}) async {
  if (await preferFolderBrowser(context)) {
    if (!context.mounted) return null;
    final extensions = allowPng ? const ['json', 'png'] : const ['json'];
    return Navigator.push<PickedFile>(
      context,
      MaterialPageRoute(builder: (_) => LocalFileScreen(extensions: extensions)),
    );
  }
  return pickLocalFile(allowPng: allowPng);
}

class LocalFileScreen extends StatefulWidget {
  const LocalFileScreen({super.key, required this.extensions});

  final List<String> extensions;

  @override
  State<LocalFileScreen> createState() => _LocalFileScreenState();
}

class _Entry {
  const _Entry(this.entity, this.name, this.isDirectory);

  final FileSystemEntity entity;
  final String name;
  final bool isDirectory;
}

class _LocalFileScreenState extends State<LocalFileScreen> {
  late Directory _root;
  late Directory _current;
  List<_Entry> _entries = const [];
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _root = readableStorageRoot() ?? Directory('/storage/emulated/0');
    _current = _root;
    try {
      _entries = _list(_root);
    } on FileSystemException {
      _error = '打不开这个文件夹';
    }
  }

  bool get _isRoot => _current.path == _root.path;

  void _open(Directory dir) {
    List<_Entry> entries = const [];
    String? error;
    try {
      entries = _list(dir);
    } on FileSystemException {
      error = '打不开这个文件夹';
    }
    setState(() {
      _current = dir;
      _entries = entries;
      _error = error;
    });
  }

  List<_Entry> _list(Directory dir) {
    final allowed = widget.extensions.map((item) => item.toLowerCase()).toSet();
    final entries = <_Entry>[];
    for (final entity in dir.listSync(followLinks: false)) {
      final parts = entity.uri.pathSegments.where((part) => part.isNotEmpty).toList();
      final name = parts.isEmpty ? entity.path : parts.last;
      if (name.startsWith('.')) continue;
      if (entity is Directory) {
        entries.add(_Entry(entity, name, true));
        continue;
      }
      if (entity is! File) continue;
      final dot = name.lastIndexOf('.');
      if (dot < 0 || dot == name.length - 1) continue;
      final ext = name.substring(dot + 1).toLowerCase();
      if (!allowed.contains(ext)) continue;
      entries.add(_Entry(entity, name, false));
    }
    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  void _up() {
    if (_isRoot) {
      Navigator.pop(context);
      return;
    }
    _open(_current.parent);
  }

  Future<void> _pick(File file, String name) async {
    setState(() => _busy = true);
    try {
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        showNotice(context, '这个文件是空的');
        return;
      }
      Navigator.pop(context, PickedFile(name, bytes));
    } on FileSystemException {
      if (mounted) showNotice(context, '没有读到这个文件');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shortcuts = _isRoot ? _shortcuts() : const <Directory>[];
    return PopScope(
      canPop: _isRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _open(_current.parent);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _busy ? () {} : _up),
          title: Text(_isRoot ? '内部存储' : _folderName(_current)),
        ),
        body: _busy
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (shortcuts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final dir in shortcuts)
                            ActionChip(
                              label: Text(_folderName(dir)),
                              onPressed: () => _open(dir),
                            ),
                        ],
                      ),
                    ),
                  Expanded(child: _body()),
                ],
              ),
      ),
    );
  }

  Widget _body() {
    if (_error != null) {
      return Center(child: Text(_error!));
    }
    if (_entries.isEmpty) {
      return const Center(child: Text('这个文件夹里没有可导入的文件'));
    }
    return ListView.builder(
      itemCount: _entries.length,
      itemBuilder: (context, index) {
        final entry = _entries[index];
        return ListTile(
          leading: Icon(entry.isDirectory ? Icons.folder_outlined : Icons.description_outlined),
          title: Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () {
            if (entry.isDirectory) {
              _open(entry.entity as Directory);
            } else {
              _pick(entry.entity as File, entry.name);
            }
          },
        );
      },
    );
  }

  List<Directory> _shortcuts() {
    const names = ['Download', 'Documents', '下载', '文档'];
    final found = <Directory>[];
    final seen = <String>{};
    for (final name in names) {
      final dir = Directory('${_root.path}/$name');
      if (!dir.existsSync() || !seen.add(dir.path)) continue;
      found.add(dir);
    }
    return found;
  }

  String _folderName(Directory dir) {
    final parts = dir.uri.pathSegments.where((part) => part.isNotEmpty).toList();
    return parts.isEmpty ? dir.path : parts.last;
  }
}
