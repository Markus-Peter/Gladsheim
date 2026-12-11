#!/usr/bin/bash
# More GPU memory for local AI on integrated AMD GPUs (gladsheim-gpu-memory).
# The command is in every edition; the automatic first-boot default only in
# standard and dx – in mini Markus runs `gladsheim-gpu-memory auto` himself.
# Runs after 65-boot.sh, which rebuilt the initramfs: whether ttm is in it
# decides how the value is applied (kernel argument or /etc/modprobe.d).
set -xeuo pipefail

tool=/usr/bin/gladsheim-gpu-memory
unit=/usr/lib/systemd/system/gladsheim-gpu-memory.service
chmod +x "${tool}"
test -f "${unit}"

mapfile -t kernels < <(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d -printf '%f\n')
test "${#kernels[@]}" = 1
kver=${kernels[0]}

# ttm must take pages_limit (as a module option or, if built in, as ttm.… on
# the kernel command line – both work with a kernel argument)
if grep -q '/ttm\.ko' "/usr/lib/modules/${kver}/modules.builtin"; then
    echo "ttm is built into the kernel"
    in_initrd=builtin
else
    modinfo -k "${kver}" -F parm ttm > /tmp/ttm-parm.txt
    grep -q '^pages_limit:' /tmp/ttm-parm.txt
    lsinitrd "/usr/lib/modules/${kver}/initramfs.img" > /tmp/initrd-list.txt
    if grep -q '/ttm\.ko' /tmp/initrd-list.txt; then in_initrd=yes; else in_initrd=no; fi
    rm -f /tmp/ttm-parm.txt /tmp/initrd-list.txt
fi
echo "ttm in the initramfs: ${in_initrd}"

# In the initramfs (or built in), ttm reads its options before /etc/modprobe.d
# of the real system exists → a kernel argument. Otherwise modprobe.d works.
case ${in_initrd} in
    yes|builtin) method=karg ;;
    no)          method=modprobe ;;
esac
echo "${method}" > /usr/share/gladsheim/gpu-memory-method
echo "GPU memory value applied as: ${method}"
if [[ ${method} == karg ]]; then
    command -v rpm-ostree
fi

# --- the arithmetic (same expectations as Starhaven) ------------------------------
gib=1048576
expect() { # expect <MemTotal KiB> <result in pages, or "default">
    local got
    got=$(GLADSHEIM_GPU_MEMORY_MEMTOTAL_KIB=$1 "${tool}" auto --dry-run)
    if [[ ${got} != "$2" ]]; then
        echo "FAIL: auto for $1 KiB gives ${got}, expected $2" >&2
        exit 1
    fi
}
expect $(( 16 * gib )) default
expect $(( 32 * gib )) default
expect $(( 64 * gib )) $(( 48 * gib / 4 ))            # 16 GiB stay for the system
expect 97937818 19587563                               # 93.4 GiB: 20 % stay (74.7 GiB for the GPU)
expect $(( 128 * gib )) 26843545                       # 20 % stay (102.4 GiB for the GPU)

# --- set / reset, with a stand-in for `rpm-ostree kargs` ---------------------------
t=$(mktemp -d)
cat > "${t}/kargs" <<'EOF'
#!/usr/bin/bash
f=$(dirname "$0")/cmdline
touch "$f"
case ${1:-} in
    --append=*)  echo "${1#--append=}" >> "$f" ;;
    --replace=*) k=${1#--replace=}; sed -i "s/^${k%%=*}=.*/${k}/" "$f" ;;
    --delete=*)  grep -vx "${1#--delete=}" "$f" > "$f.new" || true; mv "$f.new" "$f" ;;
    "")          tr '\n' ' ' < "$f"; echo ;;
esac
EOF
chmod +x "${t}/kargs"
export GLADSHEIM_GPU_MEMORY_CONF=${t}/gpu-memory.conf GLADSHEIM_GPU_MEMORY_KARGS=${t}/kargs \
       GLADSHEIM_GPU_MEMORY_MODPROBE=${t}/modprobe.conf GLADSHEIM_GPU_MEMORY_STAMP=${t}/done
