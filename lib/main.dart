import 'dart:io';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfx/pdfx.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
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
 @override State<HomePage> createState()=>_HomePageState();
}
class _HomePageState extends State<HomePage>{
 static const _key='readlight_recent_pdf_paths';
 List<String> _recent=[]; bool _loading=true;
 @override void initState(){super.initState();_loadRecent();}
 Future<void> _loadRecent() async{
  final prefs=await SharedPreferences.getInstance();final paths=prefs.getStringList(_key)??[];
  final valid=paths.where((p)=>File(p).existsSync()).toList();
  if(!mounted)return;setState(() {_recent = valid; _loading = false;});
  if(valid.length!=paths.length)await prefs.setStringList(_key,valid);
 }
 Future<String> _copyIntoApp(String source) async{
  final dir=await getApplicationDocumentsDirectory();
  final folder=Directory(dir.path+Platform.pathSeparator+'Readlight');await folder.create(recursive:true);
  if(source.startsWith(folder.path))return source;
  final safe=source.split(Platform.pathSeparator).last.replaceAll(RegExp(r'[^A-Za-z0-9._ -]'),'_');
  final target=folder.path+Platform.pathSeparator+DateTime.now().millisecondsSinceEpoch.toString()+'_'+safe;
  return (await File(source).copy(target)).path;
 }
 Future<void> _remember(String path) async{
  _recent=[path,..._recent.where((p)=>p!=path)].take(15).toList();
  final prefs=await SharedPreferences.getInstance();await prefs.setStringList(_key,_recent);
  if(mounted)setState((){});
 }
 Future<void> _openPath(String path) async{
  if(!File(path).existsSync()){await _loadRecent();return;}
  final pace=await showDialog<int>(context:context,barrierDismissible:false,builder:(ctx)=>AlertDialog(
   title:const Text('Choose reading pace'),
   content:const Text('Choose task difficulty. The focus marker advances automatically.'),
   actions:[
    TextButton(onPressed:()=>Navigator.pop(ctx,200),child:const Column(crossAxisAlignment:CrossAxisAlignment.end,children:[Text('HARD TASK'),Text('1 line / 200 sec')])),
    FilledButton(onPressed:()=>Navigator.pop(ctx,5),child:const Column(crossAxisAlignment:CrossAxisAlignment.end,children:[Text('EASY TASK'),Text('1 line / 5 sec')])),
   ]));
  if(!mounted||pace==null)return;
  await _remember(path);
  if(!mounted)return;
  Navigator.of(context).push(MaterialPageRoute(builder:(_)=>ReaderPage(path:path,secondsPerLine:pace)));
 }
 Future<void> _openPdf() async{
  try{
   final result=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:const['pdf'],withData:false);
   if(!mounted||result==null||result.files.isEmpty)return;final path=result.files.single.path;
   if(path==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Save this PDF to Files and try again.')));return;}
   await _openPath(await _copyIntoApp(path));
  }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not open this PDF.')));}
 }
 Future<void> _remove(String path) async{
  _recent.remove(path);final prefs=await SharedPreferences.getInstance();await prefs.setStringList(_key,_recent);if(mounted)setState((){});
 }
 @override Widget build(BuildContext context)=>Scaffold(backgroundColor:const Color(0xFFF4F5F2),
  body:SafeArea(child:Padding(padding:const EdgeInsets.fromLTRB(24,20,24,20),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Row(children:[Container(width:38,height:38,decoration:BoxDecoration(color:const Color(0xFF17212B),borderRadius:BorderRadius.circular(12)),child:const Icon(Icons.light_mode_rounded,color:Color(0xFFD5E9E1))),const SizedBox(width:12),const Text('READLIGHT',style:TextStyle(letterSpacing:2.1,fontWeight:FontWeight.w800,fontSize:13))]),
   const SizedBox(height:24),const Text('Recently opened',style:TextStyle(fontSize:27,fontWeight:FontWeight.w700,color:Color(0xFF17212B))),
   const SizedBox(height:8),const Text('Your PDFs stay on this device.',style:TextStyle(color:Color(0xFF65717A))),const SizedBox(height:16),
   Expanded(child:_loading?const Center(child:CircularProgressIndicator()):_recent.isEmpty?const Center(child:Text('No recent PDFs. Open a file to begin.')):
    ListView.separated(itemCount:_recent.length,separatorBuilder:(_,__)=>const SizedBox(height:8),itemBuilder:(context,i){
     final path=_recent[i];final name=path.split(Platform.pathSeparator).last.replaceFirst(RegExp(r'^\d+_'),'');
     return Card(color:Colors.white,child:ListTile(leading:const Icon(Icons.picture_as_pdf_outlined),title:Text(name,maxLines:2,overflow:TextOverflow.ellipsis),subtitle:const Text('Stored locally'),onTap:()=>_openPath(path),trailing:IconButton(icon:const Icon(Icons.close),tooltip:'Remove from recent',onPressed:()=>_remove(path))));
    })),
   SizedBox(width:double.infinity,height:56,child:FilledButton.icon(onPressed:_openPdf,icon:const Icon(Icons.add),label:const Text('Open a PDF'),style:FilledButton.styleFrom(backgroundColor:const Color(0xFF17212B),foregroundColor:Colors.white,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))))),
  ]))));
}

