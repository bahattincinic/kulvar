<p align="center">
  <img alt="Mac'te Kulvar: spora göre bu hafta, yılın gidişi ve iki haftalık takvim" src="docs/images/overview-mac-tr.webp" width="900">
</p>

<h1 align="center">Kulvar</h1>

<p align="center">
  <b>Antrenmanların, kulvar kulvar.</b><br>
  Garmin aktivitelerini kendi Mac'ine ve iPhone'una al, toplamda ne ettiğini gör.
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

- **Bu hafta:** Her sporun kendi kulvarı var. Çizgi, geçen hafta aynı gün nerede olduğunu gösterir; yani salı günü koca bir haftayla kıyaslanmaz.
- **Takvim:** Haftalar satır, günler sütun, haftanın toplamı yanında. Özet'te bu hafta ve geçen hafta, **Aktiviteler → Takvim**'de tüm geçmiş.
- **Hacim:** Haftalık, aylık, yıllık mesafe, süre, tırmanış ve antrenman sayısı.
- **Karşılaştırma:** İstediğin iki hafta, ay veya yıl yan yana. Biri henüz bitmediyse ikisi de aynı gün sayısında kesilir.
- **Aktivite:** Rota ve yükselti aynı eğim renklerini kullanır. Grafikte gezindikçe haritadaki nokta da ilerler. Saat kaydettiyse tempo, nabız, güç, turlar, nabız bölgeleri ve havuz boyları da var.
- **Senkronizasyon:** İlki tüm geçmişi alır, sonrakiler saniyeler sürer. Yarıda kalırsa kaldığı yerden devam eder.

<p align="center">
  <img alt="Spora göre haftalık antrenman süresi" src="docs/images/volume-tr.webp" width="260">
  <img alt="Takvim görünümünde aktiviteler" src="docs/images/calendar-tr.webp" width="260">
</p>

## Başlangıç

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
- Aktiviteler cihazdaki bir SQLite dosyasında ve FIT klasöründe durur. iCloud'a hiçbir şey gitmez.
- Haritalar Apple'dan gelir, bu yüzden Apple hangi bölgeye baktığını görür.
- Garmin, anahtarın yalnızca sahibi tarafından ve ticari olmayan amaçla kullanılmasına izin verir. Anahtarını paylaşma.

Testler, klasör düzeni ve mimari için [English README](README.md) ve [docs/architecture.md](docs/architecture.md).

Kulvar'ın Garmin ile bir bağı yoktur. Demo rotaları © OpenStreetMap katkıcıları.

## Lisans

[MIT](LICENSE)
