#!/bin/sh

ROOTDIR="/root/bin"
TMPDIR="/tmp"

WWWDIR=$(readlink /var/www)
[ -z "$WWWDIR" ] && WWWDIR="/var/www"

MODE=""
DEV_NAME="ББИ II"
MODE_NAME="---"

if [ ! -f ${ROOTDIR}/.ATLAS -a ! -f ${ROOTDIR}/.SARA2 -a ! -f ${ROOTDIR}/.SIU ]; then
    touch "${ROOTDIR}/.ATLAS"
fi

if [ -f ${ROOTDIR}/.ATLAS ]; then
    MODE="ATLAS"
    MODE_NAME="Атлас"
    APP_NAME="bbi2-atlas"
    APPDIR="${ROOTDIR}/atlas"
    CFGFILE="${APPDIR}/atlas.cfg"
    WITSCFGFILE="${APPDIR}/wits.cfg"
    STATUSFILE="${APPDIR}/atlas.sts"
    TELEMETRYFILE="${TMPDIR}/telemetry-atlas.txt"
    ATLAS_DIR="${APPDIR}"
    touch "${ATLAS_DIR}/.ATLAS"
fi

if [ -f ${ROOTDIR}/.SARA2 ]; then
    MODE="SARA2"
    MODE_NAME="Sara2"
    APP_NAME="bbi2-sara2"
    APPDIR="${ROOTDIR}/sara2"
    CFGFILE="${APPDIR}/sara2.cfg"
    STATUSFILE="${APPDIR}/sara2.sts"
    TELEMETRYFILE="${TMPDIR}/telemetry-sara2.txt"
    SARA2_DIR="${APPDIR}"
    touch "${SARA2_DIR}/.SARA2"
fi

if [ -f ${ROOTDIR}/.SIU ]; then
    MODE="SIU"
    MODE_NAME="APS SIU"
    APP_NAME="bbi2-siu"
    APPDIR="${ROOTDIR}/aps"
    CFGFILE="${APPDIR}/siu.cfg"
    WITSCFGFILE="${APPDIR}/wits.cfg"
    STATUSFILE="${APPDIR}/siu.sts"
    TELEMETRYFILE="${TMPDIR}/telemetry-siu.txt"
    SIU_DIR="${APPDIR}"
    touch "${SIU_DIR}/.SIU"
fi

APPCTRL="app-ctrl"
ADCCFGFILE="${APPDIR}/adc.cfg"
APPLOGFILE="/var/log/${APP_NAME}.log"

WCPVERFILE="${WWWDIR}/cgi-bin/bbi/VERSION"

if [ -r "${WCPVERFILE}" ]; then
    TEXT=$(cat "${WCPVERFILE}")
    if [ ! -z "$TEXT" ]; then
        WCPVER_TITLE="$TEXT"
    fi
fi

#----------------------------------------------------------
log()
{
    local NN EE
    while [ $# -gt 0 ]; do
        case "$1" in
            -n) NN="-n"; shift ;;
            -e) EE="-e"; shift ;;
            *)  break ;;
        esac
    done

    if [ -f "${LOG_FILE_UPDATE}" ]; then
        FILE_SIZE=$(wc -c < "${LOG_FILE_UPDATE}" 2>/dev/null)
        if [ "${FILE_SIZE:-0}" -gt "${LOG_FILE_MAX_SIZE}" ]; then
            tail -c "${LOG_FILE_MAX_SIZE}" "${LOG_FILE_UPDATE}" > "${LOG_FILE_UPDATE}.tmp" 2>/dev/null
            mv -f "${LOG_FILE_UPDATE}.tmp" "${LOG_FILE_UPDATE}" 2>/dev/null
        fi
    fi

    echo $NN $EE "$*" >> "${LOG_FILE_UPDATE}"
}

urldecode()
{
    awk 'BEGIN {
        for (i = 0; i < 256; i++) hex[sprintf("%02X", i)] = sprintf("%c", i)
    }
    {
        gsub(/\+/, " ")
        while (match($0, /%[0-9A-Fa-f]{2}/)) {
            code = toupper(substr($0, RSTART + 1, 2))
            $0 = substr($0, 1, RSTART - 1) hex[code] substr($0, RSTART + 3)
        }
        print
    }'
}

read_post_data()
{
    if [ -z "$POST_READ_DONE" ]; then
        if [ -n "$CONTENT_LENGTH" ] && [ "$CONTENT_LENGTH" -gt 0 ]; then
            read -r -n "$CONTENT_LENGTH" POST_DATA
        fi
        POST_READ_DONE=1
    fi
}

get_post_param()
{
    printf '%s' "$POST_DATA" | awk -v key="$1" '
    BEGIN {
        RS = "&"
        for (i = 0; i < 256; i++) hex[sprintf("%02X", i)] = sprintf("%c", i)
    }
    {
        idx = index($0, "=")
        if (idx > 0 && substr($0, 1, idx - 1) == key) {
            val = substr($0, idx + 1)
            gsub(/\+/, " ", val)
            while (match(val, /%[0-9A-Fa-f]{2}/)) {
                code = toupper(substr(val, RSTART + 1, 2))
                val = substr(val, 1, RSTART - 1) hex[code] substr(val, RSTART + 3)
            }
            printf "%s", val
            exit
        }
    }'
}


get_app_uptime()
{
    APP_UPTIME_LABEL="Время_работы"
    APP_UPTIME="---"
    if [ ! -z "${APP_NAME}" ]; then
        APP_UPTIME=$(ps -o comm,etime | awk '$1 == "'${APP_NAME}'" {printf "%s", $2} END {print ""}')
    fi
}

get_system_time()
{
    DATE=$(date "+%d.%m.%Y %H:%M:%S")
    TIMEZONE=$(cat /etc/timezone 2>/dev/null || echo "UTC")
    SYS_TIME="$DATE &nbsp;&nbsp; [$TIMEZONE]"

    SYSUPTIME=$(awk '{
        ts = int($1)
        if (ts < 86400) {
            printf "%02d:%02d:%02d", ts/3600, (ts%3600)/60, ts%60
        } else if (int(ts/2592000) == 0) {
            printf "%d дн %02d:%02d:%02d", (ts%2592000)/86400, ((ts%2592000)%86400)/3600, (((ts%2592000)%86400)%3600)/60, ((ts%2592000)%86400)%60
        } else {
            printf "%d мес %d дн %02d:%02d:%02d", ts/2592000, (ts%2592000)/86400, ((ts%2592000)%86400)/3600, (((ts%2592000)%86400)%3600)/60, ((ts%2592000)%86400)%60
        }
    }' /proc/uptime)
}

