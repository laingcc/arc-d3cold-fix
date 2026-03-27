#!/bin/bash
# Fix Intel Arc B580 D3cold boot issue on amoeba (LGA1150 / C226 platform).
#
# Symptom: no POST video on cold boot after shutdown — card enters D3cold and
#          older UEFI/BIOS cannot wake it during GOP init.
# Fix:     keep power/control = "on" across shutdown so D3cold is never entered.
#
# PCI address verified: 0000:01:00.0  (NOT 03:00.0, which is the ITE bridge)
set -e

sudo tee /etc/systemd/system/arc-power-fix.service > /dev/null << 'EOF'
[Unit]
Description=Prevent Intel Arc D3cold on shutdown
DefaultDependencies=no
Before=shutdown.target reboot.target halt.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'echo on > /sys/bus/pci/devices/0000:01:00.0/power/control || true'
ExecStop=/bin/sh -c 'echo on > /sys/bus/pci/devices/0000:01:00.0/power/control || true'

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable arc-power-fix.service
sudo systemctl restart arc-power-fix.service

echo ""
echo "Service status:"
systemctl status arc-power-fix.service

echo ""
echo "power/control (should be 'on'):"
cat /sys/bus/pci/devices/0000:01:00.0/power/control 2>/dev/null || echo "  (device not enumerated — normal if running from GTX 960)"
