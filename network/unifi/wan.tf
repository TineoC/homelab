# Primary WAN (Verizon Fios, DHCP). Adopted to turn on IPv6: DHCPv6 with
# prefix delegation, so each VLAN gets its own /64 out of the delegated
# prefix. Everything not set here keeps the controller's value.
import {
  to = unifi_wan.internet
  id = "Internet 1"
}

resource "unifi_wan" "internet" {
  name         = "Internet 1"
  networkgroup = "WAN"
  type         = "dhcp"
  type_v6      = "dhcpv6"

  dhcpv6 = {
    wan_delegation_type = "pd"
    pd = {
      size_auto = true # take whatever prefix size the ISP hands out (/56 on Fios)
    }
  }
}
