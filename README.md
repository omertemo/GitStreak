# GitStreak

GitHub katkı serisini (streak) masaüstünde gösteren SwiftUI paneli.

<p align="center">
  <img src="docs/widget.png" alt="GitStreak masaüstü widget'ı" width="370">
</p>

- macOS orta boy widget boyutunda (344×163 pt): seri sayacı, bugünün durumu, son 20 haftanın katkı ızgarası
- Bir günün üzerine gelince o günün katkı sayısı durum etiketinde görünür
- **Widget'a tıklayınca** ayrıntı penceresi açılır: izlenecek GitHub kullanıcı adı (boş = gh oturumu),
  tüm istatistikler (mevcut/en uzun seri, bu hafta/ay/yıl, son 20 hafta, tüm zamanlar, en iyi gün, en aktif gün) ve ayarlar
- Seçilen saatte bugün katkı yoksa "seri tehlikede" bildirimi (varsayılan 20:00)
- Sağ tık menüsü: Ayrıntılar, Yenile, profili aç, her zaman üstte, hatırlatma saati, girişte başlat, çık
- Sürükleyerek taşınır ve konumu hatırlanır; veri 15 dakikada bir yenilenir, son durum önbelleğe yazılır.

### Ayrıntı penceresi

Widget'a tıklayınca açılır: izlenecek kullanıcıyı değiştirme, tüm istatistikler ve ayarlar.

<p align="center">
  <img src="docs/details.png" alt="GitStreak ayrıntı penceresi" width="400">
</p>

## Kurulum

```bash
./scripts/build-app.sh        # build/GitStreak.app
open build/GitStreak.app
# kalıcı kurulum + girişte başlat:
ditto build/GitStreak.app /Applications/GitStreak.app
/Applications/GitStreak.app/Contents/MacOS/GitStreak --enable-login-item   # kapatmak: --disable-login-item
open /Applications/GitStreak.app
```

Güncelleme: uygulamayı sağ tık menüsünden kapat, `./scripts/build-app.sh` çalıştır ve `ditto` ile yeniden kopyala.

Token sırası: `GITHUB_TOKEN` → `~/.config/gitstreak/token` → `gh auth token`.
`gh auth login` yapılmışsa ek bir ayar gerekmez.

Önizleme (gerçek veriyle PNG): `.build/debug/GitStreak --snapshot out.png [--light] [--details]`

## Derleme notları (Xcode'suz, yalnız Command Line Tools)

- `swift build` varsayılan derleme sistemi bu ortamda "Unknown error parsing property list" hatası veriyor, bu yüzden `--build-system native` kullanılıyor.
- SDK'daki SwiftUI `@State` makrosunun eklentisi CLT'de yok. View durumunu `@State` yerine `Store`'da (`@Published`) tutun.

## Lisans

MIT, ayrıntılar için [LICENSE](LICENSE).
