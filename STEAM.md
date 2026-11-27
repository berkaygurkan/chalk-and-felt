# Chalk & Felt — arkadaşla online (Steam)

## Nasıl çalışıyor
- 2 kişi, 8 top ya da snooker. Oyun türünü ve kırmızı sayısını **masayı kuran** (ev sahibi) seçer.
- Fizik deterministik: sırası gelen yalnız vuruşu gönderir (`{dir, speed, side, vert}` + beyazın yeri); iki bilgisayar aynı sonucu kendisi hesaplar.
  Vuruş bitince ev sahibi son konumları ve kural sonucunu gönderir, misafir bunlarla düzeltir (ev sahibi otoriter).
- Nişan alırken rakibin ıstakası, güç çekişi ve falsosu saniyede 10 kez gelir (izleme).
- Taşıma: Steam açıksa Steam lobisi + Steam relay (port açmak gerekmez). Steam yoksa IP ile (ENet, UDP **24566**).
- Kod: ağ `scripts/net.gd`, oyun tarafı `scripts/game.gd` "çevrimiçi" bölümü (`_net_*`). Eklenti: `addons/godotsteam` (GodotSteam GDExtension 4.24, pelus'tan).
- App ID: Steamworks App ID gelene kadar **480 (Spacewar)**. Gelince `scripts/net.gd` başındaki `STEAM_APP_ID`'ye yaz; `build/steam_appid.txt` silinebilir.

## Deneme (iki Steam hesabı gerekir)
Tek hesapla kendi masana katılamazsın. İki bilgisayar (ya da bir arkadaş) ve iki ayrı Steam hesabı lazım.
1. İki tarafta da Steam açık ve giriş yapılmış olsun. İki taraf da `build/` klasörünün tamamını kullansın
   (`ChalkAndFelt.exe` + yanındaki `libgodotsteam…dll`, `steam_api64.dll`, `steam_appid.txt`).
2. İki hesap Steam'de arkadaş olsun. Oyun açılınca Steam ikinizi de "Spacewar oynuyor" gösterir; bu normal (480 test uygulaması).
3. **Sen:** Menü → **Arkadaşla oyna** → 8 Top / Snooker seç → **Masa kur (Steam)** → **Arkadaşını davet et**. Oyunun içinde Steam arkadaş
   listen açılır (oyunda olanlar üstte); arkadaşının yanındaki **Davet et**'e bas. Davet Steam sohbetine gider. ("Steam penceresi" düğmesi Steam
   katmanını dener; oyun Steam'den başlatılmadığı için çoğu zaman açılmaz, gerek yok.)
4. **Arkadaşın:** önce oyunu AÇSIN (480 test kimliği yüzünden, oyun kapalıyken daveti kabul ederse Steam Spacewar'ı açmaya çalışır). Oyun açıkken
   davet gelince menüde "**X seni davet etti — Katıl**" çıkar; basınca bağlanır. Steam sohbetindeki davete tıklamak ya da arkadaş listesinde
   sana sağ tık → **Oyuna katıl** da olur.
5. Bağlanınca oyun hemen başlar. Esc ya da **Menü**: Devam et / Pes et / Masadan ayrıl. Bitişte **Tekrar oyna** (iki taraftan biri basınca yeni oyun).
6. Rakip ayrılır ya da bağlantı koparsa "Rakip masadan ayrıldı." yazar ve menüye dönülür.

Sorun olursa bakılacaklar: davet gelmiyorsa ikiniz de 480 (Spacewar) olarak görünüyor musunuz; Steam katmanı (Shift+Tab) açılıyor mu
(Steam ayarlarında "oyun içi Steam katmanı" açık olmalı); `build/` klasöründe iki dll var mı.

## Masa kodu ile (her yerden; Steam, VPN, port açma gerekmez)
- Menü → Arkadaşla oyna → **Masa kur (kodla)** → ekranda 4 harflik kod çıkar (ör. `KX7P`). Arkadaşın kodu kutuya yazıp **Katıl**
  (kutu kod mu IP mi kendisi anlar). Dolu masa / yanlış kod / sunucu yok durumları ayrı mesaj verir.
- İki taraf da aracı sunucuya WebSocket ile bağlanır; sunucu Godot paketlerini karşıya aktarır (`scripts/relay_peer.gd` = MultiplayerPeerExtension,
  ev sahibi 1, misafir 2). Oyun kodu değişmedi: ENet/Steam ile aynı RPC'ler.
- Sunucu: `relay/` (Cloudflare Worker + Durable Object, her kod bir oda). Ücretsiz plan yeter (~20 mesaj/sn oyun başına; günlük sınır ~1 gün kesintisiz oyun).
- Adres `scripts/net.gd` → `RELAY_URL` (boşsa "kodla" düğmesi görünmez). Yayınlama (bir kez, Cloudflare hesabıyla):
  `cd relay && npx wrangler login && npx wrangler deploy` → çıkan `https://chalk-felt-relay.<ad>.workers.dev` adresini `wss://…` olarak `RELAY_URL`'e yaz, exe'yi yeniden dışa aktar.
- Yerel deneme: `cd relay && npx wrangler dev --port 8787`, oyunlara `--net-relay=ws://127.0.0.1:8787` (ev sahibine `--net-code=TEST`, misafire `--net-join=TEST`).
  `--fixed-fps` hızlandırılmış testte izleme paketi gerçek saate bağlı (sunucuyu boğmasın). `CF_RELAY_DEBUG=1` soket durumlarını yazar.

## Steam olmadan (aynı ağ / aynı bilgisayar)
- Menü → Arkadaşla oyna → **Masa kur (IP ile)**. Ekranda yerel IP yazar. Öbür taraf IP'yi yazıp **Katıl**.
- Aynı bilgisayarda iki kopya: ikincisi `127.0.0.1`. İnternet üzerinden IP ile oynamak için ev sahibi UDP 24566'yı açmalı (Steam'de gerekmez).

## Testler (başsız, Steam kapalı)
```
G=".../Godot_v4.7.2-stable_win64_console.exe"
export CF_PORT=24599   # kullanıcının açık oyunu 24566 tutabilir
"$G" --headless --fixed-fps 20 --path . -- --game=pool --net-host --net-auto --net-games=3 &
"$G" --headless --fixed-fps 20 --path . -- --net-join=127.0.0.1 --net-auto --net-games=3
# maç: ev sahibine --match=2 (3'te 2) ; snooker: ev sahibine --snooker --reds=6 ; kopma: --net-act=leave:3 ; ağdan pes: --net-act=concede:5
```
Her vuruşta iki taraf `NET_RESULT q=… hash=…` yazar; iki günlükte bu satırlar aynı olmalı, `NET_DRIFT` çıkmamalı.
Steam'i başsızda zorlamak: `CF_STEAM=1`; pencereli kopyada kapatmak: `CF_NOSTEAM=1`. `--shot`, `--selfplay`, `--net-*` argümanlarıyla Steam hiç açılmaz.
