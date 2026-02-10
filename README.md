# N8N on Google Cloud Platform - Terraform

Infrastructure as Code para provisionar uma instancia N8N production-ready no GCP usando Cloud Run v2, Cloud SQL PostgreSQL e Secret Manager.

**Do zero absoluto**: este Terraform cria o projeto GCP, ativa APIs, provisiona toda infra, e cria o bucket para seu proprio state. Nao precisa de nada pre-existente alem de uma conta GCP com billing.

## Arquitetura

```
  +------------------------------------------------------------------+
  |                     GCP Project (criado pelo Terraform)           |
  |                                                                    |
  |  +------------------+     +-----------------+                      |
  |  |   Cloud Run v2   |---->| Secret Manager  |                      |
  |  |   (n8nio/n8n)    |     | - DB password   |                      |
  |  +--------+---------+     | - Encryption key|                      |
  |           |               +-----------------+                      |
  |           | Cloud SQL connector (Unix socket)                      |
  |           |                                                        |
  |  +--------+---------+     +-----------------+                      |
  |  | Cloud SQL        |     | GCS Bucket      |                      |
  |  | PostgreSQL 15    |     | (tfstate)       |                      |
  |  +------------------+     +-----------------+                      |
  +------------------------------------------------------------------+
```

### Componentes

| Recurso | Descricao |
|---------|-----------|
| **GCP Project** | Projeto dedicado criado automaticamente com billing vinculado |
| **Cloud Run v2** | Servico serverless rodando a imagem oficial `n8nio/n8n` |
| **Cloud SQL PostgreSQL 15** | Banco de dados gerenciado com backup automatico e PITR |
| **Secret Manager** | Armazena senha do banco e chave de criptografia do N8N |
| **Service Account** | Identidade dedicada com permissoes minimas (least privilege) |
| **GCS Bucket** | Bucket para o Terraform state (criado dentro do novo projeto) |
| **IAM** | Roles granulares: Cloud SQL Client, Secret Accessor, Logging, Monitoring |

### Como funciona o deploy do zero

O deploy usa uma estrategia de **2 fases** para resolver o problema do ovo-e-galinha (o bucket de state nao pode existir antes do projeto):

```
Fase 1: terraform init (local state) → terraform apply
        Cria: projeto + APIs + SQL + Cloud Run + secrets + bucket GCS

Fase 2: terraform init -migrate-state
        Move o state local para o bucket GCS recem-criado
```

O `bootstrap.sh` automatiza tudo isso em um unico comando.

### Seguranca

- Senha do banco gerada automaticamente (32 caracteres) e armazenada no Secret Manager
- Chave de criptografia do N8N gerada automaticamente e armazenada no Secret Manager
- Conexao Cloud Run -> Cloud SQL via Cloud SQL connector (Unix socket, sem IP exposto)
- SSL obrigatorio no Cloud SQL (`ENCRYPTED_ONLY`)
- Service Account dedicada com principio do menor privilegio
- Sem chaves de servico (usa Workload Identity nativo do Cloud Run)
- Protecao contra exclusao acidental do Cloud SQL e do projeto
- Provider sem project default (o projeto nao existe no init)

## Pre-requisitos

1. [Terraform](https://developer.hashicorp.com/terraform/downloads) >= 1.5.0
2. [Google Cloud SDK](https://cloud.google.com/sdk/docs/install) (`gcloud`)
3. Uma conta GCP com permissoes de:
   - Criar projetos na organizacao (`roles/resourcemanager.projectCreator`)
   - Vincular billing accounts (`roles/billing.user`)

Nao precisa de projeto pre-existente. Nao precisa de bucket pre-existente.

## Passo a passo

### 1. Autenticar no GCP

```bash
gcloud auth login
gcloud auth application-default login
```

### 2. Configurar variaveis

```bash
cp terraform.tfvars.example terraform.tfvars
```

Edite `terraform.tfvars` com seus valores. Variaveis obrigatorias:

```hcl
org_id          = "123456789012"        # gcloud organizations list
billing_account = "AAAAAA-BBBBBB-CCCCCC" # gcloud billing accounts list
project_id      = "minha-empresa-n8n"    # ID desejado (voce escolhe!)
```

> **Nota sobre `project_id`**: voce escolhe o ID que quer para o projeto. O Terraform vai CRIAR um projeto com esse ID. Ele nao precisa existir antes.

### 3. Deploy automatico (recomendado)

```bash
chmod +x bootstrap.sh
./bootstrap.sh
```

O script vai:
1. Validar pre-requisitos (terraform, gcloud, autenticacao, tfvars)
2. `terraform init` com state local
3. `terraform plan` + pedir confirmacao
4. `terraform apply` (cria tudo: projeto, infra, bucket)
5. Migrar o state para o bucket GCS recem-criado
6. Limpar state local

### 4. Deploy manual (alternativa)

Se preferir rodar passo a passo:

```bash
# Fase 1: Criar tudo com state local
terraform init
terraform plan
terraform apply

# Fase 2: Migrar state para GCS
# Edite backend.tf: descomente o bloco "gcs" e remova o bloco "local"
# Substitua <PROJECT_ID> pelo seu project_id
terraform init -migrate-state

# Limpar state local
rm -f terraform.tfstate terraform.tfstate.backup
```

### 5. Acessar o N8N

Apos o deploy, a URL do Cloud Run sera exibida no output. Acesse para criar sua conta admin.

```bash
terraform output cloud_run_url
```

## Variaveis

### Obrigatorias

| Variavel | Descricao | Como obter |
|----------|-----------|------------|
| `org_id` | ID da organizacao GCP | `gcloud organizations list` |
| `billing_account` | Conta de billing GCP | `gcloud billing accounts list` |
| `project_id` | ID desejado para o novo projeto | Voce escolhe (6-30 chars, lowercase) |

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

Veja `variables.tf` para a lista completa com validacoes.

## Estrutura dos arquivos

```
terraform-n8n-gcp/
├── backend.tf                  # Backend config (local → GCS via bootstrap)
├── bootstrap.sh                # Script de deploy automatico do zero
├── main.tf                     # Toda a infraestrutura (10 secoes)
├── outputs.tf                  # Outputs uteis pos-deploy
├── provider.tf                 # Provider Google (sem project default)
├── terraform.tfvars.example    # Exemplo de variaveis
├── variables.tf                # Variaveis com validacao
├── versions.tf                 # Constraints de versao
└── .gitignore                  # Ignora state, tfvars, .terraform/
```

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
