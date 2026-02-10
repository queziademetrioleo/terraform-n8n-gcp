# N8N on Google Cloud Platform - Terraform

Infrastructure as Code para provisionar uma instancia N8N production-ready no GCP usando Cloud Run v2, Cloud SQL PostgreSQL e Secret Manager.

## Arquitetura

```
                         +------------------+
                         |   Cloud Run v2   |
                         |   (n8nio/n8n)    |
                         +--------+---------+
                                  |
                    +-------------+-------------+
                    |                           |
           +--------+--------+        +--------+--------+
           | Cloud SQL Proxy |        | Secret Manager  |
           | (Unix socket)   |        | (DB password,   |
           +--------+--------+        |  encryption key)|
                    |                 +-----------------+
           +--------+--------+
           | Cloud SQL       |
           | PostgreSQL 15   |
           +-----------------+
```

### Componentes

| Recurso | Descricao |
|---------|-----------|
| **GCP Project** | Projeto dedicado criado automaticamente com billing vinculado |
| **Cloud Run v2** | Servico serverless rodando a imagem oficial `n8nio/n8n` |
| **Cloud SQL PostgreSQL 15** | Banco de dados gerenciado com backup automatico e PITR |
| **Secret Manager** | Armazena senha do banco e chave de criptografia do N8N |
| **Service Account** | Identidade dedicada com permissoes minimas (least privilege) |
| **IAM** | Roles granulares: Cloud SQL Client, Secret Accessor, Logging, Monitoring |

### Seguranca

- Senha do banco gerada automaticamente (32 caracteres) e armazenada no Secret Manager
- Chave de criptografia do N8N gerada automaticamente e armazenada no Secret Manager
- Conexao Cloud Run -> Cloud SQL via Cloud SQL connector (Unix socket, sem IP exposto)
- SSL obrigatorio no Cloud SQL (`ENCRYPTED_ONLY`)
- Service Account dedicada com principio do menor privilegio
- Sem chaves de servico (usa Workload Identity nativo do Cloud Run)
- Protecao contra exclusao acidental do Cloud SQL e do projeto

## Pre-requisitos

1. [Terraform](https://developer.hashicorp.com/terraform/downloads) >= 1.5.0
2. [Google Cloud SDK](https://cloud.google.com/sdk/docs/install) (`gcloud`)
3. Uma conta GCP com permissoes de:
   - Criar projetos na organizacao
   - Vincular billing accounts
   - Criar recursos (Cloud Run, Cloud SQL, Secret Manager, IAM)
4. Um bucket GCS para o state remoto do Terraform

## Passo a passo

### 1. Autenticar no GCP

```bash
gcloud auth login
gcloud auth application-default login
```

### 2. Criar o bucket para o Terraform state

```bash
# Substitua pelos seus valores
export STATE_PROJECT_ID="seu-projeto-admin"
export STATE_BUCKET="n8n-terraform-state-bucket"
export REGION="southamerica-east1"

gsutil mb -p $STATE_PROJECT_ID -l $REGION gs://$STATE_BUCKET
gsutil versioning set on gs://$STATE_BUCKET
```

### 3. Configurar variaveis

```bash
cp terraform.tfvars.example terraform.tfvars
# Edite terraform.tfvars com seus valores
```

### 4. Atualizar o backend

Edite `backend.tf` e substitua o nome do bucket pelo bucket criado no passo 2.

### 5. Executar Terraform

```bash
terraform init
terraform plan
terraform apply
```

### 6. Acessar o N8N

Apos o `terraform apply`, a URL do Cloud Run sera exibida no output `cloud_run_url`. Acesse para criar sua conta de administrador.

## Variaveis

### Obrigatorias

| Variavel | Descricao | Exemplo |
|----------|-----------|---------|
| `org_id` | ID da organizacao GCP | `"123456789012"` |
| `billing_account` | Conta de billing GCP | `"AAAAAA-BBBBBB-CCCCCC"` |
| `project_id` | ID unico do projeto | `"my-company-n8n-prod"` |

### Opcionais (com defaults)

| Variavel | Default | Descricao |
|----------|---------|-----------|
| `region` | `southamerica-east1` | Regiao GCP |
| `app_name` | `n8n` | Prefixo para nomes de recursos |
| `n8n_image` | `docker.io/n8nio/n8n:latest` | Imagem Docker do N8N |
| `cloud_run_min_instances` | `1` | Minimo de instancias (evita cold start) |
| `cloud_run_max_instances` | `5` | Maximo de instancias |
| `cloud_run_cpu` | `1` | CPUs por instancia |
| `cloud_run_memory` | `1Gi` | Memoria por instancia |
| `db_tier` | `db-f1-micro` | Tier do Cloud SQL |
| `db_availability_type` | `ZONAL` | Tipo de disponibilidade (`REGIONAL` para HA) |
| `custom_domain` | `""` | Dominio customizado |
| `db_deletion_protection` | `true` | Protecao contra exclusao |

Veja `variables.tf` para a lista completa.

## Sugestoes de melhorias enterprise

### Monitoramento e alertas
- Configurar Cloud Monitoring alerting policies (CPU, memoria, latencia, erros 5xx)
- Criar dashboards customizados para metricas do N8N
- Integrar com PagerDuty/Opsgenie para alertas criticos

### CI/CD
- Pipeline no Cloud Build ou GitHub Actions para `terraform plan` em PRs
- `terraform apply` automatico na branch main apos aprovacao
- Validacao com `terraform validate` e `tflint` no CI

### Versionamento de imagem
- Usar tags especificas em vez de `latest` (ex: `n8nio/n8n:1.70.3`)
- Automatizar atualizacao de versao via Dependabot ou Renovate
- Manter politica de rollback com revisoes do Cloud Run

### Logging
- Configurar log sinks para BigQuery para analise de longo prazo
- Criar metricas baseadas em logs para erros de workflows
- Implementar log-based alerting para eventos criticos

### Backup e disaster recovery
- Cloud SQL: backups automaticos ja configurados (30 retencoes + PITR)
- Para DR cross-region: configurar read replicas em outra regiao
- Exportar backups periodicos para outro projeto/bucket

### Rede e seguranca adicional
- Cloud Armor WAF para protecao contra DDoS e OWASP Top 10
- Identity-Aware Proxy (IAP) como camada adicional de autenticacao
- VPC Service Controls para isolar o perimetro de dados
- Private Service Connect para acesso sem IP publico

### Custos
- Configurar budgets e alerts no Billing
- Usar committed use discounts para Cloud SQL
- Revisar metricas de utilizacao para right-sizing periodico
