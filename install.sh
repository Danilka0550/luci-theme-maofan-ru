#!/bin/sh
# MaoFan RU/EN — скрипт установки, обновления и удаления для OpenWrt / ImmortalWrt
# Совместимость: OpenWrt / ImmortalWrt / iStoreOS 23.05 / 24.10 (opkg) и 25.12+ (apk)
# Страница проекта: https://github.com/huladabang/luci-theme-maofan

set -eu

REPO="${MAOFAN_REPO:-huladabang/luci-theme-maofan}"
DEFAULT_VER="1.1.0"
DEFAULT_REL="r4"
META_URL="https://mao.fan/openwrt/theme/latest.json"
API_URL="https://api.github.com/repos/${REPO}/releases/latest"
MANIFEST_FILE="/etc/maofan/installed-files.list"

ACTION="install"
REQ_VER=""
CUSTOM_MIRROR="${MIRROR:-}"
AUTO_ENABLE=1
TMP_DIR=""

log()  { printf '[MaoFan] %s\n' "$*"; }
warn() { printf '[MaoFan] Внимание: %s\n' "$*" >&2; }
die()  { printf '[MaoFan] Ошибка: %s\n' "$*" >&2; exit 1; }

cleanup() {
	[ -n "${TMP_DIR:-}" ] && [ -d "$TMP_DIR" ] && rm -rf "$TMP_DIR"
}
trap cleanup EXIT INT TERM

usage() {
	cat <<'EOF'
Установщик темы и панели управления MaoFan для OpenWrt

Использование:
  sh install.sh [параметры]

Параметры:
  --version <версия>   Установить указанную версию (например, 1.1.0; по умолчанию определяется последняя версия)
  --mirror <префикс>    Префикс зеркала GitHub (например, https://ghfast.top/)
  --no-enable        Только установить/обновить, не переключая текущую тему LuCI
  --uninstall        Удалить компоненты MaoFan и восстановить тему по умолчанию (сетевые настройки не изменяются)
  -h, --help         Показать справку
EOF
}

while [ "$#" -gt 0 ]; do
	case "$1" in
		--version)
			[ "$#" -ge 2 ] || die "после --version требуется значение"
			REQ_VER="$2"
			shift 2
			;;
		--mirror)
			[ "$#" -ge 2 ] || die "после --mirror требуется значение"
			CUSTOM_MIRROR="$2"
			shift 2
			;;
		--no-enable)
			AUTO_ENABLE=0
			shift
			;;
		--uninstall)
			ACTION="uninstall"
			shift
			;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			die "Неизвестный параметр: $1 (используйте --help для справки)"
			;;
	esac
done

# Проверка базовой среды
[ "$(id -u)" -eq 0 ] || die "Запустите этот скрипт на роутере OpenWrt с правами root"
[ -f /etc/openwrt_release ] || [ -d /usr/lib/lua/luci ] || [ -d /usr/share/ucode/luci ] || \
	die "Среда OpenWrt / ImmortalWrt не обнаружена. Запустите скрипт по SSH на роутере"

# Выбор инструмента загрузки
FETCH_TOOL=""
if command -v curl >/dev/null 2>&1; then
	FETCH_TOOL="curl"
elif command -v uclient-fetch >/dev/null 2>&1; then
	FETCH_TOOL="uclient-fetch"
elif command -v wget >/dev/null 2>&1; then
	FETCH_TOOL="wget"
fi

fetch_to_file() {
	url="$1"
	dest="$2"
	timeout="${3:-20}"
	case "$FETCH_TOOL" in
		curl)
			curl -fsSL --connect-timeout 8 --max-time "$timeout" -o "$dest" "$url" >/dev/null 2>&1
			;;
		uclient-fetch)
			uclient-fetch -q -T "$timeout" -O "$dest" "$url" >/dev/null 2>&1
			;;
		wget)
			wget -q -T "$timeout" -O "$dest" "$url" >/dev/null 2>&1
			;;
		*)
			return 1
			;;
	esac
}

