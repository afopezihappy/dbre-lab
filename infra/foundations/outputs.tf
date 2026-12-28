output "vpc_id" { value = aws_vpc.this.id }
output "private_subnet_ids" { value = { for k, s in aws_subnet.private : k => s.id } }
output "hosts_security_group_id" { value = aws_security_group.hosts.id }
