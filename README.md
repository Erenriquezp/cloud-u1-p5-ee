# cloud-u1-p5-ee

Talleres de Terraform en AWS (`us-east-1`). Computación Grid y Cloud, U1.

## Uso
1. Iniciar el Learner Lab y configurar la CLI: `aws configure` (key, secret, **session token**, `us-east-1`).
2. Entrar a la carpeta del taller: `cd taller12-efs`
3. `terraform init`
4. `terraform plan`
5. `terraform apply`
6. `terraform destroy` al terminar (luego *End Lab*).

Cada carpeta es un proyecto aparte con su propio estado.

## Qué se sube y qué no
- Sí: los `.tf`, `.terraform.lock.hcl`, `.gitignore`, `README.md`.
- No: `.terraform/`, `*.tfstate*`, `*.tfvars`, llaves `.pem`, `notas/`.
