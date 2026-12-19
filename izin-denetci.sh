#!/usr/bin/env bash
#
# izin-denetci.sh - Pardus için dosya izin denetçisi
# Kullanım: ./izin-denetci.sh [--gui | --tui | --tara | --izin | --sahip |
#           --sablon | --rapor | --cron-ekle | --cron-kaldir | --cron-durum | --yardim]
#

# Betiğin bulunduğu dizin (ayar dosyası da burada aranır)
BETIK_DIZINI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AYAR_DOSYASI="${AYAR_DOSYASI:-$BETIK_DIZINI/ayarlar.conf}"

# ---------------------------------------------------------------
# log_yaz SEVIYE MESAJ
#   İşlemleri tarih bilgisiyle log dosyasına ekler (>>).
#   SEVIYE: BILGI, UYARI veya HATA
# ---------------------------------------------------------------
log_yaz() {
    local seviye="$1"
    shift
    local zaman
    zaman="$(date '+%Y-%m-%d %H:%M:%S')"
    echo "[$zaman] [$seviye] $*" >> "$LOG_DOSYASI"
}

# ---------------------------------------------------------------
# hata_ver MESAJ
#   Hatayı hem ekrana (stderr) hem log dosyasına yazar.
# ---------------------------------------------------------------
hata_ver() {
    echo "HATA: $*" >&2
    log_yaz "HATA" "$*"
}

# ---------------------------------------------------------------
# ayarlari_yukle
#   ayarlar.conf dosyasını okur, log ve rapor dizinlerini hazırlar.
# ---------------------------------------------------------------
ayarlari_yukle() {
    if [ ! -f "$AYAR_DOSYASI" ]; then
        echo "HATA: Ayar dosyası bulunamadı: $AYAR_DOSYASI" >&2
        exit 1
    fi

    # shellcheck source=ayarlar.conf
    source "$AYAR_DOSYASI"

    # Log ve rapor dizinleri yoksa oluştur; oluşturulamazsa dur
    if ! mkdir -p "$(dirname "$LOG_DOSYASI")" "$RAPOR_DIZINI" 2>/dev/null; then
        echo "HATA: Log/rapor dizini oluşturulamadı. Yazma izniniz var mı?" >&2
        exit 1
    fi

    # Log dosyası yazılabilir değilse (örn. sahibi root ise) baştan dur.
    # Yoksa "2>> log" kullanan find ve chmod komutları hiç çalışmaz.
    if ! { : >> "$LOG_DOSYASI"; } 2>/dev/null; then
        echo "HATA: Log dosyasına yazılamıyor: $LOG_DOSYASI" >&2
        echo "Dosyanın sahibini ve iznini denetleyin: ls -l \"$LOG_DOSYASI\"" >&2
        exit 1
    fi

    log_yaz "BILGI" "Ayarlar yüklendi ($AYAR_DOSYASI), hedef dizin: $HEDEF_DIZIN"
}

# ---------------------------------------------------------------
# dizin_kontrol DIZIN
#   Taranacak dizinin var olduğunu ve okunabildiğini denetler.
# ---------------------------------------------------------------
dizin_kontrol() {
    local dizin="$1"
    if [ -z "$dizin" ]; then
        hata_ver "Dizin belirtilmedi."
        return 1
    elif [ ! -d "$dizin" ]; then
        hata_ver "Dizin bulunamadı: $dizin"
        return 1
    elif [ ! -r "$dizin" ]; then
        hata_ver "Dizini okuma izniniz yok: $dizin"
        return 1
    fi
    return 0
}

