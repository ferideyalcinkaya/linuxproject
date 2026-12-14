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

# --- Ana akış ---
ayarlari_yukle
