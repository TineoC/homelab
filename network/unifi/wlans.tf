# Passwords come from secrets.sops.yaml (TF_VAR_wifi_*_passphrase) and are
# write-only: sent to the controller, never stored in state. Bump
# passphrase_wo_version after rotating one.
variable "wifi_office_passphrase" {
  type      = string
  sensitive = true
}

variable "wifi_tv_passphrase" {
  type      = string
  sensitive = true
}

variable "wifi_guest_passphrase" {
  type      = string
  sensitive = true
}

locals {
  wlans = {
    office = {
      ssid       = "Tineo-Office"
      passphrase = var.wifi_office_passphrase
      bands      = ["2g", "5g", "6g"]
      wpa3_only  = true
    }
    tv = {
      ssid       = "Tineo-TV"
      passphrase = var.wifi_tv_passphrase
      bands      = ["2g", "5g"] # TVs rarely do 6 GHz / WPA3
      wpa3_only  = false
    }
    guest = {
      ssid       = "Tineo-Guest"
      passphrase = var.wifi_guest_passphrase
      bands      = ["2g", "5g", "6g"]
      wpa3_only  = false
    }
  }
}

resource "unifi_wlan" "vlan" {
  for_each = local.wlans

  name                  = each.value.ssid
  security              = "wpapsk"
  passphrase_wo         = each.value.passphrase
  passphrase_wo_version = 1
  network_id            = unifi_network.vlan[each.key].id
  user_group_id         = unifi_wlan.main.user_group_id
  ap_group              = unifi_wlan.main.ap_group
  wlan_bands            = each.value.bands

  is_guest     = each.key == "guest"
  l2_isolation = each.key == "guest" # guests can't see each other

  wpa3 = {
    support    = true
    transition = !each.value.wpa3_only
  }
}
