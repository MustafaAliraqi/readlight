import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  double _dim=0.58, _focusY=0.46, _focusHeight=0.19;
  final ReadingTracker _tracker=ReadingTracker();
  bool _cameraEnabled=false, _fullscreen=false;
  SensorCapabilities? _sensorCapabilities;
  @override
  void initState() {
    super.initState();
    _controller=PdfControllerPinch(document: PdfDocument.openFile(widget.path));
    _tracker.addListener(_onTrackerUpdate);
    SensorCapabilities.detect().then((v){if(mounted)setState(()=>_sensorCapabilities=v);});
  }
  void _onTrackerUpdate(){if(mounted&&_cameraEnabled&&_tracker.calibrated)setState(()=>_focusY=_tracker.focusY);}
  Future<void> _toggleCamera() async {
    if(_cameraEnabled){setState(()=>_cameraEnabled=false);await _tracker.stop();return;}
    setState(()=>_cameraEnabled=true);await _tracker.start();
    if(!_tracker.running&&mounted){setState(()=>_cameraEnabled=false);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(_tracker.status)));}
  }
  Future<void> _enterFullscreen(bool landscape) async {
    setState(()=>_fullscreen=true);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations(landscape?[DeviceOrientation.landscapeLeft,DeviceOrientation.landscapeRight]:[DeviceOrientation.portraitUp]);
  }
  Future<void> _exitFullscreen() async {
    setState(()=>_fullscreen=false);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp,DeviceOrientation.landscapeLeft,DeviceOrientation.landscapeRight]);
  }
  void _fullscreenOptions()=>showModalBottomSheet<void>(context:context,backgroundColor:const Color(0xFF20252A),
    builder:(ctx)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Padding(padding:EdgeInsets.all(16),child:Text('FULL SCREEN MODE',style:TextStyle(color:Colors.white,fontWeight:FontWeight.bold))),
      ListTile(leading:const Icon(Icons.fit_screen,color:Color(0xFFB8D8D0)),title:const Text('Fullscreen · fit',style:TextStyle(color:Colors.white)),
        subtitle:const Text('Keep current orientation',style:TextStyle(color:Colors.white60)),onTap: () {Navigator.pop(ctx);_enterFullscreen(false);}),
      ListTile(leading:const Icon(Icons.screen_rotation,color:Color(0xFFB8D8D0)),title:const Text('Fullscreen · landscape',style:TextStyle(color:Colors.white)),
        subtitle:const Text('Rotate to landscape',style:TextStyle(color:Colors.white60)),onTap: () {Navigator.pop(ctx);_enterFullscreen(true);}),
    ])));
  void _showFocusControls()=>showModalBottomSheet<void>(context:context,isScrollControlled:true,backgroundColor:const Color(0xFF20252A),
    builder:(ctx)=>SafeArea(child:StatefulBuilder(builder:(context,refresh){
      void update(VoidCallback fn){setState(fn);refresh(fn);}
      return Padding(padding:const EdgeInsets.all(20),child:SingleChildScrollView(child:_controls(update)));
    })));
  Widget _controls(void Function(VoidCallback) update)=>Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
    if(_cameraEnabled)Row(children:[const Icon(Icons.face_retouching_natural,size:16,color:Color(0xFFB8D8D0)),const SizedBox(width:8),
      Expanded(child:Text(_tracker.status,style:const TextStyle(color:Colors.white70,fontSize:11))),
      if(_tracker.running)TextButton(onPressed:_tracker.calibrate,child:const Text('Calibrate'))]),
    if(_sensorCapabilities!=null)Padding(padding:const EdgeInsets.only(left:24,bottom:8),child:Text(_sensorCapabilities!.summary,style:const TextStyle(color:Colors.white54,fontSize:10))),
    _slider('SURROUNDING DIM',_dim,'${(_dim*100).round()}%',0.15,0.82,(v)=>update(()=>_dim=v)),
    _slider('FOCUS POSITION',_focusY,'${(_focusY*100).round()}%',0.08,0.92,(v)=>update(()=>_focusY=v)),
    _slider('FOCUS HEIGHT',_focusHeight,'${(_focusHeight*100).round()}%',0.10,0.34,(v)=>update(()=>_focusHeight=v)),
    Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:()=>update(() {_focusY=0.46;_focusHeight=0.19;}),icon:const Icon(Icons.center_focus_strong_outlined),label:const Text('Reset focus band'))),
  ]);
  Widget _slider(String title,double value,String text,double min,double max,ValueChanged<double> change)=>Column(children:[
    Row(children:[Text(title,style:const TextStyle(color:Colors.white70,fontSize:10,letterSpacing:1.1)),const Spacer(),Text(text,style:const TextStyle(color:Color(0xFFB8D8D0),fontSize:12))]),
    Slider(value:value,onChanged:change,min:min,max:max,activeColor:const Color(0xFFB8D8D0),inactiveColor:Colors.white24)]);
  void _drag(DragUpdateDetails d,double h)=>setState(()=>_focusY=(_focusY+d.delta.dy/h).clamp(0.08,0.92).toDouble());
  Widget _page()=>LayoutBuilder(builder:(context,c){
    final h=c.maxHeight,bh=h*_focusHeight,top=(h*_focusY-bh/2).clamp(0.0,h-bh).toDouble();
    return Stack(clipBehavior:Clip.hardEdge,children:[
      Positioned.fill(child:PdfViewPinch(controller:_controller)),
      Positioned.fill(child:IgnorePointer(child:CustomPaint(painter:FocusShadePainter(top:top,bandHeight:bh,opacity:_dim)))),
      Positioned(left:0,right:0,top:top,height:bh,child:GestureDetector(behavior:HitTestBehavior.translucent,onVerticalDragUpdate:(d)=>_drag(d,h),
        child:Container(decoration:BoxDecoration(border:Border.symmetric(horizontal:BorderSide(color:const Color(0xFFB8D8D0).withValues(alpha:0.8),width:1)))))),
      if(_cameraEnabled&&_tracker.camera!=null&&_tracker.camera!.value.isInitialized)
        Positioned(right:12,top:12,width:104,height:138,child:ClipRRect(borderRadius:BorderRadius.circular(14),child:CameraPreview(_tracker.camera!))),
      if(!_fullscreen)Positioned(left:14,top:14,child:Container(padding:const EdgeInsets.all(9),decoration:BoxDecoration(color:Colors.black.withValues(alpha:0.5),borderRadius:BorderRadius.circular(20)),
        child:const Text('DRAG THE LIGHT BAND',style:TextStyle(color:Colors.white,fontSize:9,letterSpacing:1.1)))),
    ]);
  });
  Widget _round(IconData icon,String tip,VoidCallback action)=>Material(color:Colors.black.withValues(alpha:0.58),shape:const CircleBorder(),
    child:IconButton(onPressed:action,tooltip:tip,icon:Icon(icon,color:Colors.white),constraints:const BoxConstraints.tightFor(width:46,height:46)));
  @override
  void dispose(){
    _tracker.removeListener(_onTrackerUpdate);_tracker.dispose();_controller.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp,DeviceOrientation.landscapeLeft,DeviceOrientation.landscapeRight]);
    super.dispose();
  }
  @override
  Widget build(BuildContext context)=>Scaffold(backgroundColor:const Color(0xFF20252A),
    appBar:_fullscreen?null:AppBar(backgroundColor:const Color(0xFF20252A),foregroundColor:Colors.white,
      title:Text(widget.path.split(Platform.pathSeparator).last,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:14)),
      actions:[
        IconButton(onPressed:_fullscreenOptions,icon:const Icon(Icons.fullscreen),tooltip:'Fullscreen options'),
        IconButton(onPressed:_toggleCamera,icon:Icon(_cameraEnabled?Icons.videocam:Icons.videocam_off),tooltip:'Camera reading tracking'),
        IconButton(onPressed:()=>setState(()=>_focusY=0.46),icon:const Icon(Icons.center_focus_strong_outlined),tooltip:'Center focus')]),
    body:_fullscreen?Stack(children:[
      Positioned.fill(child:_page()),
      Positioned(left:8,top:8,child:_round(Icons.arrow_back,'Back to reader',_exitFullscreen)),
      Positioned(right:8,top:8,child:_round(Icons.fullscreen_exit,'Exit fullscreen',_exitFullscreen)),
      Positioned(right:8,bottom:12,child:_round(Icons.tune,'Focus controls',_showFocusControls)),
    ]):Column(children:[
      Expanded(child:_page()),
      SafeArea(top:false,child:ConstrainedBox(constraints:BoxConstraints(maxHeight:MediaQuery.of(context).size.height*0.43),
        child:SingleChildScrollView(padding:const EdgeInsets.fromLTRB(22,12,22,16),child:_controls((fn)=>setState(fn))))),
    ]));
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
