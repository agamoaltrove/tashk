#!/bin/bash
## tashk - [bash] Manage todo lists
## author: Agamo
# notes: ...

tashk_version="1.4.1"

export LANG=C.UTF-8

## arguments
# properties are extracted from tashk rc file ($HOME/.tashkrc) : 
# tashk_PARENTDIR from data.parent.dir
# tashk_FILE from data.tashk.file
# tashk_BCKFILE from data.backup.file
# tashk_DEFAULTPROJ from default.project

## ANSI-COLOR
# text mode
ANSI_reset=$'\033[0m'
ANSI_bold=$'\033[1m'
#ANSI_ital=$'\033[3m'
ANSI_undln=$'\033[4m'
ANSI_invrt=$'\033[7m'
# color mode
ANSI_fgRed=$'\033[31m'
ANSI_fgGreen=$'\033[32m'
ANSI_fgYellow=$'\033[33m'
ANSI_fgBlue=$'\033[34m'
ANSI_fgMagenta=$'\033[35m'
#ANSI_fgCyan='\033[36m'

## HELP/VERSION
show_usage () {
  printf "Usage: %btashk%b <COMMAND>%b\n" "\033[1;32m" "\033[1;33m" "\033[0m"
  printf "    'tashk help' for more information\n"
}
show_version () {
  printf 'version %s\n' "$tashk_version"
}
show_help () {
  cat <<HELP
tashk - author: Agam0 - $(show_version)
Manage tasks and tasks lists

Usage: tashk [FILTER] <COMMAND> [OPTION] [argument]

Filters:
  UUID for specific task
  PROJECT for specific project (project names must be called with the "@" prefix)

where:
  tashk show all                              print all the tasks
  tashk add <argument>                        add a task to default list

  tashk <UUID> show                           print task info
  tashk <UUID> del, delete                    delete task
  tashk <UUID> done                           set "DONE" status of task 
  tashk <UUID> todo                           set "TODO" status of task
  tashk <UUID> rename                         rename object of task
  tashk <UUID> edit <ATTRIBUTE> <argument>
    where ATTRIBUTEs are:
      st, status <DONE|TODO>                  edit status of task (status can be "DONE" or "TODO")
      due, duedate <date>                     edit due date (datre format is YYYY/MM/DD) 
      obj, object <argument>                  edit object of task
  tashk <UUID> moveto @<PROJECT>              move task to project

  tashk @<PROJECT> show                       print all the tasks of project
  tashk @<PROJECT> add <argument>             add a task for selected project. If project not exists, tashk will ask for creating e new one
  tashk @<PROJECT> del, delete                delete a project and all of his tasks
   tashk @<PROJECT> rename                     rename a project
   tashk @<PROJECT> moveto @<PROJECT>          move all the tasks of a project to another project

  tashk stats                                 show statistics with completion bars
  tashk calendar [next|prev|YYYY/MM]          show monthly calendar with due tasks

  tashk version                               get version of tashk
  tashk help, --help, -h                      show this help text

check properties file ($HOME/.tashkrc) for default configuration

HELP
}

## INPUT FUNCTIONS
ask_confirm () {
  # ask confirm
  while true; do
    read -rp "Confirm [Y/n] " confirm
    case $confirm in
      [Yy]*|""|" " ) break ;;
      [Nn]*) return 1 ; break ;;
      *) echo "Please answer... ";;
    esac
  done
  return 0
}

## EXIT ON CODE
exit_on_code () {
  CODE=$1 ; MESSAGE=$2
  case $CODE in
    "0") # normal exit 
      echo "$MESSAGE" && exit 0 ;;
    "1") # exit on error
      echo "(error) $MESSAGE" && exit 1 ;;
    "1u") # exit on error, show usage
      echo "(error) $MESSAGE" && show_usage && exit 1 ;;
    "2") # exit on unexpected error
      echo "(error) $MESSAGE" && exit 2 ;;
  esac
}


## DATE WRAPPERS (portable GNU/BSD)
if date -d "@0" +'%s' >/dev/null 2>&1; then
  date_ts_to_fmt() { date -d "@$1" +"$2"; }
  date_str_to_ts() { date -d "$1" +'%s'; }
  date_validate()  { date -d "$1" >/dev/null 2>&1; }
else
  date_ts_to_fmt() { date -r "$1" +"$2"; }
  date_str_to_ts() { date -j -f "%Y/%m/%d" "$1" +'%s'; }
  date_validate()  { date -j -f "%Y/%m/%d" "$1" >/dev/null 2>&1; }
fi
# CHECK TASHK COMMAND
is_tashk_cmd () {
  case "$1" in
    show|add|edit|done|todo|rename|moveto|move|del|delete|note|debug|version|help|stats|calendar|--help|-h) return 0 ;;
    *) return 1 ;;
  esac
}


