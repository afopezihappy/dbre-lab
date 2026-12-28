output "servers" {
  value = { for n, s in aws_instance.this : n => { id = s.id, ip = s.private_ip, kind = local.servers[n].kind } }
}
output "disks" {
  value = { for k, v in aws_ebs_volume.this : k => v.id }
}
output "load_balancer" {
  value = var.load_balancer_enabled ? aws_lb.db[0].dns_name : null
}
output "rds" {
  value = var.rds_enabled ? {
    host   = aws_db_instance.app[0].address
    secret = aws_db_instance.app[0].master_user_secret[0].secret_arn
    proxy  = var.proxy_enabled ? aws_db_proxy.app[0].endpoint : ""
  } : null
}
