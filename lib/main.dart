import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';
import 'package:camera/camera.dart';
import 'reading_tracker.dart';
import 'sensor_capabilities.dart';

void main() => runApp(const ReadlightApp());

class ReadlightApp extends StatelessWidget {
  const ReadlightApp({super.key});

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF17212B);
    return MaterialApp(
      title: 'Readlight',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFB8D8D0)),
        scaffoldBackgroundColor: const Color(0xFFF4F5F2),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFF4F5F2), foregroundColor: ink),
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
  Future<void> _openPdf() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: false,
      );
      if (!mounted || result == null || result.files.isEmpty) return;
      final path = result.files.single.path;
      if (path == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This PDF could not be opened from its current location. Try saving it to Files first.')),
        );
        return;
      }
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ReaderPage(path: path),
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open that PDF. The file may be damaged or inaccessible.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 22, 26, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(width: 38, height: 38, decoration: BoxDecoration(
                  color: const Color(0xFF17212B), borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.light_mode_rounded, color: Color(0xFFD5E9E1))),
                const SizedBox(width: 12),
                const Text('READLIGHT', style: TextStyle(letterSpacing: 2.1, fontWeight: FontWeight.w800, fontSize: 13)),
              ]),
              const Spacer(),
              const Text('A quieter way\nto read.', style: TextStyle(
                fontSize: 43, height: 1.08, letterSpacing: -1.6, fontWeight: FontWeight.w700,
                color: Color(0xFF17212B))),
              const SizedBox(height: 18),
              const Text('Keep your place in the page. Let everything around it fall back.',
                style: TextStyle(fontSize: 16, height: 1.55, color: Color(0xFF65717A))),
              const SizedBox(height: 34),
              Container(
                height: 220, width: double.infinity,
                decoration: BoxDecoration(color: const Color(0xFFE5E9E4), borderRadius: BorderRadius.circular(24)),
                child: Stack(children: [
                  Positioned.fill(child: Padding(
                    padding: const EdgeInsets.all(26),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(width: 90, height: 7, decoration: BoxDecoration(color: const Color(0xFF9BA9A3), borderRadius: BorderRadius.circular(4))),
                      const SizedBox(height: 20),
                      ...List.generate(5, (i) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Container(height: 6, width: i == 4 ? 145 : double.infinity,
                          decoration: BoxDecoration(color: const Color(0xFFBBC4BE), borderRadius: BorderRadius.circular(4))),
                      )),
                    ]),
                  )),
                  Positioned(left: 15, right: 15, top: 89, child: Container(
                    height: 57, decoration: BoxDecoration(color: const Color(0xFFFDFCF8),
                      borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFB6D6CA), width: 1.5)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    child: Column(children: [
                      Container(height: 5, color: const Color(0xFF687B75)),
                      const SizedBox(height: 8),
                      Container(height: 5, width: 180, alignment: Alignment.centerLeft, color: const Color(0xFF9AA9A2)),
                    ]),
                  )),
                  Positioned(right: 20, bottom: 18, child: Text('FOCUS PREVIEW',
                    style: TextStyle(fontSize: 9, letterSpacing: 1.5, color: Colors.blueGrey.shade500, fontWeight: FontWeight.w700))),
                ]),
              ),
              const Spacer(),
              SizedBox(width: double.infinity, height: 58, child: FilledButton.icon(
                onPressed: _openPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Open a PDF', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF17212B), foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17))),
              )),
              const SizedBox(height: 14),
              const Center(child: Text('Your files stay on your device',
                style: TextStyle(fontSize: 12, color: Color(0xFF7C878D)))),
            ],
          ),
        ),
      ),
    );
  }
}

class ReaderPage extends StatefulWidget {
  const ReaderPage({super.key, required this.path});
  final String path;
  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  late final PdfControllerPinch _controller;
  double _dim = 0.58;
  double _focusY = 0.46;
  double _focusHeight = 0.19;
  final ReadingTracker _tracker = ReadingTracker();
  bool _cameraEnabled = false;
  SensorCapabilities? _sensorCapabilities;

  @override
  void initState() {
    super.initState();
    _controller = PdfControllerPinch(document: PdfDocument.openFile(widget.path));
    _tracker.addListener(_onTrackerUpdate);
    SensorCapabilities.detect().then((value) {
      if (mounted) setState(() => _sensorCapabilities = value);
    });
  }

