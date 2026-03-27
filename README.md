# Intel Arc D3cold Boot Fix

Fixes a class of boot failure where an Intel Arc GPU produces no video output
after a clean shutdown — not even during POST — on older platforms.

## Symptom

- First boot after installing the card works fine.
- After a normal shutdown, subsequent boots produce no video at all — no POST,
  no BIOS splash, nothing.
- The system still boots fully and is reachable over the network/SSH.
- Reinserting the card, or booting with a different GPU first, makes it work
  again until the next shutdown.

## Root Cause

Intel Arc cards enter **D3cold** (a deep PCIe power state) on shutdown. On
older platforms — particularly pre-Skylake boards — the UEFI firmware cannot
wake a D3cold device during GOP (Graphics Output Protocol) initialization. The
BIOS never sees the card, so no video.

This is a platform firmware limitation, not a driver or OS bug. It affects
boards that predate the PCIe D3cold spec being widely supported in consumer
BIOS implementations (roughly anything before ~2015, and some boards after).

Known affected hardware:
- Intel LGA1150 (Haswell/Devil's Canyon) with C226/Z97/H97 chipsets
- Likely also LGA1155, LGA2011, and other era boards

## Fix

A systemd service keeps `power/control` set to `on` at startup and — more
importantly — reapplies it just before shutdown, preventing the card from
entering D3cold when the system powers off.

## Usage

### 1. Find your Arc card's PCI address

```bash
lspci | grep -i arc
```

Example output:
```
01:00.0 VGA compatible controller: Intel Corporation ... Arc ...
```

The address is the `XX:XX.X` at the start of the line — in this example,
`0000:01:00.0`.

**Do not assume it is `01:00.0`.** Verify it on your machine. If you have
other PCIe devices (storage controllers, USB cards, etc.) the address will
differ.

### 2. Edit the script

Open `fix-arc-service.sh` and replace both occurrences of `0000:01:00.0` with
your card's actual address:

```bash
sed -i 's/0000:01:00.0/0000:XX:XX.X/g' fix-arc-service.sh
```

### 3. Run the script

```bash
chmod +x fix-arc-service.sh
./fix-arc-service.sh
```

This will:
- Write `/etc/systemd/system/arc-power-fix.service`
- Enable and start it
- Print the service status and current `power/control` value (`on` = good)

### 4. Test

Shut down fully and power back on. If the fix is working you should get video
on first try.

Note: on most platforms this issue only manifests after a full power-off, since
a reboot keeps PCIe slot power continuous. However, some boards (particularly
older ones) reset PCIe slot power during reboot as well, in which case you will
see the failure on reboot too. The fix covers both cases.

## Notes

- The service uses `|| true` on both `ExecStart` and `ExecStop` so it stays in
  `active (exited)` state even if the card isn't enumerated at boot time (e.g.
  if you're temporarily running a different GPU). This is intentional — the
  ExecStop must fire at shutdown, and a failed ExecStart would prevent that.

- If the card is not currently enumerated (you're booting from a different GPU
  to recover), the script will still install the service correctly. The
  verification at the end will just note that the sysfs path doesn't exist yet.

- This does not affect suspend/resume — it only prevents D3cold on full
  shutdown. If you have suspend issues, that is a separate problem.

- If the fix does not work, other things worth checking:
  - BIOS PCIe power management settings (disable ASPM, disable L1 substates)
  - CSM/legacy mode toggle (Arc is UEFI-only; some boards route VGA through CSM
    in ways that confuse GOP)
  - BIOS update (some LGA1150 boards received PCIe compatibility patches)
  - Kernel parameters `pcie_port_pm=off pcie_aspm=off` (less likely to help
    since the issue is pre-OS, but worth ruling out)