fetch_text() {
	url="$1"
	timeout="${2:-8}"
	case "$FETCH_TOOL" in
		curl)
			curl -fsSL --connect-timeout 5 --max-time "$timeout" "$url" 2>/dev/null
			;;
		uclient-fetch)
			uclient-fetch -q -T "$timeout" -O - "$url" 2>/dev/null
			;;
		wget)
			wget -q -T "$timeout" -O - "$url" 2>/dev/null
			;;
		*)
			return 1
			;;
	esac
}

# Определение менеджера пакетов: проверяется активная база пакетов (OpenWrt 23.05/24.10 opkg, 25.12+/SNAPSHOT apk и прошивки с обоими менеджерами)
PKG_MGR=""
if command -v apk >/dev/null 2>&1 && [ -s /lib/apk/db/installed ]; then
	PKG_MGR="apk"
elif command -v opkg >/dev/null 2>&1 && [ -s /usr/lib/opkg/status ]; then
	PKG_MGR="opkg"
elif command -v apk >/dev/null 2>&1; then
	PKG_MGR="apk"
elif command -v opkg >/dev/null 2>&1; then
	PKG_MGR="opkg"
else
	PKG_MGR="unpack"
fi

# Удаление одним действием
do_uninstall() {
	log "Удаление темы и панели MaoFan..."
	if command -v uci >/dev/null 2>&1; then
		cur_theme="$(uci -q get luci.main.mediaurlbase || true)"
		if [ "$cur_theme" = "/luci-static/maofan" ]; then
			if [ -d /www/luci-static/argon ]; then
				uci set luci.main.mediaurlbase='/luci-static/argon'
				log "Тема переключена обратно на Argon"
			else
				uci set luci.main.mediaurlbase='/luci-static/bootstrap'
				log "Тема переключена обратно на Bootstrap"
			fi
		fi
		uci -q delete luci.themes.Maofan || true
		uci commit luci >/dev/null 2>&1 || true
	fi

	[ -x /etc/init.d/maofan-collector ] && /etc/init.d/maofan-collector stop >/dev/null 2>&1 || true
	[ -x /etc/init.d/maofan-collector ] && /etc/init.d/maofan-collector disable >/dev/null 2>&1 || true

	if command -v apk >/dev/null 2>&1; then
		apk del luci-theme-maofan luci-app-maofan maofan-data maofan-stun >/dev/null 2>&1 || true
	fi
	if command -v opkg >/dev/null 2>&1; then
		opkg remove luci-theme-maofan luci-app-maofan maofan-data >/dev/null 2>&1 || true
	fi

	if [ -f "$MANIFEST_FILE" ]; then
		while IFS= read -r fpath; do
			[ -n "$fpath" ] || continue
			case "$fpath" in
				/etc/config/maofan) continue ;;
			esac
			rm -f "$fpath" 2>/dev/null || true
		done < "$MANIFEST_FILE"
		rm -f "$MANIFEST_FILE"
	fi

	rm -rf /usr/libexec/maofan-stun /tmp/maofan-history.json /tmp/maofan-history.json.new /tmp/maofan-nat.json /tmp/maofan-wallpapers.json /tmp/luci-indexcache* /tmp/luci-modulecache
	[ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd reload >/dev/null 2>&1 || true
	log "Удаление завершено. /etc/config/maofan и все сетевые настройки сохранены."
	exit 0
}

[ "$ACTION" = "uninstall" ] && do_uninstall

[ -n "$FETCH_TOOL" ] || die "Не найден curl / uclient-fetch / wget; невозможно скачать пакеты"

# Проверка шаблонизатора LuCI на ucode (отличие OpenWrt 23.05+ от старых Lua-версий 21.02 / 22.03)
if [ ! -d /usr/share/ucode/luci/template ]; then
	die "В прошивке используется старая Lua-версия LuCI (не найден /usr/share/ucode/luci/template), например OpenWrt 21.02 / 22.03 или старая заводская прошивка. MaoFan поддерживает только LuCI на ucode в OpenWrt / ImmortalWrt 23.05 / 24.10 / 25.12+."
fi

# Проверка свободного места (не менее 300 КБ)
avail_kb="$(df -k /overlay 2>/dev/null | awk 'NR==2 {print $4}')"
if [ -z "$avail_kb" ]; then
	avail_kb="$(df -k / 2>/dev/null | awk 'NR==2 {print $4}')"
