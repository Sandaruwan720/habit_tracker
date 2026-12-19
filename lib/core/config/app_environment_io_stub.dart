import 'package:habitflow/core/config/app_environment.dart';

/// Web/non-IO stub returning null because local filesystem `.env` files are
/// unavailable outside `dart:io` environments.
AppEnvironment? loadWorkspaceDotEnv(
  AppEnvironment? Function(String content) parser, {
  String? workingDirectoryPath,
}) => null;