set_system_time()
{
    # запрос на синхронизацию времени
    echo "Content-type: text/plain; charset=utf-8"
    echo ""

    get_system_time

    # Очищаем от потенциально опасных символов (оставляем только цифры и точку)
    RAW_TIME=$(echo "$QUERY_STRING" | sed 's/set_time=//')
    CLEAN_TIME=$(echo "$RAW_TIME" | sed 's/[^0-9.]//g')

    # Проверяем, что строка не пустая и соответствует базовой длине формата
    if [ -z "$CLEAN_TIME" ] || [ ${#CLEAN_TIME} -lt 12 ]; then
        echo "ERR_INVALID_FORMAT"
        return
    fi
    if date -s "$CLEAN_TIME" >/dev/null 2>&1; then
        hwclock -w -u >/dev/null 2>&1
        get_system_time
        echo "$DATE<br>[$TIMEZONE]"
    else
        echo "ERR_SET_DATE_FAILED"
    fi
}

get_versions()
{
    V_SERIAL=$(cat /etc/serialno 2>/dev/null || echo "N/A")
    V_SYSTEM=$(cat /etc/os-release 2>/dev/null | grep PRETTY_NAME | cut -d"=" -f 2 | sed s/\"//g || echo "Unknown")
    V_OSNAME=$(uname -a | sed 's/PREEMPT/PREEMPT<br>/')
    V_FW_NAME=$(cat /sys/firmware/devicetree/base/amba/esz7@43c00000/name 2>/dev/null | tr -d '\n\r"')
    V_FW_VER=$(cat /sys/firmware/devicetree/base/amba/esz7@43c00000/version 2>/dev/null | tr -d '\n\r"')
    V_MOD_VER=$(cat /sys/devices/soc0/amba/43c00000.esz7/version 2>/dev/null | grep Module)
    V_ROOTFS_VER=$(head -n 1 /etc/rootfs.issue)

    V_FMWVER="DeviceTree: ${V_FW_NAME} ${V_FW_VER}<br>${V_MOD_VER}<br>Rootfs: ${V_ROOTFS_VER}"

    #if which script; then 
    #    STR=$(script -q -c "${ROOTDIR}/esz7-term -v" /dev/null)
    #else
    #    STR=$(${ROOTDIR}/esz7-term -v 2>/dev/null)
    #fi
    #V_APP2VER=$(echo "$STR" | cut -d '[' -f 1 | tr -d '\n\r')
    #[ -z "$V_APP2VER" ] && V_APP2VER="[no firmware]"

    local STR=$(${APPDIR}/${APPCTRL} version 2>/dev/null)
    V_APP1VER=$(echo "$STR" | cut -d'[' -f 1 | tr -d '\r\n')
    [ -z "$V_APP1VER" ] && V_APP1VER="[no firmware]"

    V_WCPVER="---"
    [ -f "${WCPVERFILE}" ] && V_WCPVER=$(cat ${WCPVERFILE} 2>/dev/null | tr -d '\n\r')
}

get_error_in_telemetry()
{
    if [ -r "${TELEMETRYFILE}" ]; then
        while IFS=' ' read -r key val1 val2 val3 val4 val5 val6 val7; do
            set -- $key $val1 $val2 $val3 $val4 $val5 $val6 $val7
            case "$1" in
                sendto1:) SENDSTATUS1="$2 $3 $4 $5 $6 $7" ;;
                sendto2:) SENDSTATUS2="$2 $3 $4 $5 $6 $7" ;;
                sendto3:) SENDSTATUS3="$2 $3 $4 $5 $6 $7" ;;
            esac
        done < "${TELEMETRYFILE}"
    fi
}

api_get_status()
{
    get_system_time
    get_versions
    get_error_in_telemetry

    local TIME="$DATE<br>[$TIMEZONE]"

    IPADR=$(ip addr show 2>/dev/null | awk '/inet / && /eth0/ {print$2}' | cut -d '/' -f 1 | head -n 1)

    chmod u+x,u-w,g-rwx,o-rwx ${APPDIR}/${APP_NAME} >/dev/null 2>&1
    chmod u+x,u-w,g-rwx,o-rwx ${APPDIR}/${APPCTRL}  >/dev/null 2>&1

    local TASKS
    local STR
    local STATUS="STOP"

    STR=$(cd "${APPDIR}" && ./${APPCTRL} status 2>/dev/null)
    if [ ! -z "${STR}" ]; then
        STATUS="RUN"
        TASKS=$(echo "${STR}" | sed ':a;N;$!ba;s/\n/<br>/g')
    fi

    echo "Content-type: application/json"
    echo "Cache-Control: no-cache"
    echo ""
    echo "{"
    echo "  \"mode\":        \"${MODE}\",  "
    echo "  \"time\":        \"${TIME}\",  "
    echo "  \"sysuptime\":   \"${SYSUPTIME}\","
    echo "  \"status\":      \"${STATUS}\","
    echo "  \"ipadr\":       \"${IPADR}\", "
    echo "  \"serial\":      \"${V_SERIAL}\","
    echo "  \"cfgname\":     \"${CFGFILE}\","
    echo "  \"adccfgname\":  \"${ADCCFGFILE}\","
    echo "  \"app1ver\":     \"${V_APP1VER}\","
    echo "  \"app2ver\":     \"${V_APP2VER}\","
    echo "  \"app3ver\":     \"${V_APP3VER}\","
    echo "  \"system\":      \"${V_SYSTEM}\","
    echo "  \"osname\":      \"${V_OSNAME}\","
    echo "  \"fmwver\":      \"${V_FMWVER}\","
    echo "  \"tasks\":       \"${TASKS}\", "
    echo "  \"sendstatus1\": \"${SENDSTATUS1}\","
    echo "  \"sendstatus2\": \"${SENDSTATUS2}\","
    echo "  \"sendstatus3\": \"${SENDSTATUS3}\""
    echo "}"
}

api_get_network()
{
    # читается вывод /bin/setup/ и формируется JSON-строка
    STR=$(setup)
    IP=$(echo   "$STR" | grep "ip:"      | awk '{print $2}')
    MSK=$(echo  "$STR" | grep "netmask:" | awk '{print $2}')
    GW=$(echo   "$STR" | grep "gateway:" | awk '{print $2}')
    MAC=$(echo  "$STR" | grep "mac:"     | awk '{print $2}')

    echo "Content-type: application/json"
    echo "Cache-Control: no-cache"
    echo ""
    echo "{"
    echo "  \"ip\":   \"$IP\",  "
    echo "  \"msk\":  \"$MSK\", "
    echo "  \"gw\":   \"$GW\",  "
    echo "  \"mac\":  \"$MAC\""
    echo "}"
}

api_save_network()
{
    read_post_data
    NEW_IP=$( get_post_param "net_ip")
    NEW_MSK=$(get_post_param "net_mask")
    NEW_GW=$( get_post_param "net_gw")
    NEW_MAC=$(get_post_param "net_mac")

    setup --ip "$NEW_IP" --msk "$NEW_MSK" --gw "$NEW_GW" --mac  "$NEW_MAC" >/dev/null 2>&1

    echo "Content-Type: text/plain"
    echo ""
    echo "SUCCESS"
}

api_get_services()
{
    # читается вывод /bin/setup/ и формируется JSON-строка
    local STR=$(setup)
    local SSH=$(echo  "$STR" | grep "ssh:"   | awk '{print $2}')
    local FTP=$(echo  "$STR" | grep "ftp:"   | awk '{print $2}')
    local HTTP=$(echo "$STR" | grep "http:"  | awk '{print $2}')

    echo "Content-type: application/json"
    echo "Cache-Control: no-cache"
    echo ""
    echo "{"
    echo "  \"ssh\":  \"$SSH\", "
    echo "  \"ftp\":  \"$FTP\", "
    echo "  \"http\": \"$HTTP\""
    echo "}"
}

api_save_services()
{
    read_post_data
    NEW_SSH=$( get_post_param "ssh")
    NEW_FTP=$( get_post_param "ftp")
    NEW_HTTP=$(get_post_param "http")

    setup --ssh "$NEW_SSH" --ftp "$NEW_FTP" --http "$NEW_HTTP" >/dev/null 2>&1

    #echo "Content-Type: text/plain; charset=UTF-8"
    echo "Content-Type: text/plain"
    echo ""
    echo "SUCCESS"
}

