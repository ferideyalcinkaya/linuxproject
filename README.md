# İzin Denetçisi (izin-denetci)

**Pardus için dosya izin denetim ve düzeltme aracı**

BLM0365 Linux Araçları ve Kabuk Programlama dersi, 2026-2027 Güz dönemi projesi
Seçilen modül: **3.7 Dosya İzin Denetçisi**

---

## Proje Hakkında

Linux'ta yanlış ayarlanmış dosya izinleri ciddi güvenlik açıklarına yol açabilir.
Herkesin yazabildiği bir dosya başkası tarafından değiştirilebilir, sahibi silinmiş
bir dosya sahipsiz kalabilir, unutulan bir betik çalıştırılabilir durumda kalabilir.

**İzin Denetçisi**, bir dizin ağacını tarayarak bu tür riskli dosyaları bulan,
izinleri düzelten ve sonuçları raporlayan bir Bash aracıdır. Aracın tüm işlevleri
tek bir betikte toplanır; üç farklı arayüz aynı fonksiyonları kullanır.

## Planlanan Özellikler

- [x] Herkese yazılabilir (world-writable) dosyaları bulma
- [x] Sahibi veya grubu olmayan dosyaları bulma
- [x] Çalıştırma izni olan betikleri bulma
- [x] Seçilen dosyaların izinlerini ve sahibini değiştirme (`chmod`, `chown`)
- [x] Bir dizine izin şablonu uygulama (dizinler 755, dosyalar 644)
- [x] Riskli dosyaların listesini içeren rapor üretme
- [x] Raporu cron ile otomatik zamanlama
- [x] Yapılan işlemlerin tarihli log kaydı

## Çalışma Kipleri

| Kip | Araç | Kullanım |
|-----|------|----------|
| GUI | Zenity | `./izin-denetci.sh --gui` |
| TUI | whiptail | `./izin-denetci.sh --tui` |
| CLI | — | `./izin-denetci.sh --rapor` |

## Geliştirme Durumu

🚧 Proje geliştirme aşamasındadır. Kurulum adımları, kullanım kılavuzu, ekran
görüntüleri ve tanıtım videosu proje tamamlandığında bu sayfaya eklenecektir.

## Komut Satırı (CLI) Kullanımı

```bash
./izin-denetci.sh --rapor                  # HEDEF_DIZIN için rapor üretir
./izin-denetci.sh --rapor ~/Belgeler       # Belirtilen dizin için rapor
./izin-denetci.sh --cron-ekle "30 2 * * *" # Her gece 02:30'da otomatik rapor
./izin-denetci.sh --cron-durum             # Zamanlanmış görevi gösterir
./izin-denetci.sh --cron-kaldir            # Zamanlanmış görevi kaldırır
./izin-denetci.sh --yardim                 # Tüm seçenekler
```

Raporlar `~/.local/share/izin-denetci/raporlar/` dizinine tarihli adla kaydedilir.
Yapılan işlemler ve hatalar `~/.local/share/izin-denetci/izin-denetci.log` dosyasına yazılır.
Bu yollar ve varsayılan cron zamanı `ayarlar.conf` dosyasından değiştirilebilir.

## Dosya Yapısı

```
linuxproject/
├── izin-denetci.sh   # Ana betik
├── ayarlar.conf      # Ayar dosyası
└── README.md         # Bu dosya
```
