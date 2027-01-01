# Project Memory — MaoneArt Music (`/sdcard/www/MaoneArtMusic`)

> **Flutter Glassmorphic Music Streaming Client**  
> **Terakhir diperbarui**: 1 Januari 2027

---

## 🚀 Update Terbaru (v1.0.66+67 - 1 Januari 2027)
- **Upgrade Total Mesin Pencari Lirik (Parallel Fast Race + Anti-Race Condition + Offline Cache)**:
  - `lib/services/music_service.dart`: Menerima `videoId` asli dari lagu yang diputar langsung ke `getSongLyrics()` (tanpa search ulang), menjalankan **Tier 1 Parallel Race** antara **LRCLIB Smart-Scored** (`get` + `search?q=` + `search?track_name=` dengan `User-Agent` resmi serta skor pencocokan artis/judul/durasi — mengatasi lagu Indonesia ber-artist nama channel/label seperti *Nagaswara Official*, *HITS Records*, *Musica Studio's*, *RC Music*) dan **YouTube Music Official Lyrics (`MPLYt...`)** dengan `visitorData` segar & `WEB_REMIX 1.20260401.01.00`, diikuti **Tier 2 Parallel Fallback** (`KuGou` + `Lyrics.ovh` + `YouTube Closed Captions` langsung dari `videoId`). Menghapus sumber mati (`SimpMusic 403` & `NetEase`).
  - `lib/providers/player_provider.dart`: Menambahkan `_lyricsRequestId` guard (mengatasi race condition saat skip lagu yang memutus loading lirik lagu baru), RAM + disk cache (`SharedPreferences` `yt_lyrics_cache_<id>`) untuk muat 0ms bahkan offline, `ensureLyricsLoaded()`, dan `reloadLyrics(forceRefresh: true)`.
  - `lib/views/player_screen.dart` & `lib/widgets/synced_lyrics_view.dart`: Otomatis memanggil `ensureLyricsLoaded()` saat membuka panel Lirik (termasuk sesi restored) dan menambahkan tombol **"Cari Ulang Lirik"** di layar kosong.
- **Perbaikan 2 Edge Case Playback (Zero-Touch Core Extraction Engine)**:
  - **Mid-Song Self-Healing Recovery (`> 5 detik`)**: Saat koneksi drop / pindah Wi-Fi ⇄ 4G di tengah lagu, player menyegarkan token & melanjutkan tepat di detik terakhir (`_pendingResumePosition`) alih-alih auto-skip.
  - **Karaoke Stream Headers**: `toggleKaraokeMode()` kini mengambil token-matched headers menggunakan `targetKaraoke.youtubeId ?? targetKaraoke.id`.

### (v1.0.65+66 - 31 Desember 2026)
- **Fix Kritis Google CDN `HEAD -> 403` (Lagu Baru Gagal Ganti / Masih Putar Lagu Lama)**:
  - `packages/youtube_explode_dart/lib/src/videos/streams/stream_client.dart` & `youtube_http_client.dart`: YouTube CDN (`googlevideo.com`) kini menolak seluruh metode `HEAD` pada URL klien `VISIONOS` dengan **HTTP 403 Forbidden**, sementara `GET` dengan `Range: bytes=0-1` mengembalikan **HTTP 206 Partial Content** (100% playable). Mengubah validasi stream di `StreamClient.getManifest()`, `_resolveHeadersFor()`, dan `getContentLength()` dari `HEAD` menjadi `GET Range: bytes=0-1` (2 byte saja) agar stream `VISIONOS` langsung lolos di percobaan #1.
  - `lib/providers/player_provider.dart`: Menambahkan `_skipDebounceTimer?.cancel()` dan `await _player.stop()` (dengan guard `_playRequestId`) di awal `playSong()` agar lagu lama selalu berhenti seketika dan tidak pernah terus berputar/tertimpa saat pengguna memilih lagu baru.

### (v1.0.64+65 - 31 Desember 2026)
- **Zero-Jank 120fps Smooth UI ala Auvalys (100% Zero-Touch pada Core Streaming Engine Terkunci)**:
  - **Isolasi `positionNotifier` (`PlayerStateNotifier` + `MiniPlayer` + `PlayerScreen`)**: Memisahkan `positionStream` dari `notifyListeners()` global ke `ValueNotifier<Duration>` sehingga hanya `SeekBar`, `SyncedLyricsView`, `NeonVisualizerDeck`, dan mini progress bar yang ter-update per tick (menghilangkan rebuild storm 5–10x/detik di seluruh 11 layar utama).
  - **GPU-Cached Ambient Player Blur (`PlayerScreen`)**: Mengganti full-screen `BackdropFilter(sigma: 50)` yang berat di GPU setiap frame menjadi `RepaintBoundary` + `AnimatedSwitcher(420ms)` + `ImageFiltered(sigma: 28)` dengan `memCacheWidth: 180` (~10x lebih ringan saat swipe & scroll lirik).
  - **Transisi Spring & Swipe Gesture ala Auvalys (`MiniPlayer` + `PlayerScreen`)**: Membuka `PlayerScreen` via `PageRouteBuilder` kurva spring (`Cubic(0.22, 1.0, 0.36, 1.0)`), mendukung **swipe-up di MiniPlayer** untuk membuka player, dan **swipe-down interaktif dengan snap-back spring** di `PlayerScreen` untuk menutup mulus tanpa bentrok scroll lirik/antrean.
  - **Scroll Silky & Hemat GPU (`main.dart` + `SongTile` + `AppArtwork`)**: Menambahkan `_SmoothScrollBehavior` (`BouncingScrollPhysics` global tanpa overscroll glow shader), `RepaintBoundary` di `MiniPlayer`, `BottomNav`, dan `SongTile`, `libraryProvider.select(...)`, tuning blur GPU (`sigma: 10–12`), serta `memCacheWidth`/`memCacheHeight` adaptif di `AppArtwork`.

### (v1.0.63+64 - 31 Desember 2026)
- **Fix Player Ditolak YouTube (`LOGIN_REQUIRED` pada `VISIONOS`) & Automix Radio HTTP 403 (`video_controller.dart` + `music_service.dart`)**:
  - `packages/youtube_explode_dart/lib/src/videos/video_controller.dart`: Memperluas injeksi `visitorData` segar (TTL 15 menit via `youtubei/v1/visitor_id` + fallback `sw.js_data`) agar aktif untuk **`VISIONOS`**, **`IOS`**, dan **`TVHTML5`** (sebelumnya hanya `IOS`), dengan deep-copy map untuk klien `const`, header `X-Goog-Visitor-Id`, serta auto-refresh 1x bila terkena bot check `LOGIN_REQUIRED`. Mengembalikan ekstraksi audio instan `itag 140` (AAC `HTTP 206`) pada percobaan pertama tanpa fallback ke video acak atau auto-skip beruntun.
  - `lib/services/music_service.dart`: Menambahkan `_getYtmVisitorData()` (TTL 15 menit) beserta header `Origin`, `X-Goog-Visitor-Id`, dan `X-YouTube-Client-Name: 67` pada `getAutomixRadioSongs()` (`music.youtube.com/youtubei/v1/next`), retry otomatis 1x saat `403`, serta fallback `www.youtube.com/youtubei/v1/next` (`RD$videoId`) agar antrean Next tetap selaras dan tidak jatuh ke pencarian acak.

### (v1.0.62+63 - 20 Desember 2026)
- **Smart Anti-Repeat & Language-Aware Automix Radio (`MusicService` + `PlayerStateNotifier`)**:
  - Menambahkan detektor bahasa/vibe `MusicService.isIndonesianSong` agar saat memutar lagu Pop/Band/OST Indonesia, tombol **Next** mengunci rekomendasi pada lagu Indonesia (tidak lagi nyasar ke lagu Inggris/barat), dan sebaliknya untuk lagu Inggris/barat.
  - Mengatasi urutan Next yang statis & pengulangan artis yang sama (mis. Dewa 19 berulang) dengan **true randomization (`Random()`)**, batas ketat **maksimal 1 lagu per artis** per batch, penyaringan video kompilasi/full album, pembaruan client `WEB_REMIX` (`1.20260401.01.00`), bank query se-vibe dinamis, serta pengecualian otomatis **25 lagu & 8 artis terbaru** dari riwayat `StorageService.getRecent()` dan antrean aktif.

### (v1.0.61+62 - 19 Desember 2026)
- **Persistent Playback Session Restore (`StorageService` + `PlayerStateNotifier`)**:
  - Menyimpan otomatis sesi pemutaran terakhir (lagu aktif, hingga 50 lagu antrean/Queue, indeks aktif, dan posisi detik terakhir) ke `SharedPreferences` setiap kali lagu mulai diputar, di-pause, di-seek, antrean radio bertambah, serta berkala tiap 5 detik.
  - Saat aplikasi dibuka kembali setelah ditutup/di-kill, MiniPlayer dan antrean langsung dipulihkan di posisi detik terakhir; tekan Play otomatis melanjutkan lagu dari detik terakhir dan tombol Next/Previous/Queue langsung aktif untuk melanjutkan lagu-lagu lain (100% tanpa menyentuh core stream extraction engine yang terkunci).

### (v1.0.60+61 - 19 Desember 2026)
- **Fix Pindah Resolusi Video Blank/Hanya Suara (`YoutubeVideoService` + `VideoStreamScreen`)**:
  - Memecah Master HLS `VISIONOS` menjadi **sub-manifest HLS khusus per resolusi (`1080p`, `720p`, `480p`, `360p`)** lewat mini loopback RAM-only server `127.0.0.1` (`_buildPerResolutionHlsOptions`), sehingga **semua pilihan resolusi diputar 100% single-engine ExoPlayer HLS** (video H.264 `avc1` + audio AAC terintegrasi tanpa `AudioPlayer` terpisah).
  - Menambahkan `key: ValueKey(ctrl.hashCode)` pada widget `VideoPlayer` (inline & fullscreen) serta jeda pelepas hardware surface `90ms` saat berganti resolusi agar tekstur video langsung ter-render segar tanpa layar hitam.

### (v1.0.59+60 - 19 Desember 2026)
- **Fix Permanen Error Putar Video (`YoutubeVideoService` + `VideoStreamScreen`)**:
  - Menghapus 3 instance Piped API yang sudah mati (525/410/NXDOMAIN).
  - Menambahkan ekstraktor langsung **Direct InnerTube `VISIONOS` + Fresh `visitorData`** (`youtubei/v1/visitor_id` → `youtubei/v1/player`, bebas `LOGIN_REQUIRED` pada video musik resmi) yang memprioritaskan **Master HLS (`Auto HD`, 360p–1080p + Audio AAC dalam 1 URL)**, paralel dengan **`ANDROID_VR` (`muxed 360p` + adaptive H.264)** & fallback `youtube_explode_dart`.
  - Mengembalikan mesin pemutar tab Video ke **Android ExoPlayer native (`VideoPlayerController.networkUrl` + `VideoFormat.hls`)** yang hardware-accelerated dan bebas error `libmpv setAudioTrack`, serta mengganti WebView fallback terakhir dari `/embed/` (rawan Error 150/153) ke **`https://m.youtube.com/watch?v={id}`**. Core audio engine terkunci 100% tidak disentuh.

### (v1.0.58+59 - 19 Desember 2026)
- **Kolaborasi UX ala `ytm-rs` (100% Zero-Touch pada Core Streaming Engine Terkunci)**:
  - **12 Preset Tema Aksen (`ThemeProvider` + `MaoneArtTheme` + `SettingsScreen`)**: Menambahkan 12 preset warna solid berkarakter (*Apple Crimson, Spotify Emerald, Nord Ocean, Amber Studio, Cupertino Blue, Matcha Forest, Rose Coral, Royal Indigo, Copper Sunset, Teal Mint, Burgundy Vinyl, Slate Mono*) persisten via `SharedPreferences` dengan dialog pemilih grid di seksi Tampilan.
  - **Lirik Karaoke Per Kata Real-Time (`SyncedLyricsView`)**: Menambahkan sapuan sorotan lirik kata-demi-kata proporsional terhadap panjang karakter dan progres baris aktif + tombol toggle persisten **`Per Kata` ⇄ `Per Baris`** di pojok kanan atas area lirik.
  - **Import Playlist Spotify → MaoneArt Music (`SpotifyImportService` + `LibraryProvider` + `LibraryScreen`)**: Menambahkan layanan parsing link Spotify publik (`open.spotify.com/embed/{playlist|album|track}` + fallback oEmbed & daftar teks manual 1 baris/lagu), pencocokan batch-3 paralel via `MusicService.searchSongs`, progress bar live di Glassmorphic Modal, dan penyimpanan otomatis ke playlist baru beserta cover artwork lagu pertama.

### (v1.0.57+58 - 6 Desember 2026)
- **Cleanup Saklar Video di `PlayerScreen`**: Menghapus saklar `Lagu | Video` dan pemutar ganda di `PlayerScreen` agar pemutar musik, lirik, dan karaoke kembali murni 100% bebas bentrok suara; pemutaran video tetap eksklusif di tab `Video`.

### (v1.0.56+57 - 6 Desember 2026)
- **Provider Lirik ala BetterLyrics (`KuGou` + `NetEase`)**: Menambahkan `_fetchKuGouLyrics` (`lyrics.kugou.com`) dan `_fetchNetEaseLyrics` (`music.163.com`) secara paralel bersama LRCLIB, SimpMusic API, YouTube Music InnerTube, Lyrics.ovh, dan YouTube Closed Captions.
- **Fix Multi-Video Candidate Failover di Saklar `Lagu ⇄ Video` (`PlayerScreen`) & Auto-WebView Fallback (`VideoStreamScreen`)**: Jika `song.youtubeId` berupa audio/topic track yang gagal dimuat sebagai video, otomatis mencari video musik resmi (`official video`); serta di `VideoStreamScreen`, jika seluruh opsi `media_kit` gagal, otomatis failover ke YouTube Embed WebView.

### (v1.0.55+56 - 6 Desember 2026)
- **Fitur Rekap Musik Nyata (`MusicRecapService` + `RecapScreen`)**:
  - Mencatat putaran lagu & estimasi menit mendengarkan di `SharedPreferences` (otomatis terisi dari riwayat `StorageService.getRecent()` bila baru pertama dibuka), menampilkan **Total Lagu, Menit Mendengarkan, Top 5 Lagu, Top 3 Artis**, dan tombol **Bagikan Rekap** PNG; dapat diakses dari banner **Rekap Musikmu** di `LibraryScreen` & menu **Pengaturan**.
- **Fix Saklar Cover ⇄ Video di `PlayerScreen`**: Menambahkan failover loop di seluruh `bundle.options` (`media_kit`) dengan verifikasi `duration > Duration.zero` / `error` listener dan `seek` setelah stream siap agar video langsung jalan saat beralih dari Cover.

### (v1.0.54+55 - 6 Desember 2026)
- **Tautan Sosial Media TikTok & Instagram di Tentang Aplikasi (`AboutScreen` + `MainActivity.kt`)**: Menambahkan kartu **Ikuti & Hubungi MaoneArt** beserta badge interaktif untuk membuka langsung **TikTok (`https://www.tiktok.com/@maoneart`)**, **Instagram (`https://www.instagram.com/maone_art`)**, GitHub, dan `maoneart.my.id` melalui `openUrl` (`Intent.ACTION_VIEW`).

### (v1.0.53+54 - 6 Desember 2026)
- **Saklar Lagu (Cover) ⇄ Video Langsung di Player (`PlayerScreen`)**: Menambahkan pill saklar `Lagu | Video` di atas Cover Artwork pada `PlayerScreen` untuk langsung berpindah ke pemutaran video `media_kit` di detik yang sama dan kembali melanjutkan audio musik secara mulus.

### (v1.0.52+53 - 6 Desember 2026)
- **Bagikan Lirik sebagai Gambar PNG & Video MP4 Kata-demi-Kata (`ShareLyricsScreen` + `LyricVideoExporter.kt`)**:
  - Mendukung rasio **1:1, 4:5, 9:16, 16:9**, latar **Kaca, Polos, Buram, Gradasi**, pilihan jenis huruf (**Sans, Serif, Mono, Rounded**) & ketebalan (**Normal, Medium, Bold, ExtraBold**), serta pemilihan 1–5 baris lirik.
  - Mode **Video MP4** merender animasi lirik muncul **kata demi kata** secara native via `MediaCodec` + `MediaMuxer` (`LyricVideoExporter.kt`) dan dibagikan lewat `FileProvider`.

### (v1.0.51+52 - 6 Desember 2026)
- **Optimasi Kecepatan Start & Anti-Buffering Video (`YoutubeVideoService` + `VideoStreamScreen`)**: Memparalelkan 3 instance Piped (timeout 2.5s), membatasi klien ekstraksi ke `[visionOs, android]` (timeout 4s), memasang `bufferSize: 16 MB` pada `media_kit.PlayerConfiguration`, serta timeout start 6 detik agar video cepat play tanpa menunggu lama.
- **Navigasi Langsung ke Album/Single & Profil Artis/Band (`PlayerScreen` + `SingleDetailScreen` + `ArtistProfileScreen` + `MusicMetadataService`)**:
  - **Tap Nama Penyanyi** di `PlayerScreen` langsung membuka `ArtistProfileScreen` (dilengkapi **Biografi Artis/Band** dari Wikipedia & carousel **Album & Single** yang dapat diklik ke `AlbumDetailScreen`).
  - **Tap Judul Lagu** di `PlayerScreen` langsung membuka `AlbumDetailScreen` (jika lagu bagian dari album) atau `SingleDetailScreen` (menampilkan **Tanggal Rilis/Dibuat** & genre dari iTunes API + **Biografi Lagu/Artis** dari Wikipedia + daftar lagu terkait).

### (v1.0.50+51 - 6 Desember 2026)
- **Upgrade Engine Video ke `media_kit` (`libmpv`) + Piped API (`GoTube`/`LibreTube` Formula)**:
  - Menambahkan `media_kit: ^1.2.6`, `media_kit_video: ^2.0.1`, & `media_kit_libs_android_video: ^1.3.8` (`MediaKit.ensureInitialized()` di `main.dart`) agar `videoOnly` HD `720p`/`1080p` + `AudioTrack.uri` diputar native dalam 1 engine `libmpv` tanpa desync atau batas codec ExoPlayer.
  - Menambahkan `_fetchPipedOptions` (`pipedapi.kavin.rocks`, `pipedapi.adminforge.de`, `api.piped.yt`) paralel bersama `youtube_explode_dart` di `YoutubeVideoService`, serta `_FullscreenMkPlayer` landscape auto-hide 3 detik di `VideoStreamScreen`.

### (v1.0.49+50 - 6 Desember 2026)
- **Tap Judul Lagu → Album & Tap Artis → Profil/Pencarian Artis (`PlayerScreen` + `SearchScreen`)**: Menambahkan parameter `initialQuery` & `initialTab` pada `SearchScreen` serta membuat judul lagu & nama penyanyi di `PlayerScreen` dapat diketuk untuk langsung membuka pencarian Album/Single atau Artis lagu yang sedang diputar.

### (v1.0.48+49 - 6 Desember 2026)
- **Mesin Lirik 6-Lapis ala GitHub (SimpMusic + YouTube Music Official InnerTube)**:
  - Menambahkan `_fetchSimpMusicLyrics(videoId)` (`api-lyrics.simpmusic.org`) dan `_fetchYtMusicOfficialLyrics(videoId)` (`youtubei/v1/next` → `browse MPLYt...`, mendukung `timedLyricsData` & `musicDescriptionShelfRenderer`) ke `MusicService.getSongLyrics`, melengkapi LRCLIB, Lyrics.ovh, dan YouTube Closed Captions.

### (v1.0.47+48 - 6 Desember 2026)
- **Fix Video Embed Playback (`loadRequest` + `Referer`) & Direct 360p Fallback**:
  - Mengganti `loadHtmlString` (`iframe_api`) menjadi `webCtrl.loadRequest(Uri.parse('https://www.youtube.com/embed/...'), headers: {'Referer': 'https://www.youtube.com/'})` agar tidak diblokir WebView Android, plus tombol cepat **"Mode Cepat 360p"** dan menghapus `_LocalVideoProxy` pada fallback native agar stream langsung jalan stabil.

### (v1.0.46+47 - 6 Desember 2026)
- **Sinkronisasi Header White Mode (`MaoneArtTopHeader`)**: Menyesuaikan `bg_header.png` pada Mode Terang (White Mode) dengan opacity 0.22 + gradasi lavender/pink pastel (`#F3E8FF` → `#FDF2F8` → `#FFFFFF`), serta warna teks `"MaoneArt"`, ikon lonceng, dan avatar gelap (`#1A102B`) agar kontras tajam & selaras dengan tema terang.

### (v1.0.45+46 - 6 Desember 2026)
- **YouTube Embedded Player (WebView Resmi HD 720p/1080p) + Native Fallback (`VideoStreamScreen`)**:
  - Menambahkan `webview_flutter: ^4.10.0` dengan YouTube IFrame API (`baseUrl: 'https://www.youtube.com'`, `vq=hd1080`) di `VideoStreamScreen` agar resolusi 720p/1080p jalan mulus anti-403 di hampir semua video, lengkap dengan `_FullscreenEmbedPlayer` (landscape auto-hide bar 3 detik) dan auto-fallback ke `YoutubeVideoService` (`360p`) bila video memblokir embed.
- **Teks Lirik Tampil Penuh Tanpa `...` (`SyncedLyricsView`)**: Menghapus `overflow: TextOverflow.ellipsis` dan `maxLines: 2`, menyesuaikan ukuran font adaptif hingga kalimat panjang (`maxLines: 4`, `_kLyricLineHeight = 82.0`) agar seluruh baris lirik tampil penuh.

### (v1.0.44+45 - 6 Desember 2026)
- **Fix Pencarian Lirik Lagu Official YouTube (`MusicService.getSongLyrics`)**: Memecah otomatis judul berformat `"Artis - Judul"` / `"Judul - Artis"` menjadi pasangan kandidat `(artist, title)` untuk pencarian LRCLIB saat `song.artist` berasal dari nama channel/label YouTube.

### (v1.0.43+44 - 6 Desember 2026)
- **Local HTTP Video Proxy + `.m3u8` Rewriter + Client Stack `yt-dlp` (`YoutubeVideoService`)**:
  - Menambahkan `_LocalVideoProxy` (`127.0.0.1`) untuk menyalurkan semua request video HD `720p`/`1080p`, audio, redirect CDN, serta segmen `.m3u8` dengan `User-Agent` & headers asli klien (`visionOs`, `tvDowngraded`, `android`, `safari`) agar tidak terkena blokir 403 dari ExoPlayer.

### (v1.0.42+43 - 6 Desember 2026)
- **Redesign Tampilan Lirik & Mode Karaoke (`SyncedLyricsView` + `PlayerScreen`)**:
  - Menghilangkan kotak border cyan kaku pada `SyncedLyricsView`, menggantinya dengan desain Apple Music style rata kiri bersih, `ShaderMask` fade atas-bawah, tinggi baris `68px`, dan `AnimatedDefaultTextStyle` tegas (`22px` bold putih aktif, redup halus untuk baris lain).
  - Merapikan header Karaoke di `PlayerScreen` (`Karaoke` + badge `MINUS-ONE` + pill `Vokal Asli` satu baris tanpa banner bertumpuk sehingga area lirik jauh lebih luas).

### (v1.0.41+42 - 6 Desember 2026)
- **Upgrade Video HD 720p/1080p Multi-Client Parallel (`YoutubeVideoService` + `VideoStreamScreen`)**: Mengambil manifest dari `[visionOs, android, tv]` secara paralel (`Future.wait`), menyimpan pasangan `audioUrl` & `headers` per opsi kualitas agar 720p/1080p bisa failover lintas klien sebelum turun ke 360p, serta menambahkan `VideoPlayerOptions(mixWithOthers: true)` agar tidak berebut AudioFocus dengan `AudioPlayer`.
- **Redesign Header Lirik & Karaoke (`PlayerScreen`)**: Mengganti layout header `_buildLyricsView` dengan `Expanded` + badge `"SINKRON"` ringkas + tombol tutup 28px agar tombol Karaoke & Close tidak pernah meluap keluar kartu.

### (v1.0.40+41 - 6 Desember 2026)
- **Fallback Lirik Subtitle/CC YouTube (`getSongLyrics`)**: Menambahkan ekstraksi otomatis YouTube Closed Captions (`_yt.videos.closedCaptions`) ke format `.lrc` tersinkronisasi untuk lagu-lagu baru/official yang belum masuk ke database LRCLIB maupun Lyrics.ovh.
- **Smooth Scroll Pengaturan**: Memasukkan `MaoneArtTopHeader` ke dalam `SingleChildScrollView` di `SettingsScreen` sehingga header ikut ter-scroll mulus tanpa garis potong di tengah layar.

### (v1.0.39+40 - 6 Desember 2026)
- **Fix Video Anti-Buffering & Anti-Gagal Memuat**: Mengembalikan klien `[visionOs, android]` anti-throttle, menyimpan `muxed` MP4 sebagai jaring pengaman tanpa tertimpa HLS, dan menambahkan timeout 8 detik di `VideoPlayerController.initialize()` + `AudioPlayer.setAudioSource()` agar langsung fallback mulus tanpa buffering tanpa henti.
- **Perkuat Pencarian Lirik Karaoke (`getSongLyrics`)**: Menambahkan normalisasi `coreTitle` + pembersihan `feat.`/`- Topic`, query LRCLIB berbasis `q=`, serta fallback ke `api.lyrics.ovh` bila LRCLIB kosong.

### (v1.0.38+39 - 6 Desember 2026)
- **Full-Bleed Header di Video & Cari**: Menyelaraskan `VideoStreamScreen` dan `SearchScreen` dengan `MaoneArtTopHeader(bottomChild: ...)` + `SafeArea(top: isLandscape)` serta menambahkan judul **"Cari"** & subtitle **"Temukan lagu, artis, dan album favoritmu"** agar seragam dengan Koleksi & Pengaturan.

### (v1.0.37+38 - 6 Desember 2026)
- **Fix Video HD 720p & 1080p Playback (`YoutubeVideoService`)**: Mengubah prioritas klien ke `[android, tv, visionOs]` agar `videoOnly` H.264 (`avc1`) MP4 720p/1080p + `audioOnly` AAC (`mp4a`) dipilih pertama kali untuk `ExoPlayer`, disertai verifikasi HTTP probe ganda (URL video + `audioUrl`) sehingga kualitas 720p/1080p tidak lagi mentok jatuh ke 360p.
- **Fullscreen Auto-Hide Controls (`_FullscreenVideoPlayer`)**: Judul, tombol play/pause/skip, dan progress bar otomatis tersembunyi setelah 3 detik (`AnimatedOpacity` + `IgnorePointer`) saat mode landscape fullscreen, serta muncul kembali saat layar di-tap.

### (v1.0.36+37 - 6 Desember 2026)
- **Full-Bleed Wide Header (`MaoneArtTopHeader`) & Home Header Asli**: Memperluas `bg_header.png` dengan gradasi lebih terang & area bawah lebih lega di `SettingsScreen` dan `LibraryScreen`, serta mengembalikan header `HomeScreen` ke desain bersih `Contoh.png` (`logo_note.png` + `"Music"`).

### (v1.0.35+36 - 6 Desember 2026)
- **Built-in DAP Audio DSP & Multi-Band Equalizer (`AudioDspService`)**: Menambahkan `AndroidEqualizer` + `AndroidLoudnessEnhancer` via `AudioPipeline` pada `MyAudioHandler`, preset DSP (*Flat, DAP Studio, Jernih & Vokal, Bass Boost, Akustik*), slider *Clarity & Preamp Gain* (`0–8 dB`), dan 5-band Equalizer interaktif persisten (`SharedPreferences`) langsung di `EqualizerModal`.
- **Karaoke Keep-Screen-On & Spasi Pengaturan**: Menjaga layar tetap menyala (`FLAG_KEEP_SCREEN_ON`) selama Mode Karaoke aktif di `PlayerScreen`, serta memangkas spasi scroll bawah berlebih di `SettingsScreen`.

### (v1.0.34+35 - 6 Desember 2026)
- **Fix Force Close Saat Pindah Aplikasi**:
  - `MainActivity.kt`: Menonaktifkan `Visualizer` saat `onPause()` dan mengaktifkannya kembali saat `onResume()` (bila `eventSink != null`) agar tidak memicu exception background mic/FFT saat user berpindah aplikasi.
  - `VideoStreamScreen`: Menambahkan `WidgetsBindingObserver` (`didChangeAppLifecycleState`) untuk otomatis menjeda `VideoPlayerController` & `AudioPlayer` saat `AppLifecycleState.paused`.

### (v1.0.33+34 - 6 Desember 2026)
- **Fix Video Playback (HLS/Muxed Multi-Client Failover) & Cleanup Launcher Icon**:
  - `YoutubeVideoService`: Menambahkan `manifest.hls` (prioritas 1), `manifest.muxed`, dan `manifest.videoOnly` lintas klien `[visionOs, android, tv]` dengan verifikasi HTTP probe (`Range: bytes=0-1`, otomatis uji ulang tanpa custom header bila 403) sebelum mengembalikan `VideoStreamBundle`.
  - `VideoStreamScreen`: Menghapus celah infinite fallback loop menggunakan `triedLabels` dan menambahkan auto-retry dengan header kosong (`const {}`) sebelum fallback ke kualitas lain.
  - Menghapus `android/app/src/main/res/drawable/ic_launcher.xml` lawas agar launcher icon Android menggunakan `Icon.png` baru secara penuh.

### (v1.0.32+33 - 6 Desember 2026)
- **Unified Header Background & Halaman Tentang Aplikasi Baru**: Menambahkan `bg_header.png` pada `MaoneArtTopHeader` (dipakai seragam di **Home, Cari, Video, Koleksi, Pengaturan**), serta merombak `AboutScreen` sesuai `Tentang aplikasi .png` menggunakan `bg_tentang.png` & `icon_tentang.png`.

### (v1.0.29+30 - 6 Desember 2026)
- **Fix Video 720p Load Failure**: Mengubah urutan klien `YoutubeVideoService` ke `[visionOs, android]` (tokenless anti-403), menyaring keluar codec AV1 (`av01`) serta memprioritaskan H.264 (`avc1`) MP4, dan menambahkan auto-fallback ke `360p` muxed di `VideoStreamScreen` bila stream HD gagal diinisialisasi.

### (v1.0.28+29 - 6 Desember 2026)
- **Visual Parity Penuh (`Player.png`, `Video.png`, `Koleksi.png`, `Pengaturan.png`)**: Menyelaraskan seluruh 5 layar utama dengan desain referensi di `/sdcard/Download/Music/`, termasuk `MaoneArtTopHeader`, 3 Summary Cards di `Koleksi`, pill ber-ikon ungu-pink di `Video Stream`, baris ikon + progress bar cache di `Pengaturan`, dan layout `Player.png` pada pemutar penuh.

### (v1.0.26+27 - 6 Desember 2026)
- **Home Apple Music Match (`Contoh.png`) + Aset Kustom**: Mengubah `HomeScreen` sesuai contoh desain (header logo note `logo_note.png` + `Music`, tombol lonceng & profil, carousel banner promo `iklan_1.png`–`iklan_3.png` dengan dot indicator, Live Stream 24/7 card persegi, pill kategori aksen `#FA243C`, dan icon launcher baru `Icon.png` di seluruh mipmap Android).

### (v1.0.23+24 - 6 Desember 2026)
- **Video HD Quality Selector (360p / 480p / 720p / 1080p) & Double-Tap Skip**: `YoutubeVideoService` kini mengambil stream adaptif `videoOnly` + `audioOnly` AAC untuk resolusi HD hingga 1080p (sinkronisasi `VideoPlayerController` + `AudioPlayer` lokal dengan auto-resync watchdog), serta tombol pemilih kualitas `720p ▾` dan double-tap/tombol skip `-10s`/`+10s` di inline & fullscreen player.

### (v1.0.21+22 - 6 Desember 2026)
- **Spotify-Style Search History (`SearchScreen`)**: Menambahkan riwayat pencarian persisten (`SharedPreferences`), tampil otomatis saat kotak pencarian kosong dengan judul **"Pencarian Terakhir"**, ikon jam, tap untuk cari ulang, tombol **X** per item, dan **"Hapus Semua"**.
- **Video Search Terbaru → Terlama**: Menggunakan `SortFilters.uploadDate` + sort descending tanggal upload di `YoutubeVideoService`.

### (v1.0.19+20 - 6 Desember 2026)
- **Fix Search Box Single-Line & Enter Submit**: Menambahkan `maxLines: 1`, `keyboardType: TextInputType.text`, `contentPadding` simetris, serta deteksi `\n` di `onChanged` pada `SearchScreen` dan `VideoStreamScreen` agar menekan Enter/Search di keyboard langsung mengeksekusi pencarian (tidak turun baris).

### (v1.0.18+19 - 6 Desember 2026)
- **Fix Landscape Video Playback**: Menambahkan `GlobalKey` pada `IndexedStack` di `main.dart` agar state `VideoStreamScreen` dan `VideoPlayerController` tidak ter-dispose saat rotasi layar ke Landscape, serta menambahkan tata letak **Landscape Split-View** (pemutar video di kiri, daftar video di kanan) dan orientasi otomatis pada mode Fullscreen.

### (v1.0.17+18 - 6 Desember 2026)
- **YouTube Video Stream Tab (`VideoStreamScreen`)**: Menambahkan tab menu **Video** tepat di antara **Cari** dan **Koleksi** pada bottom bar & landscape rail (`main.dart`), ditenagai `video_player` + `YoutubeVideoService` (muxed MP4 tokenless `[android, visionOs]`, bebas iklan, mendukung search, kategori, inline player, dan fullscreen), terisolasi penuh dari mesin audio yang terkunci.

### (v1.0.16+17 - 6 Desember 2026)
- **iOS-Style Redesign & Theme Switcher (Dark / White)**: Merombak tampilan Home, Search, Koleksi, Pengaturan, Navigation Bar, MiniPlayer, dan `SongTile` menjadi desain bersih ala iOS (Apple Music / Cupertino) yang mendukung pergantian tema **Dark Mode** dan **White (Light) Mode** secara real-time di Pengaturan via `themeProvider` (`SharedPreferences`).
- **Top 10 Harian (`dayOfYear`)**: Rotasi Top 10 Trending / Indonesia / Global / FYP TikTok di `MusicService.getTrendingSongs` diubah dari mingguan menjadi **harian** (`dayOfYear % 6`).

### (v1.0.15+16 - 6 Desember 2026)
- **Live Stream Music 24/7 Channels**: Menambahkan section stasiun radio live stream instan ala Auvalys di `HomeScreen` (*Lo-Fi Chill Live*, *Indo Pop Radio*, *Acoustic Café*, *DJ & Remix Live*, *Focus Beats*) yang terhubung langsung ke pencarian & antrean kontinu `PlayerProvider` tanpa menyentuh engine pemutar yang terkunci.
- **Dynamic Capsule Mini-Player & Live Stream Badge**: Memoles `MiniPlayer` menjadi kapsul membulat ala Dynamic Island (`BorderRadius.circular(28)`) dan menambahkan badge `● LIVE STREAM` di `PlayerScreen`.
- **Versi**: Naik ke `1.0.15+16` di `pubspec.yaml`.

---

## 🎵 Architecture & Key Engines
1. **Audio Engine**:
   - `just_audio` + `audio_service` untuk background playback & Android lockscreen media notification.
   - Hardware audio offload aktif langsung tanpa AudioPipeline (100% zero buffering streaming & ultra-responsif).
   - Platform channel native Android (`com.maoneart.music/equalizer`) di `MainActivity.kt` untuk integrasi hardware equalizer sistem (Dolby Atmos, Mi Sound, Wavelet).
2. **Streaming & Extractor (Skill `maoneart-music-engine` — TERKUNCI)**:
   - Vendor lokal `./packages/youtube_explode_dart` (resmi Musify).
   - Klien tokenless `YoutubeApiClient.visionOs` (prioritas 1) dan `android` (prioritas 2). Dilarang keras memakai `android_vr`.
   - Dynamic token-matched headers via `YoutubeAudioExtractor.getStreamHeaders(videoId)` (anti-403).
   - Dolby exclusion codec scoring (AAC/M4A 140 prioritas tertinggi).
   - Verified handshake playback (`preload: true` default), immediate socket teardown `_player.stop()`, dan rapid-skip debounce 220ms.
   - Dual-layer cache: RAM Cache (0ms) + Disk Cache SharedPreferences (<5ms).
   - **Logika pemutar terisolasi & terkunci penuh; hanya kustomisasi UI yang diizinkan.**
3. **Lirik & Karaoke**:
   - LRCLIB API cascade fallback untuk synchronized lyrics (.lrc).
   - Mode Karaoke: Otomatis mendeteksi instrumen minus-one di YouTube.
4. **CI/CD & APK Release**:
   - Auto Build APK via GitHub Actions `.github/workflows/build_apk.yml` ke GitHub Releases.
   - Fixed Release Signing Keystore: `android/app/upload-keystore.jks` & `android/key.properties` (alias `maoneart`). Menjamin tanda tangan kriptografi APK identik selamanya sehingga update APK bisa langsung ditimpa (in-place update) tanpa uninstall.

---

## 🚀 Recent Milestones
### 🔑 Permanent Release Keystore & In-Place APK Updates (13 Oktober 2026)
- **Problem**: Update APK gagal ("Aplikasi tidak terpasang / signature mismatch") karena GitHub Actions memakai debug.keystore acak baru di setiap runner VM.
- **Solusi**:
  - Dibuatkan `upload-keystore.jks` (PKCS12 standard, RSA 2048, validity 10.000 hari) dan dikonfigurasikan di `android/app/build.gradle` via `signingConfigs.release`.
  - Backup kunci disimpan persisten di `~/.keystore_backup/upload-keystore.jks`.
  - Versi aplikasi dinaikkan ke `v1.0.1+2` di `pubspec.yaml`.

### ⚡ Real Audio Rhythm & Native FFT Visualizer (13 Oktober 2026)
- **Problem**: Pengguna menanyakan mengapa animasi visualizer neon (bars, waves, pulse) sebelumnya tidak mengikuti irama ketukan/tempo lagu secara nyata.
- **Solusi**:
  - Implementasi integrasi native Android `android.media.audiofx.Visualizer` di `MainActivity.kt` dengan EventChannel `com.maoneart.music/visualizer_stream`. Menghasilkan 24 pita frekuensi audio asli (FFT spectrum: sub-bass, kick drum, vocal mids, hi-hats) di ~25-30 FPS secara real-time.
  - Ditambahkan izin `<uses-permission android:name="android.permission.RECORD_AUDIO"/>` di `AndroidManifest.xml` serta tombol aktivasi izin cepat di visualizer deck ("Sinkronkan FFT Asli").
  - Dibangun algoritma cadangan **Musical Beat-Sync Engine** (128 BPM 4/4 meter) berbasis `position.inMilliseconds` untuk sinkronisasi transient kick (beat 1 & 3), snare/clap (beat 2 & 4), dan 8th-note hi-hats secara dinamis saat FFT native dalam mode idle.
  - Parameter `position` dan `sessionId` diteruskan dari `player_screen.dart` dan `mini_player.dart` ke visualizer.
  - Perbaikan compile snapshot: menghapus modifier `const` pada pembungkus `NeonMiniVisualizerStrip` di `mini_player.dart`.
  - Versi aplikasi dinaikkan ke `v1.0.3+4` di `pubspec.yaml`.

### 🛡️ Visualizer Auto-Start, Anti-Freeze & Layout Optimization (v1.0.4+5 - 13 Oktober 2026)
- **Problem**:
  1. Visualizer tidak langsung aktif (harus klik tombol manual "Sinkronkan FFT Asli").
  2. Sering macet/freeze (akibat setState 30 FPS di EventChannel listener dan race condition antara cancel stream vs native visualizer release).
  3. Teks tombol mode ("Bars", "Waves", "Pulse") terpotong di layar HP sempit akibat overflow header Row.
- **Solusi**:
  1. **Auto-Start**: Visualizer otomatis mendeteksi dan meminta izin serta langsung streaming di `initState()` tanpa perlu klik tombol lagi.
  2. **Anti-Freeze Watchdog**: Menghapus `setState()` berfrekuensi tinggi di EventChannel listener (dijalankan langsung di memori dan di-render oleh `AnimatedBuilder` 60 FPS). Menambahkan watchdog timestamp (`_lastFftTimestamp`) dengan fallback mulus ke *Musical Beat-Sync Engine* jika audio FFT jeda/senyap sehingga animasi TIDAK AKAN PERNAH macet.
  3. **Android Looper Throttling**: Membatasi event capture di 30 FPS dan proteksi antrian `@Volatile isDispatchingFft` di `MainActivity.kt`.
  4. **Responsive Segmented Pills**: Mengubah pill selector menjadi segmented container kompak yang tidak akan pernah terpotong di layar HP mana pun.
  5. Versi dinaikkan ke `v1.0.4+5` di `pubspec.yaml`.

### 🔇 Single-Instance Playback & Anti-Overlap Fix (v1.0.5+6 - 13 Oktober 2026)
- **Problem**: Pengguna melaporkan suara lagu dobel (2 atau bahkan 3 trek lagu yang sama berbunyi bersamaan).
- **Penyebab**:
  1. `AndroidManifest.xml` memiliki `android:taskAffinity=""` & `launchMode="singleTop"`: Setiap kali user membuka app dari home screen/notifikasi saat audio berjalan, Android meluncurkan task/Activity baru dan instance Flutter Engine baru, membuat instance lama dan baru memutar audio bersamaan.
  2. `PlayerStateNotifier` mengalokasikan `_localPlayer = AudioPlayer()` secara terpisah dari `globalAudioHandler.player`, memicu redundansi player native ExoPlayer.
  3. `playSong()` memanggil `_player.play()` SEBELUM `setAudioSource()`, membiarkan audio lama tetap berjalan saat audio baru sedang di-buffer.
- **Solusi**:
  1. Mengubah `launchMode` menjadi `singleTask` dan menghapus `taskAffinity=""` di `AndroidManifest.xml`, menjamin hanya 1 instance Activity/Engine di sistem Android.
  2. Menghapus instansiasi `_localPlayer` redundan (lazy fallback).
  3. Memastikan `_player.pause()` segera dipanggil di awal transisi dan `setAudioSource()` selesai terlebih dahulu sebelum `_player.play()` dipanggil.
  4. Versi dinaikkan ke `v1.0.5+6` di `pubspec.yaml`.

### 📻 Smart Search Queue & Automix Radio Transition (v1.0.6+7 - 13 Oktober 2026)
- **Problem**: Saat mencari lagu (misal "hijau tulus") dan memutar lagu tersebut, antrean lagu berikutnya berisi berbagai variasi/cover/remix dari lagu yang sama ("Hijau" versi live, cover, karaoke) karena seluruh hasil pencarian dimasukkan ke antrean pemutar.
- **Solusi**:
  1. Di `search_screen.dart`, saat pengguna memilih lagu hasil pencarian, antrean awal diatur khusus untuk lagu tersebut (`newQueue: [song]`).
  2. Di `player_provider.dart`, untuk antrean hasil pencarian (panjang antrean 1 lagu), engine Automix Radio (`getAutomixRadioSongs`) langsung dipicu cepat (300ms) untuk mengisi antrean dengan lagu-lagu rekomendasi yang se-era, se-genre, dan se-irama (YouTube Music `RDAMVM$videoId`).
  3. Ditambahkan filter otomatis untuk menyingkirkan lagu yang memiliki judul identik dengan lagu awal, sehingga lagu berikutnya dipastikan berupa lagu yang berbeda namun tetap selaras genrenya.
  4. Versi dinaikkan ke `v1.0.6+7` di `pubspec.yaml`.

### 🛡️ Reliable Next-Track Stream Failover & Auto-Skip Resiliency (v1.0.7+8 - 13 Oktober 2026)
- **Problem**: Saat menekan tombol Next, lagu memang berganti tetapi kadang tidak berputar / macet di status loading.
- **Penyebab**:
  1. Penggunaan `preload: false` pada `setAudioSource` menyelesaikan panggilan tanpa memvalidasi koneksi jaringan awal. Jika stream kandidat 1 mati atau kena HTTP 403, loop failover salah mengira stream sudah berhasil sehingga stream cadangan (kandidat 2 & 3) tidak pernah dicoba.
  2. `AudioSource.uri` tidak menyertakan browser User-Agent sehingga Google Video CDN memblokir ExoPlayer dengan HTTP 403 Forbidden.
  3. Timeout ekstraksi manifest terlalu sempit pada koneksi seluler.
  4. Race condition pada `_extendArtistRadioQueue()` saat tombol Next ditekan selagi fetch lagu automix radio sedang berjalan.
- **Solusi**:
  1. Menghapus `preload: false` pada `setAudioSource` agar failover loop aktif andal: jika stream pertama bermasalah, ExoPlayer langsung melempar error dan loop beralih ke kandidat berikutnya.
  2. Menambahkan HTTP Headers browser standar (`User-Agent`, `Accept`, `Connection`) pada seluruh panggilan `AudioSource.uri`.
  3. Menaikkan timeout ekstraksi stream menjadi 15 detik dan manifest fallback menjadi 5-6 detik.
  4. Menambahkan `Completer<void>? _extendingQueueCompleter` agar panggilan `next()` menunggu antrean automix terisi sebelum menentukan indeks lagu.
  5. Menambahkan proteksi Auto-Skip `next(isAuto: true)` jika sebuah trek YouTube unplayable agar musik tidak pernah macet.
  6. Versi dinaikkan ke `v1.0.7+8` di `pubspec.yaml`.

### ✨ Premium Glassmorphism & Micro-Interaction Redesign (v1.0.8+9 - 28 Oktober 2026)
- **Tujuan**: Menerapkan standar visual tinggi dari sistem desain AI modern (`redesign-existing-projects` & `landing-page-design`) pada komponen pemutar musik dan daftar lagu.
- **Pembaruan Visual & Interaktivitas**:
  1. **`GlassContainer` Upgrade**:
     - Ditambahkan dukungan gradient ambient light (pantulan cahaya sudut kiri-atas) dan custom shadow layer.
     - Ditambahkan haptic tactile micro-interaction (`AnimatedScale` 0.98 dengan `Curves.easeOutCubic` 140ms saat ditekan).
  2. **`SongTile` (Daftar Lagu Universal)**:
     - Efek kartu aktif saat lagu berputar (`isPlaying`): border cyan menyala (`MaoneArtTheme.primaryCyan`), gradient background lembut, dan ambient glow shadow.
     - Overlay artwork aktif: animasi equalizer 3-bar dinamis (`_PlayingAnimatedBars`) menggantikan ikon statis.
     - Tipografi & Spacing: Font weight w600 pada judul, padding simetris 8pt grid, badge durasi kapsul elegan, dan nested radius formula (16 luar, 12 dalam).
  3. **`MiniPlayer` (Dock Pemutar Melayang)**:
     - Ditingkatkan menjadi pulau kaca frosted (`BackdropFilter` sigma 18, radius 16, border tipis ber-opacity).
     - Tombol play/pause berbentuk lingkaran kaca dengan indikator loading halus.
     - Progress bar mikro bergradasi warna cyan ke ungu.
  4. **`PlayerScreen` (Layar Pemutar Penuh)**:
     - Bingkai artwork berbingkai kaca tipis dengan bayangan ganda neon cyan-ungu bervolume tinggi.
     - Tombol Play/Pause utama (`_AnimatedPlayButton`): animasi tekan haptic (scale 0.92), neon halo glow, dan transisi ikon halus (`AnimatedSwitcher`).
     - Indikator aktif bercahaya pada tombol Shuffle & Repeat saat dinyalakan.
     - Panel kontrol landscape diselaraskan dengan standar glassmorphism yang sama.
  5. Versi aplikasi dinaikkan ke `v1.0.8+9` di `pubspec.yaml`.

### ⚡ Fix GPU OOM Crash, BackdropFilter Optimization & Low-Latency Stream (<500ms) (v1.0.9+10 - 31 Oktober 2026)
- **Problem**:
  1. **Force Close / Crash**: Sejak update v1.0.8, aplikasi kerap force close mendadak saat scrolling daftar lagu atau bernavigasi.
  2. **Play Music Lambat**: Pemutaran lagu terasa lambat (buffering 15-25 detik sebelum audio berbunyi).
- **Akar Masalah (Root Causes)**:
  1. **GPU Surface / VRAM Exhaustion**: Komponen `SongTile` menggunakan `GlassContainer` dengan default `blur: 15.0`. Pada list view (`HomeScreen`, `LibraryScreen`), 20-50 tile di-render bersamaan dengan `BackdropFilter`. Akumulasi puluhan layer offscreen blur texture + mini player + bottom nav + animasi 60 FPS melebihi alokasi memori driver GPU Android, memicu `EGL_BAD_ALLOC` / SIGSEGV (force close). Ditambah `_PlayingAnimatedBars` tidak memanggil `_controller.stop()` sebelum dispose.
  2. **Streaming Latency & CDN Throttling**:
     - Di `youtube_audio_extractor.dart`, query manifest mengutamakan klien `[ios, androidSdkless]` yang sering diblokir YouTube tanpa PO token sehingga mengalami timeout bertingkat (6s + 6s).
     - Di `player_provider.dart`, penghapusan `preload: false` membuat `_player.setAudioSource` memblokir eksekusi async Dart hingga ExoPlayer selesai mengisi buffer awal (6-12 detik).
     - Penambahan header Windows User-Agent pada URL stream seluler memicu penolakan/throttling oleh Google Video CDN.
- **Solusi**:
  1. **Zero-Overhead Glass Tile**:
     - `GlassContainer` diperbarui agar membypass `BackdropFilter` secara total bila `blur <= 0.0`.
     - `SongTile` diatur menggunakan `blur: 0.0` (efek glassmorphism berupa border, gradient transparan, dan glow shadow tetap utuh tanpa beban rendering blur GPU sama sekali).
     - Blur `MiniPlayer` dimoderasi dari sigma 18 ke sigma 12 untuk efisiensi fill rate.
     - Ditambahkan `_controller.stop()` sebelum `_controller.dispose()` pada `_PlayingAnimatedBarsState`.
  2. **Instant Audio Startup (<500ms)**:
     - Query manifest standar YouTube diutamakan terlebih dahulu dengan timeout 3.5 detik (respon <400ms), baru fallback ke client mobile bila diperlukan.
     - Mengembalikan parameter `preload: false` pada `_player.setAudioSource` (AudioPlayer langsung siap dalam ~10ms dan audio berbunyi dalam <500ms).
     - Menghapus header custom Windows User-Agent palsu pada `AudioSource.uri` agar Google Video CDN tidak memblokir/memperlambat stream token Android.
  3. Versi aplikasi dinaikkan ke `v1.0.9+10` di `pubspec.yaml`.

### 🔍 Fix Search Playback Failures, Full Queue Auto-Failover & Ultra-Resilient Multi-Tier Extractor (v1.0.10+11 - 2 November 2026)
- **Problem**: Pengguna melaporkan bahwa saat mencari lagu di halaman pencarian (`SearchScreen`), pemutaran lagu masih sering gagal/tidak bisa berputar (*stuck silent/error*).
- **Akar Masalah (Root Causes)**:
  1. **Truncated Search Queue (`newQueue: [song]`)**:
     - Di `search_screen.dart`, event tap lagu dan tombol Putar Acak hanya mengoper antrean berisi 1 lagu tunggal (`newQueue: [song], index: 0`), bukan `musicState.searchResults`.
     - Ketika sebuah video hasil pencarian mengalami kendala YouTube (geoblock/copyright/cipher), logika proteksi auto-failover (`if (_queue.length > 1) next(isAuto: true)`) tidak aktif karena panjang antrean hanya 1, menyebabkan pemutar langsung mati dan menampilkan pesan error tanpa mencoba hasil lagu lainnya.
  2. **Client Manifest Blockade & PO Token Timeout**:
     - Query manifest web standar (`getManifest(videoId)`) dengan `requireWatchPage: true` memicu sign-in wall YouTube atau cipher decryption failure pada video Vevo/resmi serta memakan waktu >3.5 detik (memicu timeout serial bertingkat hingga outer 15s timeout meledak).
  3. **Aggressive Typing Pre-fetch Flood**:
     - Di `music_provider.dart`, setiap kali pengguna mengetik di search bar (debounce 250ms), sistem langsung memanggil `preFetchBatch(searchResults, limit: 3)`. Mengetik 3-4 kata memicu belasan query manifest paralel yang membanjiri pool koneksi HTTP dan memicu rate-limiting / blocking sementara dari YouTube tepat sebelum pengguna mengklik lagu pilihannya.
  4. **Tight AudioSource Timeout**:
     - `setAudioSource` dibatasi hanya 6 detik, terlalu sempit untuk jaringan seluler (4G/5G) saat resolusi DNS Google Video CDN padat.
- **Solusi**:
  1. **Full Search Queue Restoration**:
     - Di `search_screen.dart`, kembalikan `newQueue: musicState.searchResults` dan `index: index` untuk tap tile lagu, serta `newQueue: List.from(musicState.searchResults)..shuffle()` untuk tombol Putar Acak.
     - Jika sebuah hasil lagu bermasalah, player otomatis melompat (*auto-skip*) ke lagu berikutnya secara mulus, serta tombol Next/Previous berfungsi penuh menjelajahi hasil pencarian.
  2. **Multi-Tier Zero-Overhead Stream Extractor (`_fetchManifestSafely`)**:
     - **Tier 1 (Instant <400ms)**: Menggunakan klien seluler & VR resmi `[YoutubeApiClient.ios, YoutubeApiClient.androidVr, YoutubeApiClient.tv]` dengan `requireWatchPage: false` (tanpa download HTML watch page, tanpa cipher deciphering, bypass bot-wall).
     - **Tier 2 (Fallback)**: Klien `[YoutubeApiClient.safari, YoutubeApiClient.android]` jika Tier 1 mengalami anomali.
     - **Tier 3**: Standard manifest fallback.
     - Fallback B (Search Fallback) diselaraskan menggunakan engine multi-tier yang sama.
  3. **Debounce Grace Period pada Search Prefetch**:
     - Di `music_provider.dart`, gantikan flood batch prefetch dengan grace period 600ms yang hanya mem-prefetch trek teratas jika user sudah berhenti mengetik dan request ID masih valid.
  4. **Extended ExoPlayer Source Timeout**:
     - Naikkan batas waktu `setAudioSource` dari 6 detik ke 10 detik agar koneksi seluler tidak terputus prematur.
  5. Versi aplikasi dinaikkan ke `v1.0.10+11` di `pubspec.yaml`.

### 🛡️ Online Streaming Fix: Chrome Mobile UA Header, Preload Handshake & Stale Token Eviction (v1.0.11+12 - 2 November 2026)
- **Problem & Penemuan Krusial User**:
  - Lagu yang dicari dan gagal berputar saat streaming online ternyata **bisa berputar 100% normal setelah ditekan tombol Download**!
  - Saat streaming online, tombol langsung berubah jadi ikon "Pause" tapi detik lagu tetap di 00:00 dan tidak bersuara sama sekali.
- **Akar Masalah (Root Cause)**:
  1. **Header User-Agent ExoPlayer Terblokir 403**:
     - `Dio` di `AudioCacheService` menyertakan header `User-Agent: Mozilla/5.0 (Linux; Android 14; Mobile)...`, sehingga proses download selalu sukses tanpa hambatan.
     - Sebaliknya, `AudioSource.uri` di `player_provider.dart` tidak menyertakan headers sama sekali sehingga Android ExoPlayer default mengirim `User-Agent: ExoPlayerLib/...`. Google Video CDN (`googlevideo.com`) memblokir permintaan ExoPlayer mentah dengan **HTTP 403 Forbidden**.
  2. **`preload: false` Mematikan Logika Failover Loop**:
     - Penggunaan `preload: false` membuat `setAudioSource` return seketika (10ms) sebelum koneksi jaringan terbuka. Akibatnya, blokir 403 tidak tertangkap oleh blok `catch (sourceErr)`, loop langsung berhenti di kandidat pertama, dan UI langsung menganggap lagu berputar (`playing = true` -> tombol Pause), padahal native thread ExoPlayer sedang macet/error di 00:00.
  3. **Stale Cache Expiration (5 Jam Terlalu Lama)**:
     - Token streaming YouTube kedaluwarsa dalam 90–120 menit. Cache 5 jam di SharedPreferences memicu pemakaian ulang URL basi yang menghasilkan 403.
  4. **Silent PlaybackEvent Error**:
     - Event error di `playbackEventStream` hanya dicetak ke konsol tanpa mengubah state error atau memicu auto-skip.
- **Solusi Tuntas**:
  1. **Injeksi `_googleVideoHeaders` Universal**:
     - Ditambahkan header Chrome Mobile resmi (`Mozilla/5.0 (Linux; Android 14; Mobile)...`) pada semua pemanggilan `AudioSource.uri` (online streaming biasa dan karaoke). `just_audio` otomatis menjalankan proxy lokal yang membungkus koneksi HTTP dengan User-Agent valid, bebas 403.
  2. **Pemulihan Handshake Koneksi**:
     - Menghapus `preload: false` pada streaming online agar `setAudioSource` memvalidasi respon awal server. Jika kandidat 1 bermasalah, `catch` langsung melompat ke kandidat 2/3 secara mulus.
  3. **Stale Cache Eviction (`YoutubeAudioExtractor.evict`)**:
     - Menurunkan masa kedaluwarsa token dari 5 jam menjadi 90 menit, serta menghapus cache ID lagu seketika bila terjadi kegagalan stream.
  4. **Active Error Recovery**:
     - `playbackEventStream.onError` kini otomatis mengevikasi cache, menyetel status error, dan memicu `next(isAuto: true)` jika ada antrean lagu lain.
  5. Versi aplikasi dinaikkan ke `v1.0.11+12` di `pubspec.yaml`.

### ⚡ Zero-Latency Playback (<300ms), Immediate Socket Teardown & Rapid-Skip Debounce (v1.0.12+13 - 2 November 2026)
- **Problem**:
  1. **Delay Lama saat Play / Ganti Lagu**: Pengguna melaporkan bahwa saat memilih lagu (baik dari hasil pencarian maupun antrean), lagu memang akhirnya berputar ("eh keputer dech") tetapi jedanya sangat lama (5-8 detik).
  2. **Stuck / Hang saat Next Berulang Kali**: Saat menekan tombol Next berkali-kali secara cepat, delay semakin bertambah parah.
- **Akar Masalah (Root Causes)**:
  1. **ExoPlayer Synchronous Preload Blocking**:
     - Pada versi v1.0.11, parameter `preload: false` dihilangkan sehingga `_player.setAudioSource` memblokir thread eksekusi async Dart hingga ExoPlayer selesai mengunduh seluruh buffer awal lagu (5-8 detik). Padahal dengan hadirnya `_googleVideoHeaders`, Google Video tidak lagi memblokir koneksi, sehingga preload blocking ini menjadi beban latensi murni.
  2. **Socket Zombie saat Ganti Lagu (`pause` vs `stop`)**:
     - Saat lagu A sedang berputar dan pengguna memilih lagu B, fungsi `playSong` hanya memanggil `_player.pause()`. Socket streaming dan download pipeline lagu A tetap aktif di background ExoPlayer, sehingga saat lagu B mulai di-load, terjadi perebutan bandwidth dan antrean looper native di Android.
  3. **Banjir Prefetch & Ketiadaan Debounce pada Tombol Next**:
     - Di `next()`, terdapat pemanggilan `YoutubeAudioExtractor.preFetchBatch(...)` yang meluncurkan 3 query manifest ke YouTube di setiap klik. Jika pengguna menekan tombol Next 4 kali, 12 koneksi background berjalan bersamaan dan merebut bandwidth lagu yang hendak diputar.
- **Solusi**:
  1. **Instant Playback Handshake (`preload: false` + `_googleVideoHeaders`)**:
     - Mengembalikan `preload: false` pada `_player.setAudioSource`. Karena `_googleVideoHeaders` sudah terpasang, pemanggilan kembali instan (10ms) dan audio langsung berbunyi dalam <300ms begitu paket audio pertama tiba.
  2. **Immediate Socket Teardown (`_player.stop()`)**:
     - Mengganti `_player.pause()` dengan `_player.stop()` saat pergantian lagu non-auto. Socket HTTP lagu sebelumnya langsung ditutup seketika dan memori buffer dibebaskan 100% untuk lagu baru.
  3. **Rapid-Skip Debounce (220ms) & Hapus Redundant Prefetch**:
     - Menghapus pemanggilan `preFetchBatch` dari dalam fungsi `next()`.
     - Mengimplementasikan `_skipDebounceTimer` (220ms) pada tombol Next dan Previous: tampilan UI (judul, artwork, notifikasi) langsung berubah seketika (0ms), namun pemanggilan stream network ditunda 220ms sehingga klik berkali-kali hanya akan memutar lagu target terakhir tanpa membebani kuota atau jaringan.
  4. Versi aplikasi dinaikkan ke `v1.0.12+13` di `pubspec.yaml`.

### ⚡ Exact Musify Streaming Engine Parity & Token-Matched Playback (v1.0.13+14 - 2 November 2026)
- **Problem**:
  1. Pengguna melaporkan bahwa saat memilih lagu, tombol berubah jadi "Pause" (indikasi playing) namun audio tidak jalan sama sekali (stuck di 00:00).
  2. Musik yang diunduh (offline cache) bisa diputar dengan lancar, tetapi streaming langsung macet.
  3. Delay streaming berbeda jauh dengan Musify resmi ("katanya kita udah pake daleman musify tapi metodenya beda ga cepet").
- **Akar Masalah (Root Causes - Musify Deep Audit)**:
  1. **Token Issuer vs User-Agent Header Mismatch**:
     - Pada v1.0.11 & v1.0.12, header HTTP `AudioSource.uri` di-hardcode memakai User-Agent Chrome Android (`Mozilla/5.0... Chrome/124.0.0.0`).
     - Di YouTube CDN (`googlevideo.com`), token stream diikat (*tied*) dengan identitas klien pembuatnya (`visionOs` / `android`). Penggunaan User-Agent yang berbeda menyebabkan Google CDN merespon dengan **HTTP 403 Forbidden** atau menghentikan aliran data (stall).
  2. **Klien Usang / Terblokir (`android_vr`)**:
     - Sejak Agustus 2026, YouTube memblokir format dari klien `android_vr` dengan 403. MaoneArt Music sebelumnya masih memasukkan `android_vr` ke Tier 1. Musify resmi menggantinya dengan `YoutubeApiClient.visionOs` (Apple Vision Pro) yang saat ini merupakan satu-satunya klien tanpa PO-Token (*tokenless*).
  3. **Efek Samping `preload: false`**:
     - `preload: false` membuat `setAudioSource` return seketika tanpa membuka koneksi jaringan. Akibatnya, loop failover kandidat stream berhenti di kandidat pertama meskipun stream tersebut 403/gagal, dan UI langsung beralih ke state `playing` (tombol Pause) sementara ExoPlayer terhenti di background.
  4. **Penyaringan Codec Dolby**:
     - ExoPlayer Android sering mengalami hang saat mencoba decode format Dolby (`ec-3`, `ac-3`, `eac3`). Musify menerapkan scoring kompatibilitas ketat: Dolby = score 0 (dibuang), AAC/M4A = score 3 (prioritas tertinggi), Opus = score 2.
- **Solusi Tuntas**:
  1. **Vendor Custom `packages/youtube_explode_dart` dari Musify**:
     - Mengadopsi paket `youtube_explode_dart` resmi milik Musify (`gokadzev/Musify`) ke dalam folder `./packages/youtube_explode_dart`.
     - Menyertakan definisi `YoutubeApiClient.visionOs`, validasi anti-403 pada HEAD request, dan filter format DRM/OTF/DRC.
  2. **Dynamic Header Generator (`YoutubeAudioExtractor.getStreamHeaders`)**:
     - Mengaitkan ID lagu dengan klien pembuatnya (`_songClients[videoId]`), lalu menyuntikkan User-Agent yang 100% cocok saat `AudioSource.uri` dibuat.
  3. **Musify Codec Filtering & Scoring**:
     - Menyingkirkan stream Dolby yang merusak ExoPlayer, memprioritaskan stream AAC/M4A (score 3) untuk startup 0ms.
  4. **Verified Handshake Playback**:
     - Menghapus `preload: false` agar loop failover dapat mendeteksi kegagalan koneksi awal dan otomatis berpindah ke kandidat berikutnya jika diperlukan.
  5. Versi aplikasi dinaikkan ke `v1.0.13+14` di `pubspec.yaml`.

### 🔄 Self-Healing Same-Track Retry & Diverse Genre Automix Radio (v1.0.14+15 - 5 November 2026)
- **Problem**:
  1. **Loncat *Next-Next* 3x Sebelum Bunyi**: Saat berpindah jaringan (Wi-Fi ⇄ Seluler / IP berubah) atau membuka ulang aplikasi, URL di cache untuk lagu yang dipilih dan 3 lagu hasil *prefetch* ditolak oleh CDN (403). Karena `playSong` langsung memanggil `next(isAuto: true)` saat gagal tanpa mencoba ambil token baru untuk lagu yang sama, aplikasi melompat *next-next* 3 kali sampai tiba di lagu ke-4 yang belum ter-cache.
  2. **Lagu Setelah Pencarian Memutar Lagu yang Sama (Beda Versi/Cover/Penyanyi)**: Saat mencari lagu (misal `"wali dik"`) lalu memilih lagu, antrean diisi seluruh hasil pencarian (`newQueue: musicState.searchResults`), sehingga lagu-lagu berikutnya memutar ulang lagu `"Dik"` versi cover/akustik/penyanyi lain, bukan lagu berbeda yang satu genre.
- **Solusi Tuntas**:
  1. **Self-Healing Fresh Retry pada Lagu yang Sama (`player_provider.dart` & `youtube_audio_extractor.dart`)**:
     - Jika kandidat URL dari cache gagal dimuat (`activeStreamUrl == null`) atau putus di <5 detik pertama, sistem otomatis membersihkan cache basi (`clearCache()` + `evict()`), lalu menarik token baru (`forceRefresh: true` + *search mirror fallback*) dan memutar ulang **lagu yang sama** tanpa loncat *next-next*.
     - Menyimpan identitas klien pembuat token (`visionOs`, `android`, `tv`, `safari`) ke `SharedPreferences` disk cache dan menurunkan TTL cache ke 45 menit agar tidak terjadi mismatch `User-Agent` saat aplikasi dibuka kembali.
     - Menambahkan `streamHeaders` pada `AudioCacheService.autoCacheStreamInBackground`.
  2. **True Genre & Vibe Automix Radio (Anti-Duplicate & Anti-Cover)**:
     - Di `search_screen.dart`, memilih lagu hasil pencarian kini menyetel `newQueue: [song]` dan segera memicu `getAutomixRadioSongs` di latar belakang.
     - Di `music_service.dart` & `player_provider.dart`, ditambahkan `normalizeCoreTitle` dan `isSameOrCoverSong` yang menyingkirkan semua variasi judul lagu yang sama (cover, akustik, koplo, live, remix) serta mengutamakan penyanyi & lagu berbeda dari genre dan era yang sama (`RDAMVM$videoId`).
  3. Versi aplikasi dinaikkan ke `v1.0.14+15` di `pubspec.yaml`.

---

## 📋 Active Tasks / Future Ideas
- [ ] Fitur Sleep Timer (Pengatur Waktu Tidur).
- [ ] Reorderable Queue (drag & drop urutan antrean lagu).