for m in karg modprobe; do
    export GLADSHEIM_GPU_MEMORY_METHOD=${m}
    GLADSHEIM_GPU_MEMORY_MEMTOTAL_KIB=$(( 64 * gib )) "${tool}" set 56
    grep -qx "pages_limit=$(( 56 * gib / 4 ))" "${GLADSHEIM_GPU_MEMORY_CONF}"
    if [[ ${m} == karg ]]; then
        grep -qx "ttm.pages_limit=$(( 56 * gib / 4 ))" "${t}/cmdline"
        GLADSHEIM_GPU_MEMORY_MEMTOTAL_KIB=$(( 64 * gib )) "${tool}" set 40    # replaces, not adds
        test "$(grep -c '^ttm.pages_limit=' "${t}/cmdline")" = 1
        grep -qx "ttm.pages_limit=$(( 40 * gib / 4 ))" "${t}/cmdline"
    else
        grep -qx "options ttm pages_limit=$(( 56 * gib / 4 ))" "${GLADSHEIM_GPU_MEMORY_MODPROBE}"
    fi
    if GLADSHEIM_GPU_MEMORY_MEMTOTAL_KIB=$(( 64 * gib )) "${tool}" set 57; then
        echo "FAIL: set 57 on 64 GiB must be refused" >&2
        exit 1
    fi
    "${tool}" reset
    test ! -e "${GLADSHEIM_GPU_MEMORY_CONF}"
    test ! -e "${GLADSHEIM_GPU_MEMORY_MODPROBE}"
    if grep -q 'ttm.pages_limit' "${t}/cmdline" 2>/dev/null; then
        echo "FAIL: reset left the kernel argument" >&2; exit 1
    fi
done
export GLADSHEIM_GPU_MEMORY_METHOD=${method}

# --- the detection, on made-up PCI trees ------------------------------------------------
fake=${t}/sys
pci() { # pci <tree> <address> <class> <vendor>
    install -d "${fake}/$1/bus/pci/devices/$2"
    echo "$3" > "${fake}/$1/bus/pci/devices/$2/class"
    echo "$4" > "${fake}/$1/bus/pci/devices/$2/vendor"
}
# A Ryzen laptop (like the TUXEDO): GPU, its HDMI audio, the processor's own devices on one slot.
pci apu 0000:66:00.0 0x038000 0x1002
pci apu 0000:66:00.1 0x040300 0x1002
pci apu 0000:66:00.2 0x108000 0x1022
pci apu 0000:66:00.4 0x0c0330 0x1022
# A desktop with a Radeon card only.
pci card 0000:03:00.0 0x030000 0x1002
pci card 0000:03:00.1 0x040300 0x1002
# A laptop with an integrated AMD GPU and an NVIDIA one (ROG).
pci hybrid 0000:66:00.0 0x038000 0x1002
pci hybrid 0000:66:00.2 0x108000 0x1022
pci hybrid 0000:01:00.0 0x030000 0x10de
# A virtual machine.
pci vm 0000:00:01.0 0x030000 0x1af4

GLADSHEIM_GPU_MEMORY_SYSFS=${fake}/apu "${tool}" detect
for tree in card hybrid vm; do
    if GLADSHEIM_GPU_MEMORY_SYSFS=${fake}/${tree} "${tool}" detect; then
        echo "FAIL: ${tree} must not count as an integrated-AMD-only machine" >&2
        exit 1
    fi
done

# First boot writes the value once on such a machine; a reset is not undone; others: nothing.
GLADSHEIM_GPU_MEMORY_SYSFS=${fake}/apu GLADSHEIM_GPU_MEMORY_MEMTOTAL_KIB=97937818 "${tool}" auto --first-boot
grep -qx "pages_limit=19587563" "${GLADSHEIM_GPU_MEMORY_CONF}"
test -e "${GLADSHEIM_GPU_MEMORY_STAMP}"
GLADSHEIM_GPU_MEMORY_SYSFS=${fake}/apu GLADSHEIM_GPU_MEMORY_MEMTOTAL_KIB=97937818 "${tool}" status
"${tool}" reset
rm -f "${GLADSHEIM_GPU_MEMORY_STAMP}"
GLADSHEIM_GPU_MEMORY_SYSFS=${fake}/hybrid GLADSHEIM_GPU_MEMORY_MEMTOTAL_KIB=97937818 "${tool}" auto --first-boot
test ! -e "${GLADSHEIM_GPU_MEMORY_CONF}"
rm -rf "${t}"
unset GLADSHEIM_GPU_MEMORY_CONF GLADSHEIM_GPU_MEMORY_KARGS GLADSHEIM_GPU_MEMORY_MODPROBE \
      GLADSHEIM_GPU_MEMORY_STAMP GLADSHEIM_GPU_MEMORY_METHOD

# Nothing configured in the image itself
test ! -e /etc/gladsheim/gpu-memory.conf
test ! -e /etc/modprobe.d/gladsheim-gpu-memory.conf

# --- the automatic default: standard and dx only ----------------------------------
if [[ ${EDITION} == mini ]]; then
    systemctl disable gladsheim-gpu-memory.service 2>/dev/null || true
    echo "mini: command only, no automatic default"
else
    systemctl enable gladsheim-gpu-memory.service
    echo "${EDITION}: automatic default on first boot"
fi
