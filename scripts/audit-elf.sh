#!/bin/sh
set -eu
export LC_ALL=C

usage() {
    echo "usage: $0 [--guarded] [--link-command FILE] [--update-allowlist] ELF..." >&2
    exit 2
}

root="$(cd "$(dirname "$0")/.." && pwd)"
allowlist="$root/security/platform-api.allow"
ipc_allowlist="$root/security/raw-ipc.allow"
nm="$DEVKITPRO/devkitA64/bin/aarch64-none-elf-nm"
guarded=
link_command=
update=
while [ $# -gt 0 ]; do
    case "$1" in
        --guarded) guarded=1 ;;
        --link-command) shift; link_command="$1" ;;
        --update-allowlist) update=1 ;;
        -*) usage ;;
        *) break ;;
    esac
    shift
done
[ $# -gt 0 ] || usage

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failed=0

fail() {
    echo "audit: FAIL: $*" >&2
    failed=1
}

"$nm" -g --defined-only "$DEVKITPRO/libounce/lib/libounce.a" "$DEVKITPRO/portlibs/switch2/lib/libkaihen.a" 2>/dev/null |
    awk 'NF == 3 && $2 ~ /^[TWDBRV]$/ { print $3 }' | sort -u > "$work/platform"

denied='^(fsOpen|fsdevMount|fs(Create|Delete|Extend|Format|Set|Write|Erase|Corrupt|Register|Unregister|Mount|Disable|Ensure)[A-Z]|(fsldr|fspr|ncm|es|lr|spl|pm|ldr|bpc|i2c|gpio|pwm|pinmux|pcv|setcal|nsvm|nsdev|nsam|pctl|pgl)[A-Z]|setsysSet|clkrstSet|ns[A-Za-z]*(Delete|Install|Write|Format|Cleanup|Move|Register)|svc(WriteDebugProcessMemory|ReadWriteRegister|CallSecureMonitor|SetProcessMemoryPermission|MapProcessMemory|MapProcessCodeMemory|UnmapProcessCodeMemory|MapPhysicalMemory|SetUnsafeLimit|CreateProcess|StartProcess|TerminateProcess|MapDeviceAddressSpace|KernelDebug|ChangeKernelTraceState|SetHardwareBreakPoint|DebugActiveProcess|ControlCodeMemory))'
permitted='^(fsOpenSdCardFileSystem|fsdevMountSdmc|fsdevMountDevice)$'

: > "$work/used"
for elf in "$@"; do
    name="$(basename "$elf")"
    "$nm" --defined-only "$elf" | awk '{ print $3 }' | sort -u > "$work/$name.all"

    grep -qx '__ounce_platform' "$work/$name.all" || fail "$name is not linked against libounce"

    comm -12 "$work/$name.all" "$work/platform" > "$work/$name.api"
    cat "$work/$name.api" >> "$work/used"

    hits="$(grep -E "$denied" "$work/$name.api" | grep -v -E "$permitted" || true)"
    [ -z "$hits" ] || fail "$name links privileged platform functions: $(echo $hits)"

    if [ -n "$guarded" ]; then
        for function in fsFsCreateFile fsFsDeleteFile fsFsCreateDirectory fsFsDeleteDirectory \
            fsFsDeleteDirectoryRecursively fsFsCleanDirectoryRecursively fsFsRenameFile fsFsRenameDirectory \
            fsFsOpenFile fsFsSetConcatenationFileAttribute; do
            if grep -qx "$function" "$work/$name.all" && ! grep -qx "__wrap_$function" "$work/$name.all"; then
                fail "$name calls $function without the write guard"
            fi
        done
    fi
done

sort -u "$work/used" > "$work/used.sorted"
if [ -n "$update" ]; then
    cp "$work/used.sorted" "$allowlist"
    echo "audit: wrote $(wc -l < "$allowlist") symbols to $allowlist"
else
    new="$(comm -23 "$work/used.sorted" "$allowlist")"
    [ -z "$new" ] || fail "platform functions not in security/platform-api.allow: $(echo $new)"
fi

if [ -n "$link_command" ]; then
    if [ ! -f "$link_command" ]; then
        fail "no link command at $link_command"
        exit 1
    fi
    link_command="$(cd "$(dirname "$link_command")" && pwd)/$(basename "$link_command")"
    dirs=
    for token in $(cat "$link_command"); do
        case "$token" in -L*) dirs="$dirs ${token#-L}" ;; esac
    done
    cd "$(dirname "$link_command")/../.."
    for token in $(cat "$link_command"); do
        file=
        case "$token" in
            -l*)
                for dir in $dirs; do
                    if [ -f "$dir/lib${token#-l}.a" ]; then
                        file="$dir/lib${token#-l}.a"
                        break
                    fi
                done
                ;;
            *.a | *.o) file="$token" ;;
        esac
        [ -n "$file" ] || continue
        case "$file" in "$DEVKITPRO"/libounce/* | "$DEVKITPRO"/libnx/*) continue ;; esac
        refs="$("$nm" -u "$file" 2>/dev/null | awk '{ print $2 }' |
            grep -E '^(fs[A-Z]|fsdev|romfs|sm[A-Z]|service[A-Z]|tipc|svc(SendSyncRequest|SendAsyncRequest|ConnectToNamedPort|ConnectToPort))' |
            sort -u | tr '\n' ' ' || true)"
        [ -n "$refs" ] || continue
        if ! grep -qx "$(basename "$file")" "$ipc_allowlist"; then
            fail "$(basename "$file") uses filesystem or IPC services directly: $refs"
        fi
    done
fi

[ "$failed" -eq 0 ] || exit 1
echo "audit: passed: $*"
