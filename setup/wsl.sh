# WSL2 helpers, sourced by setup/setup_wsl2.sh and serve/run_wsl2.sh. Why they exist: docs/wsl2.md, "Memory".

# win_ps COMMAND: run a PowerShell command on the Windows side; prints nothing if WSL can't start Windows programs
win_ps() {
    local ps
    ps=$(command -v powershell.exe) || ps=/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe
    [ -x "$ps" ] || return 0
    "$ps" -NoProfile -NonInteractive -Command "$1" </dev/null 2>/dev/null | tr -d '\r' || true
}

# win_commit: "<limit> <free>" of Windows' commit charge (RAM + page files) in whole GB
win_commit() {
    win_ps '$o = Get-CimInstance Win32_OperatingSystem; "{0} {1}" -f [int][math]::Floor($o.TotalVirtualMemorySize/1MB), [int][math]::Floor($o.FreeVirtualMemory/1MB)'
}

# win_disk: "<drive letter> <free GB>" of the Windows drive holding this distro's virtual disk. df inside WSL shows the
# virtual disk's maximum size instead, about 1 TB whatever the drive really has left.
win_disk() {
    [[ ${WSL_DISTRO_NAME:-} =~ ^[A-Za-z0-9._-]+$ ]] || return 0
    win_ps '$p = (Get-ChildItem HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss | Get-ItemProperty | Where-Object DistributionName -eq "'"$WSL_DISTRO_NAME"'").BasePath -replace "^\\\\\?\\", ""; if ($p) { $d = $p.Substring(0, 1); "{0} {1}" -f $d, [int][math]::Floor((Get-PSDrive $d).Free/1GB) }'
}

# wsl_ram_gb: RAM visible inside WSL, in whole GB
wsl_ram_gb() { awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo; }

# can_cap: systemd can run a command under a memory limit
can_cap() { systemctl --user show-environment >/dev/null 2>&1; }

# capped GB COMMAND...: run COMMAND with RAM, including the file cache it fills, limited to GB
capped() {
    local gb=$1; shift
    if can_cap; then
        systemd-run --user --scope --quiet -p MemoryMax="${gb}G" -p MemorySwapMax=4G -- "$@"
    else
        echo "warning: no systemd user session, so this step runs without a memory limit (docs/wsl2.md, Memory)" >&2
        "$@"
    fi
}
