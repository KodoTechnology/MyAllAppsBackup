# KodoFlow

KodoFlow is a cross-platform workflow automation studio built with Flutter.

## Features

- Vertically stacked workflow builder with reorderable action cards
- Searchable action library and action configuration
- Nested IF, repeat, and for-each workflow logic
- Variable interpolation with live execution logs
- Shell, HTTP, file, wait, variable, and logging actions
- JSON import/export and local workflow backups
- Local execution history and plugin registry
- Responsive desktop/mobile navigation

## Run

```bash
flutter pub get
flutter run
```

## Workflow JSON

KodoFlow uses JSON files with `format: "KodoFlow"` and version 1.
Actions are represented as steps and may contain nested `children` for
conditions and loops.
