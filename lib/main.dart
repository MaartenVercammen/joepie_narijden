import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_file_saver/flutter_file_saver.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Joepie',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const ButtonPage(),
    );
  }
}

class ButtonPage extends StatefulWidget {
  const ButtonPage({super.key});

  @override
  State<ButtonPage> createState() => _ButtonPageState();
}

class _ButtonPageState extends State<ButtonPage> {
  final List<String> _log = [];
  int _counter = 1;
  String _statusMessage = '';
  bool _loading = false;

  static const List<String> _buttons = [
    'L',
    'R',
    'TL',
    'TR',
    'YL',
    'YR',
    'LLL',
    'RLL',
    'KPL',
    'KPR',
    'KPRD',
    'RP',
  ];

  Future<File> _getCsvFile() async {
    final directory = await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    return File('${directory.path}/joepie_log.csv');
  }

  Future<void> _ensurePermissions() async {
    if (Platform.isAndroid) {
      await Permission.manageExternalStorage.request();
    }
    await Permission.location.request();
  }

  Future<Position?> _getLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
        if (perm == LocationPermission.denied) return null;
      }
      if (perm == LocationPermission.deniedForever) return null;
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<String?> _pickRpNumber() {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select RP number'),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(8, (i) {
            final n = (i + 1).toString();
            return ElevatedButton(
              onPressed: () => Navigator.of(context).pop(n),
              child: Text(n, style: const TextStyle(fontSize: 20)),
            );
          }),
        ),
      ),
    );
  }

  Future<String?> _pickInfo() async {
    const predefined = [
      'Onverhard',
      'Doodlopend',
      'bosweg',
      'veldweg',
      'kassei',
      '',
    ];
    final TextEditingController freeTextController = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select info'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...predefined.map((opt) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(opt),
                      child: Text(
                        opt.isEmpty ? '(empty)' : opt,
                        style: const TextStyle(fontSize: 18),
                      ),
                    ),
                  )),
              const SizedBox(height: 10),
              TextField(
                controller: freeTextController,
                decoration: const InputDecoration(
                  labelText: 'Free text',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 6),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(freeTextController.text),
                child: const Text('Use free text'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onButtonPressed(String label) async {
    String effectiveLabel = label;
    if (label == 'RP') {
      final picked = await _pickRpNumber();
      if (picked == null) return;
      effectiveLabel = 'RP$picked';
    }

    // Show info popup for all buttons except CP button
    String? info;
    final isCpButton = label == 'CP';
    if (!isCpButton) {
      info = await _pickInfo();
      if (info == null) return;
    }

    await _ensurePermissions();

    setState(() => _loading = true);
    try {
      if (label == 'CP') {
        final pos = await _getLocation();
        final gps = pos != null ? ',${pos.latitude},${pos.longitude}' : ',,';
        final entry = ',post$gps,';
        setState(() {
          _log.add(entry);
          _counter = 1;
        });
        try {
          final file = await _getCsvFile();
          if (!await file.exists()) {
            await file.writeAsString('number,button,latitude,longitude,info\n');
          }
          await file.writeAsString('$entry\n', mode: FileMode.append);
          setState(() {
            _statusMessage = 'Saved: $entry → ${file.path}';
          });
        } catch (e) {
          setState(() {
            _statusMessage = 'Error saving: $e';
          });
        }
        return;
      }

      final pos = await _getLocation();
      final gps = pos != null ? ',${pos.latitude},${pos.longitude}' : ',,';
      final entry = '$_counter,$effectiveLabel$gps,${info ?? ''}';
      setState(() {
        _log.add(entry);
        _counter++;
      });

      try {
        final file = await _getCsvFile();
        // Write header if file is new
        if (!await file.exists()) {
          await file.writeAsString('number,button,latitude,longitude,info\n');
        }
        await file.writeAsString('$entry\n', mode: FileMode.append);
        setState(() {
          _statusMessage = 'Saved: $entry → ${file.path}';
        });
      } catch (e) {
        setState(() {
          _statusMessage = 'Error saving: $e';
        });
      }
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _undoLast() async {
    if (_log.isEmpty) return;

    final lastEntry = _log.last;

    int newCounter;
    if (lastEntry == 'cp') {
      // Restore counter to what it was before KP reset it
      if (_log.length >= 2) {
        final prevEntry = _log[_log.length - 2];
        if (prevEntry == 'kp') {
          newCounter = 1;
        } else {
          final n = int.tryParse(prevEntry.split(',').first) ?? 0;
          newCounter = n + 1;
        }
      } else {
        newCounter = 1;
      }
    } else {
      // last entry is "N,label,..." — restore counter to N
      final n = int.tryParse(lastEntry.split(',').first) ?? 1;
      newCounter = n;
    }

    setState(() {
      _log.removeLast();
      _counter = newCounter;
      _statusMessage = 'Undone: $lastEntry';
    });

    await _ensurePermissions();
    try {
      final file = await _getCsvFile();
      if (await file.exists()) {
        final lines = await file.readAsLines();
        if (lines.length > 1) {
          lines.removeLast();
          await file.writeAsString('${lines.join('\n')}\n');
        }
      }
    } catch (e) {
      setState(() {
        _statusMessage = 'Error undoing: $e';
      });
    }
  }

  Future<void> _exportCsv() async {
    try {
      final source = await _getCsvFile();
      if (!await source.exists()) {
        setState(() {
          _statusMessage = 'Nothing to export yet.';
        });
        return;
      }
      final contents = await source.readAsString();
      await FlutterFileSaver().writeFileAsString(
        fileName: 'joepie_log.csv',
        data: contents,
      );
      setState(() {
        _statusMessage = 'Saved to Downloads: joepie_log.csv';
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'Export error: $e';
      });
    }
  }

  Future<void> _clearLog() async {
    await _ensurePermissions();
    try {
      final file = await _getCsvFile();
      if (await file.exists()) {
        await file.delete();
      }
      setState(() {
        _log.clear();
        _counter = 1;
        _statusMessage = 'Log cleared.';
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'Error clearing: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('Joepie'),
        actions: [
          IconButton(
            icon: const Icon(Icons.undo),
            tooltip: 'Undo last',
            onPressed: _undoLast,
          ),
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Export CSV to Downloads',
            onPressed: _exportCsv,
          ),
          IconButton(
            icon: const Icon(Icons.delete_forever),
            tooltip: 'Clear log',
            onPressed: _clearLog,
          ),
        ],
      ),
      body: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 80,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepOrange,
                      foregroundColor: Colors.white,
                      textStyle: const TextStyle(
                          fontSize: 32, fontWeight: FontWeight.bold),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => _onButtonPressed('CP'),
                    child: const Text('Controle post'),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  flex: 3,
                  child: GridView.count(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 2.5,
                    children: _buttons.map((label) {
                      return ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          textStyle: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.bold),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => _onButtonPressed(label),
                        child: Text(label),
                      );
                    }).toList(),
                  ),
                ),
                const Divider(),
                if (_statusMessage.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      _statusMessage,
                      style: const TextStyle(color: Colors.green, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Press log:',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _log.length,
                          itemBuilder: (context, index) {
                            return Text(_log[index],
                                style:
                                    const TextStyle(fontFamily: 'monospace'));
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_loading)
            const ModalBarrier(dismissible: false, color: Colors.black45),
          if (_loading)
            const Center(
              child: CircularProgressIndicator(),
            ),
        ],
      ),
    );
  }
}