# ---------------------------------------------------------------
# find_calistir DIZIN [find ifadeleri...]
#   HARIC_DIZINLER dizisindeki dizinleri atlayarak find çalıştırır.
#   Erişilemeyen alt dizinlerin hataları log dosyasına gider (2>>);
#   tarama başarısız sayılmaz, kullanıcıya uyarı verilir.
# ---------------------------------------------------------------
find_calistir() {
    local dizin="$1"
    shift
    local atla=()
    local ad kod=0

    # Dizideki her ad için "-name AD -o" parçası ekle
    for ad in "${HARIC_DIZINLER[@]}"; do
        atla+=(-name "$ad" -o)
    done

    if [ ${#atla[@]} -gt 0 ]; then
        unset 'atla[${#atla[@]}-1]'          # sondaki fazla -o'yu sil
        find "$dizin" -type d \( "${atla[@]}" \) -prune -o "$@" 2>> "$LOG_DOSYASI" || kod=$?
    else
        find "$dizin" "$@" 2>> "$LOG_DOSYASI" || kod=$?
    fi

    # find, tek bir alt dizini okuyamasa bile 0 dışında kod döndürür
    if [ "$kod" -ne 0 ]; then
        echo "UYARI: Bazı dizinler okunamadı, sonuç eksik olabilir. Ayrıntı: $LOG_DOSYASI" >&2
        log_yaz "UYARI" "Tarama eksik olabilir (find çıkış kodu: $kod): $dizin"
    fi
    return 0
}

# ---------------------------------------------------------------
# tara_herkese_yazilabilir DIZIN
#   Herkesin yazabildiği (o+w) dosya ve dizinleri listeler.
#   Çıktı biçimi: IZIN SAHIP YOL
# ---------------------------------------------------------------
tara_herkese_yazilabilir() {
    local dizin="${1:-$HEDEF_DIZIN}"
    dizin_kontrol "$dizin" || return 1

    log_yaz "BILGI" "Herkese yazılabilir dosya taraması: $dizin"
    # Yapışkan bitli (sticky, örn. /tmp) dizinler güvenli sayılır, atlanır
    find_calistir "$dizin" -perm -0002 ! \( -type d -perm -1000 \) \
        ! -type l -printf '%m %u %p\n'
}

# ---------------------------------------------------------------
# tara_sahipsiz DIZIN
#   Sahibi veya grubu sistemde kayıtlı olmayan dosyaları listeler.
#   (Örn. silinen bir kullanıcıdan geriye kalan dosyalar.)
#   Çıktı biçimi: IZIN SAHIP:GRUP YOL  (kayıtsız olanlar sayı görünür)
# ---------------------------------------------------------------
tara_sahipsiz() {
    local dizin="${1:-$HEDEF_DIZIN}"
    dizin_kontrol "$dizin" || return 1

    log_yaz "BILGI" "Sahipsiz dosya taraması: $dizin"
    find_calistir "$dizin" \( -nouser -o -nogroup \) -printf '%m %u:%g %p\n'
}

# ---------------------------------------------------------------
# betik_mi DOSYA
#   Dosya "#!" ile başlıyorsa veya uzantısı BETIK_UZANTILARI
#   dizisindeyse 0 (evet), değilse 1 (hayır) döndürür.
# ---------------------------------------------------------------
betik_mi() {
    local dosya="$1"
    local ilk_iki="" uzanti

    # Okuma izni yoksa yalnızca uzantıya bakılır
    if [ -r "$dosya" ]; then
        IFS= read -r -n 2 ilk_iki < "$dosya"
        [ "$ilk_iki" = "#!" ] && return 0
    fi

    for uzanti in "${BETIK_UZANTILARI[@]}"; do
        [[ "$dosya" == *."$uzanti" ]] && return 0
    done
    return 1
}

# ---------------------------------------------------------------
# tara_calistirilabilir_betikler DIZIN
#   Çalıştırma izni olan betikleri listeler. Derlenmiş programlar
#   betik olmadığı için listeye girmez.
#   Çıktı biçimi: IZIN SAHIP YOL
# ---------------------------------------------------------------
tara_calistirilabilir_betikler() {
    local dizin="${1:-$HEDEF_DIZIN}"
    local satir
    dizin_kontrol "$dizin" || return 1

    log_yaz "BILGI" "Çalıştırılabilir betik taraması: $dizin"
    # -perm /111: sahip, grup veya diğerlerinden en az birinde x izni var
    find_calistir "$dizin" -type f -perm /111 -printf '%m %u %p\0' |
        while IFS= read -r -d '' satir; do
            # İlk iki alanı (izin ve sahip) atınca dosya yolu kalır
            if betik_mi "${satir#* * }"; then
                printf '%s\n' "$satir"
            fi
        done
}

# ---------------------------------------------------------------
# izin_gecerli_mi IZIN
#   İznin 3 veya 4 haneli sekizlik sayı olduğunu denetler (644, 1777).
# ---------------------------------------------------------------
izin_gecerli_mi() {
    if [[ ! "$1" =~ ^[0-7]{3,4}$ ]]; then
        hata_ver "Geçersiz izin: '$1' (örnek: 644, 755)"
        return 1
    fi
}

# ---------------------------------------------------------------
# izin_degistir IZIN DOSYA...
#   Verilen dosyaların iznini chmod ile değiştirir.
#   Bir dosyada hata olsa da kalanlara devam eder, sonunda 1 döndürür.
# ---------------------------------------------------------------
izin_degistir() {
    local izin="$1"
    shift
    local dosya eski sonuc=0

    izin_gecerli_mi "$izin" || return 1
    if [ $# -eq 0 ]; then
        hata_ver "İzni değiştirilecek dosya seçilmedi."
        return 1
    fi

    for dosya in "$@"; do
        # chmod bağlantının kendisini değil hedefini değiştirir, bu yüzden atla
        if [ -L "$dosya" ]; then
            hata_ver "Sembolik bağlantı atlandı: $dosya"
            sonuc=1
            continue
        elif [ ! -e "$dosya" ]; then
            hata_ver "Dosya bulunamadı: $dosya"
            sonuc=1
            continue
        fi

        eski="$(stat -c '%a' -- "$dosya")"
        if chmod -- "$izin" "$dosya" 2>> "$LOG_DOSYASI"; then
            echo "$eski -> $izin  $dosya"
            log_yaz "BILGI" "İzin değişti: $eski -> $izin $dosya"
        else
            hata_ver "İzin değiştirilemedi (yetkiniz var mı?): $dosya"
            sonuc=1
        fi
    done
    return "$sonuc"
}

# ---------------------------------------------------------------
# sahip_degistir SAHIP[:GRUP] DOSYA...
#   Verilen dosyaların sahibini (ve istenirse grubunu) değiştirir.
#   chown yönetici yetkisi ister.
# ---------------------------------------------------------------
sahip_degistir() {
    local yeni="$1"
    shift
    local kullanici="${yeni%%:*}"
    local dosya eski sonuc=0

    if [ "$EUID" -ne 0 ]; then
        hata_ver "Sahip değiştirmek için yönetici yetkisi gerekir (sudo ile çalıştırın)."
        return 1
    elif [[ ! "$yeni" =~ ^[^:]+(:[^:]+)?$ ]]; then
        hata_ver "Geçersiz sahip: '$yeni' (örnek: ali veya ali:ogrenci)"
        return 1
    elif ! getent passwd "$kullanici" > /dev/null; then
        hata_ver "Kullanıcı bulunamadı: $kullanici"
        return 1
    elif [[ "$yeni" == *:* ]] && ! getent group "${yeni#*:}" > /dev/null; then
        hata_ver "Grup bulunamadı: ${yeni#*:}"
        return 1
    elif [ $# -eq 0 ]; then
        hata_ver "Sahibi değiştirilecek dosya seçilmedi."
        return 1
    fi

    for dosya in "$@"; do
        if [ ! -e "$dosya" ] && [ ! -L "$dosya" ]; then
            hata_ver "Dosya bulunamadı: $dosya"
            sonuc=1
            continue
        fi

        eski="$(stat -c '%U:%G' -- "$dosya")"
        # -h: sembolik bağlantıysa hedefini değil bağlantının kendisini değiştir
        if chown -h -- "$yeni" "$dosya" 2>> "$LOG_DOSYASI"; then
            echo "$eski -> $yeni  $dosya"
            log_yaz "BILGI" "Sahip değişti: $eski -> $yeni $dosya"
        else
            hata_ver "Sahip değiştirilemedi: $dosya"
            sonuc=1
        fi
    done
    return "$sonuc"
}

# ---------------------------------------------------------------
# sablon_dizini_uygun_mu DIZIN
#   Şablonun zarar vereceği yerleri reddeder: sistem dizinleri,
#   ev dizininin kökü (içinde .ssh vardır) ve anahtar dizinleri.
# ---------------------------------------------------------------
sablon_dizini_uygun_mu() {
    local tam_yol
    dizin_kontrol "$1" || return 1
    tam_yol="$(realpath -- "$1")" || return 1

    if [[ "$tam_yol" =~ ^/(etc|usr|boot|dev|proc|sys|run|bin|sbin|lib[^/]*)(/|$) ]] ||
       [[ "$tam_yol" =~ ^/(var|opt|srv|root|tmp)?$ ]] ||
       [[ "$tam_yol" =~ ^/home(/[^/]+)?$ ]] ||
       [[ "$tam_yol" =~ /\.(ssh|gnupg)(/|$) ]] ||
       [ "$tam_yol" = "$(realpath -- "$HOME")" ]; then
        hata_ver "Güvenlik nedeniyle bu dizine şablon uygulanamaz: $tam_yol"
        return 1
    fi
}

# ---------------------------------------------------------------
# sablon_adaylari DIZIN TUR IZIN
#   İzni şablona uymayan dizinleri (TUR=d) veya dosyaları (TUR=f) bulur.
#   Yollar, boşluklu adlar bozulmasın diye \0 ile ayrılır.
# ---------------------------------------------------------------
sablon_adaylari() {
    local dizin="$1" tur="$2" izin="$3"
    local kosul=(-type "$tur" ! -perm "$izin")

    # chmod 755, dizindeki setgid bitini silmez; 2755 de uygun sayılır
    if [ "$tur" = "d" ] && [ ${#izin} -eq 3 ]; then
        kosul+=(! -perm "2$izin")
    fi
    find_calistir "$dizin" "${kosul[@]}" -print0
}

# ---------------------------------------------------------------
# sablon_uygula DIZIN [onizle]
#   Dizinlere SABLON_DIZIN_IZNI, dosyalara SABLON_DOSYA_IZNI uygular.
#   İkinci parametre "onizle" ise hiçbir şeyi değiştirmeden listeler.
# ---------------------------------------------------------------
sablon_uygula() {
    local dizin="$1" kip="${2:-uygula}"
    local tur izin sonuc=0 toplam=0
    local adaylar=()

    # Yanlışlıkla tüm hedef dizin değişmesin diye varsayılan dizin yok
    sablon_dizini_uygun_mu "$dizin" || return 1
    izin_gecerli_mi "$SABLON_DIZIN_IZNI" || return 1
    izin_gecerli_mi "$SABLON_DOSYA_IZNI" || return 1
    log_yaz "BILGI" "İzin şablonu ($kip): $dizin"

    for tur in d f; do
        case "$tur" in
            d) izin="$SABLON_DIZIN_IZNI" ;;
            f) izin="$SABLON_DOSYA_IZNI" ;;
        esac

        mapfile -d '' -t adaylar < <(sablon_adaylari "$dizin" "$tur" "$izin")
        [ ${#adaylar[@]} -eq 0 ] && continue
        toplam=$((toplam + ${#adaylar[@]}))

        if [ "$kip" = "onizle" ]; then
            stat -c "%a -> $izin  %n" -- "${adaylar[@]}"
        else
            izin_degistir "$izin" "${adaylar[@]}" || sonuc=1
        fi
    done

    echo "Şablona uymayan öğe sayısı: $toplam"
    return "$sonuc"
}

# ---------------------------------------------------------------
# sablon_onayla_uygula DIZIN [--onizle | --evet]
#   CLI için şablon akışı: önce değişecekleri gösterir, onay alırsa
#   uygular. --onizle yalnızca gösterir, --evet onay sormadan uygular.
#   Terminal yoksa (örn. betik içinden) --evet olmadan uygulamaz.
# ---------------------------------------------------------------
sablon_onayla_uygula() {
    local dizin="$1" secenek="${2:-}" cevap

    if [ -z "$dizin" ]; then
        hata_ver "Şablon uygulanacak dizin belirtilmedi (örnek: --sablon ~/paylasim)"
        return 1
    fi

    case "$secenek" in
        --onizle)
            sablon_uygula "$dizin" onizle
            return
            ;;
        --evet)
            sablon_uygula "$dizin"
            return
            ;;
        "") ;;
        *)
            hata_ver "Geçersiz seçenek: '$secenek' (--onizle veya --evet)"
            return 1
            ;;
    esac

    sablon_uygula "$dizin" onizle || return 1
    if [ ! -t 0 ]; then
        hata_ver "Onay alınamadı (terminal yok). Onaysız uygulamak için --evet ekleyin."
        return 1
    fi

    read -r -p "Bu değişiklikler uygulansın mı? [e/H] " cevap
    case "$cevap" in
        [eE]|[eE][vV][eE][tT])
            sablon_uygula "$dizin"
            ;;
        *)
            echo "İptal edildi, hiçbir izin değiştirilmedi."
            log_yaz "BILGI" "İzin şablonu kullanıcı tarafından iptal edildi: $dizin"
            ;;
    esac
}

# ---------------------------------------------------------------
# tara_goster [TUR] [DIZIN]
#   Seçilen taramayı çalıştırıp sonucu ekrana başlıkla yazar.
#   TUR: yazilabilir, sahipsiz, betik veya hepsi (varsayılan: hepsi)
# ---------------------------------------------------------------
tara_goster() {
    local tur="${1:-hepsi}" dizin="${2:-$HEDEF_DIZIN}"
    local secilenler=() t sonuc adet

    case "$tur" in
        yazilabilir|sahipsiz|betik) secilenler=("$tur") ;;
        hepsi) secilenler=(yazilabilir sahipsiz betik) ;;
        *)
            hata_ver "Geçersiz tarama türü: '$tur' (yazilabilir, sahipsiz, betik, hepsi)"
            return 1
            ;;
    esac
    dizin_kontrol "$dizin" || return 1

    for t in "${secilenler[@]}"; do
        case "$t" in
            yazilabilir) echo "=== Herkese yazılabilir dosyalar ==="
                         sonuc="$(tara_herkese_yazilabilir "$dizin")" ;;
            sahipsiz)    echo "=== Sahibi veya grubu olmayan dosyalar ==="
                         sonuc="$(tara_sahipsiz "$dizin")" ;;
            betik)       echo "=== Çalıştırma izni olan betikler ==="
                         sonuc="$(tara_calistirilabilir_betikler "$dizin")" ;;
        esac

        if [ -z "$sonuc" ]; then
            echo "Bulunamadı."
        else
            printf '%s\n' "$sonuc"
            adet=$(printf '%s\n' "$sonuc" | wc -l)
            echo "($adet öğe)"
        fi
        echo
    done
}