api_get_misc_config()
{
    # читается вывод /bin/setup/ и формируется JSON-строка
    STR=$(setup)
    LANG=$(echo  "$STR" | grep "lang:"   | awk '{print $2}')
    SERNO=$(echo "$STR" | grep "serial:" | awk '{print $2}')

    echo "Content-type: application/json"
    echo "Cache-Control: no-cache"
    echo ""
    echo "{"
    echo "  \"lang\":  \"$LANG\", "
    echo "  \"serno\": \"$SERNO\""
    echo "}"
}

api_save_misc_config()
{
    read_post_data
    NEW_LANG=$( get_post_param "lang")
    NEW_SERNO=$(get_post_param "serno")

    setup --lang "$NEW_LANG" --sno "$NEW_SERNO" >/dev/null 2>&1

    echo "Content-Type: text/plain"
    echo ""
    echo "SUCCESS"
}

api_get_versions()
{
    get_versions

    echo "Content-Type: application/json"
    echo "Cache-Control: no-cache"
    echo ""
    cat << EOF
{
"app_ver": "${APP_NAME}.zip<br>${V_APP1VER}",
"wcp_ver": "wcp.zip<br>Web Control Panel Ver. ${V_WCPVER}",
"fmw_ver": "xme072420.zip<br>${V_FMWVER}"
}
EOF

}

api_get_telemetry()
{
    get_app_uptime

    echo "Content-type: application/json"
    echo "Cache-Control: no-cache"
    echo ""

    if [ ! -f "${TELEMETRYFILE}" ]; then
        echo "{"
        echo "  \"mode\":   \"${MODE}\","
        echo "  \"appuptime\": \"${APP_UPTIME:-0}\","
        echo "  \"appuptime_label\": \"${APP_UPTIME_LABEL:-Online_Time}\""
        echo "}"
        return
    fi

    awk -v uptime="${APP_UPTIME:-0}" -v uptime_label="${APP_UPTIME_LABEL:-Online_Time}" -v mode="${MODE}" '
    BEGIN {
        print "{"
        printf "  \"mode\":      \"%s\",", mode
        printf "  \"appuptime\": \"%s\",", uptime
        printf "  \"appuptime_label\": \"%s\"", uptime_label
    }
    NF >= 2 && $1 ~ /:$/ {
        gsub(/\r/, "")
        key = $1
        sub(/:$/, "", key)

        if (key == "ps1"  || key == "ps2" || key == "hkld" || key == "ch1" || key == "ch2" || key == "ch3" || key == "ch4") {
            printf ",\n  \"%s\": [", key
            for (i = 2; i <= NF; i++) {
                printf "%s%s", (i > 2 ? "," : ""), $i
            }
            printf "]"
        } else if (NF == 3) {
            printf ",\n  \"%s\": \"%s\"", key, $2
            printf ",\n  \"%s_u\": \"%s\"", key, $3
        } else {
            val = substr($0, index($0, $2))
            gsub(/"/, "\\\"", val)
            printf ",\n  \"%s\": \"%s\"", key, val
        }
    }
    END {
        print "\n}"
    }
    ' "${TELEMETRYFILE}" 2>/dev/null || echo "{\"mode\":\"${MODE}\",\"appuptime\":\"${APP_UPTIME:-0}\"}"
}

api_get_protocol()
{
    CONTENT="[отсутствует]"
    if [ -r "${APPLOGFILE}" ]; then
        #LINES=$(wc -l ${APPLOGFILE} | awk {'print $1'})
        #CONTENT=$(tac ${APPLOGFILE} 2>/dev/null | sed ':a;N;$!ba;s/\n/\\n/g')
        LINES=100
        CONTENT=$(tail -n "${LINES}" "${APPLOGFILE}" 2>/dev/null | tac | sed 's/\\/\\\\/g; s/"/\\"/g' | sed ':a;N;$!ba;s/\n/\\n/g')

    fi
    echo "Content-type: application/json"
    echo "Cache-Control: no-cache"
    echo ""
    echo "{"
    echo "  \"lines\":   \"${LINES}\","
    echo "  \"content\": \"${CONTENT}\" "
    echo "}"
}

