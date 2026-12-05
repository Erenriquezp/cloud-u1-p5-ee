# Taller 15 completo: 2 instancias EC2 + Amazon EFS montado en ambas con user data.
# Comprobar al final: abrir http://<IP pública>/efs/ en cada instancia; las dos
# muestran los archivos instancia-1.txt e instancia-2.txt (EFS compartido).

# Configuracion del proveedor de AWS
provider "aws" {
  region = var.region
}

# Datos (data): leer algo que ya existe en la cuenta, sin crearlo.
# Subredes de la VPC por defecto, solo en las zonas elegidas (una por AZ).
data "aws_subnets" "subredes" {
  filter {
    name   = "vpc-id"
    values = [var.vpc_id]
  }
  filter {
    name   = "availability-zone"
    values = var.zonas
  }
}

# ---------------- Security groups (vacios: las reglas van aparte) ----------------

# SG de las instancias
resource "aws_security_group" "mi-sg-efs-instancias-14" {
  name        = "mi-security-group-terraform-efs-instancias" # Nombre
  description = "Security Group para mi instancia Terraform"
  vpc_id      = var.vpc_id
}

# SG del EFS
resource "aws_security_group" "mi-sg-efs-14" {
  name        = "mi-security-group-terraform-efs" # Nombre
  description = "Security Group para el EFS"
  vpc_id      = var.vpc_id
}

# ---------------- Reglas SG Instancias ----------------
# Entrada: SSH
resource "aws_vpc_security_group_ingress_rule" "entrada_ssh_intancias" {
  security_group_id = aws_security_group.mi-sg-efs-instancias-14.id
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = "0.0.0.0/0"
}

# Entrada: HTTP (pagina de comprobacion)
resource "aws_vpc_security_group_ingress_rule" "entrada_http_instancias" {
  security_group_id = aws_security_group.mi-sg-efs-instancias-14.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# Salida: EFS 2049 hacia el SG del EFS (redundante con All traffic, pero queda si se quita)
resource "aws_vpc_security_group_egress_rule" "salida-efs" {
  security_group_id            = aws_security_group.mi-sg-efs-instancias-14.id
  ip_protocol                  = "tcp"
  from_port                    = 2049
  to_port                      = 2049
  referenced_security_group_id = aws_security_group.mi-sg-efs-14.id
}

# Salida: Internet (dnf install necesita descargar paquetes)
resource "aws_vpc_security_group_egress_rule" "salida-internet" {
  security_group_id = aws_security_group.mi-sg-efs-instancias-14.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------------- Reglas SG EFS ----------------
# Entrada: 2049 solo desde el SG de las instancias
resource "aws_vpc_security_group_ingress_rule" "entrada-efs" {
  security_group_id            = aws_security_group.mi-sg-efs-14.id
  ip_protocol                  = "tcp"
  from_port                    = 2049
  to_port                      = 2049
  referenced_security_group_id = aws_security_group.mi-sg-efs-instancias-14.id
}
# Salida: no se requiere (stateful)

# ---------------- Amazon EFS ----------------
resource "aws_efs_file_system" "efs" {
  creation_token = "mi-efs-terraform"
  encrypted      = true

  tags = {
    Name = "mi-efs-terraform"
  }
}

# Destino de montaje: uno por subred (AZ), con el SG del EFS
resource "aws_efs_mount_target" "destinos" {
  count           = length(data.aws_subnets.subredes.ids)
  file_system_id  = aws_efs_file_system.efs.id
  subnet_id       = data.aws_subnets.subredes.ids[count.index]
  security_groups = [aws_security_group.mi-sg-efs-14.id]
}

# ---------------- Instancias ----------------
resource "aws_instance" "instancias_efs" {
  count                  = var.cantidad_instancias
  ami                    = var.ami_id
  instance_type          = var.tipo_instancia
  key_name               = var.nombre_llave
  subnet_id              = element(data.aws_subnets.subredes.ids, count.index) # una AZ distinta por instancia
  vpc_security_group_ids = [aws_security_group.mi-sg-efs-instancias-14.id]

  # Esperar a que los destinos de montaje existan antes de arrancar (si no, el mount falla)
  depends_on = [aws_efs_mount_target.destinos]

  # Si se cambia el script, recrear la instancia (el user data corre solo en el primer arranque)
  user_data_replace_on_change = true

  user_data = <<-EOT
    #!/bin/bash
    # 1. Apache y cliente de EFS
    dnf install -y httpd amazon-efs-utils
    systemctl enable --now httpd

    # 2. Montar el EFS (reintenta: su DNS puede tardar un poco en responder)
    mkdir -p /mnt/efs
    for i in $(seq 1 20); do
      mount -t efs -o tls ${aws_efs_file_system.efs.id}:/ /mnt/efs && break
      sleep 15
    done
    # Montaje permanente (sobrevive a reinicios)
    echo "${aws_efs_file_system.efs.id}:/ /mnt/efs efs _netdev,tls 0 0" >> /etc/fstab

    # 3. Comprobacion: cada instancia deja un archivo en el EFS
    echo "Escrito por la instancia ${count.index + 1} ($(hostname)) el $(date)" > /mnt/efs/instancia-${count.index + 1}.txt

    # 4. Pagina web: datos de la instancia + enlace a la carpeta compartida
    ln -s /mnt/efs /var/www/html/efs
    cat > /var/www/html/index.html <<EOF
    <h1>Instancia ${count.index + 1}</h1>
    <p>IP privada: $(hostname -I)</p>
    <p>Hostname: $(hostname)</p>
    <p><a href="/efs/">Archivos en el EFS compartido</a></p>
    EOF
  EOT

  tags = {
    Name = "MiInstanciaTerraform-${count.index + 1}"
  }
}