# ---------------------------------------------------------------
# rapor_uret [DIZIN]
#   Üç taramayı da çalıştırır, riskli dosyaların listesini tarihli
#   bir rapor dosyasına yazar. Rapor dosyasının yolunu ekrana basar.
# ---------------------------------------------------------------
rapor_uret() {
    local dizin="${1:-$HEDEF_DIZIN}"
    local rapor_dosyasi gecici tumu i adet toplam=0 tum_izinli
    # Bölüm başlıkları ve onları üreten tarama fonksiyonları (paralel diziler)
    local basliklar=("Herkese yazılabilir dosyalar"
                     "Sahibi veya grubu olmayan dosyalar"
                     "Çalıştırma izni olan betikler")
    local taramalar=(tara_herkese_yazilabilir
                     tara_sahipsiz
                     tara_calistirilabilir_betikler)

    dizin_kontrol "$dizin" || return 1
    rapor_dosyasi="$RAPOR_DIZINI/rapor_$(date '+%Y-%m-%d_%H-%M-%S').txt"

    if ! gecici="$(mktemp)" || ! tumu="$(mktemp)"; then
        hata_ver "Geçici dosya oluşturulamadı."
        rm -f "$gecici"
        return 1
    fi
    # Ctrl+C ile yarıda kesilirse geçici dosyalar geride kalmasın
    trap 'rm -f "$gecici" "$tumu" "$rapor_dosyasi.tmp"; exit 130' INT TERM

    log_yaz "BILGI" "Rapor hazırlanıyor: $dizin"
    {
        echo "İZİN DENETÇİSİ RAPORU"
        echo "Tarih     : $(date '+%d.%m.%Y %H:%M:%S')"
        echo "Dizin     : $dizin"
        echo "Hazırlayan: $(id -un)@$(hostname)"

        for i in "${!taramalar[@]}"; do
            "${taramalar[$i]}" "$dizin" > "$gecici"
            adet=$(wc -l < "$gecici")
            cat "$gecici" >> "$tumu"
            toplam=$((toplam + adet))

            echo
            echo "=== ${basliklar[$i]} ($adet) ==="
            if [ "$adet" -eq 0 ]; then
                echo "Bulunamadı."
            else
                echo "İZİN  SAHİP  YOL"
                cat "$gecici"
            fi

            # Herkese yazılabilir dosyalar arasında 777 ve 666 olanlar en risklisi
            if [ "$i" -eq 0 ] && [ "$adet" -gt 0 ]; then
                tum_izinli=$(grep -cE '^[0-7]?(777|666) ' "$gecici")
                echo "--> Bunlardan $tum_izinli tanesi herkese tam açık (777/666)."
            fi
        done

        echo
        echo "=== Özet ==="
        echo "Toplam kayıt       : $toplam"
        # Bir dosya birden çok bölümde görünebilir; yolları tekilleştirip say
        echo "Farklı riskli dosya: $(cut -d' ' -f3- "$tumu" | sort -u | wc -l)"
        echo "Sahiplere göre riskli kayıt sayısı (ilk 5):"
        # Tüm bölümlerdeki satırlardan sahip adını al, say, çoktan aza sırala
        grep -E '^[0-7]{3,4} ' "$tumu" |
            awk '{ split($2, s, ":"); print s[1] }' | sort | uniq -c | sort -rn | head -5
    } > "$rapor_dosyasi.tmp"
    local kod=$?
    rm -f "$gecici" "$tumu"
    trap - INT TERM
    if [ "$kod" -ne 0 ] || ! mv -- "$rapor_dosyasi.tmp" "$rapor_dosyasi" 2>> "$LOG_DOSYASI"; then
        rm -f "$rapor_dosyasi.tmp"
        hata_ver "Rapor dosyası yazılamadı: $rapor_dosyasi"
        return 1
    fi

    log_yaz "BILGI" "Rapor oluşturuldu ($toplam riskli öğe): $rapor_dosyasi"
    echo "$rapor_dosyasi"
}

# ---------------------------------------------------------------
# Cron ile zamanlama
#   Araç, crontab'a kendi satırını bu işaretle ekler; böylece
#   kullanıcının diğer cron görevlerine hiç dokunmadan bulup siler.
# ---------------------------------------------------------------
CRON_ISARETI="# izin-denetci otomatik rapor"

# ---------------------------------------------------------------
# cron_hazir_mi
#   crontab komutunun kurulu olduğunu denetler.
# ---------------------------------------------------------------
cron_hazir_mi() {
    if ! command -v crontab > /dev/null 2>&1; then
        hata_ver "crontab komutu bulunamadı. Kurmak için: sudo apt install cron"
        return 1
    fi
}

# ---------------------------------------------------------------
# cron_zamani_gecerli_mi ZAMAN
#   "dakika saat gün ay haftagünü" biçimini (5 alan) veya
#   @daily gibi kısaltmaları kabul eder.
# ---------------------------------------------------------------
cron_zamani_gecerli_mi() {
    local alan='[0-9*/,-]+'
    if [[ "$1" =~ ^@(hourly|daily|weekly|monthly|yearly)$ ]] ||
       [[ "$1" =~ ^$alan\ +$alan\ +$alan\ +$alan\ +$alan$ ]]; then
        return 0
    fi
    hata_ver "Geçersiz cron zamanı: '$1' (örnek: \"30 2 * * *\" veya @daily)"
    return 1
}

# ---------------------------------------------------------------
# cron_mevcut_satir
#   Crontab'daki bu araca ait satırı yazar, yoksa 1 döndürür.
# ---------------------------------------------------------------
cron_mevcut_satir() {
    # Kullanıcının hiç crontab'ı yoksa "crontab -l" hata verir; boş sayılır
    crontab -l 2>/dev/null | grep -F -- "$CRON_ISARETI"
}

# ---------------------------------------------------------------
# cron_ekle [ZAMAN] [DIZIN]
#   Rapor üretimini crontab'a ekler. Zaman verilmezse CRON_ZAMANI,
#   dizin verilmezse HEDEF_DIZIN kullanılır. Eski kayıt varsa
#   yenisiyle değiştirilir (aynı görev iki kez eklenmez).
# ---------------------------------------------------------------
cron_ekle() {
    local zaman="${1:-$CRON_ZAMANI}"
    local dizin="${2:-$HEDEF_DIZIN}"
    local betik satir

    cron_hazir_mi || return 1
    cron_zamani_gecerli_mi "$zaman" || return 1
    dizin_kontrol "$dizin" || return 1

    betik="$BETIK_DIZINI/$(basename "${BASH_SOURCE[0]}")"
    dizin="$(realpath -- "$dizin")"

    # Boşluklu yollar bozulmasın diye %q ile kabuğa uygun hale getir.
    # Cron'un çıktısı (uyarılar dahil) aracın log dosyasına eklenir.
    satir="$zaman $(printf '%q' "$betik") --rapor $(printf '%q' "$dizin")"
    satir+=" >> $(printf '%q' "$LOG_DOSYASI") 2>&1"
    # Cron, komuttaki % işaretini satır sonu sayar; kaçış karakteri ekle
    satir="${satir//%/\\%} $CRON_ISARETI"

    # Eski satırı süz, yenisini ekle, hepsini crontab'a geri yükle
    if ! { crontab -l 2>/dev/null | grep -vF -- "$CRON_ISARETI"; echo "$satir"; } | crontab - 2>> "$LOG_DOSYASI"; then
        hata_ver "Crontab güncellenemedi (cron kullanımınız kısıtlı olabilir)."
        return 1
    fi

    log_yaz "BILGI" "Cron görevi eklendi: $satir"
    echo "Otomatik rapor zamanlandı: $zaman"
    echo "Taranacak dizin: $dizin"
}

# ---------------------------------------------------------------
# cron_kaldir
#   Bu araca ait cron satırını siler; diğer görevler korunur.
# ---------------------------------------------------------------
cron_kaldir() {
    local kalan kod=0

    cron_hazir_mi || return 1
    if ! cron_mevcut_satir > /dev/null; then
        echo "Zamanlanmış bir rapor görevi yok."
        return 0
    fi

    kalan="$(crontab -l 2>/dev/null | grep -vF -- "$CRON_ISARETI")"
    # Başka görev kalmadıysa crontab'ı tamamen sil, kaldıysa onları yükle
    if [ -z "$kalan" ]; then
        crontab -r 2>> "$LOG_DOSYASI" || kod=$?
    else
        printf '%s\n' "$kalan" | crontab - 2>> "$LOG_DOSYASI" || kod=$?
    fi

    if [ "$kod" -ne 0 ]; then
        hata_ver "Cron görevi kaldırılamadı."
        return 1
    fi
    log_yaz "BILGI" "Cron görevi kaldırıldı"
    echo "Otomatik rapor görevi kaldırıldı."
}