api_save_atlas_config()
{
    read_post_data
    HOST1=$(   get_post_param "host1")

    PORT11=$(  get_post_param "port11")
    PORT12=$(  get_post_param "port12")
    HOST2=$(   get_post_param "host2")
    PORT21=$(  get_post_param "port21")
    PORT22=$(  get_post_param "port22")
    HOST3=$(   get_post_param "host3")
    PORT31=$(  get_post_param "port31")
    PORT32=$(  get_post_param "port32")
    PROTOVER=$(get_post_param "proto_ver")

    CHNUM_PRESS1=$(get_post_param "press1_chnum")
    CHNUM_PRESS2=$(get_post_param "press2_chnum")
    CHNUM_HKLD=$(  get_post_param "hkld_chnum")

    local head="${CFGFILE}.head"
    awk '/^#/ && !done { print; next } { done=1 }' "${CFGFILE}" > "${head}"

    mv "$head" ${CFGFILE}.new
    printf "host1=%s\n"       "$HOST1"     >> ${CFGFILE}.new
    printf "port11=%d\n"      "$PORT11"    >> ${CFGFILE}.new
    printf "port12=%d\n\n"    "$PORT12"    >> ${CFGFILE}.new

    printf "host2=%s\n"       "$HOST2"     >> ${CFGFILE}.new
    printf "port21=%d\n"      "$PORT21"    >> ${CFGFILE}.new
    printf "port22=%d\n\n"    "$PORT22"    >> ${CFGFILE}.new

    printf "host3=%s\n"       "$HOST3"     >> ${CFGFILE}.new
    printf "port31=%d\n"      "$PORT31"    >> ${CFGFILE}.new
    printf "port32=%d\n\n"    "$PORT32"    >> ${CFGFILE}.new

    printf "proto_ver=%s\n"   "$PROTOVER"  >> ${CFGFILE}.new

    printf "press1_chnum=%-4s       # [1..4]\n" "$CHNUM_PRESS1" >> ${CFGFILE}.new
    printf "press2_chnum=%-4s       # [1..4]\n" "$CHNUM_PRESS2" >> ${CFGFILE}.new
    printf "hkld_chnum=%-4s         # [1..4]\n" "$CHNUM_HKLD"   >> ${CFGFILE}.new

    echo "" >> ${CFGFILE}.new

    local current_date="$(date +%c)"
    awk -v d="# Updated: ${current_date}" '
    NR==1 {
        if ($0 ~ /^# *Updated:/) { print d; next } 
        else { print d; print $0; next }
    } 
    {print}' "${CFGFILE}.new" > "${CFGFILE}"

    rm -f "${CFGFILE}.new" >/dev/null 2>&1

    echo "Content-Type: text/plain"
    echo ""
    echo "SUCCESS"
}

api_save_siu_config()
{
    read_post_data
    ads_cmd_port=$( get_post_param "ads_cmd_port")
    ads_data_port=$(get_post_param "ads_data_port")
    ss_cmd_port=$(  get_post_param "ss_cmd_port")
    ss_dats_port=$( get_post_param "ss_dats_port")
    dtr_cmd_port=$( get_post_param "dtr_cmd_port")
    dtr_data_port=$(get_post_param "dtr_data_port")
    systemunits=$(  get_post_param "systemunits")
    decimal=$(      get_post_param "decimal")
    channels=$(     get_post_param "channels")

    local head="${CFGFILE}.head"
    awk '/^#/ && !done { print; next } { done=1 }' "${CFGFILE}" > "${head}"

    mv "$head" ${CFGFILE}.new

    printf "ads_cmd_port=%d\n"  "$ads_cmd_port"  >> ${CFGFILE}.new
    printf "ads_data_port=%d\n" "$ads_data_port" >> ${CFGFILE}.new
    printf "ss_cmd_port=%d\n"   "$ss_cmd_port"   >> ${CFGFILE}.new
    printf "ss_dats_port=%d\n"  "$ss_dats_port"  >> ${CFGFILE}.new
    printf "dtr_cmd_port=%d\n"  "$dtr_cmd_port"  >> ${CFGFILE}.new
    printf "dtr_data_port=%d\n" "$dtr_data_port" >> ${CFGFILE}.new
    printf "systemunits=%s\n"   "$systemunits"   >> ${CFGFILE}.new
    printf "decimal=%s\n"       "$decimal"       >> ${CFGFILE}.new
    printf "channels=%s\n"      "$channels"      >> ${CFGFILE}.new

    local current_date="$(date +%c)"
    awk -v d="# Updated: ${current_date}" '
    NR==1 {
        if ($0 ~ /^# *Updated:/) { print d; next } 
        else { print d; print $0; next }
    } 
    {print}' "${CFGFILE}.new" > "${CFGFILE}"

    rm -f "${CFGFILE}.new" >/dev/null 2>&1

    echo "Content-Type: text/plain"
    echo ""
    echo "SUCCESS"
}

api_get_sara2_config()
{
    if [ ! -s "${CFGFILE}" ]; then
        local current_date="$(date +%c)"
        printf "# $current_date\n#\n"  > "${CFGFILE}"
        printf "ServerPort=13675\n"    >> ${CFGFILE}
        printf "BroadcastPort=13677\n" >> ${CFGFILE}
    fi
    echo "Content-Type: text/plain; charset=UTF-8"
    echo ""
    cat "${CFGFILE}" 2>/dev/null
}

api_save_sara2_config()
{
    read_post_data
    SERVERPORT=$(get_post_param "ServerPort")
    BROADCASTPORT=$(get_post_param "BroadcastPort")

    local head="${CFGFILE}.head"
    awk '/^#/ && !done { print; next } { done=1 }' "${CFGFILE}" > "${head}"

    mv "$head" ${CFGFILE}.new

    printf "ServerPort=%d\n"    "$SERVERPORT"    >> ${CFGFILE}.new
    printf "BroadcastPort=%d\n" "$BROADCASTPORT" >> ${CFGFILE}.new

    echo "" >> ${CFGFILE}.new

    local current_date="$(date +%c)"
    awk -v d="# Updated: ${current_date}" '
    NR==1 {
        if ($0 ~ /^# *Updated:/) { print d; next } 
        else { print d; print $0; next }
    } 
    {print}' "${CFGFILE}.new" > "${CFGFILE}"

    rm -f "${CFGFILE}.new" >/dev/null 2>&1

    echo "Content-Type: text/plain"
    echo ""
    echo "SUCCESS"
}

get_adc_ref()
{
    if [ ! -s "${ADCCFGFILE}" ]; then
        echo "ref=2.5\n" >> ${ADCCFGFILE}
    fi
    ADC_REF_LINE=$(grep "^ref=" "${ADCCFGFILE}")
    local REF="$(echo "${ADC_REF_LINE}" | cut -d= -f 2)"
    ADC_SCALE_LINE="$(printf "scale=%0.16f\n" $(echo "${REF}/((2^23)-1)" | bc -l))"
}

api_get_adc_config()
{
    get_adc_ref
    echo -e "Content-Type: text/plain; charset=UTF-8\n"
    echo "$ADC_REF_LINE"
    echo "$ADC_SCALE_LINE"
}

api_save_adc_config()
{
    read_post_data
    REF=$(get_post_param "ref" | tr ',' '.')

    cp -v "${ADCCFGFILE}" "${ADCCFGFILE}.bak" >/dev/null 2>&1
    if grep -q "^ref=" "${ADCCFGFILE}"; then
        sed "s/^ref=.*/ref=${REF}/" -i "${ADCCFGFILE}"
    else
        echo "ref=${REF}\n" >> "${ADCCFGFILE}"
    fi

    local SCALE=$(printf "%0.16f" $(echo "${REF}/((2^23)-1)" | bc -l))
    #if grep -q "^scale=" "${ADCCFGFILE}"; then
    #    sed "s/^scale=.*/scale=${SCALE}/" -i "${ADCCFGFILE}"
    #else
    #    echo "scale=${SCALE}\n" >> "${ADCCFGFILE}"
    #fi

    #echo "" >> ${ADCCFGFILE}.new

    local current_date="$(date +%c)"
    awk -v d="# Updated: ${current_date}" '
    NR==1 {
        if ($0 ~ /^# *Updated:/) { print d; next } 
        else { print d; print $0; next }
    } 
    {print}' "${ADCCFGFILE}" > "${ADCCFGFILE}.upd"
    mv "${ADCCFGFILE}.upd" "${ADCCFGFILE}"

    echo "Content-Type: text/plain"
    echo ""
    echo "SUCCESS ${SCALE}"
}

api_get_wits_config()
{
    if [ ! -r ${WITSCFGFILE} ]; then
        current_date="$(date +%c)"
        cat > ${WITSCFGFILE} << EOF
# Created: ${current_date}
#
port=5005
rec01=The Well
rec03=151
pressure1=21
pressure2=41
hookload=14
encoder1=12
encoder2=42

EOF
    fi

    echo "Content-Type: text/plain; charset=UTF-8"
    echo ""
    cat "${WITSCFGFILE}" 2>/dev/null
}

api_save_wits_config()
{
    read_post_data
    PORT=$(     get_post_param "port")
    WELLID=$(   get_post_param "wellid" | tr ' :.,' '____')
    RECID=$(    get_post_param "recid")
    PS1_CODE=$( get_post_param "ps1_code")
    PS2_CODE=$( get_post_param "ps2_code")
    HKLD_CODE=$(get_post_param "hkld_code")
    ENC1_CODE=$(get_post_param "enc1_code")
    ENC2_CODE=$(get_post_param "enc2_code")

    local head="${WITSCFGFILE}.head"
    awk '/^#/ && !done { print; next } { done=1 }' "${WITSCFGFILE}" > "${head}"

    mv "$head" ${WITSCFGFILE}.new
    printf "port=%d\n"        "$PORT"      >> ${WITSCFGFILE}.new
    printf "rec01=%s\n"       "$WELLID"    >> ${WITSCFGFILE}.new
    printf "rec03=%s\n"       "$RECID"     >> ${WITSCFGFILE}.new
    printf "pressure1=%02d\n" "$PS1_CODE"  >> ${WITSCFGFILE}.new
    printf "pressure2=%02d\n" "$PS2_CODE"  >> ${WITSCFGFILE}.new
    printf "hookload=%02d\n"  "$HKLD_CODE" >> ${WITSCFGFILE}.new
    printf "encoder1=%02d\n"  "$ENC1_CODE" >> ${WITSCFGFILE}.new
    printf "encoder2=%02d\n"  "$ENC2_CODE" >> ${WITSCFGFILE}.new

    local current_date="$(date +%c)"
    awk -v d="# Updated: ${current_date}" '
    NR==1 {
        if ($0 ~ /^# *Updated:/) { print d; next } 
        else { print d; print $0; next }
    } 
    {print}' "${WITSCFGFILE}.new" > "${WITSCFGFILE}"

    rm -f "${WITSCFGFILE}.new" >/dev/null 2>&1

    echo "Content-Type: text/plain"
    echo ""
    echo "SUCCESS"
}

get_archive_format()
{
    TARGET_FILE="$1"

    if [ ! -f "$TARGET_FILE" ]; then
        echo "file not found"
        return
    fi

    HEX=$(hexdump -n 8 -e '8/1 "%02x"' "$TARGET_FILE" 2>/dev/null)
    case "$HEX" in
        504b0304*)      echo "zip"      ;;
        1f8b08*)        echo "tar.gz"   ;;
        425a68*)        echo "tar.bz2"  ;;
        377abcaf271c*)  echo "7z"       ;;
        526172211a07*)  echo "rar"      ;;
        *)              echo "unkn"     ;;
    esac
}