fi
if [ -n "$avail_kb" ] && [ "$avail_kb" -lt 300 ] 2>/dev/null; then
	die "Недостаточно свободного места на роутере (около ${avail_kb} КБ; требуется не менее 300 КБ)"
fi

# Определение номера версии
detect_latest_version() {
	raw="$(fetch_text "$META_URL" 5 || true)"
	ver="$(printf '%s' "$raw" | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"v\{0,1\}\([0-9][0-9.]*\)".*/\1/p' | head -n 1)"
	if [ -n "$ver" ]; then
		printf '%s\n' "$ver"
		return 0
	fi
	raw="$(fetch_text "$API_URL" 6 || true)"
	ver="$(printf '%s' "$raw" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\{0,1\}\([0-9][0-9.]*\)".*/\1/p' | head -n 1)"
	if [ -n "$ver" ]; then
		printf '%s\n' "$ver"
		return 0
	fi
	printf '%s\n' "$DEFAULT_VER"
}

if [ -n "$REQ_VER" ]; then
	VERSION="$(printf '%s' "$REQ_VER" | sed 's/^[vV]//')"
else
	log "Проверка последней версии..."
	VERSION="$(detect_latest_version)"
fi

case "$VERSION" in
	*-r*)
		PKG_VER="$VERSION"
		TAG_VER="v$(printf '%s' "$VERSION" | sed 's/-r[0-9]*$//')"
		;;
	*)
		PKG_VER="${VERSION}-${DEFAULT_REL}"
		TAG_VER="v${VERSION}"
		;;
esac

log "Подготовка к установке MaoFan ${PKG_VER} (менеджер пакетов: ${PKG_MGR}, загрузчик: ${FETCH_TOOL})"

TMP_DIR="$(mktemp -d /tmp/maofan-install.XXXXXX)"
BASE_URL="https://github.com/${REPO}/releases/download/${TAG_VER}"

download_asset() {
	fname="$1"
	dest="$TMP_DIR/$fname"
	raw_url="${BASE_URL}/${fname}"

	if [ -n "$CUSTOM_MIRROR" ]; then
		m_prefix="$(printf '%s' "$CUSTOM_MIRROR" | sed 's:/*$::')"
		if fetch_to_file "${m_prefix}/${raw_url}" "$dest" 25; then
			return 0
		fi
	fi

	# Сначала прямое подключение к GitHub; при ошибке используются зеркала
	for prefix in "" "https://ghfast.top/" "https://gh-proxy.com/"; do
		if fetch_to_file "${prefix}${raw_url}" "$dest" 25; then
			return 0
		fi
	done
	return 1
}

if [ "$PKG_MGR" = "apk" ]; then
	PKG1="maofan-data-${PKG_VER}.apk"
	PKG2="luci-app-maofan-${PKG_VER}.apk"
	PKG3="luci-theme-maofan-${PKG_VER}.apk"
	PKG4="maofan-stun-${PKG_VER}.apk"
else
	PKG1="maofan-data_${PKG_VER}_all.ipk"
	PKG2="luci-app-maofan_${PKG_VER}_all.ipk"
	PKG3="luci-theme-maofan_${PKG_VER}_all.ipk"
	PKG4=""
fi

detect_stun_arch() {
	m="$(uname -m 2>/dev/null || true)"
	darch="$(sed -n "s/^DISTRIB_ARCH=['\"]*\\([^'\"]*\\)['\"]*/\\1/p" /etc/openwrt_release 2>/dev/null | head -n 1 || true)"
	case "$m" in
		aarch64|arm64) echo "linux-arm64" ;;
		x86_64|amd64)  echo "linux-amd64" ;;
		i386|i686)     echo "linux-386" ;;
		armv7*|armv6*) echo "linux-armv7" ;;
		riscv64)       echo "linux-riscv64" ;;
		mips*)
			case "$darch" in
				mipsel*) echo "linux-mipsel" ;;
				mips_*)  echo "linux-mips" ;;
				*)
					ei="$(dd if=/bin/sh bs=1 skip=5 count=1 2>/dev/null | od -An -tx1 2>/dev/null | tr -d ' \n' || true)"
					if [ "$ei" = "01" ]; then echo "linux-mipsel"; else echo "linux-mips"; fi
					;;
			esac
			;;
		*) echo "" ;;
	esac
}

