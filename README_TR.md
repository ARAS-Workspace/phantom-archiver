<p align="center">
  <img src="https://raw.githubusercontent.com/ARAS-Workspace/phantom-archiver/press-kit/assets/phantom-archiver-app-icon.png" width="128" alt="Phantom-Archiver simgesi">
</p>

<p align="center">
  <a href="README.md">🇺🇸</a>&nbsp;&nbsp;<a href="README_TR.md">🇹🇷</a>
</p>

<h1 align="center">Phantom-Archiver</h1>

<p align="center">
  macOS için arşiv görüntüleyici ve oluşturucu. Arşivleri uygulamaya gömülü 7-Zip ile açar, çıkartır ve oluşturur.<br>
  Finder benzeri gezinme · Finder Hızlı Eylemleri · şifreli ve parçalı arşivler · 7-Zip'in okuduğu biçimler
</p>

<p align="center">
  <img src="https://raw.githubusercontent.com/ARAS-Workspace/phantom-archiver/press-kit/assets/phantom-archiver-hero-tr.png" alt="Phantom-Archiver'ın arşiv penceresi, açık ve koyu">
</p>

---

Phantom-Archiver bir arşivi Finder'ın bir klasörü gösterdiği gibi gösterir: içine girilen klasörler, Geri ve İleri, yol çubuğu, önizleme paneli, arama ve Quick Look, Finder'a sürüklenen öğeler. Arşivler açılır, çıkartılır, test edilir ve oluşturulur; bir arşiv yerinde hiç değiştirilmez.

7-Zip uygulamaya bir FFI katmanı üzerinden kütüphane olarak gömülüdür. Arşiv açmak, çıkartmak ve oluşturmak için ayrıca bir araç indirmek veya kurmak gerekmez. Sürümler Developer ID ile imzalı ve Apple tarafından onaylanmış (notarized) olarak gelir. Güncelleme denetimi bu deponun sürümlerini izler.

Sürümler `MAJOR.MINOR.PATCH` biçimindedir; her sürümün getirdikleri [CHANGELOG](CHANGELOG)'dadır.

## Gereksinimler

- macOS 15 (Sequoia) veya üzeri, Apple Silicon veya Intel
- RAR arşivi oluşturmak için RARLAB'ın `rar` aracı (aşağıdaki ipucuna bakın); RAR açmak ve çıkartmak için gerekmez

## Kurulum

| Mimari                      | Dosya                                   |
|-----------------------------|-----------------------------------------|
| Apple Silicon (M1/M2/M3/M4) | `Phantom-Archiver-<version>-arm64.dmg`  |
| Intel                       | `Phantom-Archiver-<version>-x86_64.dmg` |

