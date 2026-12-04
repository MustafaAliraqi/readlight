import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:pdfx/pdfx.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'document_service.dart';
import 'ocr_service.dart';
import 'reading_progress.dart';
import 'reading_tracker.dart';
import 'screen_awake.dart';
import 'sensor_capabilities.dart';

void main() => runApp(const ReadlightApp());

const _ink = Color(0xFF1C2926);
const _muted = Color(0xFF71807A);
const _paper = Color(0xFFF5F6F2);
const _sage = Color(0xFFDCEBE3);
const _accent = Color(0xFF426D5C);

class ReadlightApp extends StatelessWidget {
  const ReadlightApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Readlight',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: _paper,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _accent,
          brightness: Brightness.light,
          surface: _paper,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: _paper,
          foregroundColor: _ink,
          elevation: 0,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          margin: EdgeInsets.zero,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // Recent documents are stored as file names inside the library folder, not
  // absolute paths: on iOS the app container path can change after an update.
  static const _recentKey = 'readlight_recent_files';
  static const _legacyRecentKey = 'readlight_recent_pdf_paths';
  List<String> _recent = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final prefs = await SharedPreferences.getInstance();
    Directory? folder;
    try {
      folder = await DocumentService.libraryDirectory();
    } catch (_) {
      folder = null; // Storage unavailable: show an empty list, keep what is saved.
    }
    if (folder == null) {
      if (!mounted) return;
      setState(() {
        _recent = [];
        _loading = false;
      });
      return;
    }
    final names = <String>[...(prefs.getStringList(_recentKey) ?? const <String>[])];
    final legacy = prefs.getStringList(_legacyRecentKey);
    if (legacy != null) {
      for (final oldPath in legacy) {
        final name = p.basename(oldPath);
        if (!names.contains(name)) names.add(name);
      }
      await prefs.remove(_legacyRecentKey);
    }
    final valid = <String>[];
    for (final name in names) {
      final fullPath = p.join(folder.path, name);
      if (File(fullPath).existsSync()) valid.add(fullPath);
    }
    if (!mounted) return;
    setState(() {
      _recent = valid;
      _loading = false;
    });
    if (valid.length != names.length || legacy != null) {
      await _persistRecent(prefs);
    }
  }

  Future<void> _persistRecent([SharedPreferences? preferences]) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setStringList(_recentKey, _recent.map(p.basename).toList());
  }

  Future<void> _remember(String path) async {
    _recent = [path, ..._recent.where((item) => item != path)].take(30).toList();
    await _persistRecent();
    if (mounted) setState(() {});
  }

  Future<int?> _chooseReadingPace() => showDialog<int>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Choose your reading pace'),
          content: const Text(
            'Readlight can move the focus guide at a slower or faster pace. '
            'You can change the focus position at any time.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 200),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [Text('HARD TASK'), Text('One step every 200 sec')],
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 5),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [Text('EASY TASK'), Text('One step every 5 sec')],
              ),
            ),
          ],
        ),
      );

  Future<void> _openPath(String path) async {
    if (!await File(path).exists()) {
      await _loadRecent();
      return;
    }
    final extension = p.extension(path).replaceFirst('.', '').toLowerCase();
    if (!DocumentService.isSupportedPath(path)) {
      _showMessage('This file type is not supported yet.');
      return;
    }
    if (DocumentService.isImagePath(path)) {
      await _remember(path);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(
        builder: (_) => ImageOcrPage(path: path),
      ));
      return;
    }

    final pace = await _chooseReadingPace();
    if (!mounted || pace == null) return;
    await _remember(path);
    if (!mounted) return;
    final saved = await ReadingProgress.load(path);
    if (!mounted) return;
    var startPage = saved == null ? 1 : saved.round();
    if (startPage < 1) startPage = 1;
    final page = extension == 'pdf'
        ? ReaderPage(path: path, secondsPerLine: pace, initialPage: startPage)
        : TextDocumentReaderPage(path: path, secondsPerLine: pace);
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  Future<void> _pickDocument() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: DocumentService.supportedExtensions,
        withData: false,
      );
      if (!mounted || result == null || result.files.isEmpty) return;
      final path = result.files.single.path;
      if (path == null) {
        _showMessage('The selected file could not be accessed.');
        return;
      }
      await _openPath(await DocumentService.importIntoLibrary(path));
    } catch (error) {
      _showMessage('Could not open this file: $error');
    }
  }

  Future<void> _downloadFromLink() async {
    final controller = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Open from a link'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Paste a direct link to a document.'),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'https://example.com/book.pdf',
                prefixIcon: Icon(Icons.link_rounded),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'The downloaded file is stored in your Readlight library on this device.',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Download'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || url == null || url.isEmpty) return;

    final progress = ValueNotifier<double?>(null);
    final cancelToken = DownloadCancelToken();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ValueListenableBuilder<double?>(
        valueListenable: progress,
        builder: (context, value, _) => AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Downloading document'),
              const SizedBox(height: 18),
              LinearProgressIndicator(value: value),
              const SizedBox(height: 8),
              Text(value == null ? 'Connecting…' : '${(value * 100).round()}%'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: cancelToken.cancel,
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );

    try {
      final file = await DocumentService.downloadToLibrary(
        url,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          if (total > 0) progress.value = (received / total).clamp(0, 1);
        },
      );
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await _remember(file.path);
      _showMessage('Saved to your Readlight library.');
      await _openPath(file.path);
    } on DownloadCancelled {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        _showMessage('Download cancelled.');
      }
    } catch (error) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        _showMessage('Download failed: $error');
      }
    } finally {
      progress.dispose();
    }
  }

  Future<void> _removeRecent(String path) async {
    _recent.remove(path);
    await _persistRecent();
    if (mounted) setState(() {});
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _actionCard({
    required IconData icon,
    required String title,
    required String description,
    required VoidCallback onTap,
    bool primary = false,
  }) {
    final background = primary ? _ink : Colors.white;
    final foreground = primary ? Colors.white : _ink;
    return Expanded(
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: primary ? const Color(0xFFC8E0D4) : _accent, size: 24),
                const SizedBox(height: 22),
                Text(title, style: TextStyle(color: foreground, fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 5),
                Text(description, style: TextStyle(color: foreground.withValues(alpha: 0.66), fontSize: 11, height: 1.3)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _displayName(String path) {
    final name = p.basename(path);
    return name.replaceFirst(RegExp(r'^\d+_'), '');
  }

  String _formatLabel(String path) => p.extension(path).replaceFirst('.', '').toUpperCase();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.wb_twilight_rounded, color: Color(0xFFC8E0D4)),
                  ),
                  const SizedBox(width: 12),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('READLIGHT', style: TextStyle(fontSize: 12, letterSpacing: 2.3, fontWeight: FontWeight.w800, color: _ink)),
                      SizedBox(height: 2),
                      Text('A calmer way to read', style: TextStyle(color: _muted, fontSize: 11)),
                    ],
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Refresh library',
                    onPressed: _loadRecent,
                    icon: const Icon(Icons.refresh_rounded, color: _muted),
                  ),
                ],
              ),
              const SizedBox(height: 30),
              const Text('Your reading space', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: -0.7, color: _ink)),
              const SizedBox(height: 7),
              const Text('Open a file or bring a book in from the web.', style: TextStyle(color: _muted, fontSize: 13)),
              const SizedBox(height: 22),
              Row(
                children: [
                  _actionCard(
                    icon: Icons.folder_open_rounded,
                    title: 'Browse files',
                    description: 'Choose a document on your device',
                    onTap: _pickDocument,
                    primary: true,
                  ),
                  const SizedBox(width: 12),
                  _actionCard(
                    icon: Icons.link_rounded,
                    title: 'From a link',
                    description: 'Download and open a document',
                    onTap: _downloadFromLink,
                  ),
                ],
              ),
              const SizedBox(height: 27),
              Row(
                children: [
                  const Text('Recently opened', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: _ink)),
                  const Spacer(),
                  Text('${_recent.length} FILES', style: const TextStyle(fontSize: 10, letterSpacing: 1.2, color: _muted)),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _recent.isEmpty
                        ? Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.menu_book_rounded, size: 34, color: Color(0xFF91A99D)),
                                SizedBox(height: 12),
                                Text('Your library is ready', style: TextStyle(fontWeight: FontWeight.w700, color: _ink)),
                                SizedBox(height: 5),
                                Text('Documents you open will appear here and remain stored on this device.', textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12, height: 1.4)),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: _recent.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final path = _recent[index];
                              return Material(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                                  leading: Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(color: _sage, borderRadius: BorderRadius.circular(12)),
                                    child: Icon(
                                      DocumentService.isImagePath(path) ? Icons.image_outlined : Icons.description_outlined,
                                      color: _accent,
                                    ),
                                  ),
                                  title: Text(_displayName(path), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: _ink)),
                                  subtitle: Text('${_formatLabel(path)}  ·  Stored on this device', style: const TextStyle(fontSize: 10, color: _muted)),
                                  onTap: () => _openPath(path),
                                  trailing: PopupMenuButton<String>(
                                    tooltip: 'File options',
                                    onSelected: (value) {
                                      if (value == 'remove') _removeRecent(path);
                                      if (value == 'delete') _deleteFile(path);
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(value: 'remove', child: Text('Remove from recent')),
                                      PopupMenuItem(value: 'delete', child: Text('Delete local copy')),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
              const SizedBox(height: 14),
              const Text(
                'PDF  ·  DOCX  ·  EPUB  ·  ODT  ·  PPTX  ·  XLSX  ·  TXT  ·  HTML  ·  RTF  ·  IMAGES',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 9, letterSpacing: 0.3, color: _muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteFile(String path) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete local copy?'),
        content: const Text('This removes the saved file from Readlight on this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
      await ReadingProgress.clear(path);
      await _removeRecent(path);
      _showMessage('Local copy deleted.');
    } catch (error) {
      _showMessage('Could not delete this file: $error');
    }
  }
}

class ReaderPage extends StatefulWidget {
  const ReaderPage({
    super.key,
    required this.path,
    required this.secondsPerLine,
    this.initialPage = 1,
  });
  final String path;
  final int secondsPerLine;
  final int initialPage;
  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> with WidgetsBindingObserver {
  late final PdfControllerPinch _controller;
  double _dim = 0.58, _focusY = 0.46, _focusHeight = 0.19;
  final ReadingTracker _tracker = ReadingTracker();
  bool _cameraEnabled = false, _fullscreen = false;
  Timer? _readingTimer;
  SensorCapabilities? _sensorCapabilities;

  @override
  void initState() {
    super.initState();
    _controller = PdfControllerPinch(
      document: PdfDocument.openFile(widget.path),
      initialPage: widget.initialPage,
    );
    WidgetsBinding.instance.addObserver(this);
    ScreenAwake.set(true);
    _tracker.addListener(_onTrackerUpdate);
    _readingTimer = Timer.periodic(Duration(seconds: widget.secondsPerLine), (_) => _advanceReadingLine());
    SensorCapabilities.detect().then((value) {
      if (mounted) setState(() => _sensorCapabilities = value);
    });
  }

  void _onTrackerUpdate() {
    if (mounted && _cameraEnabled && _tracker.calibrated) setState(() => _focusY = _tracker.focusY);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _saveProgress();
  }

  /// Remembers the current page so the document reopens where it was left.
  void _saveProgress() {
    try {
      final dynamic page = _controller.page;
      if (page is int) unawaited(ReadingProgress.save(widget.path, page.toDouble()));
    } catch (_) {
      // The document may not be loaded yet; there is nothing to save then.
      return;
    }
  }

  void _advanceReadingLine() {
    if (!mounted) return;
    _saveProgress();
    if (_focusY >= 0.88) {
      _controller.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
      setState(() => _focusY = 0.12);
    } else {
      setState(() => _focusY = (_focusY + 0.014).clamp(0.08, 0.92).toDouble());
    }
  }

  Future<void> _toggleCamera() async {
    if (_cameraEnabled) {
      setState(() => _cameraEnabled = false);
      await _tracker.stop();
      return;
    }
    setState(() => _cameraEnabled = true);
    await _tracker.start();
    if (!_tracker.running && mounted) {
      setState(() => _cameraEnabled = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_tracker.status)));
    }
  }

  Future<void> _shareFile() async {
    await Share.shareXFiles([XFile(widget.path)], subject: p.basename(widget.path));
  }

  Future<void> _runOcr() async {
    final progress = ValueNotifier<String>('Preparing document…');
    final cancelToken = OcrCancelToken();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ValueListenableBuilder<String>(
        valueListenable: progress,
        builder: (context, value, _) => AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              const Text('Reading text from scanned pages'),
              const SizedBox(height: 8),
              Text(value, style: const TextStyle(color: _muted, fontSize: 12)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                cancelToken.cancel();
                progress.value = 'Cancelling after this page…';
              },
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
    try {
      final text = await OcrService.recognizePdf(
        widget.path,
        cancelToken: cancelToken,
        onProgress: (completed, total) {
          if (!cancelToken.isCancelled) progress.value = 'Page $completed of $total';
        },
      );
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      if (text.isEmpty) {
        _message('No readable Latin-script text was detected.');
      } else {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Recognized text · Latin OCR'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Latin-script OCR only. Arabic OCR is not included in this build.',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.52,
                    child: SingleChildScrollView(child: SelectableText(text)),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) Navigator.pop(context);
                  _message('OCR text copied.');
                },
                child: const Text('Copy text'),
              ),
              FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
            ],
          ),
        );
      }
    } on OcrCancelled {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        _message('OCR cancelled.');
      }
    } catch (error) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        _message('OCR could not complete: $error');
      }
    } finally {
      progress.dispose();
    }
  }

  void _message(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _enterFullscreen(bool landscape) async {
    setState(() => _fullscreen = true);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations(
      landscape
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp],
    );
  }

  Future<void> _exitFullscreen() async {
    setState(() => _fullscreen = false);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  void _fullscreenOptions() => showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF20252A),
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('FULL SCREEN MODE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
              ListTile(
                leading: const Icon(Icons.fit_screen, color: Color(0xFFB8D8D0)),
                title: const Text('Fullscreen · fit', style: TextStyle(color: Colors.white)),
                subtitle: const Text('Keep current orientation', style: TextStyle(color: Colors.white60)),
                onTap: () { Navigator.pop(ctx); _enterFullscreen(false); },
              ),
              ListTile(
                leading: const Icon(Icons.screen_rotation, color: Color(0xFFB8D8D0)),
                title: const Text('Fullscreen · landscape', style: TextStyle(color: Colors.white)),
                subtitle: const Text('Rotate to landscape', style: TextStyle(color: Colors.white60)),
                onTap: () { Navigator.pop(ctx); _enterFullscreen(true); },
              ),
            ],
          ),
        ),
      );

  void _showFocusControls() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF20252A),
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.48,
          minChildSize: 0.20,
          maxChildSize: 0.88,
          builder: (context, scrollController) => SafeArea(
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 5,
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(8)),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    // The sheet lives in its own route, so it must rebuild
                    // itself or the slider thumbs would not follow the finger.
                    child: StatefulBuilder(
                      builder: (context, setSheetState) => _controls((fn) {
                        setState(fn);
                        setSheetState(() {});
                      }),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _controls(void Function(VoidCallback) update) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_cameraEnabled)
            Row(
              children: [
                const Icon(Icons.face_retouching_natural, size: 16, color: Color(0xFFB8D8D0)),
                const SizedBox(width: 8),
                Expanded(child: Text(_tracker.status, style: const TextStyle(color: Colors.white70, fontSize: 11))),
                if (_tracker.running) TextButton(onPressed: _tracker.calibrate, child: const Text('Calibrate')),
              ],
            ),
          if (_sensorCapabilities != null)
            Padding(
              padding: const EdgeInsets.only(left: 24, bottom: 8),
              child: Text(_sensorCapabilities!.summary, style: const TextStyle(color: Colors.white54, fontSize: 10)),
            ),
          _slider('SURROUNDING DIM', _dim, '${(_dim * 100).round()}%', 0.15, 0.82, (v) => update(() => _dim = v)),
          _slider('FOCUS POSITION', _focusY, '${(_focusY * 100).round()}%', 0.08, 0.92, (v) => update(() => _focusY = v)),
          _slider('FOCUS HEIGHT', _focusHeight, '${(_focusHeight * 100).round()}%', 0.10, 0.34, (v) => update(() => _focusHeight = v)),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => update(() { _focusY = 0.46; _focusHeight = 0.19; }),
              icon: const Icon(Icons.center_focus_strong_outlined),
              label: const Text('Reset focus band'),
            ),
          ),
        ],
      );

  Widget _slider(String title, double value, String text, double min, double max, ValueChanged<double> change) => Column(
        children: [
          Row(
            children: [
              Text(title, style: const TextStyle(color: Colors.white70, fontSize: 10, letterSpacing: 1.1)),
              const Spacer(),
              Text(text, style: const TextStyle(color: Color(0xFFB8D8D0), fontSize: 12)),
            ],
          ),
          Slider(
            value: value,
            onChanged: change,
            min: min,
            max: max,
            activeColor: const Color(0xFFB8D8D0),
            inactiveColor: Colors.white24,
          ),
        ],
      );

  void _drag(DragUpdateDetails details, double height) => setState(
        () => _focusY = (_focusY + details.delta.dy / height).clamp(0.08, 0.92).toDouble(),
      );

  Widget _page() => LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight;
          final bandHeight = height * _focusHeight;
          final top = (height * _focusY - bandHeight / 2).clamp(0.0, height - bandHeight).toDouble();
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(child: PdfViewPinch(controller: _controller)),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: FocusShadePainter(top: top, bandHeight: bandHeight, opacity: _dim)),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: top,
                height: bandHeight,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragUpdate: (details) => _drag(details, height),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.symmetric(
                        horizontal: BorderSide(color: const Color(0xFFB8D8D0).withValues(alpha: 0.8), width: 1),
                      ),
                    ),
                  ),
                ),
              ),
              if (_cameraEnabled && _tracker.camera != null && _tracker.camera!.value.isInitialized)
                Positioned(
                  right: 12,
                  top: 12,
                  width: 104,
                  height: 138,
                  child: ClipRRect(borderRadius: BorderRadius.circular(14), child: CameraPreview(_tracker.camera!)),
                ),
              if (!_fullscreen)
                Positioned(
                  left: 14,
                  top: 14,
                  child: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(20)),
                    child: const Text('DRAG THE LIGHT BAND', style: TextStyle(color: Colors.white, fontSize: 9, letterSpacing: 1.1)),
                  ),
                ),
            ],
          );
        },
      );

  Widget _round(IconData icon, String tooltip, VoidCallback action) => Material(
        color: Colors.black.withValues(alpha: 0.58),
        shape: const CircleBorder(),
        child: IconButton(
          onPressed: action,
          tooltip: tooltip,
          icon: Icon(icon, color: Colors.white),
          constraints: const BoxConstraints.tightFor(width: 46, height: 46),
        ),
      );

  @override
  void dispose() {
    _saveProgress();
    WidgetsBinding.instance.removeObserver(this);
    ScreenAwake.set(false);
    _readingTimer?.cancel();
    _tracker.removeListener(_onTrackerUpdate);
    _tracker.dispose();
    _controller.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF20252A),
        body: Stack(
          children: [
            Positioned.fill(child: _page()),
            if (!_fullscreen)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 62,
                child: Material(
                  color: const Color(0xFF20252A),
                  child: SafeArea(
                    bottom: false,
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back, color: Colors.white),
                        ),
                        Expanded(
                          child: Text(
                            p.basename(widget.path),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                        ),
                        IconButton(
                          tooltip: 'OCR scanned pages',
                          onPressed: _runOcr,
                          icon: const Icon(Icons.document_scanner_outlined, color: Color(0xFFB8D8D0)),
                        ),
                        IconButton(
                          tooltip: 'Share or save a copy',
                          onPressed: _shareFile,
                          icon: const Icon(Icons.ios_share_rounded, color: Colors.white),
                        ),
                        IconButton(
                          onPressed: _fullscreenOptions,
                          icon: const Icon(Icons.fullscreen, color: Colors.white),
                        ),
                        IconButton(
                          onPressed: _toggleCamera,
                          icon: Icon(_cameraEnabled ? Icons.videocam : Icons.videocam_off, color: Colors.white),
                        ),
                        IconButton(
                          onPressed: () => setState(() => _focusY = 0.46),
                          icon: const Icon(Icons.center_focus_strong_outlined, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_fullscreen) ...[
              Positioned(left: 8, top: 8, child: _round(Icons.arrow_back, 'Back to reader', _exitFullscreen)),
              Positioned(right: 8, top: 8, child: _round(Icons.fullscreen_exit, 'Exit fullscreen', _exitFullscreen)),
              Positioned(right: 8, bottom: 12, child: _round(Icons.tune, 'Focus controls', _showFocusControls)),
            ] else
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Container(
                    color: const Color(0xFF20252A),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: _showFocusControls,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 2),
                            child: Column(
                              children: [
                                Container(width: 42, height: 5, decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(8))),
                                const SizedBox(height: 5),
                                const Text('SWIPE UP FOR CONTROLS  •  SWIPE DOWN TO CLOSE', style: TextStyle(color: Colors.white54, fontSize: 9, letterSpacing: 1)),
                              ],
                            ),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.38),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
                            child: _controls((fn) => setState(fn)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

class TextDocumentReaderPage extends StatefulWidget {
  const TextDocumentReaderPage({super.key, required this.path, required this.secondsPerLine});
  final String path;
  final int secondsPerLine;

  @override
  State<TextDocumentReaderPage> createState() => _TextDocumentReaderPageState();
}

class _TextDocumentReaderPageState extends State<TextDocumentReaderPage> with WidgetsBindingObserver {
  late final Future<List<String>> _document;
  final ScrollController _scroll = ScrollController();
  double _fontSize = 18, _dim = 0.16, _focusY = 0.44, _focusHeight = 0.20;
  double? _savedFraction;
  bool _positionRestored = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _document = _loadBlocks();
    WidgetsBinding.instance.addObserver(this);
    ScreenAwake.set(true);
    _timer = Timer.periodic(Duration(seconds: widget.secondsPerLine), (_) {
      if (!mounted) return;
      setState(() => _focusY = _focusY > 0.84 ? 0.16 : (_focusY + 0.012));
    });
  }

  /// Reads the document off the UI thread and splits it into display blocks,
  /// so a long book is shown by a lazily built list rather than one huge widget.
  Future<List<String>> _loadBlocks() async {
    _savedFraction = await ReadingProgress.load(widget.path);
    final text = await DocumentService.extractText(widget.path);
    return DocumentService.splitIntoBlocks(text);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _saveProgress();
  }

  /// Saves the scroll position as a fraction of the document (approximate for
  /// very long lists, whose total height is estimated while scrolling).
  void _saveProgress() {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    if (max <= 0) return;
    var fraction = _scroll.position.pixels / max;
    if (fraction < 0) fraction = 0;
    if (fraction > 1) fraction = 1;
    unawaited(ReadingProgress.save(widget.path, fraction));
  }

  void _restorePositionOnce() {
    if (_positionRestored) return;
    _positionRestored = true;
    final fraction = _savedFraction;
    if (fraction == null || fraction <= 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      final target = fraction * max;
      _scroll.jumpTo(target > max ? max : target);
    });
  }

  Future<void> _shareFile() async {
    await Share.shareXFiles([XFile(widget.path)], subject: p.basename(widget.path));
  }

  void _showControls() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF20252A),
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.46,
          minChildSize: 0.22,
          maxChildSize: 0.86,
          builder: (context, scrollController) => SafeArea(
            // The sheet lives in its own route, so it rebuilds itself when a
            // value changes; otherwise the slider thumbs would not move.
            child: StatefulBuilder(
              builder: (context, setSheetState) {
                void update(VoidCallback change) {
                  setState(change);
                  setSheetState(() {});
                }

                return ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
                  children: [
                    Center(child: Container(width: 42, height: 5, decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(8)))),
                    const SizedBox(height: 18),
                    _controlSlider('SURROUNDING DIM', _dim, 0, 0.60, (value) => update(() => _dim = value)),
                    _controlSlider('FOCUS POSITION', _focusY, 0.08, 0.92, (value) => update(() => _focusY = value)),
                    _controlSlider('FOCUS HEIGHT', _focusHeight, 0.10, 0.36, (value) => update(() => _focusHeight = value)),
                    _controlSlider('TEXT SIZE', _fontSize, 14, 30, (value) => update(() => _fontSize = value), suffix: ' px'),
                    TextButton.icon(
                      onPressed: () => update(() { _dim = 0.16; _focusY = 0.44; _focusHeight = 0.20; _fontSize = 18; }),
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('Reset reading controls'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

  Widget _controlSlider(String title, double value, double min, double max, ValueChanged<double> onChanged, {String suffix = '%'}) => Column(
        children: [
          Row(
            children: [
              Text(title, style: const TextStyle(color: Colors.white70, fontSize: 10, letterSpacing: 1)),
              const Spacer(),
              Text(suffix == ' px' ? '${value.round()} px' : '${(value * 100).round()}%', style: const TextStyle(color: Color(0xFFB8D8D0))),
            ],
          ),
          Slider(value: value, min: min, max: max, onChanged: onChanged, activeColor: const Color(0xFFB8D8D0), inactiveColor: Colors.white24),
        ],
      );

  @override
  void dispose() {
    _saveProgress();
    WidgetsBinding.instance.removeObserver(this);
    ScreenAwake.set(false);
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Widget _block(String block) {
    if (block.isEmpty) return SizedBox(height: _fontSize * 0.9);
    return Text(
      block,
      textDirection: DocumentService.isRtlText(block) ? TextDirection.rtl : TextDirection.ltr,
      style: TextStyle(fontSize: _fontSize, height: 1.72, color: const Color(0xFF29332F)),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(p.basename(widget.path), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
          actions: [
            IconButton(tooltip: 'Share or save a copy', onPressed: _shareFile, icon: const Icon(Icons.ios_share_rounded)),
            IconButton(tooltip: 'Reading controls', onPressed: _showControls, icon: const Icon(Icons.tune_rounded)),
          ],
        ),
        body: FutureBuilder<List<String>>(
          future: _document,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Could not read this document.\n${snapshot.error}', textAlign: TextAlign.center),
                ),
              );
            }
            final blocks = snapshot.data ?? const <String>[];
            if (blocks.isEmpty) return const Center(child: Text('This document contains no extractable text.'));
            _restorePositionOnce();
            return LayoutBuilder(
              builder: (context, constraints) {
                final bandHeight = constraints.maxHeight * _focusHeight;
                final top = (constraints.maxHeight * _focusY - bandHeight / 2)
                    .clamp(0.0, constraints.maxHeight - bandHeight).toDouble();
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Container(
                        color: const Color(0xFFFFFEFB),
                        child: NotificationListener<ScrollEndNotification>(
                          onNotification: (_) {
                            _saveProgress();
                            return false;
                          },
                          child: SelectionArea(
                            child: ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(26, 30, 26, 54),
                              itemCount: blocks.length,
                              itemBuilder: (context, index) => _block(blocks[index]),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(child: CustomPaint(
                        painter: FocusShadePainter(top: top, bandHeight: bandHeight, opacity: _dim),
                      )),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: top,
                      height: bandHeight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onVerticalDragUpdate: (details) => setState(
                          () => _focusY = (_focusY + details.delta.dy / constraints.maxHeight).clamp(0.08, 0.92).toDouble(),
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.symmetric(
                              horizontal: BorderSide(color: _accent.withValues(alpha: 0.55), width: 1),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Material(
            color: _ink,
            child: InkWell(
              onTap: _showControls,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.tune_rounded, size: 16, color: Color(0xFFC8E0D4)),
                    SizedBox(width: 8),
                    Text('READING CONTROLS', style: TextStyle(color: Colors.white, letterSpacing: 1.2, fontSize: 10)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class ImageOcrPage extends StatefulWidget {
  const ImageOcrPage({super.key, required this.path});
  final String path;

  @override
  State<ImageOcrPage> createState() => _ImageOcrPageState();
}

class _ImageOcrPageState extends State<ImageOcrPage> {
  bool _running = false;
  String? _text;
  String? _error;

  Future<void> _recognize() async {
    setState(() { _running = true; _error = null; });
    try {
      final text = await OcrService.recognizeImage(widget.path);
      if (mounted) setState(() => _text = text);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(p.basename(widget.path), maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: Column(
          children: [
            Expanded(
              flex: 3,
              child: InteractiveViewer(
                child: Center(child: Image.file(File(widget.path), fit: BoxFit.contain)),
              ),
            ),
            Expanded(
              flex: 2,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                ),
                child: _running
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Text('OCR error: $_error')
                        : _text == null
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Text(
                                    'Latin-script OCR only. Arabic OCR is not included yet.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: _muted, fontSize: 11),
                                  ),
                                  const SizedBox(height: 12),
                                  FilledButton.icon(
                                    onPressed: _recognize,
                                    icon: const Icon(Icons.document_scanner_outlined),
                                    label: const Text('Recognize text in image'),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Text('Recognized text · Latin OCR', style: TextStyle(fontWeight: FontWeight.w700)),
                                      const Spacer(),
                                      IconButton(
                                        tooltip: 'Copy text',
                                        onPressed: () async {
                                          await Clipboard.setData(ClipboardData(text: _text!));
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('OCR text copied.')));
                                        },
                                        icon: const Icon(Icons.copy_rounded),
                                      ),
                                      IconButton(onPressed: _recognize, icon: const Icon(Icons.refresh_rounded)),
                                    ],
                                  ),
                                  Expanded(child: SingleChildScrollView(child: SelectableText(_text!.isEmpty ? 'No text was detected.' : _text!))),
                                ],
                              ),
              ),
            ),
          ],
        ),
      );
}

class FocusShadePainter extends CustomPainter {
  const FocusShadePainter({required this.top, required this.bandHeight, required this.opacity});
  final double top;
  final double bandHeight;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final shade = Paint()..color = Colors.black.withValues(alpha: opacity);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, top), shade);
    canvas.drawRect(Rect.fromLTWH(0, top + bandHeight, size.width, size.height - top - bandHeight), shade);
  }

  @override
  bool shouldRepaint(covariant FocusShadePainter oldDelegate) =>
      oldDelegate.top != top || oldDelegate.bandHeight != bandHeight || oldDelegate.opacity != opacity;
}