STUN_ARCH="$(detect_stun_arch)"
STUN_ASSET=""
if [ "$PKG_MGR" != "apk" ] && [ -n "$STUN_ARCH" ]; then
	STUN_ASSET="maofan-stun-${STUN_ARCH}"
fi

PACKAGE_ASSETS="$PKG1 $PKG2 $PKG3"
[ -n "$PKG4" ] && PACKAGE_ASSETS="$PACKAGE_ASSETS $PKG4"
for f in $PACKAGE_ASSETS; do
	log "Загрузка ${f}..."
	download_asset "$f" || die "Не удалось загрузить ${f}. Проверьте сеть или задайте MIRROR=https://ghfast.top/"
done

STUN_DOWNLOADED=0
if [ -n "$STUN_ASSET" ]; then
	log "Загрузка встроенного инструмента проверки STUN ${STUN_ASSET} (около 60 КБ, без зависимостей)..."
	if download_asset "$STUN_ASSET"; then
		STUN_DOWNLOADED=1
	else
		warn "Не удалось загрузить ${STUN_ASSET}; будет использован системный ucode-mod-socket, если он установлен"
	fi
fi

# Необязательная проверка целостности SHA256 (проверяются только загруженные файлы)
if command -v sha256sum >/dev/null 2>&1 && download_asset "SHA256SUMS.txt"; then
	log "Проверка SHA256 установочных пакетов..."
	: > "$TMP_DIR/verify.sums"
	for f in $PACKAGE_ASSETS; do
		grep "  ${f}\$" "$TMP_DIR/SHA256SUMS.txt" >> "$TMP_DIR/verify.sums" || true
	done
	if [ "$STUN_DOWNLOADED" -eq 1 ]; then
		grep "  ${STUN_ASSET}\$" "$TMP_DIR/SHA256SUMS.txt" >> "$TMP_DIR/verify.sums" || true
	fi
	if [ -s "$TMP_DIR/verify.sums" ]; then
		(cd "$TMP_DIR" && sha256sum -c verify.sums >/dev/null 2>&1) || \
			die "Проверка SHA256 не пройдена. Установка остановлена"
	fi
fi

# Проверка основных зависимостей по фактическому запуску (достаточно встроенных в LuCI ucode + fs/ubus/uci + rpcd; дополнительных зависимостей нет)
MISSING_DEPS=""
check_runtime_deps() {
	MISSING_DEPS=""
	if ! command -v ucode >/dev/null 2>&1; then
		MISSING_DEPS="ucode ucode-mod-fs ucode-mod-ubus ucode-mod-uci"
	else
		ucode -e "require('fs')" >/dev/null 2>&1 || MISSING_DEPS="$MISSING_DEPS ucode-mod-fs"
		ucode -e "require('ubus')" >/dev/null 2>&1 || MISSING_DEPS="$MISSING_DEPS ucode-mod-ubus"
		ucode -e "require('uci')" >/dev/null 2>&1 || MISSING_DEPS="$MISSING_DEPS ucode-mod-uci"
	fi
	if ! command -v rpcd >/dev/null 2>&1 && [ ! -x /sbin/rpcd ] && [ ! -x /etc/init.d/rpcd ]; then
		MISSING_DEPS="$MISSING_DEPS rpcd"
	fi
	MISSING_DEPS="$(printf '%s' "$MISSING_DEPS" | sed 's/^ *//')"
}

