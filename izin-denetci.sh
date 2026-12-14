#!/usr/bin/env bash
#
# izin-denetci.sh - Pardus için dosya izin denetçisi
# Kullanım: ./izin-denetci.sh [--gui | --tui | --tara | --rapor | --yardim]
#

# Betiğin bulunduğu dizin (ayar dosyası da burada aranır)
BETIK_DIZINI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
