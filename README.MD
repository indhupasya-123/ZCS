
# ODOSS IV - DevSecOps Platform Git Root

This repository is the monorepo for the ODOSS IV initiative. It contains infrastructure-as-code, backend services, frontend applications, notebook environments, CI/CD workflows, security policies, and compliance tracking.

## 📁 Directory Overview

- **infra/** - Terraform modules, environment configs, and pipeline infrastructure
- **services/** - Spring Boot / Node microservices
- **frontends/** - React/Angular SPAs with shared components
- **notebooks/** - JupyterHub configs, ML scripts, demos
- **data/** - Synthetic and raw data for testing and AI
- **tests/** - Automated test suites for APIs and UIs
- **security/** - Trivy/Checkov baselines and scan history
- **validation/** - Compliance and acceptance assets
- **docs/** - Architecture, onboarding, and changelogs
- **.github/** - GitHub Actions CI/CD workflows and templates

## ✅ Quick Start

```bash
# Run this script to scaffold the directory
bash setup_odoss_git_structure.sh

# Then initialize the repo (manual)
cd odoss-git-root
git init
```

## 🔐 Security & Compliance

- NIST 800-53 Rev 5 control mapping
- CI-integrated scanning via Trivy, Checkov
- IAM least privilege, Secrets Scanning

## 🤖 AI/ML Integration

- Preconfigured JupyterHub
- Model training/evaluation scripts
- AI sample datasets and embeddings

## 📦 CI/CD

- GitHub Actions
- OpenShift Pipelines (Tekton)
- Terraform pipelines for infra automation
