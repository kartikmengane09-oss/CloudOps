# ==============================================================================
# Optional Route 53 DNS Record
#
# Disabled by default (create_dns_record = false) so hobby deployments work
# without owning a custom domain. Use outputs.sslip_domain (free DNS pointing
# straight to your Elastic IP) or DuckDNS to still test Let's Encrypt HTTPS.
# ==============================================================================

resource "aws_route53_record" "app" {
  count = var.create_dns_record && var.domain_name != "" ? 1 : 0

  zone_id = var.route53_zone_id
  name    = var.domain_name
  type    = "A"
  ttl     = 300
  records = [aws_eip.nginx.public_ip]
}
