#!/usr/bin/env bash
set -euo pipefail
read -rsp 'Paste the capstone-agent connection secret: ' JENKINS_SECRET
printf '\n'
export JENKINS_SECRET
socket_gid=$(stat -c '%g' /var/run/docker.sock)
docker run -d --init --name capstone-agent --restart unless-stopped \
  --network host --group-add "$socket_gid" \
  -e JENKINS_SECRET \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v capstone_agent_work:/home/jenkins/agent \
  capstone-agent:1.0 -url http://127.0.0.1:8080 -name capstone-agent \
  -webSocket -workDir /home/jenkins/agent
unset JENKINS_SECRET
