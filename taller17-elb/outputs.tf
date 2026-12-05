# Lo que se muestra al terminar terraform apply

output "ids_instancias" {
  description = "IDs de las instancias"
  value       = aws_instance.instancias_elb[*].id
}

output "ip_publica_instancias" {
  description = "IP pública de cada instancia"
  value       = aws_instance.instancias_elb[*].public_ip
}

output "zonas_instancias" {
  description = "Zona de disponibilidad de cada instancia"
  value       = aws_instance.instancias_elb[*].availability_zone
}

output "id_sg_elb" {
  description = "Security group del balanceador"
  value       = aws_security_group.mi-sg-elb.id
}

output "dns_alb" {
  description = "URL del balanceador"
  value       = "http://${aws_lb.mi-alb.dns_name}"
}
