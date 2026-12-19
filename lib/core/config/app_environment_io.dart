import 'dart:io';

import 'package:habitflow/core/config/app_environment.dart';
import 'package:path/path.dart' as p;

/// Searches local workspace and executable ancestor directories for
/// `.env.development`, `.env.local`, or `.env` in debug mode.
AppEnvironment? loadWorkspaceDotEnv(
  AppEnvironment? Function(String content) parser, {
  String? workingDirectoryPath,
}) {
  final searchRoots = <Directory>[
    if (workingDirectoryPath != null)
      Directory(workingDirectoryPath)
    else ...[
      Directory.current,
      File(Platform.resolvedExecutable).parent,
    ],
  ];

  for (final root in searchRoots) {
    final env = _scanAncestors(root, parser);
    if (env != null) {
      return env;
    }
  }
  return null;
}

AppEnvironment? _scanAncestors(
  Directory startDir,
  AppEnvironment? Function(String content) parser,
) {
  const candidateNames = ['.env.development', '.env.local', '.env'];
  var dir = startDir;
  for (var depth = 0; depth < 7; depth++) {
    for (final fileName in candidateNames) {
      final candidate = File(p.join(dir.path, fileName));
      try {
        if (candidate.existsSync()) {
          final parsed = parser(candidate.readAsStringSync());
          if (parsed != null && parsed.validate().isConfigured) {
            return parsed;
          }
        }
      } catch (_) {
        // Ignore unreadable files and continue checking safely.
      }
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      break;
    }
    dir = parent;
  }
  return null;
}
