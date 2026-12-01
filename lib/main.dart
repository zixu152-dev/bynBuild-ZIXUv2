import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext c) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Video Pro',
        theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xFF7C4DFF),
            brightness: Brightness.dark),
        builder: (c, w) =>
            Directionality(textDirection: TextDirection.rtl, child: w!),
        home: const Home(),
      );
}

class Style {
  final String name, grade;
  final double clip, tr;
  final List<String> trans;
  const Style(this.name, this.clip, this.tr, this.grade, this.trans);
}

const styles = [
  Style('تيك توك سريع', 1.8, 0.3,
      'eq=contrast=1.08:saturation=1.3,unsharp=5:5:0.6',
      ['slideleft', 'zoomin', 'pixelize', 'wipeleft', 'circleopen', 'radial']),
  Style('سينمائي', 4.0, 0.8,
      'eq=contrast=1.12:saturation=0.95:gamma=0.95,vignette=PI/5',
      ['fade', 'fadeblack', 'dissolve', 'smoothleft']),
  Style('هادئ وأنيق', 3.0, 0.6, 'eq=brightness=0.03:saturation=1.1',
      ['fade', 'dissolve', 'smoothright', 'smoothup']),
  Style('بدون مونتاج', 0, 0, 'null', []),
];
const fonts = ['Cairo', 'Tajawal', 'Lobster', 'Bebas Neue', 'Amiri'];
const resList = [1080, 1440, 2160];
const fpsList = [30, 60, 120, 144];
const colors = [Colors.white, Colors.yellow, Colors.redAccent, Colors.cyanAccent];

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String? src, music, out;
  final urlC = TextEditingController(),
      titleC = TextEditingController(),
      topicC = TextEditingController();
  int styleI = 0, fontI = 0, resI = 0, fpsI = 1, posI = 2, colI = 0;
  bool vertical = true, sfx = true, smooth = false, introOnly = false;
  double size = 64, origVol = 1, musVol = 0.5;
  bool busy = false;
  double? prog;
  String msg = '', suggestion = '';

  void toast(String t) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    }
  }

  Future<void> pickVideo() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.video);
    final p = r?.files.single.path;
    if (p != null) setState(() => src = p);
  }

  Future<void> pickMusic() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.audio);
    final p = r?.files.single.path;
    if (p != null) setState(() => music = p);
  }

  Future<void> fromUrl() async {
    final u = Uri.tryParse(urlC.text.trim());
    if (u == null || !u.hasScheme) return toast('الرابط غير صحيح');
    setState(() {
      busy = true;
      prog = null;
      msg = 'جاري تحميل الفيديو...';
    });
    final cl = http.Client();
    try {
      final r = await cl.send(http.Request('GET', u));
      if (r.statusCode != 200) throw 'كود ${r.statusCode}';
      if ((r.headers['content-type'] ?? '').contains('text/html')) {
        throw 'الرابط لازم يكون مباشر لملف فيديو';
      }
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/dl_${DateTime.now().millisecondsSinceEpoch}.mp4');
      final sink = f.openWrite();
      final total = r.contentLength ?? 0;
      var got = 0;
      await for (final ch in r.stream) {
        sink.add(ch);
        got += ch.length;
        if (total > 0 && mounted) setState(() => prog = got / total);
      }
      await sink.close();
      setState(() => src = f.path);
    } catch (e) {
      toast('فشل التحميل: $e');
    } finally {
      cl.close();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> renderText(double w) async {
    final txt = titleC.text.trim();
    if (txt.isEmpty) return null;
    final k = w / 1080;
    try {
      final style = GoogleFonts.getFont(fonts[fontI],
          fontSize: size * k,
          fontWeight: FontWeight.bold,
          color: colors[colI],
          shadows: [Shadow(color: Colors.black, blurRadius: 8 * k, offset: Offset(3 * k, 3 * k))]);
      try {
        await GoogleFonts.pendingFonts();
      } catch (_) {}
      final ar = RegExp(r'[\u0600-\u06FF]').hasMatch(txt);
      final tp = TextPainter(
          text: TextSpan(text: txt, style: style),
          textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
          textAlign: TextAlign.center)
        ..layout(maxWidth: w * 0.9);
      final pad = 20 * k;
      final iw = (tp.width + pad * 2).ceil(), ih = (tp.height + pad * 2).ceil();
      final rec = ui.PictureRecorder();
      tp.paint(Canvas(rec), Offset(pad, pad));
      final img = await rec.endRecording().toImage(iw, ih);
      final bd = await img.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/title.png');
      await f.writeAsBytes(bd!.buffer.asUint8List());
      return f.path;
    } catch (e) {
      toast('تعذر رسم النص');
      return null;
    }
  }

  Future<void> export() async {
    if (src == null) return toast('اختار فيديو الأول');
    setState(() {
      busy = true;
      prog = 0;
      msg = 'تحضير...';
      out = null;
    });
    try {
      final dir = await getTemporaryDirectory();
      final info = (await FFprobeKit.getMediaInformation(src!)).getMediaInformation();
      final dur = double.tryParse(info?.getDuration() ?? '') ?? 0;
      if (dur <= 0) throw 'تعذر قراءة الفيديو';
      final hasA = (info?.getStreams() ?? []).any((s) => s.getType() == 'audio');
      final st = styles[styleI];
      double L = st.clip, T = st.tr;
      final cl = <List<double>>[];
      if (L == 0 || dur < 2 * (L + T) + 0.5) {
        cl.add([0, dur]);
        T = 0;
      } else {
        L = max(L, dur / 20 - T);
        final S = L + T;
        final c = (dur / S).floor();
        for (var i = 0; i < c; i++) {
          final s = i * S;
          cl.add([s, i == c - 1 ? dur - s : S]);
        }
      }
      final n = cl.length;
      final sh = resList[resI];
      final lg = ((sh * 16 / 9) ~/ 2) * 2;
      final W = vertical ? sh : lg, H = vertical ? lg : sh;
      final fps = fpsList[fpsI];
      final fpsF = smooth ? 'minterpolate=fps=$fps:mi_mode=blend' : 'fps=$fps';
      final vf =
          '$fpsF,scale=$W:$H:force_original_aspect_ratio=increase,crop=$W:$H,setsar=1,format=yuv420p';
      final args = <String>['-y'];
      for (final c in cl) {
        args.addAll(['-ss', c[0].toStringAsFixed(3), '-t', c[1].toStringAsFixed(3), '-i', src!]);
      }
      var idx = n;
      final f = StringBuffer();
      for (var i = 0; i < n; i++) {
        f.write('[$i:v]$vf[v$i];');
        if (hasA) {
          f.write('[$i:a]aresample=48000,aformat=channel_layouts=stereo[a$i];');
        }
      }
      var cur = cl[0][1];
      var last = 'v0';
      final offs = <double>[];
      for (var k = 1; k < n; k++) {
        final off = cur - T;
        offs.add(off);
        cur += cl[k][1] - T;
        final tr = st.trans[(k - 1) % st.trans.length];
        f.write('[$last][v$k]xfade=transition=$tr:duration=$T:offset=${off.toStringAsFixed(3)}[x$k];');
        last = 'x$k';
      }
      final total = cur;
      f.write('[$last]${st.grade}[g];');
      final tp = await renderText(W.toDouble());
      if (tp != null) {
        args.addAll(['-loop', '1', '-t', total.toStringAsFixed(2), '-i', tp]);
        final ti = idx++;
        final y = ['H*0.08', '(H-h)/2', 'H*0.78-h'][posI];
        final en = introOnly ? ":enable='lt(t,4)'" : '';
        f.write('[g][$ti:v]overlay=x=(W-w)/2:y=$y$en[vout];');
      } else {
        f.write('[g]null[vout];');
      }
      String? wav;
      if (sfx && n > 1) {
        wav = '${dir.path}/whoosh.wav';
        final rc = await FFmpegKit.executeWithArguments([
          '-y', '-f', 'lavfi', '-i', 'anoisesrc=d=0.6:c=pink:a=0.6:r=48000',
          '-af', 'highpass=f=300,lowpass=f=5000,afade=t=in:d=0.3,afade=t=out:st=0.3:d=0.3',
          '-ac', '2', wav
        ]).then((s) => s.getReturnCode());
        if (!ReturnCode.isSuccess(rc)) wav = null;
      }
      final mix = <String>[];
      if (hasA) {
        var al = 'a0';
        for (var k = 1; k < n; k++) {
          f.write('[$al][a$k]acrossfade=d=$T[ac$k];');
          al = 'ac$k';
        }
        f.write('[$al]volume=$origVol[ao];');
        mix.add('[ao]');
      }
      if (wav != null) {
        args.addAll(['-i', wav]);
        final wi = idx++;
        final K = offs.length;
        f.write('[$wi:a]aresample=48000,aformat=channel_layouts=stereo,volume=0.7,asplit=$K${List.generate(K, (i) => '[w$i]').join()};');
        for (var i = 0; i < K; i++) {
          final ms = max(0, (offs[i] * 1000).round() - 200);
          f.write('[w$i]adelay=$ms|$ms[f$i];');
          mix.add('[f$i]');
        }
      }
      if (music != null) {
        args.addAll(['-stream_loop', '-1', '-i', music!]);
        final mi = idx++;
        f.write('[$mi:a]aresample=48000,aformat=channel_layouts=stereo,volume=$musVol[mu];');
        mix.add('[mu]');
      }
      if (mix.isNotEmpty) {
        f.write('${mix.join()}amix=inputs=${mix.length}:normalize=0:duration=longest,alimiter=limit=0.95[aout]');
      }
      var fg = f.toString();
      if (fg.endsWith(';')) fg = fg.substring(0, fg.length - 1);
      final o = '${dir.path}/out_${DateTime.now().millisecondsSinceEpoch}.mp4';
      args.addAll(['-filter_complex', fg, '-map', '[vout]']);
      if (mix.isNotEmpty) {
        args.addAll(['-map', '[aout]', '-c:a', 'aac', '-b:a', '320k']);
      } else {
        args.add('-an');
      }
      args.addAll([
        '-t', total.toStringAsFixed(3), '-c:v', 'libx264', '-preset', 'veryfast',
        '-crf', '14', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', o
      ]);
      final done = Completer<ReturnCode?>();
      var logs = '';
      await FFmpegKit.executeWithArgumentsAsync(
          args,
          (s) async => done.complete(await s.getReturnCode()),
          (l) => logs = l.getMessage(),
          (s) {
            if (mounted) {
              setState(() {
                prog = min(1.0, s.getTime() / (total * 1000));
                msg = 'جاري التصدير... ${(prog! * 100).toStringAsFixed(0)}%';
              });
            }
          });
      final rc = await done.future;
      if (ReturnCode.isCancel(rc)) throw 'تم الإلغاء';
      if (!ReturnCode.isSuccess(rc)) {
        throw 'فشلت المعالجة\n${logs.length > 300 ? logs.substring(logs.length - 300) : logs}';
      }
      await Gal.putVideo(o);
      setState(() => out = o);
      toast('تم الحفظ في المعرض ✅');
    } catch (e) {
      toast('$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void suggest() {
    final t = topicC.text.trim();
    if (t.isEmpty) return toast('اكتب موضوع الفيديو');
    final words = t.split(RegExp(r'\s+')).where((w) => w.length > 2).take(5);
    final tags = <String>{
      for (final w in words) '#$w',
      '#fyp', '#foryou', '#viral', '#trending', '#explore', '#اكسبلور', '#ترند'
    };
    setState(() => suggestion =
        '🔥 $t\nمتفوتش الفيديو للآخر، وقولي رأيك في الكومنتات 👇\nلايك ومتابعة لو عجبك ❤️\n\n${tags.join(' ')}');
  }

  Widget sec(String t, List<Widget> ch) => Card(
      child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            ...ch
          ])));

  Widget chips(List<String> names, int sel, void Function(int) on,
          {List<TextStyle?>? st}) =>
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (var i = 0; i < names.length; i++)
          ChoiceChip(
              label: Text(names[i], style: st?[i]),
              selected: sel == i,
              onSelected: (_) => setState(() => on(i)))
      ]);

  Widget slider(String l, double v, double a, double b, void Function(double) on) =>
      Row(children: [
        SizedBox(width: 90, child: Text(l)),
        Expanded(child: Slider(value: v, min: a, max: b, onChanged: (x) => setState(() => on(x))))
      ]);

  String nm(String p) => p.split('/').last;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Video Pro')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        sec('1) الفيديو', [
          FilledButton.icon(
              onPressed: busy ? null : pickVideo,
              icon: const Icon(Icons.video_library),
              label: const Text('اختار فيديو من الجهاز')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: TextField(
                    controller: urlC,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                        hintText: 'رابط مباشر لفيديو (mp4)', isDense: true))),
            IconButton(onPressed: busy ? null : fromUrl, icon: const Icon(Icons.download))
          ]),
          if (src != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('✔ ${nm(src!)}')),
        ]),
        sec('2) المونتاج والانتقالات', [
          chips(styles.map((e) => e.name).toList(), styleI, (i) => styleI = i),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('مؤثرات صوتية للانتقالات'),
              value: sfx,
              onChanged: (v) => setState(() => sfx = v)),
        ]),
        sec('3) النص والخط', [
          TextField(controller: titleC, decoration: const InputDecoration(hintText: 'العنوان على الفيديو (اختياري)', isDense: true)),
          const SizedBox(height: 8),
          chips(fonts, fontI, (i) => fontI = i, st: [for (final x in fonts) GoogleFonts.getFont(x)]),
          const SizedBox(height: 8),
          Row(children: [
            for (var i = 0; i < colors.length; i++)
              GestureDetector(
                  onTap: () => setState(() => colI = i),
                  child: Container(
                      margin: const EdgeInsets.only(left: 10),
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                          color: colors[i],
                          shape: BoxShape.circle,
                          border: Border.all(color: colI == i ? Colors.deepPurpleAccent : Colors.grey, width: colI == i ? 4 : 1))))
          ]),
          slider('الحجم', size, 30, 120, (x) => size = x),
          SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('فوق')),
                ButtonSegment(value: 1, label: Text('نص')),
                ButtonSegment(value: 2, label: Text('تحت'))
              ],
              selected: {posI},
              onSelectionChanged: (s) => setState(() => posI = s.first)),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('يظهر أول 4 ثواني بس'),
              value: introOnly,
              onChanged: (v) => setState(() => introOnly = v)),
        ]),
        sec('4) الموسيقى', [
          Row(children: [
            Expanded(
                child: OutlinedButton.icon(
                    onPressed: busy ? null : pickMusic,
                    icon: const Icon(Icons.music_note),
                    label: Text(music == null ? 'اختار أغنية' : nm(music!), overflow: TextOverflow.ellipsis))),
            if (music != null) IconButton(onPressed: () => setState(() => music = null), icon: const Icon(Icons.close))
          ]),
          slider('صوت الفيديو', origVol, 0, 1, (x) => origVol = x),
          slider('صوت الأغنية', musVol, 0, 1, (x) => musVol = x),
        ]),
        sec('5) الجودة', [
          chips(const ['1080p', '2K', '4K'], resI, (i) => resI = i),
          const SizedBox(height: 6),
          chips(fpsList.map((e) => '$e fps').toList(), fpsI, (i) => fpsI = i),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('عمودي 9:16 (تيك توك)'),
              value: vertical,
              onChanged: (v) => setState(() => vertical = v)),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('سلاسة الحركة (دمج فريمات)'),
              value: smooth,
              onChanged: (v) => setState(() => smooth = v)),
          const Text('4K مع 120/144 fps بطيء جدًا على الموبايل.', style: TextStyle(fontSize: 12, color: Colors.grey)),
        ]),
        sec('6) وصف وهاشتاجات', [
          TextField(controller: topicC, decoration: const InputDecoration(hintText: 'موضوع الفيديو', isDense: true)),
          const SizedBox(height: 8),
          FilledButton.tonal(onPressed: suggest, child: const Text('اقترح وصف وهاشتاجات')),
          if (suggestion.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(suggestion),
            TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: suggestion));
                  toast('تم النسخ');
                },
                icon: const Icon(Icons.copy),
                label: const Text('نسخ'))
          ]
        ]),
        if (busy) ...[
          LinearProgressIndicator(value: prog),
          Padding(padding: const EdgeInsets.all(8), child: Text(msg)),
          OutlinedButton(onPressed: () => FFmpegKit.cancel(), child: const Text('إلغاء'))
        ] else
          FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: export,
              icon: const Icon(Icons.movie_creation),
              label: const Text('ابدأ التصدير')),
        if (out != null) Padding(padding: const EdgeInsets.all(8), child: Text('✅ اتحفظ في المعرض: ${nm(out!)}')),
      ]),
    );
  }
}
