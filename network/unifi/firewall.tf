# Zone-based firewall. Built-in zones: Internal (Default LAN), External, Vpn,
# Hotspot (guest). Guest network must sit in Hotspot to keep purpose=guest.
data "unifi_firewall_zone" "internal" {
  name = "Internal"
}

data "unifi_firewall_zone" "gateway" {
  name = "Gateway"
}

resource "unifi_firewall_zone" "hotspot" {
  name        = "Hotspot"
  network_ids = [unifi_network.vlan["guest"].id]
}

resource "unifi_firewall_zone" "custom" {
  for_each = toset(["office", "tv", "homelab", "iot"])

  name        = local.vlans[each.key].name
  network_ids = [unifi_network.vlan[each.key].id]
}

locals {
  zone = {
    internal = data.unifi_firewall_zone.internal.id
    office   = unifi_firewall_zone.custom["office"].id
    tv       = unifi_firewall_zone.custom["tv"].id
    homelab  = unifi_firewall_zone.custom["homelab"].id
    iot      = unifi_firewall_zone.custom["iot"].id
  }

  # Explicit so intent is readable here, regardless of UniFi zone defaults.
  policies = {
    # Office is the trusted Wi-Fi (RADIUS-authenticated devices): it reaches
    # everything, nothing reaches it.
    allow_office_to_internal  = { action = "ALLOW", from = "office", to = "internal" }
    allow_office_to_tv        = { action = "ALLOW", from = "office", to = "tv" }
    allow_office_to_homelab   = { action = "ALLOW", from = "office", to = "homelab" }
    block_internal_to_office  = { action = "BLOCK", from = "internal", to = "office" }
    block_tv_to_office        = { action = "BLOCK", from = "tv", to = "office" }
    block_homelab_to_office   = { action = "BLOCK", from = "homelab", to = "office" }
    block_tv_to_internal      = { action = "BLOCK", from = "tv", to = "internal" }
    block_tv_to_homelab       = { action = "BLOCK", from = "tv", to = "homelab" }
    block_homelab_to_internal = { action = "BLOCK", from = "homelab", to = "internal" }
    allow_internal_to_tv      = { action = "ALLOW", from = "internal", to = "tv" }
    allow_internal_to_homelab = { action = "ALLOW", from = "internal", to = "homelab" }
    # IoT (vacuum etc.): cloud-controlled, internet only. Office may reach it
    # for local control; it reaches nothing internal.
    allow_office_to_iot   = { action = "ALLOW", from = "office", to = "iot" }
    block_iot_to_internal = { action = "BLOCK", from = "iot", to = "internal" }
    block_iot_to_office   = { action = "BLOCK", from = "iot", to = "office" }
    block_iot_to_tv       = { action = "BLOCK", from = "iot", to = "tv" }
    block_iot_to_homelab  = { action = "BLOCK", from = "iot", to = "homelab" }
  }
}

resource "unifi_firewall_policy" "zone" {
  for_each = local.policies

  name                 = title(replace(each.key, "_", " "))
  action               = each.value.action
  protocol             = "all"
  ip_version           = "BOTH" # IPv4-only blocks would leak over IPv6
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

# Gateway UI/API/SSH only from Office and Default (Internal). TV and Homelab get
# DNS, DHCP and NTP from the gateway and nothing else. Hotspot is locked down by
# UniFi already.
resource "unifi_firewall_policy" "gateway_allow" {
  for_each = toset(["tv", "homelab", "iot"])

  name                 = "Allow ${title(each.key)} to gateway services"
  action               = "ALLOW"
  protocol             = "tcp_udp"
  ip_version           = "BOTH"
  create_allow_respond = false # gateway zone rejects auto respond rules

  source = {
    zone_id         = local.zone[each.key]
    matching_target = "ANY"
  }

  destination = {
    zone_id            = data.unifi_firewall_zone.gateway.id
    matching_target    = "ANY"
    port_matching_type = "SPECIFIC"
    port               = "53,67,123,547" # DNS, DHCP, NTP, DHCPv6
  }
}

# ICMPv6 to the gateway: router/neighbor discovery. Without it SLAAC breaks.
resource "unifi_firewall_policy" "gateway_icmpv6" {
  for_each = toset(["tv", "homelab", "iot"])

  name                 = "Allow ${title(each.key)} ICMPv6 to gateway"
  action               = "ALLOW"
  protocol             = "icmpv6"
  ip_version           = "IPV6"
  create_allow_respond = false

  source = {
    zone_id         = local.zone[each.key]
    matching_target = "ANY"
  }

  destination = {
    zone_id         = data.unifi_firewall_zone.gateway.id
    matching_target = "ANY"
  }
}

# Created after the allows so the controller indexes them first.
resource "unifi_firewall_policy" "gateway_block" {
  for_each   = toset(["tv", "homelab", "iot"])
  depends_on = [unifi_firewall_policy.gateway_allow, unifi_firewall_policy.gateway_icmpv6]

  name       = "Block ${title(each.key)} to gateway"
  action     = "BLOCK"
  protocol   = "all"
  ip_version = "BOTH"
  logging    = true

  source = {
    zone_id         = local.zone[each.key]
    matching_target = "ANY"
  }

  destination = {
    zone_id         = data.unifi_firewall_zone.gateway.id
    matching_target = "ANY"
  }
}

# UDR7 LAN ports 2 and 3 are unused. The gateway ignores forward = "disabled"
# (rewrites it to "all"), so they land on Guest with no tagged VLANs instead:
# anything plugged in gets isolated internet only, never Default.
# Port 1 is the unmanaged switch, 4 is WAN, SFP+ (5) is WAN2.
resource "unifi_device_port" "unused" {
  for_each = toset(["2", "3"])

  device_mac            = "90:41:b2:8a:c0:7b"
  index                 = tonumber(each.key)
  native_networkconf_id = unifi_network.vlan["guest"].id
  tagged_vlan_mgmt      = "block_all"
}
