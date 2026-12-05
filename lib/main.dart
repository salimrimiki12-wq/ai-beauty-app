
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_selfie_segmentation/google_mlkit_selfie_segmentation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:gal/gal.dart';

void main() {
  runApp(const AIBeautyStudioApp());
}

class AIBeautyStudioApp extends StatelessWidget {
  const AIBeautyStudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AI Beauty & Muscle Studio',
      theme: ThemeData.dark().copyWith(
        primaryColor: const Color(0xFF7C4DFF),
        scaffoldBackgroundColor: const Color(0xFF0F0F13),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF181820),
          elevation: 0,
        ),
      ),
      home: const StudioHomeScreen(),
    );
  }
}

class StudioHomeScreen extends StatefulWidget {
  const StudioHomeScreen({super.key});

  @override
  State<StudioHomeScreen> createState() => _StudioHomeScreenState();
}

class _StudioHomeScreenState extends State<StudioHomeScreen> {
  File? _originalImage;
  Uint8List? _processedImageBytes;
  bool _isProcessing = false;
  String _activeTool = 'none'; // 'face', 'muscle', 'bg'

  double _beautyLevel = 0.0;
  double _muscleLevel = 0.0;
  Color _selectedBgColor = Colors.transparent;

  final ImagePicker _picker = ImagePicker();
  final SelfieSegmenter _segmenter = SelfieSegmenter(
    mode: SegmenterMode.single,
    enableRawSizeMask: true,
  );

