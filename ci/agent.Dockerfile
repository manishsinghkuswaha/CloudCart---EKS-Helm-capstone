FROM jenkins/inbound-agent:3398.v6017b_7079644-1-jdk21
USER root
ARG NODE_VERSION=24.24.0
ARG TERRAFORM_VERSION=1.16.4
ARG HELM_VERSION=4.3.3
ARG KUBECTL_VERSION=1.37.0
ARG AWSCLI_VERSION=2.43.7
RUN set -eux; \
    apt-get update; apt-get install -y --no-install-recommends ca-certificates curl git jq unzip xz-utils libstdc++6; \
    install -m 0755 -d /etc/apt/keyrings; \
    curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc; \
    chmod a+r /etc/apt/keyrings/docker.asc; . /etc/os-release; \
    printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian %s stable\n' "$(dpkg --print-architecture)" "$VERSION_CODENAME" > /etc/apt/sources.list.d/docker.list; \
    apt-get update; apt-get install -y --no-install-recommends docker-ce-cli docker-buildx-plugin; \
    rm -rf /var/lib/apt/lists/*; \
    case "$(dpkg --print-architecture)" in amd64) arch=amd64; nodearch=x64; awsarch=x86_64;; arm64) arch=arm64; nodearch=arm64; awsarch=aarch64;; *) exit 1;; esac; \
    mkdir /tmp/tools; cd /tmp/tools; \
    curl -fsSLO "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-${nodearch}.tar.xz"; \
    curl -fsSLO "https://nodejs.org/dist/v${NODE_VERSION}/SHASUMS256.txt"; \
    grep " node-v${NODE_VERSION}-linux-${nodearch}.tar.xz$" SHASUMS256.txt | sha256sum -c -; \
    tar -xJf "node-v${NODE_VERSION}-linux-${nodearch}.tar.xz"; \
    install -m 0755 "node-v${NODE_VERSION}-linux-${nodearch}/bin/node" /usr/local/bin/node; \
    install -D -m 0644 "node-v${NODE_VERSION}-linux-${nodearch}/LICENSE" /usr/local/share/licenses/node/LICENSE; \
    curl -fsSLO "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_${arch}.zip"; \
    curl -fsSLO "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_SHA256SUMS"; \
    grep "terraform_${TERRAFORM_VERSION}_linux_${arch}.zip$" "terraform_${TERRAFORM_VERSION}_SHA256SUMS" | sha256sum -c -; \
    unzip "terraform_${TERRAFORM_VERSION}_linux_${arch}.zip" terraform -d /usr/local/bin; \
    curl -fsSLO "https://get.helm.sh/helm-v${HELM_VERSION}-linux-${arch}.tar.gz"; \
    curl -fsSLO "https://get.helm.sh/helm-v${HELM_VERSION}-linux-${arch}.tar.gz.sha256sum"; \
    sha256sum -c "helm-v${HELM_VERSION}-linux-${arch}.tar.gz.sha256sum"; \
    tar -xzf "helm-v${HELM_VERSION}-linux-${arch}.tar.gz"; mv "linux-${arch}/helm" /usr/local/bin/helm; \
    curl -fsSL "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/${arch}/kubectl" -o kubectl; \
    curl -fsSL "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/${arch}/kubectl.sha256" -o kubectl.sha256; \
    printf '%s  kubectl\n' "$(cat kubectl.sha256)" | sha256sum -c -; \
    install -m 0755 kubectl /usr/local/bin/kubectl; \
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${awsarch}-${AWSCLI_VERSION}.zip" -o awscliv2.zip; \
    unzip -q awscliv2.zip; ./aws/install; \
    cd /; rm -rf /tmp/tools
USER jenkins