# ---------------------------------------------------------------
# cron_durum
#   Zamanlanmış görev varsa zamanını ve satırını gösterir.
# ---------------------------------------------------------------
cron_durum() {
    local satir

    cron_hazir_mi || return 1
    if satir="$(cron_mevcut_satir)"; then
        echo "Otomatik rapor: AÇIK"
        # Satırın başındaki zaman bölümünü (komuttan önceki kısım) ayıkla
        echo "Zaman: $(sed -E 's#^(@[a-z]+|([^ ]+ +){4}[^ ]+) +.*#\1#' <<< "$satir")"
        echo "Satır: $satir"
    else
        echo "Otomatik rapor: KAPALI"
        return 1
    fi
}

# ===============================================================
# TUI (whiptail) arayüzü
#   Ekranlar yalnızca yukarıdaki fonksiyonları çağırır; tarama,
#   izin değiştirme, rapor gibi işler için yeniden kod yazılmaz.
# ===============================================================

TUI_BASLIK="İzin Denetçisi"

# Mor tema: whiptail'in kullandığı newt kütüphanesinin renkleri
# NEWT_COLORS ortam değişkeniyle ayarlanır (öğe=yazı,arkaplan)
TUI_RENKLERI='
root=white,magenta
roottext=white,magenta
helpline=white,magenta
border=magenta,lightgray
window=black,lightgray
shadow=black,black
title=magenta,lightgray
button=white,magenta
actbutton=magenta,white
compactbutton=magenta,lightgray
label=black,lightgray
listbox=black,lightgray
actlistbox=white,magenta
sellistbox=magenta,lightgray
actsellistbox=white,magenta
checkbox=black,lightgray
actcheckbox=white,magenta
textbox=black,lightgray
acttextbox=white,magenta
entry=white,magenta
disentry=gray,lightgray
emptyscale=,lightgray
fullscale=,magenta
'

# ---------------------------------------------------------------
# tui_boyut
#   Pencere boyutlarını terminalin o anki boyutuna göre ayarlar.
# ---------------------------------------------------------------
tui_boyut() {
    local satir sutun
    satir=$(tput lines 2>/dev/null || echo 24)
    sutun=$(tput cols 2>/dev/null || echo 80)
    TUI_Y=$(( satir - 4 ))
    TUI_G=$(( sutun - 6 ))
    [ "$TUI_G" -gt 100 ] && TUI_G=100
    [ "$TUI_Y" -lt 15 ] && TUI_Y=15
    [ "$TUI_G" -lt 60 ] && TUI_G=60
    return 0
}

# ---------------------------------------------------------------
# tui_hazirla
#   whiptail kurulu mu ve gerçek bir terminalde miyiz diye bakar,
#   mor temayı etkinleştirir.
# ---------------------------------------------------------------
tui_hazirla() {
    if ! command -v whiptail > /dev/null 2>&1; then
        hata_ver "whiptail bulunamadı. Kurmak için: sudo apt install whiptail"
        return 1
    elif [ ! -t 0 ] || [ ! -t 1 ]; then
        hata_ver "TUI kipi bir terminal gerektirir (cron için --rapor kullanın)."
        return 1
    fi
    export NEWT_COLORS="$TUI_RENKLERI"
    tui_boyut
}

# ---------------------------------------------------------------
# tui_kutu WHIPTAIL_PARAMETRELERİ...
#   whiptail'i ortak üst başlıkla açar. whiptail seçimi stderr'e
#   yazdığı için 3>&1 1>&2 2>&3 ile seçim stdout'a alınır.
# ---------------------------------------------------------------
tui_kutu() {
    whiptail --backtitle "$TUI_BASLIK  |  Hedef dizin: $HEDEF_DIZIN" \
        --ok-button "Tamam" --cancel-button "İptal" \
        --yes-button "Evet" --no-button "Hayır" "$@" 3>&1 1>&2 2>&3
}

# tui_mesaj BASLIK METIN  -> tamam düğmeli bilgi kutusu
tui_mesaj() {
    tui_kutu --title "$1" --msgbox "$2" 10 "$TUI_G"
}

# tui_bekle METIN  -> uzun işlemler sürerken gösterilen kutu
tui_bekle() {
    tui_kutu --infobox "$1" 7 50
}

# ---------------------------------------------------------------
# tui_dosya_goster BASLIK DOSYA
#   Dosyayı pencerede gösterir. Kısa metinde Enter ile kapanır;
#   uzun metin kaydırılabilir olur (o zaman Tab ile Tamam'a geçilir).
# ---------------------------------------------------------------
tui_dosya_goster() {
    local baslik="$1" dosya="$2"
    if [ "$(wc -l < "$dosya")" -le $(( TUI_Y - 7 )) ]; then
        tui_kutu --title "$baslik" --textbox "$dosya" "$TUI_Y" "$TUI_G"
    else
        tui_kutu --title "$baslik  [Oklar: kaydır, Tab+Enter: kapat]" \
            --scrolltext --textbox "$dosya" "$TUI_Y" "$TUI_G"
    fi
}

# ---------------------------------------------------------------
# tui_calistir BASLIK KOMUT [PARAMETRELER...]
#   Komutu çalıştırır, tüm çıktısını (hatalar dahil) kaydırılabilir
#   bir pencerede gösterir. Çıktıda "HATA:" varsa başlıkta belirtir.
# ---------------------------------------------------------------
tui_calistir() {
    local baslik="$1" cikti kod=0
    shift

    if ! cikti="$(mktemp)"; then
        tui_mesaj "Hata" "Geçici dosya oluşturulamadı."
        return 1
    fi
    tui_bekle "İşlem sürüyor, lütfen bekleyin..."
    "$@" > "$cikti" 2>&1 || kod=$?

    [ -s "$cikti" ] || echo "(Çıktı yok)" > "$cikti"
    grep -q '^HATA:' "$cikti" && baslik="HATA - $baslik"
    tui_dosya_goster "$baslik" "$cikti"
    rm -f "$cikti"
    return "$kod"
}

# ---------------------------------------------------------------
# tui_dizin_sor [VARSAYILAN]
#   Kullanıcıdan dizin ister, başındaki ~ işaretini açar ve dizini
#   denetler. Seçilen dizini stdout'a yazar; iptalde 1 döndürür.
# ---------------------------------------------------------------
tui_dizin_sor() {
    local dizin
    dizin="$(tui_kutu --title "Dizin seçimi" \
        --inputbox "Dizin yolunu yazın:" 9 "$TUI_G" "${1-$HEDEF_DIZIN}")" || return 1
    dizin="${dizin/#\~/$HOME}"

    if ! dizin_kontrol "$dizin" 2>/dev/null; then
        tui_mesaj "Hata" "Dizin bulunamadı veya okunamıyor:\n$dizin"
        return 1
    fi
    printf '%s\n' "$dizin"
}

# ---------------------------------------------------------------
# tui_tarama
#   Tarama türünü ve dizini sorar, sonucu listeler.
# ---------------------------------------------------------------
tui_tarama() {
    local tur dizin
    tur="$(tui_kutu --title "Tarama" --menu "Hangi tarama yapılsın?" 14 "$TUI_G" 4 \
        hepsi       "Üç taramanın hepsi" \
        yazilabilir "Herkese yazılabilir dosyalar" \
        sahipsiz    "Sahibi veya grubu olmayan dosyalar" \
        betik       "Çalıştırma izni olan betikler")" || return 0
    dizin="$(tui_dizin_sor)" || return 0
    tui_calistir "Tarama sonucu: $dizin" tara_goster "$tur" "$dizin"
}

# ---------------------------------------------------------------
# tui_rapor
#   Rapor üretir ve oluşan rapor dosyasını ekranda açar.
# ---------------------------------------------------------------
tui_rapor() {
    local dizin dosya hatalar
    dizin="$(tui_dizin_sor)" || return 0
    hatalar="$(mktemp)" || return 1

    tui_bekle "Rapor hazırlanıyor, lütfen bekleyin..."
    if dosya="$(rapor_uret "$dizin" 2> "$hatalar")"; then
        tui_dosya_goster "Rapor: $dosya" "$dosya"
    else
        tui_dosya_goster "HATA - Rapor üretilemedi" "$hatalar"
    fi
    rm -f "$hatalar"
}

# ---------------------------------------------------------------
# tui_log
#   İşlem günlüğünün son 300 satırını gösterir.
# ---------------------------------------------------------------
tui_log() {
    local gecici
    if [ ! -s "$LOG_DOSYASI" ]; then
        tui_mesaj "İşlem günlüğü" "Günlük dosyası henüz boş."
        return 0
    fi
    gecici="$(mktemp)" || return 1
    tail -n 300 "$LOG_DOSYASI" > "$gecici"
    tui_dosya_goster "İşlem günlüğü (son 300 satır)" "$gecici"
    rm -f "$gecici"
}

