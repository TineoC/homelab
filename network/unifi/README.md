# UniFi gateway (OpenTofu)

Declarative config for the UniFi OS gateway at `192.168.1.1`, using the
[`ubiquiti-community/unifi`](https://search.opentofu.org/provider/ubiquiti-community/unifi) provider.

## Network layout

| VLAN | Network | Subnet | WiFi | Zone | Access |
|---|---|---|---|---|---|
| 1 | Default | 192.168.1.0/24 | Internet Tineo | Internal | Trusted devices. Managed in the UI. |
| 10 | Office | 10.0.10.0/24 | Tineo-Office (WPA3) | Office | Internet only. No access to/from Internal, TV, Homelab. |
| 20 | TV | 10.0.20.0/24 | Tineo-TV (2.4/5 GHz) | TV | Internet. Internal can reach it (casting, mDNS on); it can't reach Internal or Homelab. |
| 30 | Guest | 10.0.30.0/24 | Tineo-Guest | Hotspot | Internet only, client isolation. |
| 40 | Homelab | 10.0.40.0/24 | none | Homelab | Internal can manage it; it can't reach Internal. K8s nodes still on Default. |
| VPN | One-Click VPN | 192.168.10.0/24 | WireGuard :51820 | Vpn | Remote access. Clients added in the UI. |

The living room TV is wired via an unmanaged switch on router port 1, so it stays
on Default: retagging port 1 would cut off the switch. Use Tineo-TV, or a managed
switch port on VLAN 20, to isolate it.

Files: `networks.tf` (VLANs), `wlans.tf` (SSIDs), `firewall.tf` (zones and
policies), `vpn.tf` (adopted WireGuard server), `existing.tf` (adopted main WLAN).

WiFi passwords: `secrets.sops.yaml` is the source of truth; copies for sharing
are in Bitwarden as `WiFi <SSID>`. To rotate one, `sops set` the new value and
bump `passphrase_wo_version` in `wlans.tf`.

### VPN clients

Add a device in the UI (Settings > VPN > VPN Server > One-Click VPN > Add
Client), then scan the QR code with the WireGuard app. The server key is
UniFi-generated and pinned with `ignore_changes`, so `tofu apply` never
rotates it.

## Secrets

`secrets.sops.yaml` is encrypted with [SOPS](https://getsops.io) + [age](https://age-encryption.org)
and holds:

- `UNIFI_API_KEY`: Network app > Settings > Control Plane > Integrations.
- `TF_VAR_state_passphrase`: encrypts `terraform.tfstate`, which is committed.

The age private key is stored in Bitwarden as the secure note `homelab-age-key`.

### New device

```sh
bw login
mkdir -p ~/.config/sops/age
bw get notes homelab-age-key > ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt
```

### Rotate the API key

```sh
xclip -o -selection clipboard | tr -d '[:space:]' | jq -Rc . | sops set --value-stdin secrets.sops.yaml '["UNIFI_API_KEY"]'
```

## Usage

```sh
cd network/unifi
sops exec-env secrets.sops.yaml 'tofu init'
sops exec-env secrets.sops.yaml 'tofu plan'
sops exec-env secrets.sops.yaml 'tofu apply'
git add terraform.tfstate && git commit
```
