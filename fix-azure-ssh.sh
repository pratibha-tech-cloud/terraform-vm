#!/bin/bash

# ============================================================
# Azure VM SSH Diagnostic & Fix Script
# ============================================================

set -u

VM_IP="20.198.80.6"
SSH_USER="adminuser1"
SSH_PORT="22"

echo
echo "============================================================"
echo "       AZURE VM SSH DIAGNOSTIC & FIX SCRIPT"
echo "============================================================"
echo
echo "VM IP     : $VM_IP"
echo "SSH User  : $SSH_USER"
echo "SSH Port  : $SSH_PORT"
echo

# ------------------------------------------------------------
# 1. Internet connectivity
# ------------------------------------------------------------

echo "[1/12] Checking Internet connectivity..."

if ping -c 2 -W 2 1.1.1.1 >/dev/null 2>&1; then
    echo "[OK] Internet connectivity is working."
else
    echo "[FAIL] Internet connectivity problem."
fi

echo

# ------------------------------------------------------------
# 2. Local network information
# ------------------------------------------------------------

echo "[2/12] Checking local network configuration..."

DEFAULT_IFACE=$(ip route | awk '/default/ {print $5; exit}')
LOCAL_IP=$(ip -4 addr show "$DEFAULT_IFACE" 2>/dev/null | awk '/inet / {print $2; exit}')
GATEWAY=$(ip route | awk '/default/ {print $3; exit}')

echo "Interface : ${DEFAULT_IFACE:-Unknown}"
echo "Local IP  : ${LOCAL_IP:-Unknown}"
echo "Gateway   : ${GATEWAY:-Unknown}"

echo

# ------------------------------------------------------------
# 3. Route to Azure VM
# ------------------------------------------------------------

echo "[3/12] Checking route to Azure VM..."

ip route get "$VM_IP"

echo

# ------------------------------------------------------------
# 4. Public IP
# ------------------------------------------------------------

echo "[4/12] Checking public IP..."

