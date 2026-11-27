import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:on_audio_query_forked/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';

// ───────────── الألوان ─────────────
class C {
  static const bg = Color(0xFF0D0E13);
  static const surface = Color(0xFF171821);
  static const surface2 = Color(0xFF222433);
  static const accent = Color(0xFF8B6CFF);
  static const accent2 = Color(0xFFFF7A9C);
  static const text = Color(0xFFF2F2F7);
  static const muted = Color(0xFF8E90A6);
  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accent2],
  );
}

// ───────────── خدمة التشغيل ─────────────
class Player {
  static final audio = AudioPlayer();
  static List<SongModel> songs = [];
  static final current = ValueNotifier<SongModel?>(null);

  static Future<void> load(List<SongModel> list) async {
    songs = list;
    final sources = list
        .map((s) => AudioSource.uri(
              Uri.parse(s.uri!),
              tag: MediaItem(
                id: '${s.id}',
                title: s.title,
                artist: s.artist ?? 'فنان غير معروف',
              ),
            ))
        .toList();
    await audio.setAudioSource(
      ConcatenatingAudioSource(children: sources),
      preload: false,
    );
    audio.currentIndexStream.listen((i) {
      if (i != null && i < songs.length) current.value = songs[i];
    });
  }

  static Future<void> playSong(SongModel s) async {
    final i = songs.indexWhere((e) => e.id == s.id);
    if (i < 0) return;
    current.value = s;
    await audio.seek(Duration.zero, index: i);
    audio.play();
  }
}

String fmt(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
}

// ───────────── التطبيق ─────────────
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.example.offline_music.audio',
    androidNotificationChannelName: 'تشغيل الموسيقى',
    androidNotificationOngoing: true,
  );
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: C.bg,
  ));
  runApp(const MusicApp());
}

class MusicApp extends StatelessWidget {
  const MusicApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'موسيقاي',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: C.bg,
        colorScheme: const ColorScheme.dark(primary: C.accent, surface: C.surface),
        useMaterial3: true,
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const LibraryPage(),
    );
  }
}

// ───────────── المكتبة ─────────────
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

enum LoadState { loading, denied, empty, ready }

class _LibraryPageState extends State<LibraryPage> {
  final _query = OnAudioQuery();
  List<SongModel> _all = [];
  String _filter = '';
  LoadState _state = LoadState.loading;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() => _state = LoadState.loading);
    var p = await Permission.audio.request();
    if (!p.isGranted) p = await Permission.storage.request();
    if (!p.isGranted) {
      setState(() => _state = LoadState.denied);
      return;
    }
    final found = await _query.querySongs(
      sortType: SongSortType.TITLE,
      orderType: OrderType.ASC_OR_SMALLER,
      uriType: UriType.EXTERNAL,
      ignoreCase: true,
    );
    _all = found
        .where((s) => (s.isMusic ?? true) && (s.duration ?? 0) > 30000)
        .toList();
    if (_all.isEmpty) {
      setState(() => _state = LoadState.empty);
      return;
    }
    await Player.load(_all);
    setState(() => _state = LoadState.ready);
  }

  @override
  Widget build(BuildContext context) {
    final list = _all
        .where((s) =>
            s.title.toLowerCase().contains(_filter.toLowerCase()) ||
            (s.artist ?? '').toLowerCase().contains(_filter.toLowerCase()))
        .toList();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('مكتبتي',
                        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                  ),
                  if (_state == LoadState.ready)
                    Text('${_all.length} أغنية',
                        style: const TextStyle(color: C.muted)),
                ],
              ),
            ),
            if (_state == LoadState.ready)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _filter = v),
                  decoration: InputDecoration(
                    hintText: 'ابحث عن أغنية أو فنان',
                    hintStyle: const TextStyle(color: C.muted),
                    prefixIcon: const Icon(Icons.search_rounded, color: C.muted),
                    filled: true,
                    fillColor: C.surface,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            Expanded(child: _body(list)),
          ],
        ),
      ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }

  Widget _body(List<SongModel> list) {
    switch (_state) {
      case LoadState.loading:
        return const Center(child: CircularProgressIndicator(color: C.accent));
      case LoadState.denied:
        return _Message(
          icon: Icons.lock_outline_rounded,
          text: 'نحتاج إذن الوصول إلى الموسيقى على جهازك لعرض أغانيك.',
          action: 'السماح بالوصول',
          onTap: () async {
            if (await Permission.audio.isPermanentlyDenied) {
              openAppSettings();
            } else {
              _init();
            }
          },
        );
      case LoadState.empty:
        return _Message(
          icon: Icons.music_off_rounded,
          text: 'لم نجد أي أغاني على الجهاز. انسخ ملفات صوتية إلى الهاتف ثم أعد التحميل.',
          action: 'إعادة التحميل',
          onTap: _init,
        );
      case LoadState.ready:
        return ValueListenableBuilder<SongModel?>(
          valueListenable: Player.current,
          builder: (_, cur, __) => ListView.builder(
            padding: const EdgeInsets.only(bottom: 12),
            itemCount: list.length,
            itemBuilder: (_, i) => SongTile(
              song: list[i],
              playing: cur?.id == list[i].id,
              onTap: () => Player.playSong(list[i]),
            ),
          ),
        );
    }
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text, action;
  final VoidCallback onTap;
  const _Message(
      {required this.icon, required this.text, required this.action, required this.onTap});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: C.muted),
              const SizedBox(height: 16),
              Text(text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: C.muted, height: 1.6)),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: C.accent),
                onPressed: onTap,
                child: Text(action),
              ),
            ],
          ),
        ),
      );
}