ensure_deps() {
	check_runtime_deps

	# Если остался несовместимый ucode-mod-socket (часто после обновления SNAPSHOT между сборками), удалить его автоматически
	if [ -f /usr/lib/ucode/socket.so ] && ! ucode -e "require('socket')" >/dev/null 2>&1; then
		warn "Обнаружен остаток несовместимого ucode-mod-socket; выполняется автоматическая очистка..."
		if [ "$PKG_MGR" = "apk" ]; then
			apk del ucode-mod-socket >/dev/null 2>&1 || true
		elif [ "$PKG_MGR" = "opkg" ]; then
			opkg remove ucode-mod-socket >/dev/null 2>&1 || true
		fi
	fi

	[ -z "$MISSING_DEPS" ] && return 0

	case "$PKG_MGR" in
		opkg)
			opkg update >/dev/null 2>&1 || warn "opkg update завершился ошибкой; пробуем установить зависимости напрямую"
			log "Установка недостающих основных зависимостей через opkg: ${MISSING_DEPS}..."
			# shellcheck disable=SC2086
			opkg install $MISSING_DEPS || die "Не удалось установить обязательные зависимости: ${MISSING_DEPS} (проверьте доступность репозиториев или установите их вручную)"
			;;
		apk)
			apk update >/dev/null 2>&1 || warn "apk update завершился ошибкой; пробуем установить зависимости напрямую"
			log "Установка недостающих основных зависимостей через apk: ${MISSING_DEPS}..."
			# shellcheck disable=SC2086
			apk add $MISSING_DEPS || die "Не удалось установить обязательные зависимости: ${MISSING_DEPS} (проверьте доступность репозиториев или установите их вручную)"
			;;
		*)
			die "В системе отсутствуют необходимые компоненты: ${MISSING_DEPS}; рабочий менеджер пакетов не найден"
			;;
	esac
}

install_stun_bin() {
	[ "$STUN_DOWNLOADED" -eq 1 ] || return 0
	chmod 0755 "$TMP_DIR/$STUN_ASSET" 2>/dev/null || return 0
	if "$TMP_DIR/$STUN_ASSET" -V >/dev/null 2>&1; then
		mkdir -p /usr/libexec
		cp -f "$TMP_DIR/$STUN_ASSET" /usr/libexec/maofan-stun.new
		chmod 0755 /usr/libexec/maofan-stun.new
		mv -f /usr/libexec/maofan-stun.new /usr/libexec/maofan-stun
		log "Установлен встроенный STUN-инструмент без зависимостей (/usr/libexec/maofan-stun, ${STUN_ARCH})"
	else
		warn "${STUN_ASSET} несовместим с архитектурой CPU; пропускаем"
	fi
}

install_via_unpack() {
	log "Установка трёх компонентов в универсальном режиме распаковки (${PKG_MGR})..."
	mkdir -p /etc/maofan "$TMP_DIR/unpack"
	had_cfg=0
	[ -f /etc/config/maofan ] && had_cfg=1
	[ "$had_cfg" -eq 1 ] && cp -p /etc/config/maofan "$TMP_DIR/maofan.cfg.bak"

	: > "$TMP_DIR/manifest.raw"
	for pkgfile in "$PKG1" "$PKG2" "$PKG3"; do
		pdir="$TMP_DIR/unpack/${pkgfile%.ipk}"
		mkdir -p "$pdir"
		tar -xzf "$TMP_DIR/$pkgfile" -C "$pdir" || die "Не удалось распаковать ${pkgfile}"
		[ -f "$pdir/data.tar.gz" ] || die "Неверный формат ${pkgfile} (нет data.tar.gz)"
		tar -tzf "$pdir/data.tar.gz" | sed -n 's:^\./:/:p' >> "$TMP_DIR/manifest.raw" || true
		tar -xzf "$pdir/data.tar.gz" -C / || die "Не удалось извлечь файлы из ${pkgfile}"
	done

	if [ "$had_cfg" -eq 1 ]; then
		mv -f "$TMP_DIR/maofan.cfg.bak" /etc/config/maofan
	fi

	: > "$TMP_DIR/manifest.new"
	while IFS= read -r fpath; do
		[ -n "$fpath" ] || continue
		if [ -f "$fpath" ] || [ -L "$fpath" ]; then
			printf '%s\n' "$fpath" >> "$TMP_DIR/manifest.new"
		fi
	done < "$TMP_DIR/manifest.raw"
	sort -u "$TMP_DIR/manifest.new" > "$MANIFEST_FILE"

	[ -x /etc/uci-defaults/30-luci-theme-maofan ] && /etc/uci-defaults/30-luci-theme-maofan || true
	[ -x /etc/init.d/maofan-collector ] && /etc/init.d/maofan-collector enable >/dev/null 2>&1 || true
	[ -x /etc/init.d/maofan-collector ] && /etc/init.d/maofan-collector restart >/dev/null 2>&1 || true
	# Обновление временных меток базы пакетов для сброса кэша статических ресурсов LuCI (?v=)
	[ -f /lib/apk/db/installed ] && touch /lib/apk/db/installed 2>/dev/null || true
	[ -f /usr/lib/opkg/status ] && touch /usr/lib/opkg/status 2>/dev/null || true
}

