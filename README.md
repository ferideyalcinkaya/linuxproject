# İzin Denetçisi (izin-denetci)

**Pardus için dosya izin denetim ve düzeltme aracı**

BLM0365 Linux Araçları ve Kabuk Programlama, 2026-2027 Güz Dönemi Projesi
Seçilen modül: **3.7 Dosya İzin Denetçisi**

📺 **Tanıtım videosu:** [YouTube bağlantısı](https://www.youtube.com/watch?v=gJL1v_DNkew)

---

## İçindekiler

1. [Proje Hakkında](#proje-hakkında)
2. [Özellikler](#özellikler)
3. [Bağımlılıklar](#bağımlılıklar)
4. [Kurulum](#kurulum)
5. [Kullanım Kılavuzu](#kullanım-kılavuzu)
   - [GUI (YAD)](#1-grafik-arayüz-gui--yad)
   - [TUI (whiptail)](#2-terminal-arayüzü-tui--whiptail)
   - [CLI](#3-komut-satırı-kipi-cli)
6. [Cron ile Otomatik Rapor](#cron-ile-otomatik-rapor)
7. [Ayar Dosyası](#ayar-dosyası)
8. [Log ve Raporlar](#log-ve-raporlar)
9. [Zorunlu Özellikler Tablosu](#zorunlu-özellikler-tablosu)
10. [Dosya Yapısı](#dosya-yapısı)

---

## Proje Hakkında

Linux'ta yanlış ayarlanmış dosya izinleri ciddi güvenlik açıklarına yol açabilir.
Herkesin yazabildiği bir dosyayı başkası değiştirebilir. Sahibi silinen bir
kullanıcının dosyaları sahipsiz kalabilir. Unutulan bir betik çalıştırılabilir
durumda kalabilir.

**İzin Denetçisi**, bir dizin ağacını tarayarak bu tür riskli dosyaları bulur,
izinleri düzeltir ve sonuçları raporlar. Taramayı, izin değiştirmeyi ve raporlamayı
Bash betiğinin kendisi yapar (`find`, `chmod`, `chown`, `awk`, `grep`...). Üç arayüz
(GUI, TUI ve CLI) **aynı fonksiyonları** çağırır, aynı iş için kod tekrar yazılmaz.

## Özellikler

**Modülün asgari maddeleri**

- ✅ Herkese yazılabilir (world-writable) dosyaları bulma. Yapışkan bitli dizinler (örn. `/tmp`) güvenli sayılır.
- ✅ Sahibi veya grubu sistemde kayıtlı olmayan dosyaları bulma
- ✅ Çalıştırma izni olan betikleri bulma (uzantıya veya `#!` satırına göre)
- ✅ Seçilen dosyaların izinlerini (`chmod`) ve sahibini (`chown`) değiştirme
- ✅ Bir dizine izin şablonu uygulama (dizinler 755, dosyalar 644)
- ✅ Riskli dosyaların listesini içeren tarihli rapor

**Ek özellikler**

- 🔍 Şablon uygulamadan önce **önizleme**: hangi dosyanın izni neyden neye değişecek, önce gösterilir ve onay istenir.
- 🛡️ **Sistem dizini koruması**: `/etc`, `/usr`, `/boot`, `~/.ssh` gibi dizinlere şablon uygulanmaz.
- 🩹 **Riskli dosyaları tek ekrandan düzeltme**: GUI ve TUI'de bulunan dosyalar listelenir, seçilenlere önerilen izin uygulanır.
- 📊 Raporda **özet istatistik**: toplam kayıt, farklı riskli dosya sayısı, en çok riskli dosyası olan ilk 5 sahip.
- 🚫 Taramada atlanacak dizinler (`.git`, `node_modules`...) ayar dosyasından seçilebilir.
- 🎨 Mor tonlarında özel GUI teması ve TUI renkleri.

## Bağımlılıklar

| Paket | Ne için | Pardus'ta kurulum |
|-------|---------|-------------------|
| `bash` (4.0+) | Betiğin kendisi | Kurulu gelir |
| `findutils`, `coreutils`, `gawk`, `grep`, `sed` | Tarama ve raporlama | Kurulu gelir |
| `yad` | Grafik arayüz (GUI) | `sudo apt install yad` |
| `whiptail` | Terminal arayüzü (TUI) | `sudo apt install whiptail` |
| `cron` | Otomatik rapor zamanlama | `sudo apt install cron` |

Eksik bir bağımlılık varsa araç çalışmayı durdurur ve hangi paketin nasıl kurulacağını söyler.

## Kurulum

```bash
# 1. Bağımlılıkları kurun
sudo apt update
sudo apt install yad whiptail cron git

# 2. Depoyu indirin
git clone https://github.com/ferideyalcinkaya/linuxproject.git
cd linuxproject

# 3. Betiğe çalıştırma izni verin
chmod +x izin-denetci.sh

# 4. Çalıştığını deneyin
./izin-denetci.sh --yardim
```

> Araç PARDUS üzerinde test edilmiştir. İlk çalıştırmada log ve rapor dizini
> (`~/.local/share/izin-denetci/`) kendiliğinden oluşturulur.

## Kullanım Kılavuzu

Çalışma kipi ilk parametreyle seçilir:

| Kip | Araç | Komut |
|-----|------|-------|
| GUI | YAD | `./izin-denetci.sh --gui` |
| TUI | whiptail | `./izin-denetci.sh --tui` |
| CLI | — | `./izin-denetci.sh --rapor`, `--tara`, `--sablon` ... |

### 1. Grafik Arayüz (GUI / YAD)

```bash
./izin-denetci.sh --gui
```

![GUI ana pencere](gui-ana-menu.png)

Ana pencereden şu işlemler seçilebilir:

- **Tarama:** Dizin ve tarama türü seçilir, sonuçlar listelenir.

  ![GUI tarama](gui-tarama.png)

- **Riskli dosyaları düzelt:** Bulunan dosyalar onay kutularıyla listelenir, seçilenlere önerilen izin uygulanır.

  ![GUI düzeltme](gui-duzelt.png)

- **İzin / sahip değiştir:** Dosya seçilir, yeni izin (örn. `644`) veya sahip (örn. `ali:ogrenci`) girilir.
- **Şablon uygula:** Önce değişecek dosyalar gösterilir, onaydan sonra uygulanır.

- **Rapor, log ve cron:** Rapor üretilir ve gösterilir, log izlenir, otomatik rapor zamanlanır veya kaldırılır.

### 2. Terminal Arayüzü (TUI / whiptail)

```bash
./izin-denetci.sh --tui
```

![TUI ana menü](tui-ana-menu.png)

TUI, GUI ile aynı işlevleri menüler üzerinden sunar. Grafik oturumu olmayan
sunucularda veya SSH bağlantısında kullanılabilir.

![TUI tarama sonucu](tui-tarama.png)

Herkese yazılabilir dosyalar onay kutularıyla seçilip düzeltilebilir:

![TUI düzeltme](tui-duzelt.png)

İzin şablonu uygulanmadan önce değişecek izinler önizlenir:

![TUI şablon önizleme](tui-sablon.png)

### 3. Komut Satırı Kipi (CLI)

Hiçbir pencere açmadan, parametrelerle çalışır. Cron bu kipi kullanır.

```bash
./izin-denetci.sh --tara                     # Tüm taramalar, HEDEF_DIZIN üzerinde
./izin-denetci.sh --tara yazilabilir ~/proje # Yalnızca herkese yazılabilir dosyalar
./izin-denetci.sh --tara sahipsiz /srv       # Sahipsiz dosyalar
./izin-denetci.sh --tara betik ~/            # Çalıştırılabilir betikler

./izin-denetci.sh --izin 644 a.txt b.txt     # İzin değiştir
sudo ./izin-denetci.sh --sahip ali:ogrenci a.txt  # Sahip değiştir (root gerekir)

./izin-denetci.sh --sablon ~/proje --onizle  # Şablonla neyin değişeceğini göster
./izin-denetci.sh --sablon ~/proje           # Onay sorarak uygula
./izin-denetci.sh --sablon ~/proje --evet    # Onaysız uygula

./izin-denetci.sh --rapor                    # HEDEF_DIZIN için rapor üret
./izin-denetci.sh --rapor ~/Belgeler         # Belirtilen dizin için rapor
./izin-denetci.sh --yardim                   # Tüm seçenekler
```

![CLI örnek çıktı](cli-tara.png)

**Örnek tarama çıktısı:**

```
=== Herkese yazılabilir dosyalar ===
777 feride /home/feride/deneme/x
(1 öğe)

=== Sahibi veya grubu olmayan dosyalar ===
Bulunamadı.

=== Çalıştırma izni olan betikler ===
755 feride /home/feride/deneme/s.sh
(1 öğe)
```

## Cron ile Otomatik Rapor

```bash
./izin-denetci.sh --cron-ekle                  # Ayardaki CRON_ZAMANI ile (varsayılan 02:30)
./izin-denetci.sh --cron-ekle "0 9 * * 1" ~/   # Her pazartesi 09:00
./izin-denetci.sh --cron-ekle @daily           # Günde bir kez
./izin-denetci.sh --cron-durum                 # Zamanlanmış görevi göster
./izin-denetci.sh --cron-kaldir                # Görevi kaldır
```

Araç crontab'a yalnızca kendi satırını ekler ve siler. Bu satır bir işaretle
tanınır, kullanıcının diğer cron görevlerine dokunulmaz. Cron zamanı
eklenmeden önce biçim olarak denetlenir.

## Ayar Dosyası

Ayarlar `ayarlar.conf` dosyasından okunur. Her değer ortam değişkeniyle de ezilebilir:

```bash
HEDEF_DIZIN=/srv/paylasim ./izin-denetci.sh --rapor
```

| Ayar | Varsayılan | Açıklama |
|------|------------|----------|
| `HEDEF_DIZIN` | `$HOME` | Taranacak dizin |
| `SABLON_DIZIN_IZNI` | `755` | Şablonda dizinlere verilecek izin |
| `SABLON_DOSYA_IZNI` | `644` | Şablonda dosyalara verilecek izin |
| `RAPOR_DIZINI` | `~/.local/share/izin-denetci/raporlar` | Raporların yeri |
| `LOG_DOSYASI` | `~/.local/share/izin-denetci/izin-denetci.log` | Log dosyası |
| `HARIC_DIZINLER` | `.git proc sys node_modules .cache` | Taramada atlanan dizinler (dizi) |
| `BETIK_UZANTILARI` | `sh bash py pl` | Betik sayılan uzantılar (dizi) |
| `CRON_ZAMANI` | `30 2 * * *` | Otomatik rapor zamanı |

## Log ve Raporlar

- **Log:** `~/.local/share/izin-denetci/izin-denetci.log`. Her işlem ve hata tarihle yazılır:
  ```
  [2026-12-20 11:52:46] [BILGI] Rapor oluşturuldu (2 riskli öğe): .../rapor_2026-12-20_11-52-46.txt
  [2026-12-20 11:52:46] [HATA] Geçersiz parametre: --bogus (seçenekler için: --yardim)
  ```
- **Rapor:** `~/.local/share/izin-denetci/raporlar/rapor_YYYY-AA-GG_SS-DD-ss.txt`.
  Rapor üç taramanın sonuçlarını ve özet istatistiği içerir.

## Zorunlu Özellikler Tablosu

Tüm satır numaraları `izin-denetci.sh` dosyasına aittir (aksi belirtilmedikçe).

| No | Özellik | Dosya | Satır | Açıklama |
|----|---------|-------|-------|----------|
| 1 | Üç çalışma kipi | `izin-denetci.sh` | 1564-1616 | `ana()` içindeki `case`: `--gui` → `gui_ana_menu` (1491), `--tui` → `tui_ana_menu` (1034), diğer seçenekler CLI (1574-1610). |
| 2 | Cron ile zamanlama | `izin-denetci.sh` | 574-602, 608-631, 637-650 | `cron_ekle`, `cron_kaldir` ve `cron_durum` fonksiyonları. Crontab güncellemesi 594. |
| 3 | Günlük (log) tutma | `izin-denetci.sh` | 17-23, 102, 227, 275 | `log_yaz` tarihle `>>` ile yazar (22). `find`, `chmod` ve `chown` hataları `2>>` ile log dosyasına gider. |
| 4 | Fonksiyonlar | `izin-denetci.sh` | 17, 120, 136, 171, 203, 243, 327, 452 ... | 63 fonksiyon: `log_yaz`, `tara_herkese_yazilabilir`, `tara_sahipsiz`, `izin_degistir`, `sablon_uygula`, `rapor_uret` vb. |
| 5 | Koşul ve döngüler | `izin-denetci.sh` | `if` 39, 48; `case` 339, 1567; `for` 96, 159; `while` 179, 1000 | `case` parametre seçiminde, `for` dizi elemanlarında, `while` `find` çıktısını okumada kullanılır. |
| 6 | Dizi | `ayarlar.conf`, `izin-denetci.sh` | conf: 21, 25; sh: 92-102, 456 | `HARIC_DIZINLER` ve `BETIK_UZANTILARI` dizileri, `find` için `atla` dizisi, raporda `basliklar` dizisi. |
| 7 | Pipe zinciri | `izin-denetci.sh` | 510-511 | `grep -E \| awk \| sort \| uniq -c \| sort -rn \| head -5`: en çok riskli dosyası olan sahipler. |
| 8 | Düzenli ifade | `izin-denetci.sh` | 510, 644, 1414; `=~` 192, 296-299 | `grep -E '^[0-7]{3,4} '`, `sed -E` ile cron zamanı ayıklama, `awk` ile UID süzme. |
| 9 | Ayarlar | `ayarlar.conf`, `izin-denetci.sh` | sh: 10, 38-45 | `ayarlar.conf` dosyası `source` ile okunur. Değerler `${DEGISKEN:-varsayılan}` biçiminde ortam değişkeniyle ezilebilir. |
| 10 | Hata kontrolü | `izin-denetci.sh` | bkz. açıklama | **Eksik bağımlılık:** 538 (crontab), 710 (whiptail), 1112 (yad). **Yetkisiz çalıştırma:** 249 (`EUID`). **Hatalı girdi:** 191-196 (izin biçimi), 252 (sahip biçimi), 549-557 (cron zamanı), 1611-1614 (geçersiz parametre). **Çıkış kodları:** 102, 227, 513, 594. |

## Dosya Yapısı

```
linuxproject/
├── izin-denetci.sh       # Ana betik (tüm işlevler + GUI + TUI + CLI)
├── ayarlar.conf          # Ayar dosyası
├── *.png                 # README'deki ekran görüntüleri
├── .gitignore
└── README.md             # Bu dosya
```

## Geliştirici

Feride Yalçınkaya, BLM0365 Linux Araçları ve Kabuk Programlama, 2026-2027 Güz
