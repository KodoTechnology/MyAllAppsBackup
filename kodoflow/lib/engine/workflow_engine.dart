import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/workflow.dart';

class ExecutionRecord {
  ExecutionRecord({
    required this.workflowId,
    required this.startedAt,
    required this.finishedAt,
    required this.success,
    required this.logs,
  });

  final String workflowId;
  final DateTime startedAt;
  final DateTime finishedAt;
  final bool success;
  final List<String> logs;
}

class WorkflowEngine {
  WorkflowEngine({int this._maxSteps = 500});

  final int _maxSteps;
  int _stepsRun = 0;
  final Map<String, dynamic> variables = {};
  final StreamController<String> _logController =
      StreamController<String>.broadcast();

  Stream<String> get logStream => _logController.stream;

  Future<ExecutionRecord> execute(Workflow workflow) async {
    final started = DateTime.now();
    final logs = <String>[];
    var success = true;
    _stepsRun = 0;
    variables.clear();
    variables['workflow_name'] = workflow.name;

    for (final step in workflow.steps) {
      try {
        await _executeStep(step, logs);
      } catch (error) {
        success = false;
        final message =
            'Error in ${step.title.isEmpty ? step.type : step.title}: $error';
        logs.add(message);
        _logController.add(message);
        break;
      }
    }

    final record = ExecutionRecord(
      workflowId: workflow.id,
      startedAt: started,
      finishedAt: DateTime.now(),
      success: success,
      logs: List.unmodifiable(logs),
    );
    return record;
  }

  Future<void> _executeStep(WorkflowStep step, List<String> logs) async {
    _stepsRun++;
    if (_stepsRun > _maxSteps) {
      throw StateError('Execution limit of $_maxSteps steps exceeded');
    }

    final title = step.title.isEmpty ? step.type : step.title;
    final startMessage = 'Running: $title';
    logs.add(startMessage);
    _logController.add(startMessage);

    switch (step.type) {
      case 'wait':
        final milliseconds =
            int.tryParse(step.config['milliseconds']?.toString() ?? '1000') ??
            1000;
        await Future<void>.delayed(Duration(milliseconds: milliseconds));
      case 'set_variable':
        variables[step.config['name']?.toString() ?? 'result'] = _interpolate(
          step.config['value']?.toString() ?? '',
        );
      case 'shell':
        await _runShell(step, logs);
      case 'http':
        await _runHttp(step, logs);
      case 'create_file':
        await _createFile(step);
      case 'delete_file':
        await _deleteFile(step);
      case 'copy_file':
        await _copyFile(step);
      case 'if':
        await _executeIf(step, logs);
      case 'repeat':
        await _executeRepeat(step, logs);
      case 'foreach':
        await _executeForEach(step, logs);
      case 'log':
        final message = _interpolate(
          step.config['message']?.toString() ?? title,
        );
        logs.add(message);
        _logController.add(message);
      default:
        throw UnsupportedError('Unsupported action type: ${step.type}');
    }
  }

  String _interpolate(String input) {
    var output = input;
    variables.forEach((key, value) {
      output = output.replaceAll('{{$key}}', value.toString());
    });
    return output;
  }

  Future<void> _runShell(WorkflowStep step, List<String> logs) async {
    if (!Platform.isAndroid) {
      final command = _interpolate(step.config['command']?.toString() ?? '');
      if (command.isEmpty) throw ArgumentError('Shell command cannot be empty');
      final executable = Platform.isWindows ? 'powershell.exe' : '/bin/sh';
      final arguments = Platform.isWindows
          ? ['-NoProfile', '-Command', command]
          : ['-c', command];
      final result = await Process.run(executable, arguments);
      final output = '${result.stdout}${result.stderr}'.trim();
      if (output.isNotEmpty) {
        logs.add(output);
        _logController.add(output);
      }
      if (result.exitCode != 0) {
        throw ProcessException(
          executable,
          arguments,
          'Exit code ${result.exitCode}',
        );
      }
      variables['shell_output'] = output;
    } else {
      throw UnsupportedError(
        'Shell execution requires explicit Android native approval',
      );
    }
  }

