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
- [ ] Çalıştırma izni olan betikleri bulma
- [ ] Seçilen dosyaların izinlerini ve sahibini değiştirme (`chmod`, `chown`)
- [ ] Bir dizine izin şablonu uygulama (dizinler 755, dosyalar 644)
- [ ] Riskli dosyaların listesini içeren rapor üretme
- [ ] Raporu cron ile otomatik zamanlama
- [ ] Yapılan işlemlerin tarihli log kaydı

## Çalışma Kipleri

| Kip | Araç | Kullanım |
|-----|------|----------|
| GUI | Zenity | `./izin-denetci.sh --gui` |
| TUI | whiptail | `./izin-denetci.sh --tui` |
| CLI | — | `./izin-denetci.sh --rapor` |

## Geliştirme Durumu

🚧 Proje geliştirme aşamasındadır. Kurulum adımları, kullanım kılavuzu, ekran
görüntüleri ve tanıtım videosu proje tamamlandığında bu sayfaya eklenecektir.

## Dosya Yapısı

```
linuxproject/
├── izin-denetci.sh   # Ana betik
├── ayarlar.conf      # Ayar dosyası
└── README.md         # Bu dosya
```