class ReaderPage extends StatefulWidget {
  const ReaderPage({super.key, required this.path, required this.secondsPerLine});
  final String path;
  final int secondsPerLine;
  @override
  State<ReaderPage> createState() => _ReaderPageState();
}
class _ReaderPageState extends State<ReaderPage> {
  late final PdfControllerPinch _controller;
  double _dim=0.58, _focusY=0.46, _focusHeight=0.19;
  final ReadingTracker _tracker=ReadingTracker();
  bool _cameraEnabled=false, _fullscreen=false;
  Timer? _readingTimer;
  SensorCapabilities? _sensorCapabilities;
  @override
  void initState() {
    super.initState();
    _controller=PdfControllerPinch(document: PdfDocument.openFile(widget.path));
    _tracker.addListener(_onTrackerUpdate);
    _readingTimer=Timer.periodic(Duration(seconds:widget.secondsPerLine),(_)=>_advanceReadingLine());
    SensorCapabilities.detect().then((v){if(mounted)setState(()=>_sensorCapabilities=v);});
  }
  void _onTrackerUpdate(){if(mounted&&_cameraEnabled&&_tracker.calibrated)setState(()=>_focusY=_tracker.focusY);}
  void _advanceReadingLine(){
    if(!mounted)return;
    if(_focusY>=0.88){
      _controller.nextPage(duration:const Duration(milliseconds:280),curve:Curves.easeOut);
      setState(()=>_focusY=0.12);
    } else {
      setState(()=>_focusY=(_focusY+0.014).clamp(0.08,0.92).toDouble());
    }
  }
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
    builder:(ctx)=>DraggableScrollableSheet(expand:false,initialChildSize:0.48,minChildSize:0.20,maxChildSize:0.88,
      builder:(context,scrollController)=>SafeArea(child:Column(children:[
        Container(width:44,height:5,margin:const EdgeInsets.symmetric(vertical:12),decoration:BoxDecoration(color:Colors.white38,borderRadius:BorderRadius.circular(8))),
        Expanded(child:SingleChildScrollView(controller:scrollController,padding:const EdgeInsets.fromLTRB(20,4,20,24),child:_controls((fn)=>setState(fn)))),
      ])))); 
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
    _readingTimer?.cancel();
    _tracker.removeListener(_onTrackerUpdate);_tracker.dispose();_controller.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp,DeviceOrientation.landscapeLeft,DeviceOrientation.landscapeRight]);
    super.dispose();
  }
  @override Widget build(BuildContext context)=>Scaffold(backgroundColor:const Color(0xFF20252A),
    // Keep the PDF view in one stable Stack during fullscreen transitions (iOS black-screen fix).
    body:Stack(children:[
      Positioned.fill(child:_page()),
      if(!_fullscreen)Positioned(left:0,right:0,top:0,height:62,child:Material(color:const Color(0xFF20252A),child:SafeArea(bottom:false,child:Row(children:[
        IconButton(onPressed:()=>Navigator.of(context).maybePop(),icon:const Icon(Icons.arrow_back,color:Colors.white)),
        Expanded(child:Text(widget.path.split(Platform.pathSeparator).last,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:14))),
        IconButton(onPressed:_fullscreenOptions,icon:const Icon(Icons.fullscreen,color:Colors.white)),
        IconButton(onPressed:_toggleCamera,icon:Icon(_cameraEnabled?Icons.videocam:Icons.videocam_off,color:Colors.white)),
        IconButton(onPressed:()=>setState(()=>_focusY=0.46),icon:const Icon(Icons.center_focus_strong_outlined,color:Colors.white)),
      ])))),
      if(_fullscreen)...[
       Positioned(left:8,top:8,child:_round(Icons.arrow_back,'Back to reader',_exitFullscreen)),
       Positioned(right:8,top:8,child:_round(Icons.fullscreen_exit,'Exit fullscreen',_exitFullscreen)),
       Positioned(right:8,bottom:12,child:_round(Icons.tune,'Focus controls',_showFocusControls)),
      ]else Positioned(left:0,right:0,bottom:0,child:SafeArea(top:false,child:Container(color:const Color(0xFF20252A),child:Column(mainAxisSize:MainAxisSize.min,children:[
       GestureDetector(onTap:_showFocusControls,child:Padding(padding:const EdgeInsets.only(top:8,bottom:2),child:Column(children:[
        Container(width:42,height:5,decoration:BoxDecoration(color:Colors.white38,borderRadius:BorderRadius.circular(8))),
        const SizedBox(height:5),const Text('SWIPE UP FOR CONTROLS  •  SWIPE DOWN TO CLOSE',style:TextStyle(color:Colors.white54,fontSize:9,letterSpacing:1)),
       ]))),
       ConstrainedBox(constraints:BoxConstraints(maxHeight:MediaQuery.of(context).size.height*0.38),child:SingleChildScrollView(padding:const EdgeInsets.fromLTRB(22,8,22,12),child:_controls((fn)=>setState(fn)))),
      ])))),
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
