resource "aws_route53_zone" "primary" {
  name = "immich-dev.xyz"
}

resource "aws_route53_record" "immich_vm" {
  zone_id = aws_route53_zone.primary.zone_id
  name    = aws_route53_zone.primary.name
  type    = "A"
  ttl     = 300
  records = [aws_eip.immich_vm.public_ip]
}