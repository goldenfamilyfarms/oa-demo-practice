#!/usr/bin/env bash
# Ensemble Observability Demo — Full Teardown
# Destroys all cloud resources, reports orphaned resources,
# force-deletes stuck namespaces after 60s.
# Exit codes: 0 = success, 1 = partial failure, 2 = critical failure

set -uo pipefail

# ─── Configuration ────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_FILE="${PROJECT_ROOT}/teardown.log"
MAX_RETRIES=3
BACKOFF_BASE=5
NS_DELETE_TIMEOUT=60  # seconds before force-deleting stuck namespaces

OVERALL_EXIT=0
FAILED_STEPS=()
SUCCEEDED_STEPS=()

# ─── Source .env ──────────────────────────────────────────────────────────────

if [[ -f "${PROJECT_ROOT}/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "${PROJECT_ROOT}/.env"
  set +a
else
  echo "ERROR: .env file not found at ${PROJECT_ROOT}/.env"
  echo "Copy .env.example to .env and fill in your credentials."
  exit 2
fi

# ─── Logging ──────────────────────────────────────────────────────────────────

log() {
  local level="$1"; shift
  local msg="$*"
  local ts
  ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  echo "[${ts}] [${level}] ${msg}" | tee -a "${LOG_FILE}"
}

log_info()  { log "INFO"  "$@"; }
log_warn()  { log "WARN"  "$@"; }
log_error() { log "ERROR" "$@"; }

# ─── Credential Validation ────────────────────────────────────────────────────

validate_credentials() {
  local missing=()
  local required_vars=(
    "GRAFANA_CLOUD_API_KEY"
    "GRAFANA_CLOUD_STACK_SLUG"
    "GRAFANA_CLOUD_ORG_ID"
    "AKS_RESOURCE_GROUP"
    "AKS_CLUSTER_NAME"
    "AWS_REGION"
  )

  for var in "${required_vars[@]}"; do
    if [[ -z "${!var:-}" ]]; then
      missing+=("${var}")
    fi
  done

  if [[ ${#missing[@]} -gt 0 ]]; then
    log_error "Missing required environment variables:"
    for var in "${missing[@]}"; do
      log_error "  - ${var}"
    done
    log_error "Set these in your .env file. See .env.example for reference."
    exit 2
  fi

  log_info "All required credentials validated."
}

# ─── Retry with Exponential Backoff ───────────────────────────────────────────

retry_with_backoff() {
  local step_name="$1"; shift
  local attempt=1

  while [[ ${attempt} -le ${MAX_RETRIES} ]]; do
    log_info "[${step_name}] Attempt ${attempt}/${MAX_RETRIES}..."

    if "$@" 2>&1 | tee -a "${LOG_FILE}"; then
      log_info "[${step_name}] Succeeded on attempt ${attempt}."
      return 0
    fi

    if [[ ${attempt} -lt ${MAX_RETRIES} ]]; then
      local delay=$(( BACKOFF_BASE * (3 ** (attempt - 1)) ))
      log_warn "[${step_name}] Failed attempt ${attempt}. Retrying in ${delay}s..."
      sleep "${delay}"
    else
      log_error "[${step_name}] Failed after ${MAX_RETRIES} attempts."
    fi

    ((attempt++))
  done

  return 1
}

# ─── Teardown Steps ──────────────────────────────────────────────────────────

destroy_grafana_cloud() {
  log_info "Destroying Grafana Cloud resources..."
  (cd "${PROJECT_ROOT}/grafana/terraform" && terraform destroy -auto-approve -input=false)
}

destroy_helm() {
  log_info "Uninstalling Helm releases..."
  helm uninstall ensemble-services --namespace aks-primary 2>/dev/null || true
}

destroy_namespaces() {
  log_info "Deleting Kubernetes namespaces..."
  local namespaces=("aks-primary" "aws-secondary")

  for ns in "${namespaces[@]}"; do
    if kubectl get namespace "${ns}" &>/dev/null; then
      log_info "Deleting namespace: ${ns}"
      kubectl delete namespace "${ns}" --timeout="${NS_DELETE_TIMEOUT}s" 2>&1 | tee -a "${LOG_FILE}" || {
        log_warn "Namespace ${ns} stuck after ${NS_DELETE_TIMEOUT}s. Force-deleting..."
        force_delete_namespace "${ns}"
      }
    else
      log_info "Namespace ${ns} does not exist. Skipping."
    fi
  done
}

force_delete_namespace() {
  local ns="$1"
  log_warn "Force-deleting namespace: ${ns}"

  # Remove finalizers to unstick the namespace
  kubectl get namespace "${ns}" -o json \
    | sed 's/"kubernetes"//' \
    | kubectl replace --raw "/api/v1/namespaces/${ns}/finalize" -f - 2>&1 | tee -a "${LOG_FILE}" || {
      log_error "Force-delete failed for namespace ${ns}. Manual cleanup required:"
      log_error "  kubectl delete namespace ${ns} --grace-period=0 --force"
    }
}

destroy_terraform() {
  log_info "Destroying Terraform infrastructure..."
  (cd "${PROJECT_ROOT}/infra/terraform" && terraform destroy -auto-approve -input=false)
}

check_orphaned_resources() {
  log_info "Checking for orphaned Terraform resources..."

  local infra_state
  infra_state=$(cd "${PROJECT_ROOT}/infra/terraform" && terraform state list 2>/dev/null) || true

  local grafana_state
  grafana_state=$(cd "${PROJECT_ROOT}/grafana/terraform" && terraform state list 2>/dev/null) || true

  local has_orphans=false

  if [[ -n "${infra_state}" ]]; then
    has_orphans=true
    log_warn "Orphaned infrastructure resources detected:"
    while IFS= read -r resource; do
      log_warn "  - ${resource}"
    done <<< "${infra_state}"
    log_warn "Manual cleanup: cd infra/terraform && terraform destroy -target=<resource>"
  fi

  if [[ -n "${grafana_state}" ]]; then
    has_orphans=true
    log_warn "Orphaned Grafana Cloud resources detected:"
    while IFS= read -r resource; do
      log_warn "  - ${resource}"
    done <<< "${grafana_state}"
    log_warn "Manual cleanup: cd grafana/terraform && terraform destroy -target=<resource>"
  fi

  if [[ "${has_orphans}" == "false" ]]; then
    log_info "No orphaned resources detected. Clean teardown."
  fi
}

# ─── Orchestration ────────────────────────────────────────────────────────────

run_step() {
  local step_name="$1"
  local step_func="$2"

  if retry_with_backoff "${step_name}" "${step_func}"; then
    SUCCEEDED_STEPS+=("${step_name}")
  else
    FAILED_STEPS+=("${step_name}")
    if [[ ${OVERALL_EXIT} -lt 1 ]]; then
      OVERALL_EXIT=1
    fi
    log_warn "[${step_name}] Failed. Continuing teardown..."
  fi
}

main() {
  echo "" > "${LOG_FILE}"
  log_info "=========================================="
  log_info "Ensemble Observability Demo — Teardown"
  log_info "=========================================="

  validate_credentials

  # Reverse order of provisioning: Grafana Cloud → Alloy → Helm → Namespaces → Terraform
  run_step "Grafana Cloud Destroy" destroy_grafana_cloud
  run_step "Helm Uninstall" destroy_helm
  run_step "Namespace Cleanup" destroy_namespaces
  run_step "Terraform Destroy" destroy_terraform

  # Post-destroy: check for orphaned resources
  check_orphaned_resources

  print_summary
  exit ${OVERALL_EXIT}
}

print_summary() {
  log_info "=========================================="
  log_info "Teardown Summary"
  log_info "=========================================="

  if [[ ${#SUCCEEDED_STEPS[@]} -gt 0 ]]; then
    log_info "Succeeded: ${SUCCEEDED_STEPS[*]}"
  fi

  if [[ ${#FAILED_STEPS[@]} -gt 0 ]]; then
    log_error "Failed: ${FAILED_STEPS[*]}"
  fi

  case ${OVERALL_EXIT} in
    0) log_info "Status: SUCCESS — all resources destroyed." ;;
    1) log_warn "Status: PARTIAL FAILURE — some resources may remain. Check log." ;;
    2) log_error "Status: CRITICAL FAILURE — manual cleanup required." ;;
  esac

  log_info "Full log: ${LOG_FILE}"
}

main "$@"