class SongTile extends StatelessWidget {
  final SongModel song;
  final bool playing;
  final VoidCallback onTap;
  const SongTile({super.key, required this.song, required this.playing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            Art(id: song.id, size: 54, radius: 14),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: playing ? C.accent : C.text)),
                  const SizedBox(height: 3),
                  Text(song.artist ?? 'فنان غير معروف',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: C.muted, fontSize: 13)),
                ],
              ),
            ),
            if (playing)
              const Icon(Icons.graphic_eq_rounded, color: C.accent)
            else
              Text(fmt(Duration(milliseconds: song.duration ?? 0)),
                  style: const TextStyle(color: C.muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class Art extends StatelessWidget {
  final int id;
  final double size, radius;
  const Art({super.key, required this.id, required this.size, required this.radius});
  @override
  Widget build(BuildContext context) {
    final ph = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: C.surface2,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(Icons.music_note_rounded, color: C.muted, size: size * .45),
    );
    return QueryArtworkWidget(
      id: id,
      type: ArtworkType.AUDIO,
      artworkWidth: size,
      artworkHeight: size,
      artworkFit: BoxFit.cover,
      artworkBorder: BorderRadius.circular(radius),
      artworkQuality: FilterQuality.high,
      size: size > 200 ? 1000 : 300,
      keepOldArtwork: true,
      nullArtworkWidget: ph,
    );
  }
}

// ───────────── المشغّل المصغّر ─────────────
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SongModel?>(
      valueListenable: Player.current,
      builder: (context, s, _) {
        if (s == null) return const SizedBox.shrink();
        return GestureDetector(
          onTap: () => Navigator.of(context).push(PageRouteBuilder(
            transitionDuration: const Duration(milliseconds: 320),
            pageBuilder: (_, __, ___) => const NowPlaying(),
            transitionsBuilder: (_, a, __, child) => SlideTransition(
              position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                  .chain(CurveTween(curve: Curves.easeOutCubic))
                  .animate(a),
              child: child,
            ),
          )),
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            padding: const EdgeInsets.fromLTRB(10, 10, 14, 6),
            decoration: BoxDecoration(
              color: C.surface2,
              borderRadius: BorderRadius.circular(20),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Art(id: s.id, size: 46, radius: 12),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(s.artist ?? 'فنان غير معروف',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: C.muted, fontSize: 12)),
                          ],
                        ),
                      ),
                      const PlayPauseButton(size: 28),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const _MiniProgress(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MiniProgress extends StatelessWidget {
  const _MiniProgress();
  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
        stream: Player.audio.positionStream,
        builder: (_, p) {
          final total = Player.audio.duration?.inMilliseconds ?? 0;
          final v = total == 0 ? 0.0 : (p.data?.inMilliseconds ?? 0) / total;
          return ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: v.clamp(0.0, 1.0),
              minHeight: 3,
              backgroundColor: Colors.white12,
              valueColor: const AlwaysStoppedAnimation(C.accent),
            ),
          );
        },
      );
}

