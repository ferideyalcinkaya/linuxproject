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

# --- Ana akış ---
ayarlari_yukle