  @override
  void dispose() {
    _segmenter.close();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1080,
      maxHeight: 1080,
    );
    if (picked != null) {
      final bytes = await File(picked.path).readAsBytes();
      setState(() {
        _originalImage = File(picked.path);
        _processedImageBytes = bytes;
        _beautyLevel = 0.0;
        _muscleLevel = 0.0;
        _selectedBgColor = Colors.transparent;
        _activeTool = 'none';
      });
    }
  }

  // 1. محرك تجميل الوجه وتصفية البشرة وإشراقها
  Future<void> _applyFaceBeauty(double level) async {
    if (_originalImage == null) return;
    setState(() => _isProcessing = true);

    try {
      final rawBytes = await _originalImage!.readAsBytes();
      img.Image? image = img.decodeImage(rawBytes);
      if (image != null) {
        if (level > 0) {
          // تنعيم البشرة مع الحفاظ على الإضاءة والتفاصيل
          int radius = (level * 4).round().clamp(1, 5);
          img.Image smoothed = img.gaussianBlur(img.Image.from(image), radius: radius);
          
          // دمج الصورة المنعمة مع الأصلية للحفاظ على حدة العينين والملامح
          for (int y = 0; y < image.height; y++) {
            for (int x = 0; x < image.width; x++) {
              final origPixel = image.getPixel(x, y);
              final blurPixel = smoothed.getPixel(x, y);
              
              double alpha = level * 0.55;
              int r = ((origPixel.r * (1 - alpha) + blurPixel.r * alpha) + (level * 12)).round().clamp(0, 255);
              int g = ((origPixel.g * (1 - alpha) + blurPixel.g * alpha) + (level * 10)).round().clamp(0, 255);
              int b = ((origPixel.b * (1 - alpha) + blurPixel.b * alpha) + (level * 8)).round().clamp(0, 255);
              
              image.setPixelRgba(x, y, r, g, b, 255);
            }
          }
        }
        final encoded = Uint8List.fromList(img.encodeJpg(image, quality: 92));
        setState(() => _processedImageBytes = encoded);
      }
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  // 2. محرك إبراز وتكبير العضلات (توسيع الكتلة العضلية في منتصف الجسم والذراعين)
  Future<void> _applyMuscleBoost(double level) async {
    if (_originalImage == null) return;
    setState(() => _isProcessing = true);

    try {
      final rawBytes = await _originalImage!.readAsBytes();
      img.Image? src = img.decodeImage(rawBytes);
      if (src != null) {
        if (level > 0) {
          img.Image dst = img.Image.from(src);
          int cx = src.width ~/ 2;
          int cy = (src.height * 0.55).round(); // منطقة الصدر والذراعين
          double maxRadius = src.width * 0.35;
          double strength = level * 0.28;

          for (int y = 0; y < src.height; y++) {
            for (int x = 0; x < src.width; x++) {
              double dx = (x - cx).toDouble();
              double dy = (y - cy).toDouble();
              double distance = (dx * dx + dy * dy);
              double maxDistSq = maxRadius * maxRadius;

              if (distance < maxDistSq && distance > 0) {
                double factor = 1.0 - strength * (1.0 - distance / maxDistSq);
                int srcX = (cx + dx * factor).round().clamp(0, src.width - 1);
                int srcY = (cy + dy * factor).round().clamp(0, src.height - 1);
                dst.setPixel(x, y, src.getPixel(srcX, srcY));
              }
            }
          }
          src = dst;
        }
        final encoded = Uint8List.fromList(img.encodeJpg(src, quality: 92));
        setState(() => _processedImageBytes = encoded);
      }
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  // 3. محرك عزل وتغيير الخلفية بالذكاء الاصطناعي (Google ML Kit)
  Future<void> _applyBackgroundChange(Color bgColor) async {
    if (_originalImage == null) return;
    setState(() {
      _isProcessing = true;
      _selectedBgColor = bgColor;
    });

    try {
      final rawBytes = await _originalImage!.readAsBytes();
      if (bgColor == Colors.transparent) {
        setState(() => _processedImageBytes = rawBytes);
        return;
      }

      final inputImage = InputImage.fromFile(_originalImage!);
      final SegmentationMask? mask = await _segmenter.processImage(inputImage);
      img.Image? personImg = img.decodeImage(rawBytes);

      if (mask != null && personImg != null) {
        img.Image result = img.Image(width: personImg.width, height: personImg.height);
        
        for (int y = 0; y < personImg.height; y++) {
          for (int x = 0; x < personImg.width; x++) {
            int maskX = (x * mask.width / personImg.width).floor().clamp(0, mask.width - 1);
            int maskY = (y * mask.height / personImg.height).floor().clamp(0, mask.height - 1);
            double confidence = mask.confidences[maskY * mask.width + maskX];

            final p = personImg.getPixel(x, y);
            int r = (p.r * confidence + bgColor.red * (1 - confidence)).round().clamp(0, 255);
            int g = (p.g * confidence + bgColor.green * (1 - confidence)).round().clamp(0, 255);
            int b = (p.b * confidence + bgColor.blue * (1 - confidence)).round().clamp(0, 255);

            result.setPixelRgba(x, y, r, g, b, 255);
          }
        }
        final encoded = Uint8List.fromList(img.encodeJpg(result, quality: 92));
        setState(() => _processedImageBytes = encoded);
      }
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _saveImageToGallery() async {
    if (_processedImageBytes == null) return;
    try {
      final tempDir = await getTemporaryDirectory();
      final file = await File('${tempDir.path}/ai_studio_${DateTime.now().millisecondsSinceEpoch}.jpg').create();
      await file.writeAsBytes(_processedImageBytes!);
      await Gal.putImage(file.path);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ الصورة الاحترافية في المعرض بنجاح!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في الحفظ: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Studio Pro', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.photo_library_outlined),
          onPressed: () => _pickImage(ImageSource.gallery),
          tooltip: 'اختر صورة',
        ),
        actions: [
          if (_processedImageBytes != null)
            TextButton.icon(
              onPressed: _saveImageToGallery,
              icon: const Icon(Icons.download_rounded, color: Colors.greenAccent),
              label: const Text('حفظ', style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
      body: Column(
        children: [
          // منطقة عرض الصورة
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (_processedImageBytes == null)
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.auto_fix_high, size: 72, color: Color(0xFF7C4DFF)),
                      const SizedBox(height: 16),
                      const Text(
                        'محرر الجمال والعضلات والخلفيات بالذكاء الاصطناعي',
                        style: TextStyle(fontSize: 16, color: Colors.white70),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: () => _pickImage(ImageSource.gallery),
                        icon: const Icon(Icons.add_a_photo),
                        label: const Text('اختر صورة من المعرض'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF7C4DFF),
                          foregroundColor: Colors.white,
يُرجى استخدام الرمز البرمجي بحذر.
padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
),
),
],
)
else
InteractiveViewer(
child: Image.memory(_processedImageBytes!, fit: BoxFit.contain),
),
if (_isProcessing)
Container(
color: Colors.black54,
child: const Center(
child: Column(
mainAxisSize: MainAxisSize.min,
children: [
CircularProgressIndicator(color: Color(0xFF7C4DFF)),
SizedBox(height: 12),
Text('جاري المعالجة بالذكاء الاصطناعي...'),
],
),
),
),
],
),
),
// لوحة التحكم الديناميكية حسب الأداة المختارة
if (_processedImageBytes != null && _activeTool != 'none')
Container(
padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
color: const Color(0xFF181820),
child: _buildActiveControls(),
),
// شريط الأدوات الرئيسي في الأسفل
Container(
padding: const EdgeInsets.symmetric(vertical: 14),
decoration: const BoxDecoration(
color: Color(0xFF14141B),
border: Border(top: BorderSide(color: Colors.white10)),
),
child: Row(
mainAxisAlignment: MainAxisAlignment.spaceEvenly,
children: [
_buildNavTool(Icons.face_retouching_natural, 'تجميل الوجه', 'face'),
_buildNavTool(Icons.fitness_center, 'تعديل العضلات', 'muscle'),
_buildNavTool(Icons.wallpaper, 'تغيير الخلفية', 'bg'),
],
),
),
],
),
);
}
Widget _buildActiveControls() {
if (_activeTool == 'face') {
return Column(
children: [
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
const Text('درجة تصفية وإشراق الوجه'),
Text('${(_beautyLevel * 100).round()}%'),
],
),
Slider(
value: _beautyLevel,
activeColor: const Color(0xFF7C4DFF),
onChanged: (val) => setState(() => _beautyLevel = val),
onChangeEnd: (val) => _applyFaceBeauty(val),
),
],
);
} else if (_activeTool == 'muscle') {
return Column(
children: [
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
const Text('حجم وإبراز العضلات'),
Text('${(_muscleLevel * 100).round()}%'),
],
),
Slider(
value: _muscleLevel,
activeColor: const Color(0xFF7C4DFF),
onChanged: (val) => setState(() => _muscleLevel = val),
onChangeEnd: (val) => _applyMuscleBoost(val),
),
],
);
} else if (activeTool == 'bg') {
final colors = [
Colors.transparent,
Colors.white,
const Color(0xFF1A237E),
const Color(0xFFB71C1C),
const Color(0xFF004D40),
const Color(0xFF212121),
const Color(0xFFFF6F00),
];
return Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
const Text('اختر خلفية استوديو احترافية:'),
const SizedBox(height: 10),
SizedBox(
height: 44,
child: ListView.separated(
scrollDirection: Axis.horizontal,
itemCount: colors.length,
separatorBuilder: (, __) => const SizedBox(width: 12),
itemBuilder: (context, index) {
final c = colors[index];
final isSelected = _selectedBgColor == c;
return GestureDetector(
onTap: () => _applyBackgroundChange(c),
child: Container(
width: 44,
height: 44,
decoration: BoxDecoration(
color: c == Colors.transparent ? Colors.grey[800] : c,
shape: BoxShape.circle,
border: Border.all(
color: isSelected ? const Color(0xFF7C4DFF) : Colors.white30,
width: isSelected ? 3 : 1,
),
),
child: c == Colors.transparent
? const Icon(Icons.block, size: 20, color: Colors.white70)
: null,
),
);
},
),
),
],
);
}
return const SizedBox.shrink();
}
Widget _buildNavTool(IconData icon, String label, String toolKey) {
final isSelected = _activeTool == toolKey;
return GestureDetector(
onTap: () {
if (_processedImageBytes == null) {
_pickImage(ImageSource.gallery);
return;
}
setState(() => _activeTool = toolKey);
},
child: Column(
mainAxisSize: MainAxisSize.min,
children: [
Icon(
icon,
color: isSelected ? const Color(0xFF7C4DFF) : Colors.white60,
size: 28,
),
const SizedBox(height: 6),
Text(
label,
style: TextStyle(
fontSize: 12,
color: isSelected ? Colors.white : Colors.white60,
fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
),
),
],
),
);
}
}
