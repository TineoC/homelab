# VLAN plan. Default LAN (192.168.1.0/24, untagged) is managed in the UniFi UI:
# the provider cannot round-trip its DHCP settings.
locals {
  domain = "home.tineochristopher.com"

  vlans = {
    office  = { name = "Office", vlan = 10, subnet = "10.0.10.1/24" }
    tv      = { name = "TV", vlan = 20, subnet = "10.0.20.1/24" }
    guest   = { name = "Guest", vlan = 30, subnet = "10.0.30.1/24" }
    homelab = { name = "Homelab", vlan = 40, subnet = "10.0.40.1/24" }
    iot     = { name = "IoT", vlan = 50, subnet = "10.0.50.1/24" }
  }
}

resource "unifi_network" "vlan" {
  for_each = local.vlans

  name   = each.value.name
  vlan   = each.value.vlan
  subnet = each.value.subnet
  # purpose left unset: guest is made a guest network by joining the Hotspot
  # zone (firewall.tf); setting it here fails on zone-based-firewall consoles.

  # DHCP hands out the domain; the gateway registers <hostname>.<domain>.
  domain_name = contains(["guest", "iot"], each.key) ? null : local.domain # guests and IoT don't need device names

  # mDNS so Office phones can discover the TV for casting.
  multicast_dns = contains(["office", "tv"], each.key)

  # IPv6: a /64 from the WAN's delegated prefix, addresses via SLAAC. The
  # gateway numbers the /64s itself (it ignored VLAN-based prefix IDs).
  ipv6 = {
    interface_type            = "pd"
    client_address_assignment = "slaac"
    pd = {
      interface             = "wan" # interface name, not the WAN network id
      auto_prefixid_enabled = true
      start                 = "::2"
      stop                  = "::7d1"
    }
    ra = {
      enabled = true
    }
  }

  dhcp_server = {
    enabled = true
    start   = cidrhost(each.value.subnet, 6)
    stop    = cidrhost(each.value.subnet, 254)
  }
}
