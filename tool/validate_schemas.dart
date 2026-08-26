import 'dart:convert';
import 'dart:io';

void main() {
  final schemaDirectory = Directory('schemas/v1');
  if (!schemaDirectory.existsSync()) {
    stderr.writeln('Missing schemas/v1 directory.');
    exitCode = 1;
    return;
  }

  final schemaFiles =
      schemaDirectory
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.schema.json'))
          .toList(growable: false)
        ..sort((left, right) => left.path.compareTo(right.path));

  if (schemaFiles.isEmpty) {
    stderr.writeln('No JSON Schema files found.');
    exitCode = 1;
    return;
  }

  for (final file in schemaFiles) {
    final Object? decoded;
    try {
      decoded = jsonDecode(file.readAsStringSync());
    } on FormatException catch (error) {
      stderr.writeln('${file.path}: invalid JSON: $error');
      exitCode = 1;
      continue;
    }

    if (decoded is! Map<String, Object?>) {
      stderr.writeln('${file.path}: root must be a JSON object.');
      exitCode = 1;
      continue;
    }

    final schemaId = decoded[r'$id'];
    final schemaUri = decoded[r'$schema'];
    if (schemaId is! String || schemaId.isEmpty) {
      stderr.writeln('${file.path}: missing non-empty \$id.');
      exitCode = 1;
    }
    if (schemaUri != 'https://json-schema.org/draft/2020-12/schema') {
      stderr.writeln('${file.path}: must use JSON Schema draft 2020-12.');
      exitCode = 1;
    }
  }

  final exampleDirectory = Directory('schemas/v1/examples');
  final exampleFiles = exampleDirectory.existsSync()
      ? (exampleDirectory
            .listSync()
            .whereType<File>()
            .where((file) => file.path.endsWith('.json'))
            .toList(growable: false)
          ..sort((left, right) => left.path.compareTo(right.path)))
      : <File>[];

  if (exampleFiles.isEmpty) {
    stderr.writeln('No protocol examples found.');
    exitCode = 1;
  }

  for (final file in exampleFiles) {
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, Object?>) {
        stderr.writeln('${file.path}: example root must be a JSON object.');
        exitCode = 1;
      }
    } on FormatException catch (error) {
      stderr.writeln('${file.path}: invalid JSON example: $error');
      exitCode = 1;
    }
  }

  if (exitCode == 0) {
    stdout.writeln(
      'Parsed ${schemaFiles.length} JSON Schema files and '
      '${exampleFiles.length} examples.',
    );
  }
}
