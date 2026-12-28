import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/workflow_engine.dart';
import '../models/workflow.dart';

class WorkflowStore {
  static const _workflowsKey = 'kodoflow.workflows.v1';
  static const _historyKey = 'kodoflow.history.v1';

  Future<List<Workflow>> loadWorkflows() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_workflowsKey) ?? [];
    return raw
        .map(
          (item) => Workflow.fromJson(jsonDecode(item) as Map<String, dynamic>),
        )
        .toList();
  }

  Future<void> saveWorkflows(List<Workflow> workflows) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _workflowsKey,
      workflows.map((workflow) => workflow.toJsonString()).toList(),
    );
  }

  Future<void> recordExecution(ExecutionRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    final history = prefs.getStringList(_historyKey) ?? [];
    history.insert(
      0,
      jsonEncode({
        'workflowId': record.workflowId,
        'startedAt': record.startedAt.toIso8601String(),
        'finishedAt': record.finishedAt.toIso8601String(),
        'success': record.success,
        'logs': record.logs,
      }),
    );
    await prefs.setStringList(_historyKey, history.take(100).toList());
  }

  Future<List<Map<String, dynamic>>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_historyKey) ?? [])
        .map((item) => jsonDecode(item) as Map<String, dynamic>)
        .toList();
  }

  Future<File> exportWorkflow(Workflow workflow) async {
    final directory = await getApplicationDocumentsDirectory();
    final exportDir = Directory('${directory.path}/KodoFlow/exports');
    await exportDir.create(recursive: true);
    final safeName = workflow.name
        .replaceAll(RegExp(r'[^\w\-. ]'), '')
        .replaceAll(' ', '_');
    final file = File('${exportDir.path}/$safeName.json');
    await file.writeAsString(workflow.toJsonString());
    return file;
  }

  Future<Workflow> importWorkflow(String path) async {
    final file = File(path);
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    if (json['format'] != 'KodoFlow') {
      throw const FormatException('Not a KodoFlow workflow file');
    }
    return Workflow.fromJson(json);
  }

  Future<Directory> backup(List<Workflow> workflows) async {
    final directory = await getApplicationDocumentsDirectory();
    final backupDir = Directory(
      '${directory.path}/KodoFlow/backups/${DateTime.now().millisecondsSinceEpoch}',
    );
    await backupDir.create(recursive: true);
    for (final workflow in workflows) {
      final file = File(
        '${backupDir.path}/${workflow.id}_${workflow.name.replaceAll(' ', '_')}.json',
      );
      await file.writeAsString(workflow.toJsonString());
    }
    return backupDir;
  }
}