keep_last_files() 
{
    local MAX=$1
    local WORKDIR="$2"
    local PATTERN="$3"

    cmd="ls -rt1 $WORKDIR | grep -E \"^${PATTERN}\" | head -n -${MAX}"
    FILES=$($cmd)
    #log "FILES: $FILES"
    for file in $FILES; do
       rm -rf "$WORKDIR/$file" >/dev/null 2>&1
    done
    NUM=$(echo -n "$FILES" | wc -w)
    #log "$NUM"
    return $NUM
}


mount_uboot()
{
    # монтирование раздела загрузки
    local DIR="$1"
    if ! mount | grep "$DIR" >/dev/null 2>&1; then
        log "MOUNT:   $DIR"
        local TEXT=$(mount $DIR 2>&1)
        if [ $? -ne 0 ]; then
            msg="ERR_MOUNT_FAILED"
            echo "${msg}"
            log "$TEXT"
            log -e "${msg}\n"
            return 1
        fi
    fi
    return 0
}

umount_uboot()
{
    # демонтирование раздела загрузки
    local DIR="$1"
    if mount | grep "$DIR" >/dev/null 2>&1; then
        log "UMOUNT:  $DIR"
        TEXT="$(umount $DIR 2>&1)"
        if [ $? -ne 0 ]; then
            msg="ERR_UMOUNT_FAILED"
            echo "${msg}"
            log "$TEXT"
            log -e "${msg}\n"
            return 1
        fi
    fi
    return 0
}

save_binary()
{
    local FILENAME="$1"
    local TARGETFILE="$2"

    # имя временного файлв (с mime-заголовками и прочим)
    local RAWFILE="${STASHDIR}/${FILENAME}.raw"
    log "RAWFILE: $RAWFILE"

    # имя файла 'очищенного'
    TARGETFILE="${STASHDIR}/${TARGETFILE}.zip"

    # Читается бинарное тело POST-запроса заданной длины из стандартного ввода (stdin)
    log "LENGTH:  $(printf "%8d" $CONTENT_LENGTH)"
    head -c "$CONTENT_LENGTH" > "$RAWFILE"
    if [ ! -f "$RAWFILE" ]; then
        echo "ERR_FILE_NOT_SAVED"
        log "ERROR: $RAWFILE NOT SAVED"
        rm -f "$RAWFILE" >/dev/null 2>&1
        return 1
    fi

    local RAWFILE_SIZE=$(wc -c < "$RAWFILE")
    # ищется смещение первой пустой строки (конец заголовка)
    # переводится в десятичный вид
    local HEADER_SIZE=$(head -c 512 "$RAWFILE" | hexdump -v -e '/1 "%02x "' | awk '{
        idx = index($0, "0d 0a 0d 0a")
        if (idx > 0) {
            print (idx - 1) / 3 + 4
            exit
        }
    }')

    local BOUNDARY="${CONTENT_TYPE#*boundary=}"
    local BOUNDARY_LEN=$(printf "%s" "$BOUNDARY" | wc -c)
    local TAIL_SIZE=$((BOUNDARY_LEN + 8))
    local PAYLOAD_SIZE=$((RAWFILE_SIZE - HEADER_SIZE - TAIL_SIZE))
    local SKIP_LEN=$((HEADER_SIZE + 1))

    log "SIZE:    $(printf "%8d" $RAWFILE_SIZE)"
    log "HEADER:  $(printf "%8d" $HEADER_SIZE)"
    log "TAIL:    $(printf "%8d" $TAIL_SIZE)"
    log "PAYLOAD: $(printf "%8d" $PAYLOAD_SIZE)"

    tail -c +"${SKIP_LEN}" "${RAWFILE}" | head -c -"${TAIL_SIZE}" > "$TARGETFILE"
    log "SAVED:   $TARGETFILE"

    local CALCULATED_HASH=$(sha256sum -b "$TARGETFILE" | awk '{print $1}')
    log -n "HASH:    $CALCULATED_HASH - "
    if [ "$CALCULATED_HASH" != "$EXPECTED_HASH" ]; then
        msg="ERR_HASH_MISMATCH"
        echo "${msg}"
        log "WRONG"
        log -e "${msg}\n"
        rm -f "$RAWFILE" >/dev/null 2>&1
       return 1
    fi
    log "OK"
    rm -f "$RAWFILE" >/dev/null 2>&1
    SAVED_FILENAME="$TARGETFILE"
    return 0
}

update_app()
{
    local cmd msg TEXT
    UNPACK_DIR="$1"

    # проверка содержимого обновления
    TARGET_NAME=""
    if test -f "${UNPACK_DIR}/${APP_NAME}"; then
        TARGET_NAME="${APP_NAME}"
        TARGET_FILE="${APPDIR}/${TARGET_NAME}"

        if [ "${APP_NAME#*atlas*}" != "$APP_NAME" ]; then
            SIGNATURE=".serno_atlas atlas_run atlas_stop Firmware Vers."

        elif [ "${APP_NAME#*sara2*}" != "$APP_NAME" ]; then
            SIGNATURE="sara2.cfg sara2cfg SARA2CDA Firmware Vers."

        elif [ "${APP_NAME#*siu*}" != "$APP_NAME" ]; then
            SIGNATURE=".serno_siu [SIU] siu-data-cli siu-cmd-cli Firmware Vers."
        fi

     elif test -f "${UNPACK_DIR}/esz7-term"; then
        TARGET_NAME="esz7-term"
        TARGET_FILE="${ROOTDIR}/${TARGET_NAME}"
        SIGNATURE="Firmware Vers:"
     fi

    if [ -z "${TARGET_NAME}" ]; then
        msg="ERR_UPDATE_NAME_WRONG"
        echo "${msg}"
        log -e "${msg}\n"
        return 1
    fi

    # контроль правильности файла
    for sign in ${SIGNATURE} ; do
        NUM="$(strings "${UNPACK_DIR}/${TARGET_NAME}" | grep "${sign}" | wc -l)"
        if [ "$NUM" -eq 0 ]; then
            msg="ERR_UPDATE_CONTENT_WRONG"
            echo "${msg}"
            log -e "${msg} - signature not found\n"
            return 1
        fi
    done

    # сохранение предыдущей версии
    if [ -f "$TARGET_FILE" ]; then
        local DATE=$(date "+%Y%m%d-%H%M%S")
        BACKUPDIR="${STASHDIR}/${TARGET_NAME}-${DATE}"
        log "BACKUP:  $TARGET_FILE -> $BACKUPDIR"
        mkdir -p $BACKUPDIR >/dev/null 2>&1
        cmd="cp -f $TARGET_FILE $BACKUPDIR/"
        TEXT=$($cmd 2>&1)
        if [ $? -ne 0 ]; then
            msg="ERR_BACKUP_FAILED"
            echo "${msg}"
            log "BACKUP:  $cmd"
            log "$TEXT"
            log -e "${msg}\n"
            return 1
        fi
        [ ! -z "$TEXT" ] && log "$TEXT"
    fi

    # deleting more than five backups.
    keep_last_files 5 "${STASHDIR}" "${TARGET_NAME}-[0-9]{8}-[0-9]{6}"
    local NUM="$?"
    [ $NUM -ne 0 ] && log "BACKUP:  ${NUM} OLD RECORDS REMOVED"

    sync

    # replacing the current firmware
    cmd="cp -fv ${UNPACK_DIR}/${TARGET_NAME} ${TARGET_FILE}"
    TEXT=$(${cmd} 2>&1)
    if [ $? -ne 0 ]; then
        msg="ERR_UPDATE_FAILED"
        echo "${msg}"
        log "UDPATE: $cmd"
        log "$TEXT"
        log -e "${msg}\n"
        return 1
    fi
    log "UPGRADE: $TEXT"

    TEXT=$(chmod -v 500 ${TARGET_FILE})
    log "$TEXT"
    echo "SUCCESS"
    return 0
}

