# Lo que imprimimos en la consola, que es lo que se va a mostrar al usuario al final de la ejecución del plan de terraform.
# Se imprime lo que no tenemos, por ejemplo la intance id

output "id_efs" {
  description = "ID del sistema de archivos EFS (fs-...)"
  value       = aws_efs_file_system.efs.id
}

output "ip_publica_instancias" {
  description = "IP pública de cada instancia: abrir http://<IP>/efs/ para comprobar"
  value       = aws_instance.instancias_efs[*].public_ip
}

output "zonas_instancias" {
  description = "Zona de disponibilidad de cada instancia"
  value       = aws_instance.instancias_efs[*].availability_zone
}
