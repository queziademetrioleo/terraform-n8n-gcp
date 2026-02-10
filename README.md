# N8N on Google Cloud Platform - Terraform

Infrastructure as Code para provisionar [N8N](https://n8n.io) no GCP do zero absoluto com ambientes isolados (dev, staging, prod).

## Arquitetura

```
Internet → [Cloud Armor WAF] → [Global Load Balancer] → [Cloud Run v2] → [Cloud SQL PostgreSQL 15]
                                                              ↕
                                                       [Secret Manager]
```

**Recursos criados por ambiente:**

| Recurso | Descricao |
|---|---|
| GCP Project | Projeto isolado por ambiente |
| Cloud Run v2 | Container N8N (autoscaling, health probes) |
| Cloud SQL PostgreSQL 15 | Banco de dados persistente (encriptado, backups) |
| Secret Manager | Senha do banco + chave de criptografia N8N |
| Service Account | SA dedicada com IAM least-privilege |
| Artifact Registry | Mirror do Docker Hub (evita rate limits) |
| GCS Bucket | Terraform remote state |
| Cloud Armor WAF | Regras OWASP (opcional, recomendado para prod) |
| Global Load Balancer | HTTPS + SSL gerenciado (opcional) |

## Estrutura do Projeto

```
.
├── modules/
│   └── n8n-platform/          # Modulo reutilizavel (todos os recursos)
│       ├── versions.tf        # Constraints de providers
│       ├── project.tf         # Projeto GCP + APIs
│       ├── iam.tf             # Service account + IAM bindings
│       ├── secrets.tf         # Secret Manager + geracao de senhas
│       ├── registry.tf        # Artifact Registry Docker Hub mirror
│       ├── database.tf        # Cloud SQL PostgreSQL
│       ├── application.tf     # Cloud Run v2 service
│       ├── loadbalancer.tf    # Cloud Armor WAF + GCLB (condicional)
│       ├── storage.tf         # GCS bucket para Terraform state
│       ├── variables.tf       # Inputs do modulo
│       └── outputs.tf         # Outputs do modulo
├── envs/
│   ├── dev/                   # Ambiente de desenvolvimento
│   │   ├── main.tf            # Provider + chamada do modulo
│   │   ├── backend.tf         # Configuracao do state backend
│   │   ├── variables.tf       # Defaults especificos do ambiente
│   │   ├── outputs.tf         # Proxy dos outputs
│   │   └── terraform.tfvars.example
│   ├── staging/               # Ambiente de staging
│   │   └── ...                # Mesma estrutura do dev
│   └── prod/                  # Ambiente de producao
│       └── ...                # Mesma estrutura do dev
├── bootstrap.sh               # Script de deploy automatizado
├── .gitignore
└── README.md
```

## Defaults por Ambiente

| Parametro | Dev | Staging | Prod |
|---|---|---|---|
| Min instances | 0 (scale to zero) | 1 | 1 |
| Max instances | 2 | 3 | 5 |
| CPU / Memoria | 1 / 512Mi | 1 / 1Gi | 2 / 2Gi |
| DB tier | db-f1-micro | db-f1-micro | db-f1-micro |
| DB disponibilidade | ZONAL | ZONAL | REGIONAL (HA) |
| Backups | Desabilitado | Habilitado | Habilitado + PITR |
| Protecao de exclusao | Nao | Sim | Sim |
| WAF | Nao | Nao | Sim |
| Tag da imagem | latest | latest | **Deve fixar versao** |

## Quick Start

### Pre-requisitos

- [Terraform](https://developer.hashicorp.com/terraform/downloads) >= 1.5.0
- [gcloud CLI](https://cloud.google.com/sdk/docs/install) autenticado
- Organizacao GCP com billing habilitado
- Permissoes: `roles/resourcemanager.projectCreator` + `roles/billing.user`

### 1. Autenticar

```bash
gcloud auth login
gcloud auth application-default login
```

### 2. Configurar Ambiente

```bash
# Escolha seu ambiente
cd envs/dev

# Copie e edite o exemplo
cp terraform.tfvars.example terraform.tfvars
# Edite terraform.tfvars com seus valores:
#   - org_id          → gcloud organizations list
#   - billing_account → gcloud billing accounts list
#   - project_id      → ID unico que voce escolhe (6-30 chars, lowercase)
```

### 3. Deploy

**Opcao A: Automatizado (recomendado)**

```bash
# Da raiz do repositorio
chmod +x bootstrap.sh
./bootstrap.sh dev
```

O script faz tudo automaticamente:
1. `terraform init` com state local
2. `terraform apply` (cria todos os recursos)
3. Migra o state para o bucket GCS recem-criado

**Opcao B: Manual**

```bash
cd envs/dev

# Fase 1: State local
terraform init
terraform plan -var-file="terraform.tfvars"
terraform apply -var-file="terraform.tfvars"

# Fase 2: Migrar state para GCS
# Edite backend.tf: descomente o bloco "gcs", preencha o project-id
terraform init -migrate-state
```

### 4. Acessar N8N

```bash
terraform output n8n_url
```

Abra a URL e crie sua conta admin.

## Deploy Multi-Ambiente

Cada ambiente e totalmente isolado (projetos GCP separados, bancos separados, state separado):

```bash
./bootstrap.sh dev      # Deploy dev
./bootstrap.sh staging  # Deploy staging
./bootstrap.sh prod     # Deploy producao
```

Apos o deploy inicial, altere com:

```bash
cd envs/<env>
terraform plan -var-file="terraform.tfvars"
terraform apply -var-file="terraform.tfvars"
```

## Habilitando WAF (Producao)

No `terraform.tfvars`:

```hcl
enable_waf    = true
custom_domain = "n8n.seudominio.com"
```

Apos o apply, aponte o registro DNS A do seu dominio para o IP do load balancer:

```bash
terraform output load_balancer_ip
```

As regras OWASP do WAF comecam em **modo preview** (somente log). Revise os logs do Cloud Armor antes de ativar enforcement.

## Seguranca

- Senhas geradas automaticamente (32 caracteres) armazenadas no Secret Manager
- Conexao Cloud Run → Cloud SQL via Unix socket (sem IP exposto)
- SSL obrigatorio no Cloud SQL (`ENCRYPTED_ONLY`)
- Service Account dedicada com principio do menor privilegio
- Sem chaves de servico (Workload Identity nativo do Cloud Run)
- Protecao contra exclusao acidental do Cloud SQL e do projeto
- Provider sem project default (o projeto nao existe no init)

## Notas Importantes

- **Chave de criptografia**: Faca backup! Credenciais do N8N nao podem ser descriptografadas sem ela.
  ```bash
  gcloud secrets versions access latest \
    --secret=n8n-encryption-key \
    --project=<seu-project-id>
  ```
- **Migracao de state**: Apos o bootstrap, o `backend.tf` atualizado deve ser commitado.
- **Chicken-and-egg**: O bootstrap de 2 fases existe porque o bucket GCS para state nao pode existir antes do `terraform apply` criar ele.
- **Conexao Cloud SQL**: Usa Unix socket via Cloud SQL connector (nao precisa de VPC connector).
