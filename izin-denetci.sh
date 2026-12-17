#!/usr/bin/env bash
#
# izin-denetci.sh - Pardus için dosya izin denetçisi
# Kullanım: ./izin-denetci.sh [--gui | --tui | --tara | --rapor | --yardim]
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
#   Erişilemeyen alt dizinlerin hataları log dosyasına gider (2>>).
# ---------------------------------------------------------------
find_calistir() {
    local dizin="$1"
    shift
    local atla=()
    local ad

    # Dizideki her ad için "-name AD -o" parçası ekle
    for ad in "${HARIC_DIZINLER[@]}"; do
        atla+=(-name "$ad" -o)
    done

    if [ ${#atla[@]} -gt 0 ]; then
        unset 'atla[${#atla[@]}-1]'          # sondaki fazla -o'yu sil
        find "$dizin" -type d \( "${atla[@]}" \) -prune -o "$@" 2>> "$LOG_DOSYASI"
    else
        find "$dizin" "$@" 2>> "$LOG_DOSYASI"
    fi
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

# --- Ana akış ---
ayarlari_yukle