# ---------------------------------------------------------------
# onerilen_izinleri_uygula YOL...
#   Dosyalara SABLON_DOSYA_IZNI, dizinlere SABLON_DIZIN_IZNI verir.
#   (Herkese yazılabilir bir dizine 644 vermek onu açılmaz yapar.)
# ---------------------------------------------------------------
onerilen_izinleri_uygula() {
    local yol sonuc=0
    local dosyalar=() dizinler=()

    for yol in "$@"; do
        if [ -d "$yol" ] && [ ! -L "$yol" ]; then
            dizinler+=("$yol")
        else
            dosyalar+=("$yol")
        fi
    done

    if [ ${#dosyalar[@]} -gt 0 ]; then
        izin_degistir "$SABLON_DOSYA_IZNI" "${dosyalar[@]}" || sonuc=1
    fi
    if [ ${#dizinler[@]} -gt 0 ]; then
        izin_degistir "$SABLON_DIZIN_IZNI" "${dizinler[@]}" || sonuc=1
    fi
    return "$sonuc"
}

# ---------------------------------------------------------------
# tui_riskli_duzelt
#   Herkese yazılabilir dosyaları bulur, onay kutularıyla seçtirir
#   ve seçilenlerin iznini düzeltir.
# ---------------------------------------------------------------
tui_riskli_duzelt() {
    local dizin satir izin sahip geri yol tur yontem yeni_izin
    local secenekler=() secilenler=()
    local sinir=200      # whiptail listesi çok uzarsa yavaşlar

    dizin="$(tui_dizin_sor)" || return 0
    tui_bekle "Herkese yazılabilir dosyalar aranıyor..."

    # Tarama satırı: IZIN SAHIP YOL -> onay kutusu: YOL "IZIN SAHIP" OFF
    while IFS= read -r satir; do
        izin="${satir%% *}"
        geri="${satir#* }"
        sahip="${geri%% *}"
        yol="${geri#* }"
        tur="dosya"
        [ -d "$yol" ] && tur="dizin"
        secenekler+=("$yol" "$izin $sahip ($tur)" OFF)
        [ $(( ${#secenekler[@]} / 3 )) -ge "$sinir" ] && break
    done < <(tara_herkese_yazilabilir "$dizin" 2>/dev/null)

    if [ ${#secenekler[@]} -eq 0 ]; then
        tui_mesaj "Sonuç" "Bu dizinde herkese yazılabilir dosya bulunamadı."
        return 0
    fi

    mapfile -t secilenler < <(tui_kutu --title "Herkese yazılabilir dosyalar" \
        --separate-output --checklist \
        "$(( ${#secenekler[@]} / 3 )) öğe bulundu. Boşluk ile seçin, Enter ile onaylayın:" \
        "$TUI_Y" "$TUI_G" $(( TUI_Y - 8 )) "${secenekler[@]}")
    [ ${#secilenler[@]} -eq 0 ] && return 0

    yontem="$(tui_kutu --title "Yeni izin" --menu \
        "${#secilenler[@]} öğe seçildi. İzin nasıl belirlensin?" 12 "$TUI_G" 2 \
        oneri "Dosyalara $SABLON_DOSYA_IZNI, dizinlere $SABLON_DIZIN_IZNI ver (önerilen)" \
        elle  "İzni kendim yazacağım")" || return 0

    if [ "$yontem" = "oneri" ]; then
        tui_calistir "İzin düzeltme sonucu" onerilen_izinleri_uygula "${secilenler[@]}"
    else
        yeni_izin="$(tui_kutu --title "Yeni izin" \
            --inputbox "Sekizlik izin yazın (örnek: 644, 755):" 9 50 "$SABLON_DOSYA_IZNI")" || return 0
        tui_calistir "İzin düzeltme sonucu" izin_degistir "$yeni_izin" "${secilenler[@]}"
    fi
}

# ---------------------------------------------------------------
# tui_dosya_sor BASLIK
#   Tek bir dosya yolu ister; dosya yoksa uyarır.
# ---------------------------------------------------------------
tui_dosya_sor() {
    local yol
    yol="$(tui_kutu --title "$1" --inputbox "Dosya veya dizin yolu:" 9 "$TUI_G" "$HEDEF_DIZIN/")" || return 1
    yol="${yol/#\~/$HOME}"
    if [ ! -e "$yol" ] && [ ! -L "$yol" ]; then
        tui_mesaj "Hata" "Böyle bir dosya yok:\n$yol"
        return 1
    fi
    printf '%s\n' "$yol"
}

# tui_izin_degistir -> seçilen dosyanın iznini chmod ile değiştirir
tui_izin_degistir() {
    local yol izin
    yol="$(tui_dosya_sor "İzin değiştir (chmod)")" || return 0
    izin="$(tui_kutu --title "İzin değiştir (chmod)" --inputbox \
        "Şu anki izin: $(stat -c '%a (%A)' -- "$yol")\n\nYeni izin (örnek: 644):" \
        11 "$TUI_G" "$(stat -c '%a' -- "$yol")")" || return 0
    tui_calistir "İzin değiştirme sonucu" izin_degistir "$izin" "$yol"
}

# tui_sahip_degistir -> seçilen dosyanın sahibini chown ile değiştirir
tui_sahip_degistir() {
    local yol sahip
    if [ "$EUID" -ne 0 ]; then
        tui_mesaj "Yetki gerekli" "Sahip değiştirmek için aracı sudo ile açın:\n\nsudo $0 --tui"
        return 0
    fi
    yol="$(tui_dosya_sor "Sahip değiştir (chown)")" || return 0
    sahip="$(tui_kutu --title "Sahip değiştir (chown)" --inputbox \
        "Şu anki sahip: $(stat -c '%U:%G' -- "$yol")\n\nYeni sahip (kullanici veya kullanici:grup):" \
        11 "$TUI_G" "$(stat -c '%U:%G' -- "$yol")")" || return 0
    tui_calistir "Sahip değiştirme sonucu" sahip_degistir "$sahip" "$yol"
}

# ---------------------------------------------------------------
# tui_sablon
#   Önce değişecek öğeleri gösterir, onay alırsa şablonu uygular.
# ---------------------------------------------------------------
tui_sablon() {
    local dizin onizleme
    tui_mesaj "İzin şablonu" "Seçeceğiniz dizindeki tüm dizinlere $SABLON_DIZIN_IZNI,\ntüm dosyalara $SABLON_DOSYA_IZNI izni verilecek.\n\nÖnce değişecekler listelenecek, onayınız alınacak."
    dizin="$(tui_dizin_sor "")" || return 0
    onizleme="$(mktemp)" || return 1

    tui_bekle "Şablona uymayan öğeler aranıyor..."
    if ! sablon_uygula "$dizin" onizle > "$onizleme" 2>&1; then
        tui_dosya_goster "HATA - Şablon" "$onizleme"
        rm -f "$onizleme"
        return 0
    fi

    if grep -q 'öğe sayısı: 0$' "$onizleme"; then
        tui_mesaj "İzin şablonu" "Bu dizin zaten şablona uygun, değişecek bir şey yok."
    else
        tui_dosya_goster "Önizleme: değişecek izinler" "$onizleme"
        if tui_kutu --title "Onay" --defaultno \
            --yesno "Bu değişiklikler uygulansın mı?\n\n$dizin" 10 "$TUI_G"; then
            tui_calistir "Şablon sonucu" sablon_uygula "$dizin"
        else
            log_yaz "BILGI" "İzin şablonu kullanıcı tarafından iptal edildi: $dizin"
            tui_mesaj "İptal" "Hiçbir izin değiştirilmedi."
        fi
    fi
    rm -f "$onizleme"
}

# ---------------------------------------------------------------
# tui_cron
#   Otomatik rapor görevini gösterir, ekler veya kaldırır.
# ---------------------------------------------------------------
tui_cron() {
    local secim durum zaman dizin
    while true; do
        durum="KAPALI"
        cron_mevcut_satir > /dev/null 2>&1 && durum="AÇIK"

        secim="$(tui_kutu --title "Otomatik rapor (cron)" --cancel-button "Geri" \
            --menu "Otomatik rapor şu an: $durum" 13 "$TUI_G" 3 \
            durum  "Zamanlanmış görevi göster" \
            ekle   "Görev ekle veya zamanını değiştir" \
            kaldir "Görevi kaldır")" || return 0

        case "$secim" in
            durum)
                tui_calistir "Cron durumu" cron_durum
                ;;
            ekle)
                zaman="$(tui_kutu --title "Cron zamanı" --inputbox \
                    "dakika saat gün ay haftagünü (veya @daily, @weekly)\nÖrnek: 30 2 * * *  -> her gece 02:30" \
                    10 "$TUI_G" "$CRON_ZAMANI")" || continue
                dizin="$(tui_dizin_sor)" || continue
                tui_calistir "Cron görevi" cron_ekle "$zaman" "$dizin"
                ;;
            kaldir)
                tui_kutu --title "Onay" --defaultno \
                    --yesno "Otomatik rapor görevi kaldırılsın mı?" 8 50 &&
                    tui_calistir "Cron görevi" cron_kaldir
                ;;
        esac
    done
}

# ---------------------------------------------------------------
# tui_ana_menu
#   TUI kipinin ana döngüsü; seçilen ekranı açar.
# ---------------------------------------------------------------
tui_ana_menu() {
    local secim
    tui_hazirla || return 1
    log_yaz "BILGI" "TUI kipi başlatıldı"

    while true; do
        tui_boyut       # pencere boyutu değiştiyse yeniden ölç
        secim="$(tui_kutu --title "$TUI_BASLIK" --cancel-button "Çıkış" \
            --menu "Yapmak istediğiniz işlemi seçin:" 18 "$TUI_G" 9 \
            tara   "Riskli dosyaları tara" \
            duzelt "Herkese yazılabilir dosyaları düzelt" \
            izin   "Dosya iznini değiştir (chmod)" \
            sahip  "Dosya sahibini değiştir (chown)" \
            sablon "Dizine izin şablonu uygula" \
            rapor  "Rapor üret ve görüntüle" \
            cron   "Otomatik rapor (cron)" \
            log    "İşlem günlüğünü görüntüle" \
            cikis  "Çıkış")" || break

        case "$secim" in
            tara)   tui_tarama ;;
            duzelt) tui_riskli_duzelt ;;
            izin)   tui_izin_degistir ;;
            sahip)  tui_sahip_degistir ;;
            sablon) tui_sablon ;;
            rapor)  tui_rapor ;;
            cron)   tui_cron ;;
            log)    tui_log ;;
            cikis)  break ;;
        esac
    done

    clear
    log_yaz "BILGI" "TUI kipi kapatıldı"
}

