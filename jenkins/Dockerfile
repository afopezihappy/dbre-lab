# The Jenkins server. It runs no job itself: workers do that.
FROM jenkins/jenkins:2.580.3-lts-jdk21
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt
COPY jenkins.yaml jobs.groovy worker.sh /opt/lab/
ENV CASC_JENKINS_CONFIG=/opt/lab/jenkins.yaml JAVA_OPTS="-Djenkins.install.runSetupWizard=false -Xmx1500m -Dhudson.slaves.NodeProvisioner.initialDelay=0"