install_via_apk() {
	log "Установка четырёх компонентов через APK..."
	# Все локальные APK передаются одним вызовом, чтобы apk-resolver видел maofan-stun
	# и остальные локальные зависимости одновременно.
	apk add --allow-untrusted "$TMP_DIR/$PKG1" "$TMP_DIR/$PKG2" "$TMP_DIR/$PKG3" "$TMP_DIR/$PKG4" || \
		die "Не удалось установить APK-пакеты MaoFan. Проверьте apk update и доступность репозиториев OpenWrt."
}

install_via_opkg() {
	log "Установка трёх компонентов через opkg..."
	# Внимание: Не использовать --force-reinstall: postrm старой темы может сбросить настройки темы
	if opkg install "$TMP_DIR/$PKG1" "$TMP_DIR/$PKG2" "$TMP_DIR/$PKG3"; then
		return 0
	fi
	warn "Стандартная установка opkg не удалась (возможно, база пакетов SNAPSHOT/кастомной прошивки не совпадает с системными компонентами). Среда проверена; пробуем --nodeps..."
	if opkg install --nodeps "$TMP_DIR/$PKG1" "$TMP_DIR/$PKG2" "$TMP_DIR/$PKG3"; then
		return 0
	fi
	warn "opkg --nodeps также завершился ошибкой; переход к универсальной установке распаковкой..."
	install_via_unpack
}

ensure_deps
if [ "$PKG_MGR" = "apk" ]; then
	install_via_apk
elif [ "$PKG_MGR" = "opkg" ]; then
	install_via_opkg
else
	install_via_unpack
fi
install_stun_bin

# Очистка кэша LuCI и перезагрузка rpcd (если новый интерфейс ubus не появился, будет выполнен restart)
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache
if [ -x /etc/init.d/rpcd ]; then
	/etc/init.d/rpcd reload >/dev/null 2>&1 || true
	if command -v ubus >/dev/null 2>&1 && ! ubus list maofan >/dev/null 2>&1; then
		/etc/init.d/rpcd restart >/dev/null 2>&1 || true
	fi
fi

# Включение темы MaoFan по умолчанию (существующие настройки сохраняются)
if [ "$AUTO_ENABLE" -eq 1 ] && command -v uci >/dev/null 2>&1; then
	uci set luci.themes.Maofan='/luci-static/maofan'
	uci set luci.main.mediaurlbase='/luci-static/maofan'
	uci commit luci
	log "Тема MaoFan включена автоматически"
fi

# Очистка старого кэша NAT для повторной проверки после обновления
rm -f /tmp/maofan-nat.json

# Проверка механизма учёта трафика отдельных устройств
if ! command -v nlbw >/dev/null 2>&1; then
	if [ -r /proc/net/nf_conntrack ]; then
		log "nlbwmon не найден; автоматически включён встроенный облегчённый учёт трафика устройств через conntrack (без дополнительных зависимостей)"
	elif [ "$PKG_MGR" = "apk" ]; then
		warn "nlbwmon и conntrack не обнаружены; статистика трафика отдельных устройств будет недоступна (необязательно: apk add nlbwmon luci-app-nlbwmon)"
	else
		warn "nlbwmon и conntrack не обнаружены; статистика трафика отдельных устройств будет недоступна (необязательно: opkg install nlbwmon luci-app-nlbwmon)"
	fi
fi

lan_ip="$(uci -q get network.lan.ipaddr 2>/dev/null | awk '{print $1}' | cut -d/ -f1 || true)"
log "=============================================="
log "Установка MaoFan ${PKG_VER} завершена!"
if [ -n "$lan_ip" ]; then
	log "Обновите страницу или войдите в LuCI заново: http://${lan_ip}/"
else
	log "Обновите страницу или войдите в панель управления LuCI заново"
fi
log "Примечание: если после первого обновления появится сообщение о недостатке прав, выйдите из LuCI и войдите снова."
log "=============================================="
