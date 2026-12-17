$sw = [System.Diagnostics.Stopwatch]::StartNew()

$esc = [char]0x1b
$bel = [char]0x07


# Keybinds
# Install-Module -name PSReadLine -AllowClobber -Force -Scope CurrentUser
Set-PSReadLineOption -BellStyle None -EditMode Emacs
Set-PSReadlineKeyHandler -Chord Tab -Function Complete
# Set-PSReadLineOption -PredictionSource HistoryAndPlugin -PredictionViewStyle ListView
# Set-PSReadLineKeyHandler -Chord Tab -Function MenuComplete

# Encoding
$PSDefaultParameterValues["Out-File:Encoding"] = "utf8"
$OutputEncoding = [System.Text.Encoding]::UTF8
[System.Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[System.Console]::InputEncoding = [System.Text.Encoding]::UTF8

# Colors
# The default directory style (44;1, blue background) is hard to read with Rose Pine Dawn.
# Use the blue background blended 50% with the base color, like WezTerm's
# text_background_opacity = 0.5 did (#56949f over #faf4ed = #a8c4c6).
if ($PSStyle)
{
    $PSStyle.FileInfo.Directory = "`e[1;48;2;168;196;198m"
}
# if ($PSStyle)
# {
#     $PSStyle.FileInfo.Directory = "$esc[34;1m"
#     $PSStyle.FileInfo.SymbolicLink = "$esc[36;1m"
# }

# Others
$MaximumHistoryCount = 10000;

# aliases and functions
Set-Alias -Name ll -Value Get-ChildItem
function open($file)
{ 
    invoke-item $file
}

function settings
{
    start-process ms-settings:
}

function ln($target, $link)
{
    New-Item -ItemType SymbolicLink -Path $link -Value $target
}

# Add ~/.local/bin to PATH
$localBinPath = Join-Path $HOME ".local\bin"
if ((Test-Path $localBinPath) -and ($env:PATH -split ';' -notcontains $localBinPath))
{
    $env:PATH = "$localBinPath;" + $env:PATH
}

# ==============================================================================
# Neovim
# ==============================================================================
# Skip Windows UCRT locale resolution in Neovim (~15ms at startup) by passing LANG=C.
# Also, noctty puts its own folder on PATH, and that folder ships an older conpty.dll.
# Neovim loads "conpty.dll" from PATH at startup (before init.lua), and that
# ConPTY waits up to 3s for a DA1 reply on every pty job (e.g. Neogit's commit).
# Fixed upstream in microsoft/terminal#20536. Start nvim without that folder.
function nvim
{
    $origLang = $env:LANG
    $origPath = $env:PATH
    try
    {
        $env:LANG = "C"
        if ($env:GHOSTTY_BIN_DIR)
        {
            $nocttyDir = $env:GHOSTTY_BIN_DIR.TrimEnd('\', '/')
            $env:PATH = ($origPath -split ';' | Where-Object { $_ -and $_.TrimEnd('\', '/') -ne $nocttyDir }) -join ';'
        }
        nvim.exe @args
    } finally
    {
        if ($null -eq $origLang)
        {
            Remove-Item Env:LANG -ErrorAction SilentlyContinue
        } else
        {
            $env:LANG = $origLang
        }
        $env:PATH = $origPath
    }
}

if ( Test-Path env:NVIM )
{
    # Remove-Alias -Force -Name sp
    Remove-Item -Force Alias:\sp -ErrorAction SilentlyContinue
    . _nvim_hooks.ps1
}

# # Git completion
# # Lazy load posh-git
# Register-ArgumentCompleter -CommandName git -Native -ScriptBlock {
#     param($wordToComplete, $commandAst, $cursorPosition)
#     # Install-Module posh-git -Scope CurrentUser
#     Import-Module posh-git
#     $GitPromptSettings.EnablePromptConnection = $false
#     $realCompleter = Get-ArgumentCompleter -Native -CommandName git
#     & $realCompleter.ScriptBlock $wordToComplete $commandAst $cursorPosition
# }

# ==============================================================================
# Prompt Function
# ==============================================================================
# Prompt Lines
Set-PSReadLineOption -ExtraPromptLineCount 1
$env:VIRTUAL_ENV_DISABLE_PROMPT = 1

function Format-WeztermUserVar ($key, $val)
{
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($val)
    $b64 = [System.Convert]::ToBase64String($bytes)
    return "$esc]1337;SetUserVar=$key=$b64$bel" # OSC 1337
}

function Get-DetailedExitCode
{
    if ($? -eq $true)
    {
        return 0
    }

    $LastHistoryEntry = $(Get-History -Count 1)
    if (-not $LastHistoryEntry)
    { 
        return 1 
    }
    
    # powershell error
    $IsPowerShellError = $Error.Count -gt 0 -and $Error[0].InvocationInfo.HistoryId -eq $LastHistoryEntry.Id
    if ($IsPowerShellError)
    {
        return -1
    }
    # exit code of external command
    return $LastExitCode
}

function Get-CommandNameFromLine($line)
{
    # remove whitespaces
    $line = $line.Trim()
    
    # Get command
    if ([string]::IsNullOrEmpty($line))
    {
        $cmdName = ""
    } else
    {
        # Get first element splitted by whitespace ("git commit" -> "git")
        $cmdName = $line -split '\s+', 2 | Select-Object -First 1
    }
    return $cmdName
}

$Global:StatusUpdateAllowed = $true
$Global:LastPromptExitCode = 0
$Global:IsClearScreenRunning = $false

Set-PSReadLineKeyHandler -Key Enter -ScriptBlock {
    $line = $null
    $cursor = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)

    # OSC Sequences
    $cmdName = Get-CommandNameFromLine $line
    $WEZTERM_PROG = Format-WeztermUserVar "WEZTERM_PROG" "${cmdName}"
    $OSC133C = "$esc]133;C$bel" # FTCS_COMMAND_EXECUTED

    Write-Host -NoNewline "${WEZTERM_PROG}${OSC133C}"
    $Global:StatusUpdateAllowed = $true
    [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
}

Set-PSReadLineKeyHandler -Key Ctrl+l -ScriptBlock {
    $Global:IsClearScreenRunning = $true
    [Microsoft.PowerShell.PSConsoleReadLine]::ClearScreen()
    $Global:IsClearScreenRunning = $false
}

#=-----------------
# Color settings
#=-----------------
class AnsiColor
{
    static [string]$Reset       = "$esc[0m"
    static [string]$Black       = "$esc[30m"
    static [string]$Red         = "$esc[31m"
    static [string]$Green       = "$esc[32m"
    static [string]$Yellow      = "$esc[33m"
    static [string]$Blue        = "$esc[34m"
    static [string]$Magenta     = "$esc[35m"
    static [string]$Cyan        = "$esc[36m"
    static [string]$White       = "$esc[37m"
    static [string]$BrightBlack = "$esc[90m"
}

$colorPath      = [AnsiColor]::Cyan
$colorGitBranch = [AnsiColor]::BrightBlack
$colorGitDirty = [AnsiColor]::Magenta
$colorBorder    = [AnsiColor]::Blue
$colorSuccess   = [AnsiColor]::Green
$colorError     = [AnsiColor]::Red
$colorReset     = [AnsiColor]::Reset
$colorVenv      = [AnsiColor]::Yellow

function prompt
{
    $__savedLastPromptExitCode = Get-DetailedExitCode

    # Path
    $currentPath = $PWD.ProviderPath
    $displayPath = $currentPath.Replace($HOME, "~")

    # Error status
    if ($Global:StatusUpdateAllowed)
    {
        # Save Exit status
        $Global:LastPromptExitCode = $__savedLastPromptExitCode

        # Start update git status
        Start-UpdateGitPrompt $PWD.ProviderPath

        $Global:StatusUpdateAllowed = $false
    }

    # OSC Sequences
    $shellName = (Get-Process -Id $PID).ProcessName
    $WEZTERM_PROG = Format-WeztermUserVar "WEZTERM_PROG" "${shellName}"
    $OSC133A = "$esc]133;A$bel" # FTCS_PROMPT
    $OSC133B = "$esc]133;B$bel" # FTCS_COMMAND_START
    $OSC133D = "$esc]133;D;$Global:LastPromptExitCode$bel" # FTCS_COMMAND_FINISHED
    $OSC7 = "" # change working directory
    if ($PWD.Provider.Name -eq "FileSystem") # ignore HKLM:\, Env:\, Cert:\ and others.
    {
        $esc = [char]27
        $uri = ([System.Uri]$PWD.ProviderPath).AbsoluteUri
        $OSC7 = "${esc}]7;${uri}${esc}\"
    }

    # venv
    $venv = ""
    if ($env:VIRTUAL_ENV)
    {
        $venvName = Split-Path $env:VIRTUAL_ENV -Leaf
        $venv = " $colorVenv ($venvName)$colorReset"
    }

    # Git
    $gitPart = Get-GitPrompt $currentPath
    if ($gitPart)
    {
        $gitPart = " $gitPart"
    }

    # Face
    $isSuccess = $Global:LastPromptExitCode -eq 0
    if($isSuccess)
    {
        # $faceChar="(*'▽')"
        # $faceChar="(o^~^o)"
        # $faceChar="(o・∇・o)"
        $faceChar="(o·∇·o)"
        $faceColor=$colorSuccess
    } else
    {
        # $faceChar="(=>_<)"
        # $faceChar=" (*>△<)"
        $faceChar=" (*>∆<)"
        $faceColor=$colorError
    }
    $face = "${faceColor}${faceChar}${colorReset}"

    # User & Computer
    # Write-Host "(" -NoNewline -ForegroundColor Blue
    # Write-Host "$($env:USERNAME)@$($env:COMPUTERNAME))-" -NoNewline -ForegroundColor Yellow

    return (
        "${OSC133D}${WEZTERM_PROG}${OSC7}${OSC133A}"+
        "${colorBorder}╭─[${colorPath}${displayPath}${colorBorder}]${venv}${gitPart}`n"+
        "${colorBorder}╰──${face} < "+
        "${OSC133B}"
    )
}


###############################################
# Git
###############################################

$Global:GitPromptInitialized = $false
$Global:GitPromptTimer = $null
$Global:GitPromptRunspace = $null

# Initialize global state
$Global:GitPromptState = [hashtable]::Synchronized(@{
        Path          = ""
        Data          = $null
        PowerShell    = $null
        AsyncResult   = $null # IAsyncResult from BeginInvoke()
    })

function Initialize-GitBackend
{
    # Create Runspace
    if ($Global:GitPromptRunspace)
    {
        $Global:GitPromptRunspace.Dispose()
    }
    $Global:GitPromptRunspace = [runspacefactory]::createRunspace()
    $Global:GitPromptRunspace.Open()

    # create timer
    if ($Global:GitPromptTimer)
    {
        $Global:GitPromptTimer.Stop()
        $Global:GitPromptTimer.Dispose()
    }
    $Global:GitPromptTimer = New-Object System.Timers.Timer
    $Global:GitPromptTimer.Interval = 50
    $Global:GitPromptTimer.AutoReset = $true

    # Action when timer fires
    $OnTimerElapsed = {
        # Wait ClearScreen ends
        if ($Global:IsClearScreenRunning)
        {
            return
        }

        # Wait Event Completion
        if (-not $Global:GitPromptState.AsyncResult -or -not( $Global:GitPromptState.AsyncResult.IsCompleted ))
        {
            return
        }

        $Global:GitPromptTimer.Stop()
        try
        {
            # Get results (returns a collection, so get the first element)
            $results = $Global:GitPromptState.PowerShell.EndInvoke($Global:GitPromptState.AsyncResult)
            if ($results -and $results.Count -gt 0 -and $results[0])
            {
                $Global:GitPromptState.Data = $results[0]
            } else
            {
                $Global:GitPromptState.Data = $null
            }
        } catch
        {
            $Global:GitPromptState.Data = $null
        } finally
        {
            # Resource cleanup
            $Global:GitPromptState.PowerShell.Dispose()
            $Global:GitPromptState.PowerShell = $null
            $Global:GitPromptState.AsyncResult = $null
        }

        # Redraw prompt
        [Microsoft.PowerShell.PSConsoleReadLine]::InvokePrompt()
    }

    # Unregister previous timer callback for safely
    Unregister-Event -SourceIdentifier "GitPromptTimer" -ErrorAction SilentlyContinue

    # Register timer callback
    Register-ObjectEvent `
        -InputObject $Global:GitPromptTimer `
        -EventName Elapsed `
        -Action $OnTimerElapsed `
        -SourceIdentifier "GitPromptTimer" | Out-Null
}

function Start-UpdateGitPrompt
{
    param([Parameter(Mandatory)][string]$CurrentPath)

    # Initialize
    if (-not $Global:GitPromptInitialized)
    {
        Initialize-GitBackend
        $Global:GitPromptInitialized = $true
    }

    $Global:GitPromptTimer.Stop()

    # Refresh state
    $Global:GitPromptState.Path = $CurrentPath
    $Global:GitPromptState.Data = $null # Clear display while calculating

    # Dispose old instances
    if ($Global:GitPromptState.PowerShell)
    { 
        $Global:GitPromptState.PowerShell.Dispose() 
    }

    # Create a new instance
    $Global:GitPromptState.PowerShell = [powershell]::Create()
    $Global:GitPromptState.PowerShell.Runspace = $Global:GitPromptRunspace

    # Register Background Job
    $Global:GitPromptState.PowerShell.AddScript({
            param($targetPath)

            # Exit if git missing
            if (-not (Get-Command git -ErrorAction SilentlyContinue))
            {
                return $null
            }

            # Exit if path does not exist
            if (-not (Test-Path -LiteralPath $targetPath))
            {
                return $null
            }

            # Check if inside git work tree
            git -C "$targetPath" rev-parse --is-inside-work-tree > $null 2>&1
            if ($LASTEXITCODE -ne 0)
            {
                return $null
            }

            # Get branch name
            $branch = git -C "$targetPath" branch --show-current 2>$null
            if (-not $branch)
            {
                $branch = (git -C "$targetPath" rev-parse --short HEAD 2>$null)
            }

            # Check dirty status
            $status = git -C "$targetPath" status --porcelain 2>$null
            $dirty = [bool]$status

            # Get ahead/behind counts
            $ahead = 0
            $behind = 0
            $counts = git -C "$targetPath" rev-list --left-right --count HEAD...@`{u`} 2>$null
            if ($counts)
            {
                $parts = $counts -split '\s+'
                $ahead = [int]$parts[0]
                $behind = [int]$parts[1]
            }

            return @{
                Branch = $branch
                Dirty  = $dirty
                Ahead  = $ahead
                Behind = $behind
            }
        }).AddArgument($CurrentPath) | Out-Null

    # Begin asynchronous execution
    $Global:GitPromptState.AsyncResult = $Global:GitPromptState.PowerShell.BeginInvoke()
    $Global:GitPromptTimer.Start()
}

function Get-GitPrompt($baseColor, $DirtyColor)
{
    $data = $Global:GitPromptState.Data
    if (-not $data -or -not $data.Branch)
    {
        return ""
    }

    $result = "$colorGitBranch$($data.Branch)$colorReset"
    if ($data.Dirty)
    {
        $result += "$colorGitDirty*$colorReset"
    }
    if ($data.Ahead -gt 0)
    {
        # $result += " $colorPath⇡$($data.Ahead)$colorReset"
        $result += " $colorPath⇡$colorReset"
    }
    if ($data.Behind -gt 0)
    {
        # $result += " $colorPath⇣$($data.Behind)$colorReset"
        $result += " $colorPath⇣$colorReset"
    }
    return $result
}

$sw.Stop()
# Write-Host "Profile Load Time: $($sw.ElapsedMilliseconds) ms" -ForegroundColor Green