  void _onTrackerUpdate() {
    if (!mounted || !_cameraEnabled || !_tracker.calibrated) return;
    setState(() => _focusY = _tracker.focusY);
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_tracker.status)),
      );
    }
  }

  @override
  void dispose() {
    _tracker.removeListener(_onTrackerUpdate);
    _tracker.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _moveFocus(DragUpdateDetails details, double height) {
    setState(() => _focusY = (_focusY + details.delta.dy / height).clamp(0.12, 0.88).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF20252A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF20252A),
        foregroundColor: Colors.white,
        title: Text(widget.path.split(Platform.pathSeparator).last,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
        actions: [
          IconButton(onPressed: _toggleCamera,
            icon: Icon(_cameraEnabled ? Icons.videocam : Icons.videocam_off),
            tooltip: 'Camera reading tracking'),
          IconButton(onPressed: () => setState(() => _focusY = 0.46),
            icon: const Icon(Icons.center_focus_strong_outlined), tooltip: 'Center focus')],
      ),
      body: Column(children: [
        Expanded(child: LayoutBuilder(builder: (context, constraints) {
          final h = constraints.maxHeight;
          final bandHeight = h * _focusHeight;
          final top = (h * _focusY - bandHeight / 2).clamp(0.0, h - bandHeight).toDouble();
          return Stack(children: [
            Positioned.fill(child: PdfViewPinch(controller: _controller)),
            Positioned.fill(child: IgnorePointer(child: CustomPaint(
              painter: FocusShadePainter(top: top, bandHeight: bandHeight, opacity: _dim),
            ))),
            Positioned(left: 0, right: 0, top: top, height: bandHeight,
              child: GestureDetector(
                onVerticalDragUpdate: (d) => _moveFocus(d, h),
                child: Container(decoration: BoxDecoration(
                  border: Border.symmetric(horizontal: BorderSide(color: const Color(0xFFB8D8D0).withValues(alpha: 0.8), width: 1)),
                )),
              )),
            if (_cameraEnabled && _tracker.camera != null && _tracker.camera!.value.isInitialized)
              Positioned(right: 12, top: 12, width: 104, height: 138, child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(fit: StackFit.expand, children: [
                  CameraPreview(_tracker.camera!),
                  Align(alignment: Alignment.bottomCenter, child: Container(
                    padding: const EdgeInsets.all(5), color: Colors.black.withValues(alpha: 0.55),
                    child: Text(_tracker.calibrated ? 'HEAD TRACKING' : 'CALIBRATING',
                      style: const TextStyle(color: Colors.white, fontSize: 8, letterSpacing: 0.5)),
                  )),
                ]),
              )),
            Positioned(left: 14, top: 14, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.48), borderRadius: BorderRadius.circular(20)),
              child: const Text('DRAG THE LIGHT BAND', style: TextStyle(color: Colors.white, fontSize: 9, letterSpacing: 1.2)),
            )),
          ]);
        })),
        Container(
          color: const Color(0xFF20252A),
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_cameraEnabled) Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                const Icon(Icons.face_retouching_natural, size: 16, color: Color(0xFFB8D8D0)),
                const SizedBox(width: 8),
                Expanded(child: Text(_tracker.status, style: const TextStyle(color: Colors.white70, fontSize: 11))),
                if (_tracker.running) TextButton(onPressed: _tracker.calibrate, child: const Text('Calibrate')),
              ]),
            ),
            if (_sensorCapabilities != null) Padding(
              padding: const EdgeInsets.only(left: 24, bottom: 8),
              child: Text(_sensorCapabilities!.summary,
                style: const TextStyle(color: Colors.white54, fontSize: 10)),
            ),
            Row(children: [
              const Text('SURROUNDING DIM', style: TextStyle(color: Colors.white70, fontSize: 10, letterSpacing: 1.2)),
              const Spacer(),
              Text('${(_dim * 100).round()}%', style: const TextStyle(color: Color(0xFFB8D8D0), fontSize: 12)),
            ]),
            Slider(value: _dim, onChanged: (v) => setState(() => _dim = v),
              min: 0.15, max: 0.82, activeColor: const Color(0xFFB8D8D0), inactiveColor: Colors.white24),
            Row(children: [
              const Text('FOCUS HEIGHT', style: TextStyle(color: Colors.white70, fontSize: 10, letterSpacing: 1.2)),
              const Spacer(),
              Text('${(_focusHeight * 100).round()}%', style: const TextStyle(color: Color(0xFFB8D8D0), fontSize: 12)),
            ]),
            Slider(value: _focusHeight, onChanged: (v) => setState(() => _focusHeight = v),
              min: 0.10, max: 0.34, activeColor: const Color(0xFFB8D8D0), inactiveColor: Colors.white24),
          ]),
        ),
      ]),
    );
  }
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
