cd "d:\Resume Repository\K8s" ; cat > "K8s自动化部署.sh" << 'SCRIPT_EOF'
#!/bin/bash

################################################################################
# K8s自动化部署脚本
# 功能：自动化部署和管理Kubernetes集群及应用
################################################################################

set -e

# 配置变量
CLUSTER_NAME="k8s-cluster"
NAMESPACE="default"
LOG_FILE="k8s-deploy.log"
DEPLOYMENT_DIR="./deployments"
CONFIG_DIR="./config"
NAMESPACE_SELECTED=false

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

################################################################################
# 日志函数
################################################################################

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1" | tee -a "$LOG_FILE"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1" | tee -a "$LOG_FILE"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1" | tee -a "$LOG_FILE"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1" | tee -a "$LOG_FILE"
}

################################################################################
# 前置检查
################################################################################

check_prerequisites() {
    log_info "检查前置环境..."
    
    if ! command -v kubectl &> /dev/null; then
        log_error "kubectl未安装"
        exit 1
    fi
    log_success "kubectl已安装"
    
    if ! kubectl cluster-info &> /dev/null; then
        log_error "无法连接到K8s集群"
        exit 1
    fi
    log_success "K8s集群连接成功"
}

################################################################################
# 集群初始化
################################################################################

init_cluster() {
    log_info "初始化K8s集群..."
    
    kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f - ; true
    log_success "K8s集群初始化完成"
}

################################################################################
# 部署应用
################################################################################

deploy_application() {
    local app_name=$1
    local manifest_file=$2
    
    if [ -z "$app_name" ] || [ -z "$manifest_file" ]; then
        log_error "用法: deploy_application <应用名> <manifest文件>"
        return 1
    fi
    
    if [ ! -f "$manifest_file" ]; then
        log_error "找不到manifest文件: $manifest_file"
        return 1
    fi
    
    log_info "开始部署应用: $app_name"
    kubectl apply -f "$manifest_file" -n "$NAMESPACE" ; return 1
    log_success "应用部署成功: $app_name"
}

################################################################################
# 批量部署
################################################################################

deploy_all() {
    log_info "批量部署所有应用..."
    
    if [ ! -d "$DEPLOYMENT_DIR" ]; then
        log_error "找不到部署目录: $DEPLOYMENT_DIR"
        return 1
    fi
    
    for manifest in "$DEPLOYMENT_DIR"/*.yaml; do
        if [ -f "$manifest" ]; then
            kubectl apply -f "$manifest" -n "$NAMESPACE" ; true
        fi
    done
    
    log_success "所有应用部署完成"
}

################################################################################
# 删除应用
################################################################################

delete_application() {
    local app_name=$1
    
    if [ -z "$app_name" ]; then
        log_error "用法: delete_application <应用名>"
        return 1
    fi
    
    log_info "删除应用: $app_name"
    kubectl delete deployment "$app_name" -n "$NAMESPACE" --ignore-not-found=true
    log_success "应用已删除: $app_name"
}

################################################################################
# 查看应用状态
################################################################################

show_status() {
    log_info "集群状态:"
    kubectl cluster-info
    
    echo ""
    log_info "节点列表:"
    kubectl get nodes -o wide
    
    echo ""
    log_info "应用状态:"
    kubectl get deployments,pods,services -n "$NAMESPACE" -o wide
}

################################################################################
# 查看应用日志
################################################################################

show_logs() {
    local pod_name=$1
    
    if [ -z "$pod_name" ]; then
        log_error "用法: show_logs <Pod名>"
        return 1
    fi
    
    log_info "显示Pod日志: $pod_name"
    kubectl logs "$pod_name" -n "$NAMESPACE" --tail=100 -f
}

################################################################################
# 进入容器
################################################################################

exec_container() {
    local pod_name=$1
    local command=${2:-/bin/sh}
    
    if [ -z "$pod_name" ]; then
        log_error "用法: exec_container <Pod名> [命令]"
        return 1
    fi
    
    log_info "进入容器: $pod_name"
    kubectl exec -it "$pod_name" -n "$NAMESPACE" -- "$command"
}

################################################################################
# 更新应用
################################################################################

update_application() {
    local app_name=$1
    local image=$2
    
    if [ -z "$app_name" ] || [ -z "$image" ]; then
        log_error "用法: update_application <应用名> <新镜像>"
        return 1
    fi
    
    log_info "更新应用镜像: $app_name -> $image"
    kubectl set image deployment/"$app_name" "$app_name=$image" -n "$NAMESPACE"
    log_success "应用已更新: $app_name"
}

################################################################################
# 扩缩容
################################################################################

scale_deployment() {
    local app_name=$1
    local replicas=$2
    
    if [ -z "$app_name" ] || [ -z "$replicas" ]; then
        log_error "用法: scale_deployment <应用名> <副本数>"
        return 1
    fi
    
    log_info "调整应用副本数: $app_name -> $replicas个"
    kubectl scale deployment "$app_name" --replicas="$replicas" -n "$NAMESPACE"
    log_success "应用已扩缩容"
}

################################################################################
# 健康检查
################################################################################

health_check() {
    log_info "执行集群健康检查..."
    
    local unhealthy_nodes=$(kubectl get nodes --no-headers | grep -v " Ready " | wc -l)
    if [ "$unhealthy_nodes" -eq 0 ]; then
        log_success "所有节点健康"
    else
        log_warning "发现 $unhealthy_nodes 个不健康的节点"
    fi
}

################################################################################
# 清理资源
################################################################################

cleanup() {
    log_info "清理集群资源..."
    kubectl delete all --all -n "$NAMESPACE"
    log_success "资源清理完成"
}

################################################################################
# 帮助信息
################################################################################

show_help() {
    cat << EOF
K8s自动化部署脚本

用法: bash K8s自动化部署.sh [命令] [参数]

命令:
    check               检查前置环境
    init                初始化K8s集群
    deploy <app> <文件> 部署应用
    deploy-all          批量部署所有应用
    delete <app>        删除应用
    status              查看集群和应用状态
    logs <pod>          查看Pod日志
    exec <pod> [cmd]    进入容器执行命令
    update <app> <img>  更新应用镜像
    scale <app> <num>   扩缩容应用
    health              执行健康检查
    cleanup             清理所有资源
    help                显示此帮助信息

EOF
}

################################################################################
# 主函数
################################################################################

main() {
    mkdir -p "$DEPLOYMENT_DIR" "$CONFIG_DIR"
    
    case "${1:-help}" in
        check)
            check_prerequisites
            ;;
        init)
            check_prerequisites
            init_cluster
            ;;
        deploy)
            check_prerequisites
            deploy_application "$2" "$3"
            ;;
        deploy-all)
            check_prerequisites
            deploy_all
            ;;
        delete)
            delete_application "$2"
            ;;
        status)
            show_status
            ;;
        logs)
            show_logs "$2"
            ;;
        exec)
            exec_container "$2" "$3"
            ;;
        update)
            update_application "$2" "$3"
            ;;
        scale)
            scale_deployment "$2" "$3"
            ;;
        health)
            health_check
            ;;
        cleanup)
            cleanup
            ;;
        help)
            show_help
            ;;
        *)
            log_error "未知命令: $1"
            show_help
            exit 1
            ;;
    esac
}

main "$@"
SCRIPT_EOF
echo "脚本创建成功"