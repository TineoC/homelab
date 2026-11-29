# Default LAN (192.168.1.0/24) is managed in the UniFi UI: the provider cannot
# round-trip its DHCP settings. Main WLAN below is adopted read-mostly.

# __generated__ by OpenTofu
# Please review these resources and move them into your main configuration files.

# __generated__ by OpenTofu from "name=Default"

# __generated__ by OpenTofu from "Internet Tineo"
resource "unifi_wlan" "main" {
  ap_group = {
    ids  = ["99c9db07-1efd-49cb-88e6-4e10f5ef56d3"]
    mode = "all"
  }
  bss_transition       = true
  dtim_6e              = 3
  dtim_mode            = "default"
  dtim_na              = 3
  dtim_ng              = 1
  enabled              = true
  enhanced_iot         = false
  fast_roaming_enabled = false
  group_rekey          = 0
  hide_ssid            = false
  hotspot2conf_enabled = false
  iapp_enabled         = true
  is_guest             = false
  l2_isolation         = false
  mac_filter = {
    enabled = false
    policy  = "allow"
  }
  minimum_data_rate_2g_kbps      = 1000
  minimum_data_rate_5g_kbps      = 6000
  minrate_setting_preference     = "auto"
  mlo_enabled                    = false
  multicast_enhance              = false
  name                           = "Internet Tineo"
  nas_identifier_type            = "bssid"
  network_id                     = "43d5f366-4216-4215-a11a-2c536c03f3d5"
  no2ghz_oui                     = true
  pmf_mode                       = "optional"
  private_preshared_keys_enabled = false
  proxy_arp                      = false
  radius = {
    mac_auth_enabled = false
  }
  roaming_assistant_6e = {
    enabled = true
    rssi    = -88
  }
  roaming_assistant_na = {
    enabled = false
    rssi    = -75
  }
  security      = "wpapsk"
  site          = "default"
  uapsd         = false
  user_group_id = "c5aa2e77-7ee6-4be6-8246-d3b6016d3715"
  vlan_enabled  = false
  wlan_band     = "both"
  wlan_bands    = ["2g", "5g", "6g"]
  wpa = {
    enc  = "ccmp"
    mode = "wpa2"
  }
  wpa3 = {
    enhanced_192 = false
    fast_roaming = false
    support      = true
    transition   = true
  }

  # Password was set in the UI and is not read back; never overwrite it.
  lifecycle {
    ignore_changes = [passphrase, passphrase_wo]
  }
}
