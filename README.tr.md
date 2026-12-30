<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/overview-mac-dark-tr.webp">
    <img alt="Mac'te Kulvar: toplam ve spora göre bu hafta, günleri ve yıllık mesafe" src="docs/images/overview-mac-tr.webp" width="900">
  </picture>
</p>

<h1 align="center">Kulvar</h1>

<p align="center">
  <b>Her branş, tek kulvar.</b><br>
  Garmin'deki koşu, bisiklet, yüzme ve kuvvet antrenmanlarını Mac'ine ve iPhone'una alıp toplamda ne ettiğini gösteren, ücretsiz ve açık kaynak uygulama.
</p>

<p align="center">
  <b><a href="https://bahattincinic.github.io/kulvar/tr/">Web sitesi</a></b> · <a href="README.md">English</a>
</p>

<p align="center">
  <img alt="iPhone'da özet" src="docs/images/overview-tr.webp" width="200">
  <img alt="Haritada eğime göre renklenen dağ sürüşü" src="docs/images/activity-tr.webp" width="200">
  <img alt="Yükselti, hız, nabız ve güç" src="docs/images/charts-tr.webp" width="200">
  <img alt="Bu yıl ve geçen yıl" src="docs/images/compare-tr.webp" width="200">
</p>

Kulvar'ın sunucusu da hesabı da yok. Uygulama Garmin'le senin anahtarınla konuşur ve her şeyi cihazında tutar.

## Neler yapar