## TASK FUNCTIONS
# TASK VALIDITY CHECK
check_taskID () {
  local TASK_ID="$1"
  # TASK_ID cannot be null and it must be alphanumeric and 8 char lenght
  if [ -z "${TASK_ID}" ] || [[ ! ${#TASK_ID} =~ 8 ]] || [[ ! $TASK_ID =~ ^[A-Za-z0-9]+$ ]]; then return 1 ; fi
  # OK: check passed
  return 0
}
# GET INDEX OF taskARRAY FROM TASK_ID
get_task_by_id () {
  local REQUEST_ID=$1
  for i in "${!taskARRAY[@]}"; do
    local line="${taskARRAY[$i]}"
    TASK_ID="${line#\"}"; TASK_ID="${TASK_ID%%\",*}"
    [[ "$TASK_ID" == "$REQUEST_ID" ]] && printf '%s' "$i" && return 0
  done
  echo "(error) task NOT found ($REQUEST_ID)" >&2
  return 1
}
# GET TASK INFO FROM INDEX OF taskARRAY
get_task_info () {
  local INDEX=$1
  IFS=',' read -ra fields <<< "${taskARRAY[$INDEX]}"
  TASK_ID="${fields[0]#\"}"; TASK_ID="${TASK_ID%\"}"
  TASK_STATUS="${fields[1]#\"}"; TASK_STATUS="${TASK_STATUS%\"}"
  TASK_CRTDATE="${fields[2]#\"}"; TASK_CRTDATE="${TASK_CRTDATE%\"}"
  TASK_ENDDATE="${fields[3]#\"}"; TASK_ENDDATE="${TASK_ENDDATE%\"}"
  TASK_DUEDATE="${fields[4]#\"}"; TASK_DUEDATE="${TASK_DUEDATE%\"}"
  TASK_PROJECT="${fields[5]#\"}"; TASK_PROJECT="${TASK_PROJECT%\"}"
  TASK_OBJECT="${fields[6]#\"}"; TASK_OBJECT="${TASK_OBJECT%\"}"
}
update_task () {
  local idx=$1
  taskARRAY[$idx]="$(printf '"%s","%s","%s","%s","%s","%s","%s"' \
    "$TASK_ID" "$TASK_STATUS" "$TASK_CRTDATE" "$TASK_ENDDATE" "$TASK_DUEDATE" "$TASK_PROJECT" "$TASK_OBJECT")"
}
# PRINT TASK INFO
print_task_info () {
  local MODE="$1"
  local TASK_ID="$2" ; local TASK_STATUS="$3" ; local TASK_CRTDATE="$4" ; local TASK_ENDDATE="$5" ; local TASK_DUEDATE="$6" ; local TASK_PROJECT="$7" ; local TASK_OBJECT="$8"
  # convert Date values
  [ -n "$TASK_CRTDATE" ] && SHOW_CRTDATE="$(date_ts_to_fmt "$TASK_CRTDATE" '%Y/%m/%d')" || SHOW_CRTDATE=""
  [ -n "$TASK_DUEDATE" ] && SHOW_DUEDATE="$(date_ts_to_fmt "$TASK_DUEDATE" '%Y/%m/%d')" || SHOW_DUEDATE=""
  [ -n "$TASK_ENDDATE" ] && SHOW_ENDDATE="$(date_ts_to_fmt "$TASK_ENDDATE" '%Y/%m/%d')" || SHOW_ENDDATE=""
  # print task by MODE - short, normal, extended
  case $MODE in
    "minimal")
      printf '[%b%s%b]%b@%s%b\n' \
      "${ANSI_fgYellow}" "$TASK_ID" "${ANSI_reset}" \
      "${ANSI_bold}${ANSI_fgBlue}" "$TASK_PROJECT" "${ANSI_reset}" \
      ;;
    "short")
      printf '[%b%s%b]%b@%s%b : %s\n' \
      "${ANSI_fgYellow}" "$TASK_ID" "${ANSI_reset}" \
      "${ANSI_bold}${ANSI_fgBlue}" "$TASK_PROJECT" "${ANSI_reset}" \
      "$TASK_OBJECT"
      ;;
    "normal")
      printf '[%b%s%b]%b@%s%b : [%b%s%b] %s\n  # %s%b%s%b%s%s%b%s%b%s\n' \
      "${ANSI_fgYellow}" "$TASK_ID" "${ANSI_reset}" \
      "${ANSI_bold}${ANSI_fgBlue}" "$TASK_PROJECT" "${ANSI_reset}" \
      "${ANSI_bold}" "$TASK_STATUS" "${ANSI_reset}" \
      "$TASK_OBJECT" \
      "$([ -n "$SHOW_DUEDATE" ] && printf 'DUE date[')" "${ANSI_fgBlue}" "$([ -n "$SHOW_DUEDATE" ] && printf '%s' "${SHOW_DUEDATE}")" "${ANSI_reset}" "$([ -n "$SHOW_DUEDATE" ] && printf '] ')" \
      "$([ -n "$SHOW_ENDDATE" ] && printf 'END date[')" "${ANSI_fgGreen}" "$([ -n "$SHOW_ENDDATE" ] && printf '%s' "${SHOW_ENDDATE}")" "${ANSI_reset}" "$([ -n "$SHOW_ENDDATE" ] && printf ']')"
      ;;
    "extended")
      printf '\n  %b%s%b [%b%s%b]%b@%s%b\n  %s\n  %bSTART date:%b %s\n  %bDUE date:%b   %s\n  %bEND date:%b   %s\n\n' \
      "$( [[ "$TASK_STATUS" == "DONE" ]] && printf '%b' "$ANSI_invrt$ANSI_bold$ANSI_fgGreen" || printf '%b' "$ANSI_bold$ANSI_fgYellow" )" "$TASK_STATUS" "$ANSI_reset" \
      "$ANSI_bold" "$TASK_ID" "$ANSI_reset" \
      "$ANSI_bold$ANSI_fgBlue" "$TASK_PROJECT" "$ANSI_reset" \
      "$TASK_OBJECT" \
      "$ANSI_fgYellow" "$ANSI_reset" "$SHOW_CRTDATE" \
      "$ANSI_fgYellow" "$ANSI_reset" "$SHOW_DUEDATE" \
      "$ANSI_fgYellow" "$ANSI_reset" "$SHOW_ENDDATE"
      ;;
  esac
}
# ADD
add_task () {
  # task elements:
  # id,status,crtdate,enddate,duedate,project,object
  local TASK_ID
  local TASK_STATUS="TODO"
  local TASK_CRTDATE
  local TASK_ENDDATE
  local TASK_DUEDATE
  local TASK_PROJECT="$1"
  local TASK_OBJECT="$2"
  #
  [ -z "$TASK_OBJECT" ] && echo "empty object is NOT allowed - exit(1)" && return 1
  [[ "$TASK_OBJECT" == *[,\"\\\(\)]* ]] && echo "special characters like comma (,), double quotes (\"), backslash (\\) and parentesis are NOT allowed - exit(1)" && return 1
  # set TASK UUID(8 alphanumeric hash) - check the array to make sure the UUID is unique
  local attempt=0
  while printf '%s\n' "${taskARRAY[@]}"|awk -F',' '{print $1}'|sed -e 's/^"//' -e 's/"$//'|grep -q "$TASK_ID"; do
    TASK_ID="$(tr -dc A-Za-z0-9 </dev/urandom | head -c 8 2>/dev/null || printf '%08x' $RANDOM$RANDOM$RANDOM | head -c 8)"
    attempt=$((attempt + 1))
    [ $attempt -gt 100 ] && break
  done
  # set CREATION DATE for task
  TASK_CRTDATE="$(date +'%s')"
  TASK_ENDDATE=""
  TASK_DUEDATE=""
  # add task to array
  taskARRAY+=("$( printf '"%s","%s","%s","%s","%s","%s","%s"' \
      "$TASK_ID" "$TASK_STATUS" "$TASK_CRTDATE" "$TASK_ENDDATE" "$TASK_DUEDATE" "$TASK_PROJECT" "$TASK_OBJECT" )")
  # notify UUID of created task
  printf '  Task created # ' && print_task_info "minimal" "$TASK_ID" "$TASK_STATUS" "$TASK_CRTDATE" "$TASK_ENDDATE" "$TASK_DUEDATE" "$TASK_PROJECT" "$TASK_OBJECT"
  return 0
}
# EDIT
edit_task () {
  local INDEX=$1 ; local EDITOPTION=$2 ; local EDITARGUMENT="${*:3}"
  get_task_info "$INDEX"
  ## Parse EDIT option/argument
  case "$EDITOPTION" in
    "st"|"status")
      case "${EDITARGUMENT}" in
        "TODO"|"todo") TASK_STATUS="TODO" ; TASK_ENDDATE="" ;;
        "DONE"|"done") TASK_STATUS="DONE" ; TASK_ENDDATE="$(date +'%s')" ;;
        *) echo "Invalid ARGUMENT" && return 1 ;;
      esac
      ;;
    "due"|"duedate")
      # validity date check (date format is YYYY/MM/DD)
      date_validate "$EDITARGUMENT" ; RETURN_CODE=$?
      [ "$RETURN_CODE" -ne 0 ] && echo "Invalid date" && return 1
      # check if due date is older than today
      date_TODAY=$(date +'%s') ; date_DUE=$(date_str_to_ts "$EDITARGUMENT")
      [ $(( (date_DUE - date_TODAY) / (60*60*24) )) -lt 0 ] && echo "Invalid date: Due date is older than today" && return 1
      # set valid due date
      TASK_DUEDATE="$date_DUE"
      ;;
    "obj"|"object")
      [ -z "$EDITARGUMENT" ] && echo "Empty object is NOT allowed" && return 1
      [[ "$EDITARGUMENT" == *[,\"\\\(\)]* ]] && echo "Special characters like comma (,), double quotes (\"), backslash (\\) are NOT allowed" && return 1
      # set valid object
      TASK_OBJECT="$EDITARGUMENT"
    ;;
    *) exit_on_code 1u "Unknown OPTION" ;;
  esac
  # change element of array
  update_task "$INDEX"
  # notify change
  printf '  Task changed # ' && print_task_info "normal" "$TASK_ID" "$TASK_STATUS" "$TASK_CRTDATE" "$TASK_ENDDATE" "$TASK_DUEDATE" "$TASK_PROJECT" "$TASK_OBJECT"
  return 0
}


## PROJECT FUNCTIONS
# PROJECT VALIDITY CHECK
check_project () {
  local PROJECT="$1"
  local PROJECT_NAME
  # PROJECT must start with "@" prefix
  [[ ! "$PROJECT" = @* ]] && return 1
  # PROJECT name without prefix cannot be null and it must be alphanumeric (not spaces)
  PROJECT_NAME="$(printf '%s' "$PROJECT"|sed -e 's/^@//')"
  if [ -z "$PROJECT_NAME" ] || [[ ! $PROJECT_NAME =~ ^[A-Za-z0-9]+$ ]]; then return 1 ; fi
  # OK: check passed
  return 0
}
# CALC MAX OBJECT LENGTH
calc_max_obj_length () {
  local max=0
  for __entry in "${taskARRAY[@]}"; do
    IFS=',' read -ra __f <<< "$__entry"
    __obj="${__f[6]#\"}"; __obj="${__obj%\"}"
    __len="${#__obj}"
    ((__len > max)) && max=$__len
  done
  printf '%s' "$max"
}
# GET TASKS BY PROJECT
get_tasks_by_project () {
  local PROJECT=$1
  projTasksARRAY=()
  for i in "${!taskARRAY[@]}"; do
    IFS=',' read -ra fields <<< "${taskARRAY[$i]}"
    TASK_PROJECT="${fields[5]#\"}"; TASK_PROJECT="${TASK_PROJECT%\"}"
    [[ "$TASK_PROJECT" == "$PROJECT" ]] && projTasksARRAY+=("$i")
  done
  [ ${#projTasksARRAY[@]} -eq 0 ] && return 1
  return 0
}
# SHOW TASKS BY PROJECT
show_tasks_by_project () {
  local PROJECT=$1
  local TASK_COMPLETED
  TASK_COMPLETED="$(printf '%s\n' "${taskARRAY[@]}"|grep ',"'"$PROJECT"'",'|grep -c ',"'"DONE"'",')"
  TASK_TOTAL="$(printf '%s\n' "${taskARRAY[@]}"|grep -c ',"'"$PROJECT"'",')"
  # print PROJECT tag and stats
  printf '%b %s%b %b%s%b\n' \
    "$ANSI_bold$ANSI_fgBlue\u25CF" "$PROJECT" "$ANSI_reset"\
    "$ANSI_fgBlue" "($TASK_COMPLETED/$TASK_TOTAL tasks) - $((100*TASK_COMPLETED/TASK_TOTAL))% complete" "$ANSI_reset"
  printf '     %b%-8s%b %b%-'"$maxOBJlength"'s%b %b%-10s%b %b%-10s%b\n' \
    "$ANSI_undln$ANSI_fgYellow" "UUID" "$ANSI_reset" \
    "$ANSI_undln$ANSI_fgYellow" "Object" "$ANSI_reset" \
    "$ANSI_undln$ANSI_fgYellow" "Due" "$ANSI_reset" \
    "$ANSI_undln$ANSI_fgYellow" "End" "$ANSI_reset"
  while read -r task; do
    IFS=',' read -ra f <<< "$task"
    TASK_ID="${f[0]#\"}"; TASK_ID="${TASK_ID%\"}"
    TASK_STATUS="${f[1]#\"}"; TASK_STATUS="${TASK_STATUS%\"}"
    TASK_ENDDATE="${f[3]#\"}"; TASK_ENDDATE="${TASK_ENDDATE%\"}"
    TASK_DUEDATE="${f[4]#\"}"; TASK_DUEDATE="${TASK_DUEDATE%\"}"
    TASK_OBJECT="${f[6]#\"}"; TASK_OBJECT="${TASK_OBJECT%\"}"
    # convert TASK_STATUS value
    if [[ "$TASK_STATUS" == "DONE" ]]; then
      # task is DONE - set icon to DONE and color to GREEN
      SHOW_STATUS=''$ANSI_fgGreen'\u25CF'
    else
      # task is TODO:
      ## if TASK_DUEDATE is EXPIRED set icon to WARNING ("!") and color to YELLOW
      ## else, set icon to TODO and color to default
      if [ -n "$TASK_DUEDATE" ] && [ $(( (TASK_DUEDATE - $(date +'%s')) / (60*60*24) )) -lt 0 ]; then
        SHOW_STATUS="${ANSI_fgYellow}▲"
      else
        SHOW_STATUS=''$ANSI_reset'\u25CB'
      fi
    fi
    # convert date values
    [ -n "$TASK_DUEDATE" ] && SHOW_DUEDATE="$(date_ts_to_fmt "$TASK_DUEDATE" '%Y/%m/%d')" || SHOW_DUEDATE=""
    [ -n "$TASK_ENDDATE" ] && SHOW_ENDDATE="$(date_ts_to_fmt "$TASK_ENDDATE" '%Y/%m/%d')" || SHOW_ENDDATE=""
    # print task row
    # Calculate actual padding needed for multibyte characters
    obj_length="$(printf '%s' "$TASK_OBJECT" | wc -m)"
    obj_bytes="$(printf '%s' "$TASK_OBJECT" | wc -c)"
    padding_adjust=$((obj_bytes - obj_length))
    actual_padding=$((maxOBJlength + padding_adjust))
    
    printf '   %1b %8s %-*s %10s %10s%b\n' \
      "$SHOW_STATUS" "$TASK_ID" "$actual_padding" "$TASK_OBJECT" "$SHOW_DUEDATE" "$SHOW_ENDDATE" "$ANSI_reset"
  done < <(printf '%s\n' "${taskARRAY[@]}"|grep ',"'"$PROJECT"'",')
  printf '\n'
}
# SHOW ALL TASKS
show_all_tasks () {
  local TOT_TASK_COMPLETED=0
  # check if array is empty
  [ ${#taskARRAY[@]} -eq 0 ] && echo -e "No tasks\n" && exit 0
  # get the length of the longest object in the array - only for printf purposes
  maxOBJlength=$(calc_max_obj_length)
  declare -A projset
  projects=()
  for __entry in "${taskARRAY[@]}"; do
    IFS=',' read -ra __f <<< "$__entry"
    __p="${__f[5]#\"}"; __p="${__p%\"}"
    [[ -z "${projset[$__p]}" ]] && { projset["$__p"]=1; projects+=("$__p"); }
  done
  IFS=$'\n' projects=($(sort <<< "${projects[*]}")); unset IFS
  for __p in "${projects[@]}"; do
    [[ "$__p" == "$tashk_DEFAULTPROJ" ]] && show_tasks_by_project "$__p"
  done
  for __p in "${projects[@]}"; do
    [[ "$__p" != "$tashk_DEFAULTPROJ" ]] && show_tasks_by_project "$__p"
  done
  if [ ${#projects[@]} -gt 1 ]; then
  TOT_TASK_COMPLETED="$(printf '%s\n' "${taskARRAY[@]}"|grep -c ',"'"DONE"'",')"
  TOT_TASK_TOTAL="${#taskARRAY[@]}"
  maxTASKSlength=$((maxOBJlength+36))
  printf '%b%'"$maxTASKSlength"'s%b\n\n' \
    "$ANSI_bold$ANSI_fgMagenta" "TOTAL ($TOT_TASK_COMPLETED/$TOT_TASK_TOTAL tasks) - $((100*TOT_TASK_COMPLETED/TOT_TASK_TOTAL))% complete" "$ANSI_reset"
  fi
}
# SHOW STATS
show_stats () {
  [ ${#taskARRAY[@]} -eq 0 ] && echo "No tasks" && return
  declare -A proj_total proj_done proj_overdue
  local total=0 done=0 overdue=0 now_ts maxplen=0
  now_ts=$(date +'%s')
  for entry in "${taskARRAY[@]}"; do
    IFS=',' read -ra f <<< "$entry"
    p="${f[5]#\"}"; p="${p%\"}"
    s="${f[1]#\"}"; s="${s%\"}"
    d="${f[4]#\"}"; d="${d%\"}"
    ((total++)); ((proj_total["$p"]++))
    [[ "$s" == "DONE" ]] && { ((done++)); ((proj_done["$p"]++)); }
    if [[ -n "$d" && "$s" != "DONE" && $d -lt $now_ts ]]; then
      ((overdue++)); ((proj_overdue["$p"]++))
    fi
    (( ${#p} > maxplen )) && maxplen=${#p}
  done
  printf '\n  %bSTATISTICS%b\n\n' "$ANSI_bold$ANSI_fgMagenta" "$ANSI_reset"
  local bar_len=15 pfmt="  @%-$((maxplen+1))s "
  local sorted_projs
  IFS=$'\n' sorted_projs=($(printf '%s\n' "${!proj_total[@]}" | sort)); unset IFS
  for p in "${sorted_projs[@]}"; do
    pd=${proj_done[$p]:-0}; pt=${proj_total[$p]}; pct=$((pd*100/pt))
    po=${proj_overdue[$p]:-0}; opct=$((po*100/pt))
    local fg=$((pct*bar_len/100)) fr=$((opct*bar_len/100)) i=0
    printf "$pfmt" "$p"
    for ((; i<fg; i++)); do printf '%b█%b' "$ANSI_fgGreen" "$ANSI_reset"; done
    for ((; i<fg+fr; i++)); do printf '%b█%b' "$ANSI_fgYellow" "$ANSI_reset"; done
    for ((; i<bar_len; i++)); do printf '░'; done
    printf ' %b%3d%%%b (%d/%d)' "$ANSI_bold" "$pct" "$ANSI_reset" "$pd" "$pt"
    [ $po -gt 0 ] && printf ' %b▲%d%b' "$ANSI_fgYellow" "$po" "$ANSI_reset"
    printf '\n'
  done
  printf '\n'
  tot_pct=$((done*100/total))
  printf '  %bTOTAL%b%*s ' "$ANSI_bold$ANSI_fgMagenta" "$ANSI_reset" $((maxplen-3)) ""
  local topct=$((overdue*100/total))
  local tg=$((tot_pct*bar_len/100)) tr=$((topct*bar_len/100)) i=0
  for ((; i<tg; i++)); do printf '%b█%b' "$ANSI_fgGreen" "$ANSI_reset"; done
  for ((; i<tg+tr; i++)); do printf '%b█%b' "$ANSI_fgYellow" "$ANSI_reset"; done
  for ((; i<bar_len; i++)); do printf '░'; done
  printf ' %b%3d%%%b (%d/%d)' "$ANSI_bold" "$tot_pct" "$ANSI_reset" "$done" "$total"
  [ $overdue -gt 0 ] && printf ' %b▲%d%b' "$ANSI_fgYellow" "$overdue" "$ANSI_reset"
  printf '\n\n'
}
# SHOW CALENDAR
# SHOW CALENDAR MONTH (internal)
_show_calendar_month () {
  local year=$1 month=$2 now_ts month_ts dim first_dow month_name
  now_ts=$(date +'%s')
  local mm=$(printf '%02d' $month)
  month_ts=$(date_str_to_ts "$year/$mm/01")
  month_name=$(date_ts_to_fmt "$month_ts" '%B %Y')
  case $month in 1|3|5|7|8|10|12) dim=31 ;; 4|6|9|11) dim=30 ;;
    2) dim=$(( (year%4==0 && (year%100!=0 || year%400==0)) ? 29 : 28 )) ;;
  esac
  first_dow=$(date_ts_to_fmt "$month_ts" '%u')
  declare -A day_tasks
  for entry in "${taskARRAY[@]}"; do
    IFS=',' read -ra f <<< "$entry"
    due="${f[4]#\"}"; due="${due%\"}"
    [ -z "$due" ] && continue
    due_fmt=$(date_ts_to_fmt "$due" '%Y/%m/%d')
    due_y="${due_fmt%%/*}"
    due_rest="${due_fmt#*/}"
    due_m=$((10#${due_rest%%/*})); due_d=$((10#${due_fmt##*/}))
    [ "$due_y" -ne "$year" -o "$due_m" -ne "$month" ] && continue
    s="${f[1]#\"}"; s="${s%\"}"
    obj="${f[6]#\"}"; obj="${obj%\"}"
    p="${f[5]#\"}"; p="${p%\"}"
    local icon="$([ "$s" == "DONE" ] && printf '%b' "$ANSI_fgGreen" || printf '%b' "$ANSI_fgYellow")"
    day_tasks["$due_d"]+="${icon}○${ANSI_reset} ${obj} ${ANSI_fgBlue}@${ANSI_reset}${ANSI_bold}${ANSI_fgBlue}${p}${ANSI_reset}"$'\n'
  done
  printf '\n  %b%s%b\n\n' "$ANSI_bold" "$month_name" "$ANSI_reset"
  printf '  %bMo%b %bTu%b %bWe%b %bTh%b %bFr%b %bSa%b %bSu%b\n' \
    "$ANSI_fgRed" "$ANSI_reset" "$ANSI_fgRed" "$ANSI_reset" \
    "$ANSI_fgRed" "$ANSI_reset" "$ANSI_fgRed" "$ANSI_reset" \
    "$ANSI_fgRed" "$ANSI_reset" "$ANSI_bold" "$ANSI_reset" "$ANSI_bold" "$ANSI_reset"
  local day=1 col=1
  printf '  '
  while [ $col -lt $first_dow ]; do printf '   '; ((col++)); done
  while [ $day -le $dim ]; do
    local dd=$(printf '%02d' $day)
    local due_ts=$(date_str_to_ts "$year/$mm/$dd")
    if [ -n "${day_tasks[$day]}" ]; then
      [ $due_ts -lt $now_ts ] && printf '%b' "$ANSI_fgRed" || printf '%b' "$ANSI_fgGreen"
      printf '%2d%b ' "$day" "$ANSI_reset"
    else
      printf '%2d ' "$day"
    fi
    [ $col -eq 7 ] && printf '\n  ' && col=0
    ((col++)); ((day++))
  done
  [ $col -ne 1 ] && printf '\n'
  if [ ${#day_tasks[@]} -gt 0 ]; then
    printf '\n  %bTasks:%b\n' "$ANSI_undln" "$ANSI_reset"
    for d in $(printf '%s\n' "${!day_tasks[@]}" | sort -n); do
      local dd=$(printf '%02d' $d)
      local due_ts=$(date_str_to_ts "$year/$mm/$dd")
      local date_label="$year/$mm/$dd"
      [ $due_ts -lt $now_ts ] && printf '  %b%s%b %s' "$ANSI_fgRed" "$date_label" "$ANSI_reset" "${day_tasks[$d]}" || printf '  %b%s%b %s' "$ANSI_fgGreen" "$date_label" "$ANSI_reset" "${day_tasks[$d]}"
    done
  fi
  printf '\n'
}
# SHOW CALENDAR
show_calendar () {
  local year month arg="$1" now_ts
  now_ts=$(date +'%s')
  if [ -z "$arg" ]; then
    month=$(date_ts_to_fmt "$now_ts" '%m'); month=$((10#$month))
    year=$(date_ts_to_fmt "$now_ts" '%Y')
  elif [[ "$arg" == "next" ]]; then
    month=$(date_ts_to_fmt "$now_ts" '%m')
    year=$(date_ts_to_fmt "$now_ts" '%Y')
    [ $((10#$month)) -eq 12 ] && { month=1; year=$((year+1)); } || month=$((10#$month+1))
  elif [[ "$arg" == "prev" ]]; then
    month=$(date_ts_to_fmt "$now_ts" '%m')
    year=$(date_ts_to_fmt "$now_ts" '%Y')
    [ $((10#$month)) -eq 1 ] && { month=12; year=$((year-1)); } || month=$((10#$month-1))
  elif [[ "$arg" =~ ^[0-9]{4}/[0-9]{1,2}$ ]]; then
    year="${arg%%/*}"; month="${arg#*/}"; month=$((10#$month))
  else
    exit_on_code 1 "Usage: calendar [next|prev|YYYY/MM]"
  fi
  [ $month -lt 1 -o $month -gt 12 ] && exit_on_code 1 "Invalid month"
  _show_calendar_month "$year" "$month"
  if [ -z "$1" ]; then
    local dim now_day
    now_day=$(date_ts_to_fmt "$now_ts" '%d'); now_day=$((10#$now_day))
    case $month in 1|3|5|7|8|10|12) dim=31 ;; 4|6|9|11) dim=30 ;;
      2) dim=$(( (year%4==0 && (year%100!=0 || year%400==0)) ? 29 : 28 )) ;;
    esac
    if [ $((dim - now_day)) -le 7 ]; then
      local next_m=$((month+1)) next_y=$year
      [ $next_m -gt 12 ] && { next_m=1; next_y=$((year+1)); }
      _show_calendar_month "$next_y" "$next_m"
    fi
  fi
}


## FILE MANAGEMENT
# INITIALIZE RC FILE
tashkrc_init () {
  # write default rc file
  cat > "$HOME/.tashkrc" << EOF
# Tashk Run Control File - 'tashk help' for more information
# creation date <date>

# Files
data.parent.dir=$HOME
data.tashk.file=.tasks
data.backup.file=.tasks.bck

# Default
default.project=tasks

# Options
# csvcheck option checks if the tashk file contains consistency errors.
# By default it is disabled for speed reasons. To enable it, set it to "true"
option.csvcheck=false
EOF
}
# CHECK CSV FILE
check_csvfile () {
  local ROWNUM=0
  local TASK_ID ; local TASK_STATUS ; local TASK_CRTDATE ; local TASK_ENDDATE ; local TASK_PROJECT ; local TASK_OBJECT
  while read -r csvline; do
    ROWNUM=$((ROWNUM+1))
    IFS=',' read -ra fields <<< "$csvline"
    [ ${#fields[@]} -ne 7 ] && echo "(error)[csv check:$tashk_PARENTDIR/$tashk_FILE row $ROWNUM]: Wrong number of fields" && return 1
    TASK_ID="${fields[0]#\"}"; TASK_ID="${TASK_ID%\"}"
    TASK_STATUS="${fields[1]#\"}"; TASK_STATUS="${TASK_STATUS%\"}"
    TASK_CRTDATE="${fields[2]#\"}"; TASK_CRTDATE="${TASK_CRTDATE%\"}"
    TASK_ENDDATE="${fields[3]#\"}"; TASK_ENDDATE="${TASK_ENDDATE%\"}"
    TASK_PROJECT="${fields[5]#\"}"; TASK_PROJECT="${TASK_PROJECT%\"}"
    TASK_OBJECT="${fields[6]#\"}"; TASK_OBJECT="${TASK_OBJECT%\"}"
    # check NOT NULL fields
    [ -z "$TASK_ID" ] && echo "(error)[csv check:$tashk_PARENTDIR/$tashk_FILE] row $ROWNUM: ID field cannot be null" && return 1
    [ -z "$TASK_STATUS" ] && echo "(error)[csv check:$tashk_PARENTDIR/$tashk_FILE] row $ROWNUM: STATUS field cannot be null" && return 1
    [ -z "$TASK_CRTDATE" ] && echo "(error)[csv check:$tashk_PARENTDIR/$tashk_FILE] row $ROWNUM: CREATE_DATE field cannot be null" && return 1
    [ -z "$TASK_PROJECT" ] && echo "(error)[csv check:$tashk_PARENTDIR/$tashk_FILE] row $ROWNUM: PROJECT field cannot be null" && return 1
    [ -z "$TASK_OBJECT" ] && echo "(error)[csv check:$tashk_PARENTDIR/$tashk_FILE] row $ROWNUM: OBJECT field cannot be null" && return 1
    # if STATUS is TODO, then END_DATE cannot be not null
    [ "$TASK_STATUS" == "TODO" ] && [ -n "$TASK_ENDDATE" ] && \
      echo "(error)[csv check:$tashk_PARENTDIR/$tashk_FILE] row $ROWNUM: Inconsistency between STATUS and END_DATE fields" && return 1
    # if STATUS is DONE, then END_DATE cannot be null
    [ "$TASK_STATUS" == "DONE" ] && [ -z "$TASK_ENDDATE" ] && \
      echo "(error)[csv check:$tashk_PARENTDIR/$tashk_FILE] row $ROWNUM: Inconsistency between STATUS and END_DATE fields" && return 1
  done < <(cat ~/.tasks)
  return 0
}
# WRITE TASKS ON CSV FILE
write_csvfile () {
  # backup previous csv file
  cp -a "$tashk_PARENTDIR/$tashk_FILE" "$tashk_PARENTDIR/$tashk_BCKFILE"
  # write header to csv file
  printf '"id","status","create_date","end_date","due_date","project","object"\n' > "$tashk_PARENTDIR/$tashk_FILE"
  # export matrix to csv file
  printf '%s\n' "${taskARRAY[@]}" >> "$tashk_PARENTDIR/$tashk_FILE"
}


############
### MAIN ###
############


## FILES CHECK
# check rc file or init default rc file
[ ! -f "$HOME/.tashkrc" ] && tashkrc_init
# get properties from rc file
tashk_PARENTDIR="$(sed -n 's/^data.parent.dir=\(.*\)/\1/p' < "$HOME/.tashkrc")"
tashk_FILE="$(sed -n 's/^data.tashk.file=\(.*\)/\1/p' < "$HOME/.tashkrc")"
tashk_BCKFILE="$(sed -n 's/^data.backup.file=\(.*\)/\1/p' < "$HOME/.tashkrc")"
tashk_DEFAULTPROJ="$(sed -n 's/^default.project=\(.*\)/\1/p' < "$HOME/.tashkrc")"
## check extracted properties - parent dir, file (check write permission) and backup file
if [ ! -d "$tashk_PARENTDIR" ]; then mkdir -p "$tashk_PARENTDIR" || exit 1; fi
if [ ! -f "$tashk_PARENTDIR/$tashk_FILE" ]; then touch "$tashk_PARENTDIR/$tashk_FILE" || exit 1; fi
test -w "$tashk_PARENTDIR/$tashk_FILE" || exit_on_code 1 "No write permission for file $tashk_PARENTDIR/$tashk_FILE"
if [ ! -f "$tashk_PARENTDIR/$tashk_BCKFILE" ]; then cp "$tashk_PARENTDIR/$tashk_FILE" "$tashk_PARENTDIR/$tashk_BCKFILE" || exit 1; fi
# check extracted properties - default project cannot be NULL - set default="tasks"
[ -z "$tashk_DEFAULTPROJ" ] && echo -e "Set default.project to \"tasks\"\n" && sed 's/^default.project=.*$/default.project=tasks/g' "$HOME/.tashkrc" > "$HOME/.tashkrc.tmp" && mv "$HOME/.tashkrc.tmp" "$HOME/.tashkrc"

#TODO boolean check_csvfile on properties file 
#HACK check_csvfile funcion is currently disabled for speed purposes
#check_csvfile ; RETURN_CODE=$?
#[ "$RETURN_CODE" -ne 0 ] && echo "exit(1): Bad tashk file" && exit 1

## INITIALIZE ARRAY
# create array from tasks_FILE (delete CSV header first) - if file is empty the array will be empty
readarray -t taskARRAY < <(sed -e '/"id","status","create_date","end_date","due_date","project","object"/d' \
  -e '/^$/d' "$tashk_PARENTDIR/$tashk_FILE")
#DEBUG show array in raw mode
#printf '%s\n' "${taskARRAY[@]}" ; printf '\n'

## FILTER CHECK
# get first ARGUMENT
ARG=1
if [ -z "${!ARG}" ]; then
  ## PLAIN COMMAND: run show_all_tasks function
  show_all_tasks
  exit 0
elif check_project "${!ARG}"; then
  # FILTER is a PROJECT, shift to next ARGUMENT
  SOURCE_arg="$(printf '%s' "${!ARG}"|sed -e 's/^@//')"
  SOURCE_type="project"
  ARG=$((ARG+1))
elif is_tashk_cmd "${!ARG}"; then
  SOURCE_type="none"
elif check_taskID "${!ARG}"; then
  # FILTER is a TASK_ID, shift to next ARGUMENT
  SOURCE_arg="${!ARG}"
  SOURCE_type="taskid"
  ARG=$((ARG+1))
else
  SOURCE_type="none"
fi

## PARSING OPTIONS
case "${!ARG}" in
  "show")
    # check SOURCE
    case "${SOURCE_type}" in
      "project")
        ## show project: show tasks list of a project
        requestPROJ="$SOURCE_arg"
        # check if PROJECT already exists in array
        printf '%s\n' "${taskARRAY[@]}"|awk -F',' '{print $6}'|sed -e 's/^"//' -e 's/"$//'|grep -q "$SOURCE_arg" || exit_on_code 1 "PROJECT $SOURCE_arg not exists"
        # get the length of the longest object in the array - only for printf purpose
        maxOBJlength=$(calc_max_obj_length)
        printf '\n'
        show_tasks_by_project "$SOURCE_arg"
        ;;
      "taskid")
        ## show task: show TASK_ID, creation time, age, notes...
        requestID="$SOURCE_arg"
        # search and get index of requested TASK_ID
        index=$(get_task_by_id "$requestID") || exit 1
        # get task info and print in EXTENDED mode
        get_task_info "$index"
        print_task_info "extended" "$TASK_ID" "$TASK_STATUS" "$TASK_CRTDATE" "$TASK_ENDDATE" "$TASK_DUEDATE" "$TASK_PROJECT" "$TASK_OBJECT"
        ;;
      "none")
        SUBARG1=$((ARG+1)) ; showopt="${!SUBARG1}"
        [[ "$showopt" == "all" ]] && show_all_tasks && exit 0
        #TODO other show options (case: all, done, todo, calendar, due ...)
        exit_on_code 0 "Other options [...] not implemented yet"
        ;;
    esac
    ;;
  "add")
    # check SOURCE
    case $SOURCE_type in
      "project") requestPROJ="$SOURCE_arg" ;;
      "taskid") exit_on_code 1u "Unknown COMMAND" ;;
      "none") requestPROJ="$tashk_DEFAULTPROJ" ;;
    esac
    # check if PROJECT already exists in array
    if ! printf '%s\n' "${taskARRAY[@]}"|awk -F',' '{print $6}'|sed -e 's/^"//' -e 's/"$//'|grep -q "$PROJECT"; then
      # ... or ask to creating a new one
      echo "PROJECT not exists. Proceed to create a new one?"
      ask_confirm || exit_on_code 0 "Nothing to do."
    fi
    #
    SUBARG1=$((ARG+1)) ; object="${*:SUBARG1}"
    add_task "$requestPROJ" "$object" || exit_on_code 1 "Task not created"
    # write array to CSV file
    write_csvfile
    ;;
  "edit")
    # check SOURCE
    case $SOURCE_type in
      "project") exit_on_code 1u "Unknown COMMAND" ;;
      "taskid") requestID="$SOURCE_arg" ;;
      "none") exit_on_code 1u "Bad type request: Task UUID cannot be NULL" ;;
    esac
    # parsing subarguments
    SUBARG1=$((ARG+1)) ; editopt=${!SUBARG1}
    SUBARG2=$((ARG+2)) ; editarg="${*:SUBARG2}"
    # search and get index of requested TASK_ID
    index=$(get_task_by_id "$requestID") || exit 1
    edit_task "$index" "$editopt" "$editarg" || exit_on_code 2 "Unespected error"
    # write array to CSV file
    write_csvfile
    ;;
  "done")
    # check SOURCE
    case "${SOURCE_type}" in
      "project")
        ## DONE project: all the tasks of a project will change their status to "DONE"
        requestPROJ="$SOURCE_arg"
        # ask to confirm for multiple status change
        echo -e "This operation will change the status of all tasks of the PROJECT ${ANSI_bold}${ANSI_fgBlue}@$requestPROJ${ANSI_reset}. Proceed?"
        ask_confirm || exit_on_code 0 "Nothing to do."
        # get index of elements with requestPROJ, then rename TASK_STATUS
        get_tasks_by_project "$requestPROJ" || exit_on_code 1 "project NOT found (@$requestPROJ)"
        while read -r target_index; do
          # get info from task
          get_task_info "$target_index"
          TASK_STATUS="DONE"
          TASK_ENDDATE="$(date +'%s')"
          update_task "$target_index"
          printf '  Task changed # ' && print_task_info "short" "$TASK_ID" "$TASK_STATUS" "$TASK_CRTDATE" "$TASK_ENDDATE" "$TASK_DUEDATE" "$TASK_PROJECT" "$TASK_OBJECT"
        done < <(printf '%s\n' "${projTasksARRAY[@]}")
        echo ""
        ;;
      "taskid")
        ## todo taskid: a task will change his status to "DONE"
        requestID="$SOURCE_arg"
        [ -z "$requestID" ] && exit_on_code 1u "Bad type request: Task UUID cannot be NULL"
        # search and get index of requested TASK_ID
        index=$(get_task_by_id "$requestID") || exit 1
        edit_task "$index" "status" "DONE" || exit_on_code 2 "Unespected error"
        ;;
      "none") exit_on_code 1u "Unknown source" ;;
    esac
    # write array to CSV file
    write_csvfile
    ;;
  "todo")
    # check SOURCE
    case "${SOURCE_type}" in
      "project")
        ## TODO project: all the tasks of a project will change their status to "TODO"
        requestPROJ="$SOURCE_arg"
        # ask to confirm for multiple status change
        echo -e "This operation will change the status of all tasks of the PROJECT ${ANSI_bold}${ANSI_fgBlue}@$requestPROJ${ANSI_reset}. Proceed?"
        ask_confirm || exit_on_code 0 "Nothing to do."
        # get index of elements with requestPROJ, then rename TASK_STATUS
        get_tasks_by_project "$requestPROJ" || exit_on_code 1 "project NOT found (@$requestPROJ)"
        while read -r target_index; do
          # get info from task
          get_task_info "$target_index"
          TASK_STATUS="TODO"
          update_task "$target_index"
          printf '  Task changed # ' && print_task_info "short" "$TASK_ID" "$TASK_STATUS" "$TASK_CRTDATE" "$TASK_ENDDATE" "$TASK_DUEDATE" "$TASK_PROJECT" "$TASK_OBJECT"
        done < <(printf '%s\n' "${projTasksARRAY[@]}")
        echo ""
        ;;
      "taskid")
        ## todo taskid: a task will change his status to "TODO"
        requestID="$SOURCE_arg"
        [ -z "$requestID" ] && exit_on_code 1u "Bad type request: Task UUID cannot be NULL"
        # search and get index of requested TASK_ID
        index=$(get_task_by_id "$requestID") || exit 1
        edit_task "$index" "status" "TODO" || exit_on_code 2 "Unespected error"
        ;;
      "none") exit_on_code 1u "Unknown source" ;;
    esac
    # write array to CSV file
    write_csvfile
    ;;
  "rename")
    # check SOURCE
    case "${SOURCE_type}" in
      "project")
        ## rename project: the name of a project will change
        requestPROJ="$SOURCE_arg"
        # parsing subarguments
        SUBARG1=$((ARG+1)) ; editarg="${!SUBARG1}"
        if check_project "${editarg}"; then
          newPROJ="$(printf '%s' "${editarg}"|sed -e 's/^@//')"
          # check if new PROJECT already exists in array, then ask to confirm moving/renaming
          if printf '%s\n' "${taskARRAY[@]}"|awk -F',' '{print $6}'|sed -e 's/^"//' -e 's/"$//'|grep -q "$newPROJ"; then
            echo "PROJECT already exists. Proceed by move tasks to @${newPROJ}?"
            ask_confirm || exit_on_code "Nothing to do."
          fi
          # get index of elements with requestPROJ, then rename TASK_PROJECT
          get_tasks_by_project "$requestPROJ" || exit_on_code 1 "project NOT found ($requestPROJ)"
          while read -r target_index; do
            get_task_info "$target_index"
            TASK_PROJECT="$newPROJ"
            update_task "$target_index"
          done < <(printf '%s\n' "${projTasksARRAY[@]}")
          # notify of changed project
          echo -e "  -\n  Project ${ANSI_bold}${ANSI_fgMagenta}@$requestPROJ${ANSI_reset} changes name in ${ANSI_bold}${ANSI_fgBlue}@$newPROJ${ANSI_reset}"
        else
          exit_on_code 1 "Invalid new project name ($editarg)"
        fi
        ;;
      "taskid")
        ## rename taskid: the object of a task will change
        requestID="$SOURCE_arg"
        [ -z "$requestID" ] && exit_on_code 1u "Bad type request: Task UUID cannot be NULL"
        # parsing subarguments
        SUBARG1=$((ARG+1)) ; editarg="${*:SUBARG1}"
        [ -z "$editarg" ] && exit_on_code 1 "empty object is NOT allowed"
        # search and get index of requested TASK_ID
        index=$(get_task_by_id "$requestID") || exit 1
        edit_task "$index" "object" "$editarg" || exit_on_code 2 "Unespected error"
        ;;
      "none") exit_on_code 1u "Unknown source" ;;
    esac
    # write array to CSV file
    write_csvfile
    ;;
  "note") echo "Not implemented yet." ;; # #TODO - add a note for a task (?)
  "moveto"|"move")
    # check SOURCE
    case "${SOURCE_type}" in
      "project")
        ## move project: move all tasks from a project to another
        requestPROJ="$SOURCE_arg"
        # parsing subarguments
        SUBARG1=$((ARG+1)) ; editarg="${!SUBARG1}"
        check_project "${editarg}" || exit_on_code 1 "Invalid project name ($editarg)"
        targetPROJ="$(printf '%s' "${editarg}"|sed -e 's/^@//')"
        # check if target and source projects are the same
        [ "$requestPROJ" == "$targetPROJ" ] && exit_on_code 0 "Target and source projects are the same. Nothing to do."
        # check if project exists
        printf '%s\n' "${taskARRAY[@]}"|awk -F',' '{print $6}'|sed -e 's/^"//' -e 's/"$//'|grep -q "$targetPROJ" || exit_on_code 1 "PROJECT $targetPROJ not exists"
        # ask to confirm moving
        echo -e "This operation will move all the tasks from PROJECT ${ANSI_bold}${ANSI_fgMagenta}@$requestPROJ${ANSI_reset} to PROJECT ${ANSI_bold}${ANSI_fgBlue}@$targetPROJ${ANSI_reset}. Proceed?"
        ask_confirm || exit_on_code 0 "Nothing to do."
        # get index of elements with requestPROJ, then rename TASK_PROJECT
        get_tasks_by_project "$requestPROJ" || exit_on_code 1 "project NOT found ($requestPROJ)"
        while read -r target_index; do
            get_task_info "$target_index"
            TASK_PROJECT="$targetPROJ"
            update_task "$target_index"
            echo -e "  Task moved # [$TASK_ID](${ANSI_bold}@$requestPROJ${ANSI_reset} -> ${ANSI_bold}${ANSI_fgBlue}@$TASK_PROJECT${ANSI_reset}) - $TASK_OBJECT"
        done < <(printf '%s\n' "${projTasksARRAY[@]}")
        echo ""
        ;;
      "taskid")
        ## move taskid: move task to another project
        requestID="$SOURCE_arg"
        [ -z "$requestID" ] && exit_on_code 1u "Bad type request. Task UUID cannot be NULL"
        # parsing subarguments
        SUBARG1=$((ARG+1)) ; editarg="${!SUBARG1}"
        [ -z "$editarg" ] && exit_on_code 1 "empty object is NOT allowed"
        check_project "${editarg}" || exit_on_code 1 "Invalid project name ($editarg)"
        targetPROJ="$(printf '%s' "${editarg}"|sed -e 's/^@//')"
        # check if project exists
        printf '%s\n' "${taskARRAY[@]}"|awk -F',' '{print $6}'|sed -e 's/^"//' -e 's/"$//'|grep -q "$targetPROJ" || exit_on_code 1 "PROJECT $targetPROJ not exists"
        # search and get index of requested TASK_ID
        index=$(get_task_by_id "$requestID") || exit 1
        # get info from task
        get_task_info "$index"
        # check if target and source projects are the same
        [ "$TASK_PROJECT" == "$targetPROJ" ] && exit_on_code 0 "Target and source projects are the same. Nothing to do."
        OLD_TASK_PROJECT="$TASK_PROJECT"
        TASK_PROJECT="$targetPROJ"
        update_task "$index"
        echo -e "  Task moved # [$TASK_ID](${ANSI_bold}@$OLD_TASK_PROJECT${ANSI_reset} -> ${ANSI_bold}${ANSI_fgBlue}@$TASK_PROJECT${ANSI_reset}) - $TASK_OBJECT"      
        ;;
      "none") echo "Unknown source" && exit 1 ;;
    esac
    # write array to CSV file
    write_csvfile
    ;;
  "del"|"delete")
    # check SOURCE
    case "${SOURCE_type}" in
      "project")
        ## delete project: project and all of his tasks will be deleted
        requestPROJ="$SOURCE_arg"
        # ask to confirm deletion
        echo -e "This operation will remove the PROJECT ${ANSI_bold}${ANSI_fgBlue}@$requestPROJ${ANSI_reset} and all of his tasks. Proceed?"
        ask_confirm || exit_on_code 0 "Nothing to do."
        # get index of elements with requestPROJ, then rename TASK_PROJECT
        get_tasks_by_project "$requestPROJ" || exit_on_code 1 "project NOT found (@$requestPROJ)"
        while read -r target_index; do
          # get info from task
          get_task_info "$target_index"
          # delete element from array
          unset "taskARRAY[$target_index]"
          # notify of deleted task
          printf '  Task deleted # ' && print_task_info "short" "$TASK_ID" "$TASK_STATUS" "$TASK_CRTDATE" "$TASK_ENDDATE" "$TASK_DUEDATE" "$TASK_PROJECT" "$TASK_OBJECT"
        done < <(printf '%s\n' "${projTasksARRAY[@]}")
        # save changes to array
        taskARRAY=("${taskARRAY[@]}")
        # notify of deleted project
        echo -e "  -\n  Project ${ANSI_bold}${ANSI_fgRed}@$requestPROJ${ANSI_reset} deleted."
        ;;
      "taskid")
        ## delete taskid: task will be deleted
        requestID="$SOURCE_arg"
        [ -z "$requestID" ] && exit_on_code 1u "Bad type request: Task UUID cannot be NULL"
        # search and get index of requested TASK_ID
        index=$(get_task_by_id "$requestID") || exit 1
        # get info from task
        get_task_info "$index"
        # delete element from array and save change to array
        unset "taskARRAY[$index]" && taskARRAY=("${taskARRAY[@]}")
        # notify of deleted task
        printf '  Task deleted # ' && print_task_info "normal" "$TASK_ID" "$TASK_STATUS" "$TASK_CRTDATE" "$TASK_ENDDATE" "$TASK_DUEDATE" "$TASK_PROJECT" "$TASK_OBJECT"
        ;;
      "none") exit_on_code 1 "Unknown source" ;;
    esac
    # write array to CSV file
    write_csvfile
    ;;
  "stats")
    show_stats
    ;;
  "calendar")
    SUBARG1=$((ARG+1)) ; cal_arg="${!SUBARG1}"
    show_calendar "$cal_arg"
    ;;
  "debug")
    # check_csvfile funcion
    check_csvfile ; RETURN_CODE=$?
    [ "$RETURN_CODE" -ne 0 ] && exit_on_code 1 "Bad tashk file"
    ;;
  "version") printf "tashk %s\n" "$(show_version)" ;;
  "help"|"--help"|"-h") show_help ;;
  *) exit_on_code 1u "Unknown COMMAND" ;;
esac