class PlayPauseButton extends StatelessWidget {
  final double size;
  const PlayPauseButton({super.key, required this.size});
  @override
  Widget build(BuildContext context) => StreamBuilder<PlayerState>(
        stream: Player.audio.playerStateStream,
        builder: (_, snap) {
          final playing = snap.data?.playing ?? false;
          return IconButton(
            iconSize: size,
            onPressed: playing ? Player.audio.pause : Player.audio.play,
            icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
          );
        },
      );
}

// ───────────── شاشة التشغيل الكاملة ─────────────
class NowPlaying extends StatelessWidget {
  const NowPlaying({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SongModel?>(
      valueListenable: Player.current,
      builder: (context, s, _) {
        if (s == null) return const Scaffold();
        final side = MediaQuery.of(context).size.width - 64;
        return Scaffold(
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [C.accent.withOpacity(.30), C.bg],
                stops: const [0, .65],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 36),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(32),
                        boxShadow: [
                          BoxShadow(
                              color: C.accent.withOpacity(.40),
                              blurRadius: 70,
                              spreadRadius: -8),
                        ],
                      ),
                      child: Art(id: s.id, size: side - 28, radius: 32),
                    ),
                    const Spacer(),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 24, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(s.artist ?? 'فنان غير معروف',
                              style: const TextStyle(color: C.muted, fontSize: 15)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const SeekBar(),
                    const SizedBox(height: 8),
                    const Controls(),
                    const SizedBox(height: 28),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class SeekBar extends StatelessWidget {
  const SeekBar({super.key});
  @override
  Widget build(BuildContext context) {
    // أزرار وشريط التقدّم تبقى من اليسار لليمين كما في كل مشغلات الموسيقى
    return Directionality(
      textDirection: TextDirection.ltr,
      child: StreamBuilder<Duration?>(
        stream: Player.audio.durationStream,
        builder: (_, d) {
          final total = d.data ?? Duration.zero;
          final maxMs = total.inMilliseconds > 0 ? total.inMilliseconds : 1;
          return StreamBuilder<Duration>(
            stream: Player.audio.positionStream,
            builder: (_, p) {
              final pos = p.data ?? Duration.zero;
              return Column(
                children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      activeTrackColor: Colors.white,
                      inactiveTrackColor: Colors.white24,
                      thumbColor: Colors.white,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: SliderComponentShape.noOverlay,
                    ),
                    child: Slider(
                      min: 0,
                      max: maxMs.toDouble(),
                      value: pos.inMilliseconds.clamp(0, maxMs).toDouble(),
                      onChanged: (v) =>
                          Player.audio.seek(Duration(milliseconds: v.toInt())),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(fmt(pos),
                            style: const TextStyle(color: C.muted, fontSize: 12)),
                        Text(fmt(total),
                            style: const TextStyle(color: C.muted, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class Controls extends StatelessWidget {
  const Controls({super.key});
  @override
  Widget build(BuildContext context) {
    final a = Player.audio;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          StreamBuilder<bool>(
            stream: a.shuffleModeEnabledStream,
            builder: (_, s) {
              final on = s.data ?? false;
              return IconButton(
                icon: Icon(Icons.shuffle_rounded, color: on ? C.accent : C.muted),
                onPressed: () => a.setShuffleModeEnabled(!on),
              );
            },
          ),
          IconButton(
            iconSize: 40,
            icon: const Icon(Icons.skip_previous_rounded),
            onPressed: a.seekToPrevious,
          ),
          StreamBuilder<PlayerState>(
            stream: a.playerStateStream,
            builder: (_, snap) {
              final playing = snap.data?.playing ?? false;
              return GestureDetector(
                onTap: playing ? a.pause : a.play,
                child: Container(
                  width: 74,
                  height: 74,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: C.gradient,
                  ),
                  child: Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 44,
                    color: Colors.white,
                  ),
                ),
              );
            },
          ),
          IconButton(
            iconSize: 40,
            icon: const Icon(Icons.skip_next_rounded),
            onPressed: a.seekToNext,
          ),
          StreamBuilder<LoopMode>(
            stream: a.loopModeStream,
            builder: (_, s) {
              final m = s.data ?? LoopMode.off;
              const next = {
                LoopMode.off: LoopMode.all,
                LoopMode.all: LoopMode.one,
                LoopMode.one: LoopMode.off,
              };
              return IconButton(
                icon: Icon(
                  m == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                  color: m == LoopMode.off ? C.muted : C.accent,
                ),
                onPressed: () => a.setLoopMode(next[m]!),
              );
            },
          ),
        ],
      ),
    );
  }
}