# ===============================================================
# GUI (YAD) arayüzü
#   TUI gibi bu ekranlar da yalnızca yukarıdaki fonksiyonları
#   çağırır; iş yapan kod tekrar yazılmaz.
# ===============================================================

GUI_BASLIK="İzin Denetçisi"
GUI_MOR="#6a1b9a"           # başlıklarda kullanılan koyu mor

# Mor tema (GTK3 CSS). Sistem temasını ezebilmesi için kullanıcı
# CSS'i olarak, yalnızca bu aracın pencerelerine verilir.
GUI_CSS='
window, dialog { background-color: #f6eefb; }
button, button.text-button, .dialog-action-area button, buttonbox button {
    background: #7b1fa2; color: #ffffff; border: 1px solid #5e1580;
    border-radius: 4px; box-shadow: none; text-shadow: none;
}
button:hover { background: #9c27b0; }
button:disabled { background: #ce93d8; }
button label { color: #ffffff; }
combobox button, combobox button:hover, filechooserbutton button {
    background: #ffffff; color: #4a148c; border-color: #ce93d8;
}
combobox button label, filechooserbutton button label { color: #4a148c; }
.view:selected, .view:selected:focus, treeview:selected, entry selection {
    background: #8e24aa; color: #ffffff;
}
treeview header button { background: #e1bee7; color: #4a148c; border-color: #ce93d8; }
treeview header button label { color: #4a148c; }
progressbar progress { background: #8e24aa; border-color: #6a1b9a; }
entry:focus, textview:focus { border-color: #8e24aa; }
check:checked, radio:checked { background: #8e24aa; color: #ffffff; border-color: #6a1b9a; }
'

# ---------------------------------------------------------------
# gui_hazirla
#   Grafik oturum ve YAD var mı denetler, temayı hazırlar.
# ---------------------------------------------------------------
gui_hazirla() {
    if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
        hata_ver "Grafik oturum bulunamadı. Terminalde --tui, cron için --rapor kullanın."
        return 1
    elif ! command -v yad > /dev/null 2>&1; then
        hata_ver "yad bulunamadı. Kurmak için: sudo apt install yad"
        return 1
    fi

    # Tema için geçici bir ayar dizini: GTK, XDG_CONFIG_HOME altındaki
    # gtk-3.0/gtk.css dosyasını kullanıcı CSS'i olarak yükler
    if ! GUI_TEMA_DIZINI="$(mktemp -d)" || ! mkdir -p "$GUI_TEMA_DIZINI/gtk-3.0"; then
        hata_ver "Geçici dizin oluşturulamadı."
        return 1
    fi
    printf '%s\n' "$GUI_CSS" > "$GUI_TEMA_DIZINI/gtk-3.0/gtk.css"
    # Kullanıcının yazı tipi ayarları ve dosya seçicideki yer imleri korunsun
    local dosya
    for dosya in settings.ini bookmarks; do
        if [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/$dosya" ]; then
            cp "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/$dosya" "$GUI_TEMA_DIZINI/gtk-3.0/"
        fi
    done
    # Araç kapanınca (hata ile bile) geçici tema dizini silinsin
    trap 'rm -rf "$GUI_TEMA_DIZINI"' EXIT

    # Her pencerede kullanılan ortak seçenekler (Bash dizisi)
    GUI_ORTAK=(--title="$GUI_BASLIK" --window-icon=security-high
               --center)
}

# gui_kutu YAD_PARAMETRELERİ...  -> ortak seçeneklerle YAD açar
gui_kutu() {
    XDG_CONFIG_HOME="$GUI_TEMA_DIZINI" yad "${GUI_ORTAK[@]}" "$@" 2>/dev/null
}

# gui_kacis METIN -> & < > karakterlerini Pango biçimine uygun yazar
gui_kacis() {
    sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' <<< "$1"
}

# gui_baslik METIN -> pencerelerin üstündeki mor, kalın başlık
gui_baslik() {
    printf '<span foreground="%s" size="large"><b>%s</b></span>' "$GUI_MOR" "$(gui_kacis "$1")"
}

# gui_mesaj BASLIK METIN [SIMGE] -> tamam düğmeli bilgi penceresi
gui_mesaj() {
    gui_kutu --image="${3:-dialog-information}" --width=420 \
        --text="$(gui_baslik "$1")\n\n$(gui_kacis "$2")" --button="Tamam:0"
}

# gui_hata METIN -> kırmızı simgeli hata penceresi
gui_hata() {
    gui_mesaj "Hata" "$1" dialog-error
}

# ---------------------------------------------------------------
# gui_dosya_goster BASLIK DOSYA [EK DÜĞMELER...]
#   Dosyayı eş aralıklı yazıyla, kaydırılabilir pencerede gösterir.
#   Basılan düğmenin kodunu döndürür.
# ---------------------------------------------------------------
gui_dosya_goster() {
    local baslik="$1" dosya="$2"
    shift 2
    gui_kutu --text-info --filename="$dosya" --fontname="Monospace 10" \
        --width=900 --height=560 --text="$(gui_baslik "$baslik")" \
        "$@" --button="Kapat:0"
}

# ---------------------------------------------------------------
# gui_calistir BASLIK KOMUT [PARAMETRELER...]
#   Komut çalışırken hareketli bir ilerleme çubuğu gösterir, sonra
#   çıktıyı (hatalar dahil) pencerede açar.
# ---------------------------------------------------------------
gui_calistir() {
    local baslik="$1" cikti pid kod=0
    shift

    if ! cikti="$(mktemp)"; then
        gui_hata "Geçici dosya oluşturulamadı."
        return 1
    fi

    "$@" > "$cikti" 2>&1 &
    pid=$!
    # Komut bitene kadar ilerleme penceresine "hâlâ çalışıyor" bilgisi gönder
    while kill -0 "$pid" 2>/dev/null; do
        echo "# İşlem sürüyor, lütfen bekleyin..."
        sleep 0.3
    done | gui_kutu --progress --pulsate --auto-close --no-buttons \
        --width=380 --text="$(gui_baslik "$baslik")"
    wait "$pid" || kod=$?

    [ -s "$cikti" ] || echo "(Çıktı yok)" > "$cikti"
    grep -q '^HATA:' "$cikti" && baslik="HATA - $baslik"
    gui_dosya_goster "$baslik" "$cikti"
    rm -f "$cikti"
    return "$kod"
}

# ---------------------------------------------------------------
# gui_dizin_sor [VARSAYILAN]
#   Klasör seçme penceresi açar; seçilen dizini yazar.
# ---------------------------------------------------------------
gui_dizin_sor() {
    local dizin
    dizin="$(gui_kutu --file --directory --width=800 --height=500 \
        --filename="${1:-$HEDEF_DIZIN}/" \
        --text="$(gui_baslik "Taranacak dizini seçin")")" || return 1
    if ! dizin_kontrol "$dizin" 2>/dev/null; then
        gui_hata "Dizin bulunamadı veya okunamıyor: $dizin"
        return 1
    fi
    printf '%s\n' "$dizin"
}

# ---------------------------------------------------------------
# gui_tarama
#   Tarama türü ve dizin tek formda seçilir, sonuç listelenir.
# ---------------------------------------------------------------
gui_tarama() {
    local cevap secim dizin tur
    cevap="$(gui_kutu --form --width=520 --separator=$'\t' \
        --text="$(gui_baslik "Riskli dosyaları tara")" \
        --field="Tarama türü:CB" "Hepsi!Herkese yazılabilir!Sahipsiz!Betik" \
        --field="Dizin:DIR" "$HEDEF_DIZIN" \
        --button="Tara:0" --button="Vazgeç:1")" || return 0
    IFS=$'\t' read -r secim dizin <<< "$cevap"

    case "$secim" in
        "Herkese yazılabilir") tur=yazilabilir ;;
        Sahipsiz)              tur=sahipsiz ;;
        Betik)                 tur=betik ;;
        *)                     tur=hepsi ;;
    esac
    gui_calistir "Tarama sonucu: $dizin" tara_goster "$tur" "$dizin"
}

# ---------------------------------------------------------------
# gui_rapor
#   Rapor üretir, açar; istenirse rapor klasörünü dosya
#   yöneticisinde gösterir.
# ---------------------------------------------------------------
gui_rapor() {
    local dizin cikti dosya kod=0
    dizin="$(gui_dizin_sor)" || return 0
    cikti="$(mktemp)" || return 1

    rapor_uret "$dizin" > "$cikti" 2>&1 &
    local pid=$!
    while kill -0 "$pid" 2>/dev/null; do
        echo "# Üç tarama yapılıyor..."
        sleep 0.3
    done | gui_kutu --progress --pulsate --auto-close --no-buttons \
        --width=380 --text="$(gui_baslik "Rapor hazırlanıyor")"
    wait "$pid" || kod=$?

    # rapor_uret başarıda son satıra rapor dosyasının yolunu yazar
    dosya="$(tail -n 1 "$cikti")"
    if [ "$kod" -eq 0 ] && [ -f "$dosya" ]; then
        gui_dosya_goster "Rapor: $(basename "$dosya")" "$dosya" \
            --button="Rapor klasörünü aç:2"
        if [ $? -eq 2 ]; then
            xdg-open "$RAPOR_DIZINI" > /dev/null 2>&1 &
        fi
    else
        gui_dosya_goster "HATA - Rapor üretilemedi" "$cikti"
    fi
    rm -f "$cikti"
}

# ---------------------------------------------------------------
# gui_log
#   İşlem günlüğünün son 300 satırını gösterir.
# ---------------------------------------------------------------
gui_log() {
    local gecici
    if [ ! -s "$LOG_DOSYASI" ]; then
        gui_mesaj "İşlem günlüğü" "Günlük dosyası henüz boş."
        return 0
    fi
    gecici="$(mktemp)" || return 1
    tail -n 300 "$LOG_DOSYASI" > "$gecici"
    gui_kutu --text-info --filename="$gecici" --fontname="Monospace 10" --tail \
        --width=900 --height=560 --button="Kapat:0" \
        --text="$(gui_baslik "İşlem günlüğü (son 300 satır)")"
    rm -f "$gecici"
}

# ---------------------------------------------------------------
# gui_riskli_duzelt
#   Herkese yazılabilir dosyaları onay kutulu tabloda gösterir,
#   seçilenlerin iznini önerilen veya elle yazılan izinle düzeltir.
# ---------------------------------------------------------------
gui_riskli_duzelt() {
    local dizin satir izin sahip geri yol tur dugme yeni_izin
    local satirlar=() secilenler=() i

    dizin="$(gui_dizin_sor)" || return 0

    # Tablo satırı: SEÇ İZİN SAHİP TÜR YOL
    while IFS= read -r satir; do
        izin="${satir%% *}"
        geri="${satir#* }"
        sahip="${geri%% *}"
        yol="${geri#* }"
        tur="dosya"
        [ -d "$yol" ] && tur="dizin"
        satirlar+=(FALSE "$izin" "$sahip" "$tur" "$yol")
    done < <(tara_herkese_yazilabilir "$dizin" 2>/dev/null)

    if [ ${#satirlar[@]} -eq 0 ]; then
        gui_mesaj "Sonuç" "Bu dizinde herkese yazılabilir dosya bulunamadı." emblem-default
        return 0
    fi

    mapfile -t secilenler < <(gui_kutu --list --checklist --width=900 --height=500 \
        --text="$(gui_baslik "Herkese yazılabilir dosyalar")\n$(( ${#satirlar[@]} / 5 )) öğe bulundu. Düzeltilecekleri işaretleyin." \
        --column="Seç:CHK" --column="İzin" --column="Sahip" --column="Tür" --column="Yol" \
        --print-column=5 --separator="" \
        --button="Hepsini seç!edit-select-all:2" --button="Devam:0" --button="Vazgeç:1" \
        "${satirlar[@]}"
        echo "KOD:$?")

    # Son satır YAD'ın çıkış kodu; "Hepsini seç" seçilenlere bakmadan tümünü alır
    dugme="${secilenler[-1]#KOD:}"
    unset 'secilenler[-1]'
    case "$dugme" in
        0) ;;
        2) secilenler=()
           for (( i = 4; i < ${#satirlar[@]}; i += 5 )); do
               secilenler+=("${satirlar[$i]}")
           done ;;
        *) return 0 ;;
    esac
    if [ ${#secilenler[@]} -eq 0 ]; then
        gui_mesaj "Seçim yok" "Hiçbir dosya işaretlenmedi."
        return 0
    fi

    gui_kutu --image=dialog-question --width=460 \
        --text="$(gui_baslik "Yeni izin")\n\n${#secilenler[@]} öğe seçildi. İzin nasıl belirlensin?" \
        --button="Önerilen (dosya $SABLON_DOSYA_IZNI, dizin $SABLON_DIZIN_IZNI):2" \
        --button="Kendim yazacağım:3" --button="Vazgeç:1"
    case $? in
        2) gui_calistir "İzin düzeltme sonucu" onerilen_izinleri_uygula "${secilenler[@]}" ;;
        3) yeni_izin="$(gui_kutu --entry --width=360 --entry-text="$SABLON_DOSYA_IZNI" \
               --text="$(gui_baslik "Yeni izin")\n\nSekizlik izin yazın (örnek: 644, 755):")" || return 0
           gui_calistir "İzin düzeltme sonucu" izin_degistir "$yeni_izin" "${secilenler[@]}" ;;
    esac
}

# ---------------------------------------------------------------
# gui_izin_degistir
#   Dosya seçtirir; izni okuma/yazma/çalıştırma onay kutularıyla
#   değiştirir (sekizlik sayıyı araç kendisi hesaplar).
# ---------------------------------------------------------------
gui_izin_degistir() {
    local yol eski cevap izin=0 i deger
    local kutular=() secim=()
    # Her kutunun sekizlik izindeki değeri: sahip r w x, grup r w x, diğer r w x
    local degerler=(400 200 100 40 20 10 4 2 1)

    yol="$(gui_kutu --file --width=800 --height=500 --filename="$HEDEF_DIZIN/" \
        --text="$(gui_baslik "İzni değiştirilecek dosyayı seçin")")" || return 0
    eski="$(stat -c '%a' -- "$yol")" || { gui_hata "Dosya okunamadı: $yol"; return 1; }

    # Şu anki izne göre kutuları işaretli/boş başlat
    for i in "${!degerler[@]}"; do
        if (( 8#$eski & 8#${degerler[$i]} )); then kutular+=(TRUE); else kutular+=(FALSE); fi
    done

    cevap="$(gui_kutu --form --width=480 --columns=3 --separator=$'\t' \
        --text="$(gui_baslik "İzin değiştir (chmod)")\n$(gui_kacis "$yol")\nŞu anki izin: $eski ($(stat -c '%A' -- "$yol"))" \
        --field="Sahip okuma:CHK" "${kutular[0]}" --field="Sahip yazma:CHK" "${kutular[1]}" \
        --field="Sahip çalıştırma:CHK" "${kutular[2]}" \
        --field="Grup okuma:CHK" "${kutular[3]}" --field="Grup yazma:CHK" "${kutular[4]}" \
        --field="Grup çalıştırma:CHK" "${kutular[5]}" \
        --field="Diğer okuma:CHK" "${kutular[6]}" --field="Diğer yazma:CHK" "${kutular[7]}" \
        --field="Diğer çalıştırma:CHK" "${kutular[8]}" \
        --button="Uygula:0" --button="Vazgeç:1")" || return 0

    # İşaretli kutuların değerlerini topla -> sekizlik izin
    IFS=$'\t' read -r -a secim <<< "$cevap"
    for i in "${!degerler[@]}"; do
        [ "${secim[$i]}" = "TRUE" ] && izin=$(( izin + 8#${degerler[$i]} ))
    done
    deger="$(printf '%03o' "$izin")"
    gui_calistir "İzin değiştirme sonucu" izin_degistir "$deger" "$yol"
}

# ---------------------------------------------------------------
# gui_sahip_degistir
#   Dosya seçtirir; sahip ve grubu sistemdeki listeden seçtirir.
# ---------------------------------------------------------------
gui_sahip_degistir() {
    local yol kullanicilar gruplar cevap sahip grup
    if [ "$EUID" -ne 0 ]; then
        gui_mesaj "Yetki gerekli" "Sahip değiştirmek için aracı yönetici olarak açın:  sudo -E $0 --gui" dialog-password
        return 0
    fi
    yol="$(gui_kutu --file --width=800 --height=500 --filename="$HEDEF_DIZIN/" \
        --text="$(gui_baslik "Sahibi değiştirilecek dosyayı seçin")")" || return 0

    # Gerçek kullanıcılar (UID >= 1000) ve root; YAD listesi ! ile ayrılır
    kullanicilar="$(getent passwd | awk -F: '$3 == 0 || ($3 >= 1000 && $3 < 65534) { print $1 }' | paste -sd '!')"
    gruplar="$(getent group | awk -F: '$3 == 0 || ($3 >= 1000 && $3 < 65534) { print $1 }' | paste -sd '!')"

    cevap="$(gui_kutu --form --width=460 --separator=$'\t' \
        --text="$(gui_baslik "Sahip değiştir (chown)")\n$(gui_kacis "$yol")\nŞu anki sahip: $(stat -c '%U:%G' -- "$yol")" \
        --field="Yeni sahip:CBE" "$(stat -c '%U' -- "$yol")!$kullanicilar" \
        --field="Yeni grup:CBE" "$(stat -c '%G' -- "$yol")!$gruplar" \
        --button="Uygula:0" --button="Vazgeç:1")" || return 0
    IFS=$'\t' read -r sahip grup <<< "$cevap"

    gui_calistir "Sahip değiştirme sonucu" sahip_degistir "$sahip${grup:+:$grup}" "$yol"
}

# ---------------------------------------------------------------
# gui_sablon
#   Değişecekleri önizler; "Uygula" denirse şablonu uygular.
# ---------------------------------------------------------------
gui_sablon() {
    local dizin onizleme
    dizin="$(gui_kutu --file --directory --width=800 --height=500 \
        --text="$(gui_baslik "İzin şablonu")\nSeçilen dizindeki dizinlere $SABLON_DIZIN_IZNI, dosyalara $SABLON_DOSYA_IZNI verilecek. Önce önizleme gösterilir.")" || return 0
    onizleme="$(mktemp)" || return 1

    if ! sablon_uygula "$dizin" onizle > "$onizleme" 2>&1; then
        gui_dosya_goster "HATA - İzin şablonu" "$onizleme"
    elif grep -q 'öğe sayısı: 0$' "$onizleme"; then
        gui_mesaj "İzin şablonu" "Bu dizin zaten şablona uygun, değişecek bir şey yok." emblem-default
    else
        gui_kutu --text-info --filename="$onizleme" --fontname="Monospace 10" \
            --width=900 --height=560 \
            --text="$(gui_baslik "Önizleme: değişecek izinler")\n$(gui_kacis "$dizin")" \
            --button="Uygula:0" --button="Vazgeç:1"
        if [ $? -eq 0 ]; then
            gui_calistir "Şablon sonucu" sablon_uygula "$dizin"
        else
            log_yaz "BILGI" "İzin şablonu kullanıcı tarafından iptal edildi: $dizin"
        fi
    fi
    rm -f "$onizleme"
}

# ---------------------------------------------------------------
# gui_cron
#   Otomatik rapor görevinin durumunu gösterir; ekler veya kaldırır.
# ---------------------------------------------------------------
gui_cron() {
    local durum cevap zaman dizin kod
    while true; do
        if cron_mevcut_satir > /dev/null 2>&1; then
            durum="<span foreground='#2e7d32'><b>AÇIK</b></span>  ($(gui_kacis "$(cron_durum | sed -n 's/^Zaman: //p')"))"
        else
            durum="<span foreground='#c62828'><b>KAPALI</b></span>"
        fi

        cevap="$(gui_kutu --form --width=520 --separator=$'\t' \
            --text="$(gui_baslik "Otomatik rapor (cron)")\n\nŞu anki durum: $durum\n\nZaman biçimi: dakika saat gün ay haftagünü" \
            --field="Zaman:CBE" "$CRON_ZAMANI!@daily!@weekly!0 * * * *!0 9 * * 1-5" \
            --field="Taranacak dizin:DIR" "$HEDEF_DIZIN" \
            --button="Ekle / Güncelle:2" --button="Kaldır:3" --button="Kapat:1")"
        kod=$?
        IFS=$'\t' read -r zaman dizin <<< "$cevap"

        case "$kod" in
            2) gui_calistir "Cron görevi" cron_ekle "$zaman" "$dizin" ;;
            3) gui_kutu --image=dialog-question --width=380 \
                   --text="$(gui_baslik "Onay")\n\nOtomatik rapor görevi kaldırılsın mı?" \
                   --button="Kaldır:0" --button="Vazgeç:1" &&
                   gui_calistir "Cron görevi" cron_kaldir ;;
            *) return 0 ;;
        esac
    done
}

# ---------------------------------------------------------------
# gui_ana_menu
#   GUI kipinin ana penceresi; seçilen işlemin ekranını açar.
# ---------------------------------------------------------------
gui_ana_menu() {
    local secim
    gui_hazirla || return 1
    log_yaz "BILGI" "GUI kipi başlatıldı"

    while true; do
        secim="$(gui_kutu --list --width=620 --height=400 \
            --text="$(gui_baslik "$GUI_BASLIK")\nHedef dizin: $(gui_kacis "$HEDEF_DIZIN")\nBir işlem seçip çift tıklayın veya Aç düğmesine basın." \
            --column="kod" --column="Simge:IMG" --column="İşlem" --column="Açıklama" \
            --hide-column=1 --print-column=1 --separator="" --no-headers \
            tara   system-search        "Riskli dosyaları tara"  "Yazılabilir, sahipsiz, betik" \
            duzelt edit-clear           "Riskli dosyaları düzelt" "Herkese yazılabilirleri seçip düzelt" \
            izin   document-properties  "İzin değiştir"          "chmod, onay kutularıyla" \
            sahip  system-users         "Sahip değiştir"         "chown (yönetici yetkisi gerekir)" \
            sablon view-grid            "İzin şablonu uygula"    "Dizin $SABLON_DIZIN_IZNI, dosya $SABLON_DOSYA_IZNI" \
            rapor  x-office-document    "Rapor üret"             "Riskli dosya raporu" \
            cron   alarm                "Otomatik rapor"         "Cron ile zamanla" \
            log    text-x-generic       "İşlem günlüğü"          "Log dosyasını görüntüle" \
            --button="Aç:0" --button="Çıkış:1")" || break

        case "$secim" in
            tara)   gui_tarama ;;
            duzelt) gui_riskli_duzelt ;;
            izin)   gui_izin_degistir ;;
            sahip)  gui_sahip_degistir ;;
            sablon) gui_sablon ;;
            cron)   gui_cron ;;
            rapor)  gui_rapor ;;
            log)    gui_log ;;
        esac
    done

    log_yaz "BILGI" "GUI kipi kapatıldı"
}

# ---------------------------------------------------------------
# yardim_goster
#   Kullanılabilen komut satırı parametrelerini yazar.
# ---------------------------------------------------------------
yardim_goster() {
    cat <<YARDIM
Kullanım: $(basename "$0") [SEÇENEK]

Seçenekler:
  --gui             Grafik arayüzü (YAD) açar
  --tui             Terminal arayüzünü (whiptail) açar
  --tara [TUR] [DIZIN]
                    Riskli dosyaları ekrana listeler. TUR: yazilabilir,
                    sahipsiz, betik veya hepsi (varsayılan: hepsi)
  --izin IZIN DOSYA...
                    Dosyaların iznini değiştirir (örnek: --izin 644 a.txt)
  --sahip SAHIP[:GRUP] DOSYA...
                    Dosyaların sahibini değiştirir (sudo gerekir)
  --sablon DIZIN [--onizle | --evet]
                    Dizinlere SABLON_DIZIN_IZNI, dosyalara SABLON_DOSYA_IZNI
                    uygular. Önce değişecekleri gösterip onay ister.
  --rapor [DIZIN]   Riskli dosyaların raporunu üretir (dizin verilmezse
                    ayar dosyasındaki HEDEF_DIZIN taranır)
  --cron-ekle [ZAMAN] [DIZIN]
                    Raporu cron ile zamanlar (varsayılan zaman: CRON_ZAMANI,
                    örnek: "30 2 * * *" veya @daily)
  --cron-kaldir     Zamanlanmış rapor görevini kaldırır
  --cron-durum      Zamanlanmış görev olup olmadığını gösterir
  --yardim          Bu yardım metnini gösterir

Ayar dosyası: $AYAR_DOSYASI
YARDIM
}

# ---------------------------------------------------------------
# ana PARAMETRE...
#   İlk parametreye göre yapılacak işi seçer.
# ---------------------------------------------------------------
ana() {
    ayarlari_yukle

    case "${1:-}" in
        --gui)
            gui_ana_menu || return 1
            ;;
        --tui)
            tui_ana_menu || return 1
            ;;
        --tara)
            tara_goster "${2:-}" "${3:-}" || return 1
            ;;
        --izin)
            if [ $# -lt 3 ]; then
                hata_ver "Kullanım: --izin IZIN DOSYA... (örnek: --izin 644 a.txt)"
                return 1
            fi
            shift
            izin_degistir "$@" || return 1
            ;;
        --sahip)
            if [ $# -lt 3 ]; then
                hata_ver "Kullanım: --sahip SAHIP[:GRUP] DOSYA... (örnek: --sahip ali:ogrenci a.txt)"
                return 1
            fi
            shift
            sahip_degistir "$@" || return 1
            ;;
        --sablon)
            sablon_onayla_uygula "${2:-}" "${3:-}" || return 1
            ;;
        --rapor)
            rapor_uret "${2:-}" || return 1
            ;;
        --cron-ekle)
            cron_ekle "${2:-}" "${3:-}" || return 1
            ;;
        --cron-kaldir)
            cron_kaldir || return 1
            ;;
        --cron-durum)
            cron_durum || return 1
            ;;
        ""|--yardim)
            yardim_goster
            ;;
        *)
            hata_ver "Geçersiz parametre: $1 (seçenekler için: --yardim)"
            return 2
            ;;
    esac
}

# --- Ana akış ---
# Betik doğrudan çalıştırıldıysa parametreleri işle; "source" ile
# yüklendiyse yalnızca ayarları oku (fonksiyonları tek tek denemek için).
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    ana "$@"
else
    ayarlari_yukle
fi
