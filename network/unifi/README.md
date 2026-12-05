# UniFi gateway (OpenTofu)

Declarative config for the UniFi OS gateway at `192.168.1.1`, using the
[`ubiquiti-community/unifi`](https://search.opentofu.org/provider/ubiquiti-community/unifi) provider.

## Network layout

IPv6: the WAN (`wan.tf`) gets a prefix from Verizon Fios through DHCPv6 prefix
delegation (currently `2600:4041:44c0:cf00::/56`). Each VLAN gets its own
/64 by SLAAC: Office `cf00`, TV `cf01`, Guest `cf02`, Homelab `cf03`, IoT next free. The
gateway picks the numbers. Default stays IPv4-only. Every firewall policy
matches IPv4 and IPv6 (`ip_version = "BOTH"`). TV, Homelab and IoT may also send
ICMPv6 to the gateway, which router discovery needs.

| VLAN | Network | Subnet | WiFi | Zone | Access |
|---|---|---|---|---|---|
| 1 | Default | 192.168.1.0/24 | none | Internal | Infrastructure (gateway, wired switch, K8s nodes). Managed in the UI. |
| 10 | Office | 10.0.10.0/24 | Tineo-Office (WPA3-Enterprise) | Office | Trusted Wi-Fi for laptops and phones. Reaches Internal, TV, Homelab and the gateway; nothing reaches it. |
| 20 | TV | 10.0.20.0/24 | none | TV | Internet. Internal and Office can reach it (mDNS on); it can't reach Internal, Office, Homelab or the gateway (DNS/DHCP/NTP only). |
| 30 | Guest | 10.0.30.0/24 | Tineo-Guest | Hotspot | Internet only, client isolation, 50/20 Mbps. UDR7 ports 2-3 too. |
| 40 | Homelab | 10.0.40.0/24 | none | Homelab | Internal and Office can manage it; it can't reach Internal, Office or the gateway (DNS/DHCP/NTP only). K8s nodes still on Default. |
| 50 | IoT | 10.0.50.0/24 | Tineo-IoT (WPA2, 2.4 GHz only) | IoT | Internet only, client isolation. Office can reach it; it can't reach Internal, Office, TV, Homelab or the gateway (DNS/DHCP/NTP only). Roborock vacuum. |
| VPN | One-Click VPN | 192.168.10.0/24 | WireGuard :51820 | Vpn | Remote access. Clients added in the UI. |

The living room TV is wired via an unmanaged switch on router port 1, so it stays
on Default: retagging port 1 would cut off the switch. Use Tineo-TV, or a managed
switch port on VLAN 20, to isolate it.

UDR7 ports 2 and 3 are unused and pinned to Guest: the gateway ignores
`forward = "disabled"`, so they cannot be switched off.

Files: `networks.tf` (VLANs), `wlans.tf` (SSIDs), `firewall.tf` (zones and
policies), `vpn.tf` (adopted WireGuard server), `wan.tf` (adopted primary WAN, IPv6), `dns.tf` (local DNS records).

WiFi passwords: `secrets.sops.yaml` is the source of truth; copies for sharing
are in Bitwarden as `WiFi <SSID>`. To rotate one, `sops set` the new value and
bump `passphrase_wo_version` in `wlans.tf`.

### Tineo-Office (RADIUS)

Tineo-Office is WPA3-Enterprise against the gateway's built-in RADIUS server.
Each device has its own user in `TF_VAR_radius_passwords` (a JSON map of
name to password). Connect with EAP method PEAP, phase 2 MSCHAPv2, the device's
user name and password, and CA certificate "Do not validate" (the gateway uses
a self-signed cert).

- Add a device: `./radius-user.sh add <name>` (generates a password, applies, prints the login).
- Revoke a device: `./radius-user.sh rm <name>`.

```sh
sops -d --extract '["TF_VAR_radius_passwords"]' secrets.sops.yaml | jq .  # read
sops edit secrets.sops.yaml                                               # add/remove
```

Linux laptop with Surfshark: "Allow LAN" only exempts the subnet the laptop is
on. From Office, the gateway (`192.168.1.1`) and other VLANs would go into the VPN
tunnel. Surfshark also captures all IPv6 in a dummy interface (leak protection),
so native IPv6 to home subnets and to R2 fails. These rules keep that traffic
outside the tunnel. `fe80::9041:b2ff:fe8a:c07c` is the gateway's link-local
address on Office:

```sh
nmcli con modify Tineo-Office \
  ipv4.routing-rules "priority 100 to 192.168.1.0/24 table 254, priority 101 to 10.0.0.0/16 table 254" \
  ipv6.routes "::/0 fe80::9041:b2ff:fe8a:c07c table=100" \
  ipv6.routing-rules "priority 100 to 2600:4041:44c0:cf00::/56 table 100, priority 101 to 2606:4700:2ff9::/48 table 100, priority 102 to 2606:4700:113::/48 table 100"
```

The `/56` is Verizon's delegated prefix, and the two `2606:4700` ranges are the
R2 endpoint's addresses. If either changes, update the rule.

The RADIUS server itself was enabled once through the API
(`set/setting/radius`, `enabled: true`, secret of the `Default` RADIUS profile):
the provider has no `enabled` field for it.

### VPN clients

Add a device in the UI (Settings > VPN > VPN Server > One-Click VPN > Add
Client), then scan the QR code with the WireGuard app. The server key is
UniFi-generated and pinned with `ignore_changes`, so `tofu apply` never
rotates it.

## Internal domain and TLS

Office, TV and Homelab get `home.tineochristopher.com` through DHCP, and the
gateway registers each client as `<hostname>.home.tineochristopher.com`. Guest
gets no domain. Static names live in `dns.tf`, e.g. `unifi.home.tineochristopher.com`.

The gateway's Let's Encrypt certificate is issued by UniFi OS itself, through
Cloudflare DNS-01 (Control Plane > Console > Certificates). It uses the
Cloudflare token `unifi-letsencrypt`: Zone Read and DNS Edit on
tineochristopher.com only, stored in `secrets.sops.yaml` as
`CLOUDFLARE_DNS_API_TOKEN`. The provider cannot configure this setting, so it
is set in the UI. The `gateway_tls` check in `dns.tf` warns on every plan if
`unifi.home.tineochristopher.com` serves an untrusted certificate or one that
expires within 14 days.

Linux laptop with Surfshark: Surfshark strips DNS from the Wi-Fi link, so send
the home domain to the gateway with a global systemd-resolved routing domain:

```sh
sudo mkdir -p /etc/systemd/resolved.conf.d
printf '[Resolve]\nDNS=10.0.10.1\nDomains=~home.tineochristopher.com\n' | sudo tee /etc/systemd/resolved.conf.d/home.conf
sudo systemctl restart systemd-resolved
```

## Secrets

`secrets.sops.yaml` is encrypted with [SOPS](https://getsops.io) + [age](https://age-encryption.org)
and holds:

- `UNIFI_API_KEY`: Network app > Settings > Control Plane > Integrations.
- `TF_VAR_state_passphrase`: encrypts the state client-side (AES-GCM).
- `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`: R2 S3 credentials. The
  Cloudflare API token "homelab-tfstate (OpenTofu state, bucket-scoped)" can only
  read and write objects in the `homelab-tfstate` bucket. The secret key is the
  SHA-256 of the token value.

## State

State is stored at `network/unifi/terraform.tfstate` in the private Cloudflare R2
bucket `homelab-tfstate`, with `use_lockfile` locking. It is encrypted before
upload, so R2 only holds ciphertext. The r2.dev public URL is off.

Cost: the bucket uses the Standard storage class, so it stays inside the R2 free
tier (10 GB-month storage, 1M Class A and 10M Class B operations a month). State
is about 60 KB and each plan/apply makes a handful of requests. Keep it on
Standard: Infrequent Access has no free tier and charges for retrieval.

Surfshark: see "Linux laptop with Surfshark" above. Without the IPv6 rules, the
R2 endpoint fails with `tls: handshake failure`.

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
```