  Future<void> _runHttp(WorkflowStep step, List<String> logs) async {
    final url = _interpolate(step.config['url']?.toString() ?? '');
    final method = step.config['method']?.toString().toUpperCase() ?? 'GET';
    final uri = Uri.parse(url);
    final headers = Map<String, String>.from(
      (step.config['headers'] as Map? ?? {}).map(
        (key, value) =>
            MapEntry(key.toString(), _interpolate(value.toString())),
      ),
    );
    final body = step.config['body']?.toString();
    final response = await switch (method) {
      'POST' => http.post(uri, headers: headers, body: body),
      'PUT' => http.put(uri, headers: headers, body: body),
      'PATCH' => http.patch(uri, headers: headers, body: body),
      'DELETE' => http.delete(uri, headers: headers, body: body),
      _ => http.get(uri, headers: headers),
    };
    variables['http_status'] = response.statusCode;
    variables['http_response'] = response.body;
    final message = 'HTTP $method ${response.statusCode}';
    logs.add(message);
    _logController.add(message);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException('$message: ${response.body}');
    }
  }

  Future<void> _createFile(WorkflowStep step) async {
    final path = _interpolate(step.config['path']?.toString() ?? '');
    if (path.isEmpty) throw ArgumentError('File path cannot be empty');
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      _interpolate(step.config['content']?.toString() ?? ''),
      flush: true,
    );
  }

  Future<void> _deleteFile(WorkflowStep step) async {
    final path = _interpolate(step.config['path']?.toString() ?? '');
    if (path.isEmpty) throw ArgumentError('File path cannot be empty');
    await File(path).delete();
  }

  Future<void> _copyFile(WorkflowStep step) async {
    final source = _interpolate(step.config['source']?.toString() ?? '');
    final destination = _interpolate(
      step.config['destination']?.toString() ?? '',
    );
    if (source.isEmpty || destination.isEmpty) {
      throw ArgumentError('Source and destination are required');
    }
    await File(destination).parent.create(recursive: true);
    await File(source).copy(destination);
  }

  Future<void> _executeIf(WorkflowStep step, List<String> logs) async {
    final left = _interpolate(step.config['left']?.toString() ?? '');
    final right = _interpolate(step.config['right']?.toString() ?? '');
    final operator = step.config['operator']?.toString() ?? 'equals';
    final result = switch (operator) {
      'not_equals' => left != right,
      'contains' => left.contains(right),
      'starts_with' => left.startsWith(right),
      'ends_with' => left.endsWith(right),
      'greater_than' => (num.tryParse(left) ?? 0) > (num.tryParse(right) ?? 0),
      'less_than' => (num.tryParse(left) ?? 0) < (num.tryParse(right) ?? 0),
      _ => left == right,
    };
    final branch = step.children.where((child) {
      return result
          ? child.config['branch'] != 'else'
          : child.config['branch'] == 'else';
    });
    for (final child in branch) {
      await _executeStep(child, logs);
    }
  }

  Future<void> _executeRepeat(WorkflowStep step, List<String> logs) async {
    final count =
        int.tryParse(step.config['count']?.toString() ?? '1')?.clamp(1, 100) ??
        1;
    for (var index = 0; index < count; index++) {
      variables['loop_index'] = index;
      for (final child in step.children) {
        await _executeStep(child, logs);
      }
    }
  }

  Future<void> _executeForEach(WorkflowStep step, List<String> logs) async {
    final raw =
        variables[step.config['variable']?.toString() ?? ''] ??
        step.config['items'];
    final items = raw is List
        ? raw
        : raw is String
        ? raw.split(',')
        : const <dynamic>[];
    for (var index = 0; index < items.length && index < 100; index++) {
      variables['loop_index'] = index;
      variables['loop_item'] = items[index];
      for (final child in step.children) {
        await _executeStep(child, logs);
      }
    }
  }

  void dispose() => _logController.close();
}