- **Bu hafta:** Her sporun kendi kulvarı var. Çizgi, geçen hafta aynı gün nerede olduğunu gösterir; yani salı günü koca bir haftayla kıyaslanmaz. Önceki haftalara dön, bir güne dokunup antrenmanlarını, bir spora dokunup aktivitelerini aç.
- **Kendi özetin:** Hafta, branşlar, günler ve yıl baştan hazır. **Özet'i düzenle** ile form, hedefler, yarışlar, iki haftalık takvim, son 12 ay, haftalık hacim ve yeni rekorları ekle, sırala. Kulvar sistemin açık veya koyu görünümüne uyar, Ayarlar'dan sabitleyebilirsin.
- **Takvim:** Haftalar satır, günler sütun, haftanın toplamı yanında. **Aktiviteler → Takvim**'de tüm geçmiş. Liste ve takvim spora, tarihe, isim veya yere göre filtrelenir.
- **Hacim:** Haftalık, aylık, yıllık mesafe, süre, tırmanış ve antrenman sayısı.
- **Karşılaştırma:** İstediğin iki hafta, ay veya yıl yan yana. Biri henüz bitmediyse ikisi de aynı gün sayısında kesilir.
- **Form:** Kondisyon altı haftalık, yorgunluk bir haftalık antrenman yükü ortalaması. Form ikisinin farkı, yanında bugün ne anlama geldiğini söyleyen bir cümleyle. Garmin'in yük göndermediği eski aktiviteler nabız bölgelerinden veya süreden tahmin edilir; kaç tane olduğu ekranda yazar.
- **Rekorlar ve hedefler:** Her mesafede en iyi süre, her sürede en iyi güç, en uzun ve en çok tırmanışlı antrenmanlar; bu yıl ve geçen yılla yan yana. Hafta, ay veya yıl hedefleri **Plan** ekranında, tempo işaretiyle.
- **Yarışlar:** 5K'dan tam mesafe triatlona, hazırlandığın yarışlar ve o günden beklediklerin. Sıradaki yarış aynı ekranda geri sayar, bitince kaydına bağlanır.
- **Widget'lar:** Bu hafta, form, sıradaki yarış, hedefler ve yıl; ana ekranda, kilit ekranında veya Mac masaüstünde. Mac uygulaması ücretli Apple hesabıyla imzalanmadığı için macOS bunları her yerde göstermeyebilir. iOS, seçtiği anlarda Kulvar'ın arka planda senkronize olmasına da izin verir.
- **AI asistanınla konuş:** Mac uygulaması aynı zamanda bir [MCP](https://modelcontextprotocol.io) sunucusu. Ayarlar'da AI uygulamaları'nı aç, Claude, Claude Code, Codex, GitHub Copilot veya Cursor'u seç, Kulvar'ın gösterdiğini yapıştır. MCP Apps destekleyen uygulamalarda grafikler sohbetin içinde çıkar. Yalnızca okur, haritadaki konumları hiç paylaşmaz.
- **Aktivite:** Rota ve yükselti aynı eğim renklerini kullanır. Grafikte gezindikçe haritadaki nokta da ilerler. Bir tur seçince bütün grafiklerde ve haritada öne çıkar.
- **Efor analizi:** Önceki 90 günle karşılaştırmalı güç eğrisi, nabız ve güç bölgeleri, 40 dakikadan uzun antrenmanlarda nabız kayması. Yüzmede her havuz boyu.
- **Dışa aktarma ve yedek:** Her aktivite GPX veya orijinal FIT olarak kaydedilir. Mac'te **Ayarlar → Yedek**'ten bir klasör seçersen (iCloud Drive da olur) her orijinal dosya oraya kopyalanır; Kulvar oradan hiçbir şey silmez.
- **Senkronizasyon:** İlki tüm geçmişi alır, sonrakiler saniyeler sürer. Bağlantı koparsa bir dakika sonra kendiliğinden, kaldığı dosyadan devam eder. Kulvar açıkken saatte bir kendiliğinden de çalışır.

<p align="center">
  <img alt="Spora göre haftalık antrenman süresi" src="docs/images/volume-tr.webp" width="200">
  <img alt="Takvim görünümünde aktiviteler" src="docs/images/calendar-tr.webp" width="200">
  <img alt="Kondisyon, yorgunluk ve form" src="docs/images/form-tr.webp" width="200">
  <img alt="Kişisel rekorlar" src="docs/images/records-tr.webp" width="200">
</p>

## Mac'e kur

[DMG'yi indir](https://github.com/bahattincinic/kulvar/releases/latest/download/Kulvar.dmg), Kulvar'ı Uygulamalar'a sürükle. macOS 15 veya
üstü gerekir.

Apple onayı ücretli hesap istediği için Kulvar onaylı değil, bu yüzden macOS ilk açılışta engeller: **Sistem Ayarları → Gizlilik ve
Güvenlik**'te **Yine de Aç**'ı seç. Uygulama yeni sürümleri kendi bulur, imzasını doğrular ve sen onaylayınca kurar. Güncellemeden
sonra macOS, Anahtar Zinciri'ndeki anahtar için bir kez daha izin isteyebilir.

## Kendin derle

Güncel bir Xcode (geliştirme 27.3 ile yapılıyor) ve [XcodeGen](https://github.com/yonaskolb/XcodeGen) gerekir.

```bash
brew install xcodegen
xcodegen generate
open Kulvar.xcodeproj      # My Mac'i veya bir simülatörü seçip çalıştır
```

İlk açılışta [Garmin'in anahtar sayfasında](https://connect.garmin.com/app/settings/personalApiToken) bir anahtar oluşturup
yapıştır ya da demo veriyle gez. Garmin anahtarları en fazla bir yıl geçerlidir.

**iPhone için:** `Config/Local.xcconfig.example` dosyasını `Config/Local.xcconfig` olarak kopyala, takımını ve kendine ait bir
bundle ID yaz. Ücretsiz Apple hesabı yeter, ama uygulama 7 günde bir Xcode'dan yeniden kurulmak ister.

## Verilerin

- Anahtar, Anahtar Zinciri'nde saklanır ve yalnızca Garmin'e gönderilir.
- Aktiviteler cihazdaki bir SQLite dosyasında ve FIT klasöründe durur. Yedek klasörünü oraya koymadıkça iCloud'a
  hiçbir şey gitmez.
- Widget'lar rakamlarını, gelecek yarışlarını ve hedeflerini içeren küçük bir dosyayı okur. İçinde aktivite adı veya yeri yoktur.
- Mac uygulaması yeni sürüm için GitHub'a bakar. Ayarlar'dan kapatabilirsin.
- Haritalar Apple'dan gelir, bu yüzden Apple hangi bölgeye baktığını görür.
- Garmin, anahtarın yalnızca sahibi tarafından ve ticari olmayan amaçla kullanılmasına izin verir. Anahtarını paylaşma.

Testler, klasör düzeni ve mimari için [English README](README.md) ve [docs/architecture.md](docs/architecture.md).

Kulvar'ın Garmin ile bir bağı yoktur. Demo rotaları © OpenStreetMap katkıcıları.

## Lisans

[MIT](LICENSE)
