# Tarea 7: ELB con Terraform (security groups, 3 instancias y Application Load Balancer)

provider "aws" {
  region = var.region
}

# Subredes de la VPC por defecto en las zonas elegidas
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

// Crear el security group EC2

resource "aws_security_group" "mi-sg-ec2" {
  name        = "mi-security-group-terraform-elb-instancias" # Nombre
  description = "Security Group para mi instancia Terraform"
  vpc_id      = var.vpc_id
}

// Crear el security group ELB

resource "aws_security_group" "mi-sg-elb" {
  name        = "mi-security-group-terraform-elb" # Nombre
  description = "Security Group para mi elb Terraform"
  vpc_id      = var.vpc_id
}

# ---------------- Reglas SG ELB ----------------
# Entrada: HTTP desde internet
resource "aws_vpc_security_group_ingress_rule" "entrada-http-elb" {
  security_group_id = aws_security_group.mi-sg-elb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# Salida: HTTP hacia el SG de las instancias
resource "aws_vpc_security_group_egress_rule" "salida-http-elb" {
  security_group_id            = aws_security_group.mi-sg-elb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.mi-sg-ec2.id
}

# ---------------- Reglas SG EC2 ----------------
# Entrada: HTTP solo desde el SG del ELB
resource "aws_vpc_security_group_ingress_rule" "entrada-http-ec2" {
  security_group_id            = aws_security_group.mi-sg-ec2.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.mi-sg-elb.id
}

# Entrada: SSH
resource "aws_vpc_security_group_ingress_rule" "entrada-ssh-ec2" {
  security_group_id = aws_security_group.mi-sg-ec2.id
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = "0.0.0.0/0"
}

# Salida: Internet
resource "aws_vpc_security_group_egress_rule" "salida-internet-ec2" {
  security_group_id = aws_security_group.mi-sg-ec2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------------- Instancias ----------------
resource "aws_instance" "instancias_elb" {
  count                  = var.cantidad_instancias
  ami                    = var.ami_id
  instance_type          = var.tipo_instancia
  key_name               = var.nombre_llave
  subnet_id              = element(data.aws_subnets.subredes.ids, count.index)
  vpc_security_group_ids = [aws_security_group.mi-sg-ec2.id]

  # Pagina web con los datos de cada instancia
  user_data = <<-EOT
    #!/bin/bash
    dnf update -y
    dnf install -y httpd
    systemctl enable --now httpd

    # Declarar las variables
    IP=$(hostname -I)        # IP privada
    USUARIO=$(whoami)        # root
    HOSTNAME=$(hostname)     # ip-172-31-...ec2.internal
    FECHA=$(date)            # en UTC

    cat > /var/www/html/index.html <<EOF
    <!DOCTYPE html>
    <html lang="es">
    <head>
        <meta charset="UTF-8">
        <title>Instancia ${count.index + 1} detras del ELB</title>
    </head>
    <body>
        <h1>Instancia ${count.index + 1}</h1>
        <h1>IP: $IP</h1>
        <h1>Usuario: $USUARIO</h1>
        <h1>Hostname: $HOSTNAME</h1>
        <h1>Fecha: $FECHA</h1>
    </body>
    </html>
    EOF
  EOT

  tags = {
    Name = "MiInstanciaELB-${count.index + 1}"
  }
}

# ---------------- Balanceador (ALB) ----------------

# Grupo de destino con health check
resource "aws_lb_target_group" "mi-tg" {
  name     = "tg-terraform-web"
  port     = 80
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  health_check {
    path    = "/"
    matcher = "200"
  }
}

# Registrar las 3 instancias en el grupo de destino
resource "aws_lb_target_group_attachment" "registro" {
  count            = var.cantidad_instancias
  target_group_arn = aws_lb_target_group.mi-tg.arn
  target_id        = aws_instance.instancias_elb[count.index].id
  port             = 80
}

# Application Load Balancer
resource "aws_lb" "mi-alb" {
  name               = "mi-alb-terraform"
  load_balancer_type = "application"
  internal           = false
  security_groups    = [aws_security_group.mi-sg-elb.id]
  subnets            = data.aws_subnets.subredes.ids
}

# Listener HTTP 80 hacia el grupo de destino
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.mi-alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.mi-tg.arn
  }
}
