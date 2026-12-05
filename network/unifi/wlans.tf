# Guest password comes from secrets.sops.yaml (TF_VAR_wifi_guest_passphrase)
# and is write-only: sent to the controller, never stored in state. Bump
# passphrase_wo_version after rotating it.
variable "wifi_guest_passphrase" {
  type      = string
  sensitive = true
}

variable "wifi_iot_passphrase" {
  type      = string
  sensitive = true
}

# RADIUS user name => password, from secrets.sops.yaml (TF_VAR_radius_passwords).
# One user per device, so a lost device is revoked alone.
variable "radius_passwords" {
  type      = map(string)
  sensitive = true
}

data "unifi_ap_group" "all" {
  name = "All APs"
}

data "unifi_client_qos_rate" "default" {
  name = "Default"
}

# Gateway's built-in RADIUS server (use_usg_auth_server = true).
data "unifi_radius_profile" "default" {
  name = "Default"
}

resource "unifi_radius_user" "device" {
  for_each = nonsensitive(toset(keys(var.radius_passwords)))

  name       = each.key
  password   = var.radius_passwords[each.key]
  network_id = unifi_network.vlan["office"].id
}

# Trusted Wi-Fi for laptops and phones: WPA3-Enterprise, per-device RADIUS users.
resource "unifi_wlan" "office" {
  name          = "Tineo-Office"
  security      = "wpaeap"
  network_id    = unifi_network.vlan["office"].id
  user_group_id = data.unifi_client_qos_rate.default.id
  ap_group      = { ids = [data.unifi_ap_group.all.id], mode = "all" }
  wlan_bands    = ["2g", "5g", "6g"]
  pmf_mode      = "required"

  radius = {
    profile_id = data.unifi_radius_profile.default.id
  }

  wpa3 = {
    support    = true
    transition = false
  }
}

# Guests: internet only, can't see each other, rate limited.
resource "unifi_client_qos_rate" "guest" {
  name = "Guest"
  qos_rate = {
    max_down = 50000 # kbps
    max_up   = 20000
  }
}

resource "unifi_wlan" "guest" {
  name                  = "Tineo-Guest"
  security              = "wpapsk"
  passphrase_wo         = var.wifi_guest_passphrase
  passphrase_wo_version = 1
  network_id            = unifi_network.vlan["guest"].id
  user_group_id         = unifi_client_qos_rate.guest.id
  ap_group              = { ids = [data.unifi_ap_group.all.id], mode = "all" }
  wlan_bands            = ["2g", "5g", "6g"]
  is_guest              = true
  l2_isolation          = true

  wpa3 = {
    support    = true
    transition = true
  }
}

# IoT (Roborock and friends): 2.4 GHz only, WPA2-PSK, PMF optional. Most
# smart-home radios have no 5 GHz and no WPA3, and fail to join mixed SSIDs.
resource "unifi_wlan" "iot" {
  name                  = "Tineo-IoT"
  security              = "wpapsk"
  passphrase_wo         = var.wifi_iot_passphrase
  passphrase_wo_version = 1
  network_id            = unifi_network.vlan["iot"].id
  user_group_id         = data.unifi_client_qos_rate.default.id
  ap_group              = { ids = [data.unifi_ap_group.all.id], mode = "all" }
  wlan_bands            = ["2g"]
  pmf_mode              = "optional"
  l2_isolation          = true # devices only talk to the cloud, not each other
}

moved {
  from = unifi_wlan.vlan["office"]
  to   = unifi_wlan.office
}

moved {
  from = unifi_wlan.vlan["guest"]
  to   = unifi_wlan.guest
}

# Tineo-TV SSID dropped (unifi_wlan.vlan["tv"] is destroyed): the TV is wired.
# VLAN 20 stays for a managed switch port.
