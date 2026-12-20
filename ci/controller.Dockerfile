FROM jenkins/jenkins:2.580.3-jdk21
RUN jenkins-plugin-cli --plugins workflow-aggregator git credentials-binding pipeline-stage-view timestamper