update_wcp()
{
    local cmd msg local TEXT
    local UNPACK_DIR="$1"

    # checking update content
    local list="cgi-bin/bbi/control cgi-bin/bbi/VERSION favicon.ico index.html sha256.min.js logo-64.png"
    for f in $list ; do
        if ! test -f "${UNPACK_DIR}/${f}"; then
            msg="ERR_UPDATE_CONTENT_WRONG"
            echo "${msg}"
            log "NOT FOUND: ${UNPACK_DIR}/${f}"
            log "$(ls -la ${UNPACK_DIR})"
            log -e "${msg}\n"
            return 1
        fi
    done

    # saving the previous version
    if [ -d "${WWWDIR}" ]; then
        local DATE=$(date "+%Y%m%d-%H%M%S")
        BACKUPDIR="${STASHDIR}/www-${DATE}"
        log "BACKUP:  $WWWDIR -> $BACKUPDIR"
        mkdir -p $BACKUPDIR >/dev/null 2>&1
        cmd="cp -rf $WWWDIR/. $BACKUPDIR"
        TEXT=$(${cmd} 2>&1)
        if [ $? -ne 0 ]; then
            msg="ERR_BACKUP_FAILED"
            echo "${msg}"
            log "BACKUP:  $cmd"
            log "$TEXT"
            log -e "${msg}\n"
            return 1
        fi
        [ ! -z "$TEXT" ] && log "$TEXT"
    fi
    sync

    # deleting more than 5 backups
    keep_last_files 5 "${STASHDIR}" "www-[0-9]{8}-[0-9]{6}"
    local NUM="$?"
    [ $NUM -ne 0 ] && log "BACKUP:  ${NUM} OLD RECORDS REMOVED"

    # replacement of the current version
    [ ! -d "${WWWDIR}" ] && log "$(mkdir -p ${WWWDIR} 2>&1)"
    rm -rfv "${WWWDIR:?}"/* >/dev/null 2>&1
    log "UDGRADE: ${UNPACK_DIR} -> ${WWWDIR}"
    cmd="cp -rf ${UNPACK_DIR}/. ${WWWDIR}"
    TEXT=$(${cmd} 2>&1)
    if [ $? -ne 0 ]; then
        msg="ERR_UPDATE_FAILED"
        echo "${msg}"
        log "UDPATE: $cmd"
        log "$TEXT"
        log -e "${msg}\n"
        return 1
    fi
    [ ! -z "$TEXT" ] && log "$TEXT"

    find ${WWWDIR} -type f -exec chmod -v 600 {} \; >/dev/null 2>&1
    find ${WWWDIR} -type d -exec chmod -v 700 {} \; >/dev/null 2>&1
    log "$(chmod -v 0700 ${WWWDIR}/cgi-bin/bbi/control 2>&1)"
    echo "SUCCESS"
    return 0
}

update_firmware()
{
    local cmd msg local TEXT
    local UNPACK_DIR="$1"

    # checking update content
    local list="system.dtb uImage.bin uRootfs.image.gz boot.scr.mmc.bin boot.scr.qspi.bin boot.scr.sd.bin"
    for f in $list ; do
        if ! test -f "${UNPACK_DIR}/${f}"; then
            msg="ERR_UPDATE_CONTENT_WRONG"
            echo "${msg}"
            log "NOT FOUND: ${UNPACK_DIR}/${f}"
            log "$(ls -la ${UNPACK_DIR})"
            log -e "${msg}\n"
            return 1
        fi
    done

    local UBOOTDIR="/mnt/uboot"
    mount_uboot "$UBOOTDIR"
    [ $? -ne 0 ] && return 1

    # saving the previous version
    local DATE=$(date "+%Y%m%d-%H%M%S")

    BACKUPDIR="${STASHDIR}/uboot-${DATE}"
    log "BACKUP:  $UBOOTDIR -> $BACKUPDIR"
    mkdir -p $BACKUPDIR >/dev/null 2>&1
    cmd="cp -rf ${UBOOTDIR}/. ${BACKUPDIR}"
    TEXT=$(${cmd} 2>&1)
    if [ $? -ne 0 ]; then
        msg="ERR_BACKUP_FAILED"
        echo "${msg}"
        log "BACKUP:  $cmd"
        log "$TEXT"
        log -e "${msg}\n"
        return 1
    fi
    [ ! -z "$TEXT" ] && log "$TEXT"
    sync

    # deleting more than 5 backups
    keep_last_files 5 "${STASHDIR}" "uboot-[0-9]{8}-[0-9]{6}"
    local NUM="$?"
    [ $NUM -ne 0 ] && log "BACKUP:  ${NUM} OLD RECORDS REMOVED"

    # replacement of the current version
    rm -rfv "${WWWDIR:?}"/* >/dev/null 2>&1
    log "UDGRADE: $UNPACK_DIR -> $UBOOTDIR"
    cmd="cp -rf ${UNPACK_DIR}/. ${UBOOTDIR}"
    TEXT=$(${cmd} 2>&1)
    if [ $? -ne 0 ]; then
        msg="ERR_UPDATE_FAILED"
        echo "${msg}"
        log "UDPATE:  $cmd"
        log "$TEXT"
        log -e "${msg}\n"
        return 1
    fi
    [ ! -z "$TEXT" ] && log "$TEXT"
    sync

    # unmounting the boot partition
    umount_uboot "$UBOOTDIR"
    [ $? -ne 0 ] && return 1
    log "REBOOT:  REQUIRED"

    echo "SUCCESS"
    return 0
}

#-----------------------------------------------------------
# Main()
#
# API ROUTER FOR AJAX
# This block handles background requests and 
# immediately terminates the script via `exit 0`.
#

if echo "$QUERY_STRING" | grep -q "api_get_bbi_mode"; then
    echo "Content-Type: text/plain"
    echo ""
    if [ -f "${ROOTDIR}/.ATLAS" ]; then
        rm -f ${ROOTDIR}/.SARA2 >/dev/null 2>&1
        rm -f ${SARA2_DIR}/.SARA2 >/dev/null 2>&1

        rm -f ${ROOTDIR}/.SIU >/dev/null 2>&1
        rm -f ${SIU_DIR}/.SIU >/dev/null 2>&1

        touch "${ATLAS_DIR}/.ATLAS" >/dev/null 2>&1
        echo "ATLAS"

    elif [ -f "${ROOTDIR}/.SARA2" ]; then
        rm -f ${ROOTDIR}/.SIU >/dev/null 2>&1
        rm -f ${SIU_DIR}/.SIU >/dev/null 2>&1

        touch "${SARA2_DIR}/.SARA2" >/dev/null 2>&1
        echo "SARA2"

    elif [ -f "${ROOTDIR}/.SIU" ]; then
        touch "${SIU_DIR}/.SIU" >/dev/null 2>&1
        echo "SIU"

    else
        touch "${ROOTDIR}/.ATLAS" >/dev/null 2>&1
        touch "${ATLAS_DIR}/.ATLAS" >/dev/null 2>&1
        echo "ATLAS"
    fi
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_set_bbi_mode"; then
    read_post_data
    bbimode=$(get_post_param "bbimode")

    if [ "$bbimode" == "ATLAS" ]; then
        rm -f ${ROOTDIR}/.SARA2   >/dev/null 2>&1
        rm -f ${SARA2_DIR}/.SARA2 >/dev/null 2>&1

        rm -f ${ROOTDIR}/.SIU >/dev/null 2>&1
        rm -f ${SIU_DIR}/.SIU >/dev/null 2>&1

        touch ${ROOTDIR}/.ATLAS   >/dev/null 2>&1
        touch ${ATLAS_DIR}/.ATLAS >/dev/null 2>&1

        MODE=$bbimode

    elif [ "$bbimode" == "SARA2" ]; then
        rm -f ${ROOTDIR}/.ATLAS   >/dev/null 2>&1
        rm -f ${ATLAS_DIR}/.ATLAS >/dev/null 2>&1

        rm -f ${ROOTDIR}/.SIU >/dev/null 2>&1
        rm -f ${SIU_DIR}/.SIU >/dev/null 2>&1

        touch ${ROOTDIR}/.SARA2   >/dev/null 2>&1
        touch ${SARA2_DIR}/.SARA2 >/dev/null 2>&1

        MODE=$bbimode

    elif [ "$bbimode" == "SIU" ]; then
        rm -f ${ROOTDIR}/.ATLAS   >/dev/null 2>&1
        rm -f ${ATLAS_DIR}/.ATLAS >/dev/null 2>&1

        rm -f ${ROOTDIR}/.SARA2   >/dev/null 2>&1
        rm -f ${SARA2_DIR}/.SARA2 >/dev/null 2>&1

        touch ${ROOTDIR}/.SIU >/dev/null 2>&1
        touch ${SIU_DIR}/.SIU >/dev/null 2>&1

        MODE=$bbimode
    else
        echo "Content-Type: text/plain"
        echo ""
        echo "ERR_WRONG_MODE"
        exit 0
    fi

    ${ATLAS_DIR}/${APPCTRL} stop >/dev/null 2>&1
    ${SARA2_DIR}/${APPCTRL} stop >/dev/null 2>&1
    ${SIU_DIR}/${APPCTRL} stop >/dev/null 2>&1

    echo "Content-Type: text/plain"
    echo ""
    echo "SUCCESS"
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_status"; then
    api_get_status
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_versions"; then
    api_get_versions
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_telemetry"; then
    api_get_telemetry
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_protocol"; then
    api_get_protocol
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_network"; then
    api_get_network
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_save_network"; then
    api_save_network
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_services"; then
    api_get_services
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_save_services"; then
    api_save_services
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_misc_config"; then
    api_get_misc_config
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_save_misc_config"; then
    api_save_misc_config
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_atlas_config"; then
    echo "Content-Type: text/plain; charset=UTF-8"
    echo ""
    cat "${CFGFILE}" 2>/dev/null
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_save_atlas_config"; then
    api_save_atlas_config
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_sara2_config"; then
    api_get_sara2_config
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_save_sara2_config"; then
    api_save_sara2_config
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_siu_config"; then
    echo "Content-Type: text/plain; charset=UTF-8"
    echo ""
    cat "${CFGFILE}" 2>/dev/null
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_save_siu_config"; then
    api_save_siu_config
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_adc_config"; then
    api_get_adc_config
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_save_adc_config"; then
    api_save_adc_config
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_get_wits_config"; then
    api_get_wits_config
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_save_wits_config"; then
    api_save_wits_config
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_action_start"; then
    echo "" > "${TELEMETRYFILE}"
    chmod +x ${APPDIR}/${APP_NAME} >/dev/null 2>&1
    chmod +x ${APPDIR}/${APPCTRL}  >/dev/null 2>&1
    ${APPDIR}/${APPCTRL} start 2>/dev/null
    sleep 0.5
    STR=$(${APPDIR}/${APPCTRL} status 2>/dev/null)

    echo -e "Content-Type: text/plain\n"
    if ! -z "${STR}" ]; then
        echo "RUN"
    else
        echo "WAIT"
    fi
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_action_restart"; then
    echo "" > "${TELEMETRYFILE}"
    ${APPDIR}/${APPCTRL} restart >/dev/null 2>&1
    echo -e "Content-Type: text/plain\n"
    echo "RESTART"
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_action_stop"; then
    ${APPDIR}/${APPCTRL} stop >/dev/null 2>&1
    echo -e "Content-Type: text/plain\n"
    echo "STOP"
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_action_reboot"; then
    echo -e "Content-Type: text/plain\n"
    echo "REBOOTING"
    # (sleep 1; reboot) &
    (sleep 1; reboot) </dev/null >/dev/null 2>&1 &
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "set_time"; then
    set_system_time
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_app_status"; then
    STR=""
    STR=$(${APPDIR}/${APPCTRL} status 2>/dev/null)
    echo -e "Content-Type: text/plain\n"
    if [ ! -z "$STR" ]; then
        echo "RUNNING"
    else
        echo "STOPPED"
    fi
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_sara2_get_bpos"; then

    local RESPONSE=$(echo -e "/api/get_bpos\n" | nc -w 2 -n 127.0.0.1 8100 2>/dev/null)

    echo "Content-type: application/json"
    echo "Cache-Control: no-cache"
    echo ""
    if [ -n "$RESPONSE" ]; then
        echo "$RESPONSE"
    else
        echo "{\"status\": \"ERROR\", \"msg\": \"No response\"}"
    fi
    exit 0
fi

if echo "$QUERY_STRING" | grep -q "api_sara2_set_bpos"; then

    read_post_data
    local BPOS=$(get_post_param "block_height")
    if [ -z "$BPOS" ]; then
        echo "Content-type: application/json"
        echo "Cache-Control: no-cache"
        echo ""
        echo "{\"status\": \"ERROR\", \"msg\": \"Block height value not specified\"}"
        exit 0
    fi

    local ENC1=$(get_post_param "enc1")

    local RESPONSE=$(printf "/api/set_bpos?bpos=%s&enc1=%s\n\n" "$BPOS" "$ENC1" | nc -w 2 -n 127.0.0.1 8100 2>/dev/null)

    echo "Content-type: application/json"
    echo "Cache-Control: no-cache"
    echo ""
    if [ -n "$RESPONSE" ]; then
        echo "$RESPONSE"
    else
        echo "{\"status\": \"ERROR\", \"msg\": \"No response\"}"
    fi
    exit 0
fi

if [ ! -z "$QUERY_STRING" ]; then
    UPLOAD_APP=$(echo "$QUERY_STRING" | grep "action=update_app")
    [ -z "${UPLOAD_APP}" ] && UPLOAD_WCP=$(echo "$QUERY_STRING" | grep "action=update_wcp")
    [ -z "${UPLOAD_WCP}" ] && UPLOAD_FMW=$(echo "$QUERY_STRING" | grep "action=update_firmware")
fi

if [ ! -z "${UPLOAD_APP}" ] || [ ! -z "${UPLOAD_WCP}" ] || [ ! -z "${UPLOAD_FMW}" ]; then

    LOG_FILE_UPDATE="/var/log/update.log"
    if [ ! -z "${UPLOAD_APP}" ]; then 
        LOG_FILE_UPDATE="/var/log/update_app.log"
    elif [ ! -z "${UPLOAD_WCP}" ]; then 
        LOG_FILE_UPDATE="/var/log/update_wcp.log"
    elif [ ! -z "${UPLOAD_FMW}" ]; then 
        LOG_FILE_UPDATE="/var/log/update_firmware.log"
    fi
    LOG_FILE_MAX_SIZE=$((1024 * 1024))
    get_system_time
    log -e "\n${DATE}"

    echo -e "Content-Type: text/html; charset=UTF-8\n"

    STR="$(ps a | grep -E '(/| )'${APP_NAME}'$' | awk '{print $1}')"
    if [ ! -z "$STR" ]; then
        echo "ERR_APP_NOT_STOP"
        exit 0
    fi

    STR=$(${APPDIR}/${APPCTRL} status 2>/dev/null)
    if [ ! -z "${STR}" ]; then
        echo "ERR_APP_NOT_STOP"
        exit 0
    fi

    UPLOADED_FILE_MAX_SIZE=$((1024 * 1024 * 50))
    if [ -z "$CONTENT_LENGTH" ] || [ "$CONTENT_LENGTH" -le 0 ]; then
        echo "ERR_EMPTY_CONTENT"
        exit 0
    fi
    if [ "$CONTENT_LENGTH" -gt "$UPLOADED_FILE_MAX_SIZE" ]; then
        echo "ERR_CONTENT_TOO_MUCH_SIZE"
        exit 0
    fi

    HASH=$(echo "$QUERY_STRING" | sed -n "s/.*expected_hash=\([^&]*\).*/\1/p")
    EXPECTED_HASH=$(echo "$HASH" | tr 'A-Z' 'a-z' | sed 's/[^a-f0-9]//g')
    if [ ${#EXPECTED_HASH} -ne 64 ]; then
        echo "ERR_BAD_EXPECTED_HASH"
        exit 0
    fi

    FNAME=$(echo "$QUERY_STRING" | sed -n "s/.*fn=\([^&]*\).*/\1/p")
    EXT="" ; [ "${FNAME%.*}" != "${FNAME}" ] && EXT="${FNAME##*.}"

    TARGETNAME="a5ebaca"
    if [ ! -z "${UPLOAD_APP}" ]; then 
        STR=$(echo "$FNAME" | grep esz7-term)
        if [ ! -z "$STR" ]; then
            TARGETNAME="esz7-term"
        fi
        if [ -z "$STR" ]; then
            STR=$(echo "$FNAME" | grep bbi2-atlas)
            if [ ! -z "$STR" ]; then
                TARGETNAME="bbi2-atlas"
            fi
        fi
        if [ -z "$STR" ]; then
            STR=$(echo "$FNAME" | grep bbi2-sara2)
            if [ ! -z "$STR" ]; then
                TARGETNAME="bbi2-sara2"
            fi
        fi
        if [ -z "$STR" ]; then
            STR=$(echo "$FNAME" | grep bbi2-siu)
            if [ ! -z "$STR" ]; then
                TARGETNAME="bbi2-siu"
            fi
        fi

    elif [ ! -z "${UPLOAD_WCP}" ]; then 
        TARGETNAME="w3controlpanel"

    elif [ ! -z "${UPLOAD_FMW}" ]; then 
        TARGETNAME="firmware"
    fi

    log "UPDATE:  ${FNAME}"

    STASHDIR="${ROOTDIR}/updates"
    mkdir -p "$STASHDIR"

    save_binary ${FNAME} ${TARGETNAME}
    [ $? -ne 0 ] && exit 0

    # проверка типа файла обновления
    FMT=$(get_archive_format "${SAVED_FILENAME}")
    if [ "$FMT" != "zip" ]; then
        msg="ERR_ARCH_FORMAT_WRONG"
        echo "${msg}"
        log "EXT:${EXT} FORMAT:${FMT} - BAD FORMAT"
        log -e "${msg}\n"
        exit 0
    fi

    if [ "$EXT" != "zip" ]; then
        msg="ERR_ARCH_EXT_WRONG"
        echo "${msg}"
        log -e "${msg}\n"
        exit 0
    fi

    # распаковка обновления
    UNPACK_DIR="${STASHDIR}/unpacked"
    # ls "$UNPACK_DIR" -tlp | grep '/$'  | head -n 1
    [ -d "$UNPACK_DIR" ] && rm -rf "$UNPACK_DIR" >/dev/null 2>&1
    log "UNPACK:  $SAVED_FILENAME"
    cmd="unzip -o -d ${UNPACK_DIR} ${SAVED_FILENAME}"
    TEXT=$(${cmd} 2>&1)
    if [ $? -ne 0 ]; then
        msg="ERR_UNPACK_FAILED"
        echo "${msg}"
        log "UNPACK:  $cmd"
        log "$TEXT"
        log -e "${msg}\n"
        rm -rf "${UNPACK_DIR}" >/dev/null 2>&1
        exit 0
    fi

    DIRNAME=$(ls ${UNPACK_DIR}/ -t1p | grep '/$'  | head -n 1 | sed 's/ /_/g')
    if [ ! -d "${UNPACK_DIR}/${DIRNAME}" ]; then
        msg="ERR_UNPACK_FAILED"
        echo "${msg}"
        log "NOT FOUND: ${UNPACK_DIR}/${DIRNAME}"
        log -e "${msg}\n"
        rm -rf "${UNPACK_DIR}" >/dev/null 2>&1
        exit 0
    fi
    log "READY:   ${SAVED_FILENAME}:${DIRNAME} -> ${UNPACK_DIR}"

    cmd="mv -f ${UNPACK_DIR}/${DIRNAME}/. ${UNPACK_DIR}/"
    TEXT=$(${cmd} 2>&1)
    if [ $? -ne 0 ]; then
        msg="ERR_UNPACK_FAILED"
        echo "${msg}"
        log "UNPACK:  $cmd"
        log "$TEXT"
        log -e "${msg}\n"
        rm -rf ${UNPACK_DIR} >/dev/null 2>&1
        exit 0
    fi
    [ ! -z "$TEXT" ] && log "$TEXT"
    rm -rf ${UNPACK_DIR}/${DIRNAME} >/dev/null 2>&1

    if [ ! -z "${UPLOAD_APP}" ]; then
        update_app "${UNPACK_DIR}"
    elif [ ! -z "${UPLOAD_WCP}" ]; then
        update_wcp "${UNPACK_DIR}"
    elif [ ! -z "${UPLOAD_FMW}" ]; then
        update_firmware "${UNPACK_DIR}"
    fi

    if [ -d "${UNPACK_DIR}" ]; then
        rm -rf "${UNPACK_DIR}" >/dev/null 2>&1
    fi

    exit 0
fi

if [ ! -z "$QUERY_STRING" ]; then
    echo "Content-type: text/plain; charset=utf-8"
    echo ""
    echo "ERR_500 Unsupported request \"${QUERY_STRING}\""
    exit 0
fi

