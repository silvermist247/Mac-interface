# ─────────────────────────────────────────────────────────────────────────────
#  gilded.zsh — the Gilded Shell
#  Sourced from ~/.zshrc by scripts/gilded-terminal.sh, or by hand:
#      echo 'source "/path/to/gilded-theme/zsh/gilded.zsh"' >> ~/.zshrc
#
#  Two things only:
#    1. a one-line, quiet greeting in gold, shown in interactive shells
#    2. a prompt that carries the palette without shouting
#
#  No plugins, no framework, no network calls. It is safe to drop into an
#  existing zsh setup: it defines ZSH_THEME-like variables only if unset and
#  never overrides PROMPT without being asked.
# ─────────────────────────────────────────────────────────────────────────────

# ── colours ─────────────────────────────────────────────────────────────────
# 24-bit where the terminal supports it, 256-colour fallback otherwise.
if [[ ${TERM_PROGRAM:-} == "Apple_Terminal" || ${COLORTERM:-} == truecolor || ${TERM} == *256color* ]]; then
  GILDED_C_GOLD=$'\e[38;2;201;162;39m'
  GILDED_C_IVORY=$'\e[38;2;244;239;228m'
  GILDED_C_EVERGREEN=$'\e[38;2;22;89;63m'
  GILDED_C_BURGUNDY=$'\e[38;2;138;42;56m'
  GILDED_C_DIM=$'\e[38;2;120;116;106m'
else
  GILDED_C_GOLD=$'\e[33m'
  GILDED_C_IVORY=$'\e[37m'
  GILDED_C_EVERGREEN=$'\e[32m'
  GILDED_C_BURGUNDY=$'\e[31m'
  GILDED_C_DIM=$'\e[90m'
fi
GILDED_C_RESET=$'\e[0m'

# ── the greeting ────────────────────────────────────────────────────────────
# One line, printed once per interactive shell. Shows the countdown so the
# anticipation lives in the chrome, not in a widget you have to look at.
_gilded_greeting() {
  local script="${GILDED_ROOT:-$HOME/gilded-theme}/scripts/gilded-countdown.sh"
  local countdown=""
  if [[ -x $script ]]; then
    countdown=$("$script" 2>/dev/null | head -1)
  else
    # no theme checkout? say the date instead of failing
    countdown=$(date '+%e %B')
  fi
  local hour greeting
  hour=$(date +%H)
  # strip the leading zero portably: 08 and 09 are not valid octal
  hour=${hour#0}
  [[ -z $hour ]] && hour=0
  if   (( hour < 5 ));  then greeting="a late one"
  elif (( hour < 12 )); then greeting="good morning"
  elif (( hour < 18 )); then greeting="good afternoon"
  else greeting="good evening"
  fi

  printf '%s◆%s %s%s%s   %s·%s %s%s%s\n' \
    "$GILDED_C_GOLD" "$GILDED_C_RESET" \
    "$GILDED_C_IVORY" "$greeting" "$GILDED_C_RESET" \
    "$GILDED_C_EVERGREEN" "$GILDED_C_RESET" \
    "$GILDED_C_GOLD" "$countdown" "$GILDED_C_RESET"
}

# Only on the first shell of a session (i.e. not inside tmux/ssh-ing around),
# and never when something is piping output through us.
if [[ -o interactive && -z ${GILDED_GREETED:-} && -z ${TMUX:-} ]]; then
  _gilded_greeting
  export GILDED_GREETED=1
fi

# ── the prompt ──────────────────────────────────────────────────────────────
# GILDED_PROMPT=1 to adopt it. Left opt-in so this file cannot wreck an
# existing prompt that someone loves.
# Functions are defined at top level so the file stays parseable by any shell
# linter (bash -n, shellcheck) as well as by zsh itself.
_gilded_precmd_vcs() { vcs_info 2>/dev/null || true }

_gilded_prompt() {
  vcs=""
  [[ -n ${vcs_info_msg_0_:+x} ]] && vcs="${GILDED_C_BURGUNDY} ${vcs_info_msg_0_}${GILDED_C_RESET}"
  PROMPT="%{${GILDED_C_EVERGREEN}%}\u25c6%{${GILDED_C_RESET}%} %{${GILDED_C_IVORY}%}%1~%{${GILDED_C_RESET}%}${vcs} %{${GILDED_C_GOLD}%}\u203a%{${GILDED_C_RESET}%} "
  RPROMPT="%{${GILDED_C_DIM}%}%D{%H:%M}%{${GILDED_C_RESET}%}"
}

# ── install ─────────────────────────────────────────────────────────────────
# Everything above is inert until this block runs. GILDED_PROMPT=1 in the
# environment (or the line below) adopts the prompt as well as the greeting.
if [[ ${GILDED_PROMPT:-0} == 1 ]]; then
  autoload -Uz vcs_info 2>/dev/null
  precmd_functions+=( _gilded_precmd_vcs )
  precmd_functions+=( _gilded_prompt )
fi
