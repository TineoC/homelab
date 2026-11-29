# Zone-based firewall. Built-in zones: Internal (Default LAN), External, Vpn,
# Hotspot (guest). Guest network must sit in Hotspot to keep purpose=guest.
data "unifi_firewall_zone" "internal" {
  name = "Internal"
}

resource "unifi_firewall_zone" "hotspot" {
  name        = "Hotspot"
  network_ids = [unifi_network.vlan["guest"].id]
}

resource "unifi_firewall_zone" "custom" {
  for_each = toset(["office", "tv", "homelab"])

  name        = local.vlans[each.key].name
  network_ids = [unifi_network.vlan[each.key].id]
}

locals {
  zone = {
    internal = data.unifi_firewall_zone.internal.id
    office   = unifi_firewall_zone.custom["office"].id
    tv       = unifi_firewall_zone.custom["tv"].id
    homelab  = unifi_firewall_zone.custom["homelab"].id
  }

  # Explicit so intent is readable here, regardless of UniFi zone defaults.
  policies = {
    block_office_to_internal  = { action = "BLOCK", from = "office", to = "internal" }
    block_internal_to_office  = { action = "BLOCK", from = "internal", to = "office" }
    block_office_to_tv        = { action = "BLOCK", from = "office", to = "tv" }
    block_office_to_homelab   = { action = "BLOCK", from = "office", to = "homelab" }
    block_tv_to_internal      = { action = "BLOCK", from = "tv", to = "internal" }
    block_tv_to_homelab       = { action = "BLOCK", from = "tv", to = "homelab" }
    block_homelab_to_internal = { action = "BLOCK", from = "homelab", to = "internal" }
    allow_internal_to_tv      = { action = "ALLOW", from = "internal", to = "tv" }
    allow_internal_to_homelab = { action = "ALLOW", from = "internal", to = "homelab" }
  }
}

resource "unifi_firewall_policy" "zone" {
  for_each = local.policies

  name                 = title(replace(each.key, "_", " "))
  action               = each.value.action
  protocol             = "all"
  create_allow_respond = each.value.action == "ALLOW"
  logging              = each.value.action == "BLOCK"

  source = {
    zone_id         = local.zone[each.value.from]
    matching_target = "ANY"
  }

  destination = {
    zone_id         = local.zone[each.value.to]
    matching_target = "ANY"
  }
}