PUBLIC_IP=$(curl -4 -s --max-time 8 https://api.ipify.org 2>/dev/null || true)

if [ -n "$PUBLIC_IP" ]; then
    echo "[OK] Public IP: $PUBLIC_IP"
else
    echo "[WARN] Could not determine public IP."
fi

echo

# ------------------------------------------------------------
# 5. UFW
# ------------------------------------------------------------

echo "[5/12] Checking UFW firewall..."

if command -v ufw >/dev/null 2>&1; then

    UFW_STATUS=$(sudo ufw status 2>/dev/null | head -1)

    echo "$UFW_STATUS"

    if echo "$UFW_STATUS" | grep -qi "inactive"; then
        echo "[OK] UFW is inactive."
    else
        echo "[INFO] UFW is active."
        sudo ufw status verbose
        echo
        echo "We will NOT disable UFW automatically."
    fi

else
    echo "[INFO] UFW is not installed."
fi

echo

# ------------------------------------------------------------
# 6. nftables
# ------------------------------------------------------------

echo "[6/12] Checking nftables firewall..."

if command -v nft >/dev/null 2>&1; then

    NFT_RULES=$(sudo nft list ruleset 2>/dev/null)

    if [ -z "$NFT_RULES" ]; then
        echo "[OK] No nftables rules detected."
    else
        echo "[INFO] nftables rules exist."
        echo
        echo "$NFT_RULES" | head -80
        echo
        echo "We will NOT flush nftables automatically."
    fi

else
    echo "[INFO] nft command not available."
fi

echo

# ------------------------------------------------------------
# 7. VPN
# ------------------------------------------------------------

echo "[7/12] Checking active network/VPN connections..."

if command -v nmcli >/dev/null 2>&1; then

    nmcli connection show --active

    echo

    if nmcli connection show --active | grep -qi "vpn"; then
        echo "[WARNING] VPN appears to be active."
    else
        echo "[OK] No obvious VPN connection detected."
    fi

else
    echo "[INFO] nmcli not available."
fi

echo

# ------------------------------------------------------------
# 8. Check SSH client
# ------------------------------------------------------------

echo "[8/12] Checking SSH client..."

if command -v ssh >/dev/null 2>&1; then
    echo "[OK] SSH client installed."
    ssh -V 2>&1
else
    echo "[FAIL] SSH client is not installed."

    echo
    read -r -p "Install OpenSSH client now? [y/N]: " INSTALL_SSH

    if [[ "$INSTALL_SSH" =~ ^[Yy]$ ]]; then
        sudo apt update
        sudo apt install -y openssh-client
    else
        echo "Cannot continue without SSH client."
        exit 1
    fi
fi

echo

# ------------------------------------------------------------
# 9. Check SSH configuration
# ------------------------------------------------------------

echo "[9/12] Checking SSH configuration..."

echo
echo "Relevant SSH configuration:"
echo

ssh -G "$VM_IP" 2>/dev/null | grep -Ei \
'^(hostname|user|port|proxycommand|proxyjump|identityfile) ' \
| head -40

echo

if ssh -G "$VM_IP" 2>/dev/null | grep -q '^proxycommand none'; then
    echo "[OK] No ProxyCommand is active."
else
    echo "[INFO] SSH proxy configuration may be present."
fi

echo

# ------------------------------------------------------------
# 10. TCP port 22 test
# ------------------------------------------------------------

echo "[10/12] Testing TCP port 22..."

if command -v nc >/dev/null 2>&1; then

    echo
    echo "Testing:"
    echo "nc -vz -w 5 $VM_IP 22"
    echo

    NC_OUTPUT=$(nc -vz -w 5 "$VM_IP" 22 2>&1)
    NC_RESULT=$?

    echo "$NC_OUTPUT"

    if [ "$NC_RESULT" -eq 0 ]; then
        echo
        echo "[OK] TCP port 22 is reachable."
        TCP_OK="yes"
    else
        echo
        echo "[FAIL] TCP port 22 is NOT reachable."
        TCP_OK="no"
    fi

else

    echo "[FAIL] netcat is not installed."

    read -r -p "Install netcat-openbsd now? [y/N]: " INSTALL_NC

    if [[ "$INSTALL_NC" =~ ^[Yy]$ ]]; then
        sudo apt update
        sudo apt install -y netcat-openbsd
    fi

    TCP_OK="no"
fi

echo

# ------------------------------------------------------------
# 11. Optional Wi-Fi refresh
# ------------------------------------------------------------

echo "[11/12] Network connection refresh"

echo
echo "If TCP port 22 failed, the Wi-Fi/router/ISP may be"
echo "blocking or interfering with outbound SSH traffic."
echo

read -r -p "Do you want to refresh the active Wi-Fi connection? [y/N]: " REFRESH_WIFI

if [[ "$REFRESH_WIFI" =~ ^[Yy]$ ]]; then

    if command -v nmcli >/dev/null 2>&1; then

        ACTIVE_WIFI=$(nmcli -t -f NAME,TYPE connection show --active \
            | awk -F: '$2=="wifi" {print $1; exit}')

        if [ -n "$ACTIVE_WIFI" ]; then

            echo
            echo "Refreshing Wi-Fi:"
            echo "$ACTIVE_WIFI"
            echo

            nmcli connection down "$ACTIVE_WIFI" || true
            sleep 2
            nmcli connection up "$ACTIVE_WIFI" || true

            sleep 5

            echo
            echo "[OK] Wi-Fi refresh attempted."

        else
            echo "[INFO] Active Wi-Fi connection not found."
        fi

    else
        echo "[INFO] NetworkManager is not available."
    fi

else
    echo "[INFO] Wi-Fi refresh skipped."
fi

echo

# ------------------------------------------------------------
# 12. Final SSH test
# ------------------------------------------------------------

echo "[12/12] Final SSH test"
echo

echo "Target:"
echo "ssh $SSH_USER@$VM_IP"
echo

echo "Trying SSH with 8-second timeout..."
echo

ssh \
    -o ConnectTimeout=8 \
    -o ConnectionAttempts=1 \
    "$SSH_USER@$VM_IP"

SSH_RESULT=$?

echo
echo "============================================================"
echo "                    FINAL RESULT"
echo "============================================================"

if [ "$SSH_RESULT" -eq 0 ]; then

    echo
    echo "[SUCCESS] SSH connection successful!"
    echo
    echo "VM: $VM_IP"
    echo "User: $SSH_USER"

elif [ "$SSH_RESULT" -eq 255 ]; then

    echo
    echo "[FAILED] SSH connection failed."
    echo
    echo "This usually means one of:"
    echo
    echo "1. TCP port 22 is unreachable"
    echo "2. Current Wi-Fi/network is blocking SSH"
    echo "3. Azure networking is blocking the connection"
    echo "4. SSH authentication/key problem"
    echo "5. SSH configuration problem"

else

    echo
    echo "[FAILED] SSH returned exit code: $SSH_RESULT"

fi

echo
echo "============================================================"
echo "                 DIAGNOSTIC SUMMARY"
echo "============================================================"
echo
echo "VM IP       : $VM_IP"
echo "SSH User    : $SSH_USER"
echo "Local IP    : ${LOCAL_IP:-Unknown}"
echo "Gateway     : ${GATEWAY:-Unknown}"
echo "Public IP   : ${PUBLIC_IP:-Unknown}"
echo "Interface   : ${DEFAULT_IFACE:-Unknown}"
echo "TCP 22      : ${TCP_OK:-Unknown}"
echo
echo "============================================================"
echo