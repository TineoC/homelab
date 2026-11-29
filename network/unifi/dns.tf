# Local DNS on the gateway for home.tineochristopher.com. Client hostnames are
# registered automatically from DHCP (domain_name in networks.tf); these are
# the static names. Anything not listed is forwarded upstream as usual.
resource "unifi_dns_record" "unifi" {
  name        = "unifi.${local.domain}"
  record_type = "A"
  value       = "192.168.1.1"
}

# The gateway's Let's Encrypt cert is issued and renewed by UniFi OS itself
# (Control Plane > Console > Certificates, Cloudflare DNS-01; the provider has
# no resource for it). This only warns on plan if it is missing, untrusted or
# close to expiry.
check "gateway_tls" {
  data "tls_certificate" "gateway" {
    url          = "https://unifi.${local.domain}"
    verify_chain = true
  }

  assert {
    condition     = timecmp(data.tls_certificate.gateway.certificates[0].not_after, timeadd(plantimestamp(), "336h")) > 0
    error_message = "Gateway TLS cert expires within 14 days. Check the Let's Encrypt renewal under Control Plane > Console > Certificates."
  }
}
