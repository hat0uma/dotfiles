#!/usr/bin/env zsh

# notify long command finished
function _notify (){
    local last_command="$1"
    local last_command_status="$2"
    local time_elapsed="$3"

    local level msg
    if (( last_command_status == 0 )); then
        level="info"
        msg="$_nvim_last_command completed"
    else
        level="error"
        msg="$_nvim_last_command failed"
    fi

    nvim --server "$PARENT_NVIM_ADDRESS" --remote-send "<Cmd>lua vim.notify('$msg','$level')<CR>"
}

function _notify_before_command(){
    declare -g _nvim_last_command="$1"
    declare -g _nvim_command_starttime="$EPOCHSECONDS"
}

function _notify_after_command(){
    local command_status="$?"
    if [[ -n $_nvim_last_command && -n $_nvim_command_starttime ]]; then
        local time_elapsed=$(( EPOCHSECONDS - _nvim_command_starttime ))
        local threshold="${NVIM_NOTIFY_THRESHOLD:-2}"
        if ((  time_elapsed >= threshold  )); then
            _notify "$_nvim_last_command" "$command_status" "$time_elapsed"
        fi
    fi
    unset _nvim_last_command _nvim_command_starttime
}

add-zsh-hook preexec _notify_before_command
add-zsh-hook precmd _notify_after_command

# OSC 133 shell integration (prompt / command execution tracking)
function _osc133_preexec() {
    local cmd="${1%%[[:space:]]*}"
    cmd="${cmd//[^[:print:]]/}"
    cmd="${cmd//;/}"
    if [[ -n $cmd ]]; then
        printf '\e]133;C;cmd=%s\e\\' "$cmd"
    else
        printf '\e]133;C\e\\'
    fi
}

function _osc133_precmd() {
    local last_status="$?"
    printf '\e]133;D;%s\e\\\e]133;A\e\\' "$last_status"
    return "$last_status"
}

add-zsh-hook preexec _osc133_preexec
add-zsh-hook precmd _osc133_precmd
