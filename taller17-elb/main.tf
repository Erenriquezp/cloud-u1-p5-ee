# Tarea 7: ELB con Terraform (security groups, 3 instancias y Application Load Balancer)

provider "aws" {
  region = var.region
}

// Crear el security group EC2
resource "aws_security_group" "mi_sg_terraform_ec2" {
  name        = "mi-security-group-terraform-elb-instancias-taller17"
  description = "Security Group para mi instancia Terraform"
  vpc_id      = var.vpc_id
}

// Crear el security group ELB
resource "aws_security_group" "mi_sg_terraform_elb" {
  name        = "mi-security-group-terraform-elb-taller17"
  description = "Security Group para mi elb Terraform"
  vpc_id      = var.vpc_id
}

# ---------------- Reglas SG EC2 ----------------
# Entrada: HTTP solo desde el SG del ELB
resource "aws_vpc_security_group_ingress_rule" "entrada-http-ec2" {
  security_group_id            = aws_security_group.mi_sg_terraform_ec2.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.mi_sg_terraform_elb.id
}

# Salida: Internet
resource "aws_vpc_security_group_egress_rule" "salida-internet-ec2" {
  security_group_id = aws_security_group.mi_sg_terraform_ec2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------------- Reglas SG ELB ----------------
# Entrada: HTTP desde internet
resource "aws_vpc_security_group_ingress_rule" "entrada-http-elb" {
  security_group_id = aws_security_group.mi_sg_terraform_elb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# Salida: HTTP hacia el SG de las instancias
resource "aws_vpc_security_group_egress_rule" "salida-http-elb" {
  security_group_id            = aws_security_group.mi_sg_terraform_elb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.mi_sg_terraform_ec2.id
}

# ---------------- Instancias ----------------
resource "aws_instance" "instancias_elb" {
  count                  = var.cantidad_instancias
  ami                    = var.ami_id
  instance_type          = var.tipo_instancia
  key_name               = var.nombre_llave
  subnet_id              = element(data.aws_subnets.subredes.ids, count.index)
  vpc_security_group_ids = [aws_security_group.mi_sg_terraform_ec2.id]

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

# ---------------- Crear el Balanceador (ALB) ----------------

# Application Load Balancer
resource "aws_lb" "mi-alb" {
  name               = "mi-alb-terraform"
  load_balancer_type = "application"
  internal           = false
  ip_address_type = "ipv4"
  security_groups    = [aws_security_group.mi_sg_terraform_elb.id]
  //subnets            = data.aws_subnets.subredes.ids
  subnets            = ["subnet-01b835fdf86fa0b0d",
                        "subnet-0bf3dd32beb63d589",
                        "subnet-0efbd37e14eae4a12",
                        "subnet-01bb234ad5358619d",
                        "subnet-0b6062fce74031a7f",
                        "subnet-02c9483e19cebf566"]
  tags = {
    Name = "mi-balanceador"
  }
}

# Grupo de destino (target group)
resource "aws_lb_target_group" "mi-tg" {
  name     = "mi-tg-terraform"
  port     = 80 // protocolo con el que se comunica con las intancias
  protocol = "HTTP"
  protocol_version = "HTTP1"
  target_type = "instance"
  vpc_id   = var.vpc_id
  load_balancing_algorithm_type = "round_robin"

  health_check {
    enabled = true 
    path    = "/"
    protocol = "HTTP"
    port = 80
    interval = 30
    timeout = 5
    healthy_threshold = 2
    unhealthy_threshold = 2
    matcher = "200"
  }

  tags = {
    Name = "mi-target-group-terraform"
  }
}

# Registrar las 3 instancias en el grupo de destino
resource "aws_lb_target_group_attachment" "registro" {
  count            = var.cantidad_instancias
  target_group_arn = aws_lb_target_group.mi-tg.arn // Identificador arn del tg
  target_id        = aws_instance.instancias_elb[count.index].id // Identificador de las intancias
  port             = 80
}


# Listener HTTP 80 hacia el grupo de destino del ALB
resource "aws_lb_listener" "mi-listener" {
  load_balancer_arn = aws_lb.mi-alb.arn // Asociar al balanceador
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.mi-tg.arn
  }
}