1. Mimarinize uygun DMG dosyasını [Releases](https://github.com/ARAS-Workspace/phantom-archiver/releases/latest) sayfasından indirin
2. **Phantom-Archiver** uygulamasını **Applications** klasörüne sürükleyin
3. Bir kez açın; Finder Hızlı Eylemleri ilk açılışta kurulur ve Phantom-Archiver'ın hangi arşiv türlerini açacağı sorulur

> [!TIP]
> RAR arşivlerini açmak, çıkartmak ve test etmek için başka bir şey gerekmez; bunu uygulamanın içindeki 7-Zip yapar. RAR arşivi oluşturmak için RARLAB'ın ücretli "RAR for macOS" aracı gerekir (40 günlük deneme sürümü vardır). Lisansı araçla birlikte dağıtılmasına izin vermediği için Phantom-Archiver aracı ne içerir ne de indirir.
>
> Apple Silicon için "RAR for macOS ARM", Intel için "RAR for macOS x64" dosyasını [rarlab.com](https://www.rarlab.com/download.htm) adresinden indirin, sonra *Ayarlar… → RAR aracı → RAR Aracını Kur…* ile indirdiğiniz dosyayı gösterin. `/usr/local/bin/rar` veya `/opt/homebrew/bin/rar` konumundaki bir `rar` kendiliğinden bulunur.

## Diller

İngilizce ve Türkçe. *Ayarlar… → Dil* ile bir dil seçilene kadar uygulama sistemin tercih edilen dillerini izler; bunların dışındaki her dilde İngilizce kullanılır.

## Komut satırı kipleri

Finder Hızlı Eylemleri uygulamayı şöyle başlatır:

```bash
open -n -a /Applications/Phantom-Archiver.app --args --extract-here /path/archive.rar
```

| Bayrak                    | Finder'da                          | Etkisi                                                                     |
|---------------------------|------------------------------------|----------------------------------------------------------------------------|
| —                         | Phantom-Archiver ile Aç            | Arşivi bir pencerede açar                                                  |
| `--extract-here`          | Phantom-Archiver: Buraya Çıkart    | Arşivin yanına çıkartır                                                    |
| `--extract-folder`        | Phantom-Archiver: Klasöre Çıkart   | Arşivin adını taşıyan bir klasöre çıkartır                                 |
| `--extract-to`            | Phantom-Archiver • Şuraya Çıkart…  | Hedef klasörü bir kez sorar, sonra çıkartır                                |
| `--test`                  | Phantom-Archiver • Test Et         | Arşivi test eder ve sonucu bildirir                                        |
| `--compress`              | Phantom-Archiver • Hızlı Sıkıştır  | Ayarlar'daki varsayılan biçimde, pencere açmadan bir arşiv oluşturur       |
| `--compress-dialog`       | Phantom-Archiver ile Sıkıştır…     | Arşiv Oluştur penceresini açar                                             |
| `--set-default`           | —                                  | Phantom-Archiver'ı `.rar` dosyaları için varsayılan uygulama yapar         |
| `--install-quick-actions` | —                                  | Finder Hızlı Eylemlerini (yeniden) kurar                                   |

Bayraktan sonra birden çok dosya verilebilir. Parçalı bir arşivin (`.part1.rar`, `.7z.001` …) bütün parçaları verildiğinde set yine bir kez, ilk parçadan başlanarak işlenir.

## Üçüncü taraf yazılımlar

- **7-Zip** © Igor Pavlov. GNU LGPL 2.1 veya sonrası; RAR çözücü dosyaları unRAR lisans kısıtlamasıyla, bazı dosyalar BSD 3-clause, BSD 2-clause lisanslı ya da kamu malı. Uygulamaya, kütüphanenin kaynağının ve derleme betiklerinin yayımlandığı [ARAS-Workspace/7zip-lib](https://github.com/ARAS-Workspace/7zip-lib) fork'unda derlenen statik bir kütüphane olarak bağlanır; kütüphane değiştirilmiş bir derlemedir ve uygulama paketi onun lisansını `7zip-license.txt`, atıfta bulunduğu GNU LGPL 2.1'i `lgpl-2.1.txt` olarak ve neyin değiştirildiğini ve kaynağın nerede olduğunu anlatan [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES) dosyasını taşır. Ayrıntılar [Libraries/SevenZipKit/NOTICE](Libraries/SevenZipKit/NOTICE) dosyasındadır. Bkz. [7-zip.org](https://www.7-zip.org).
- **RAR / UNRAR** © Alexander Roshal, RARLAB. Phantom-Archiver RARLAB'ın araçlarını içermez: RAR arşivleri 7-Zip'in unRAR koduyla okunur, RAR oluşturmak kullanıcının kurduğu `rar`'ı çalıştırır. Bkz. [rarlab.com](https://www.rarlab.com).

Bu projelerin hiçbiri Phantom-Archiver ile bağlantılı değildir. "WinRAR" ve "RAR" sahiplerinin ticari markalarıdır.

## Yazar

**Rıza Emre ARAS** · [ARAS-Workspace](https://github.com/ARAS-Workspace)

## Lisans

Phantom-Archiver'ın kaynak kodu [MIT Lisansı](LICENSE) ile yayımlanmıştır.
