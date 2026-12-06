FROM jenkins/jenkins:lts-jdk21

USER root
# python + ffmpeg for the tests; docker CLI (uses the host daemon), kubectl, AWS CLI v2, Node 22 for the pipeline
RUN apt-get update && apt-get install -y --no-install-recommends python3 python3-venv ffmpeg xz-utils unzip \
 && rm -rf /var/lib/apt/lists/* \
 && curl -fsSL https://download.docker.com/linux/static/stable/x86_64/docker-28.1.1.tgz \
    | tar -xz --strip-components=1 -C /usr/local/bin docker/docker \
 && curl -fsSLo /usr/local/bin/kubectl https://dl.k8s.io/release/v1.37.3/bin/linux/amd64/kubectl \
 && chmod +x /usr/local/bin/kubectl \
 && curl -fsSLo /tmp/aws.zip https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip \
 && unzip -q /tmp/aws.zip -d /tmp && /tmp/aws/install && rm -rf /tmp/aws /tmp/aws.zip \
 && NODE=$(curl -fsSL https://nodejs.org/dist/latest-v22.x/SHASUMS256.txt | grep -o 'node-v[0-9.]*-linux-x64.tar.xz') \
 && curl -fsSL https://nodejs.org/dist/latest-v22.x/$NODE | tar -xJ --strip-components=1 -C /usr/local

USER jenkins
RUN jenkins-plugin-cli --plugins workflow-aggregator git configuration-as-code job-dsl

# no setup wizard: admin user + the pipeline job come from casc.yaml
ENV JAVA_OPTS=-Djenkins.install.runSetupWizard=false \
    CASC_JENKINS_CONFIG=/usr/share/jenkins/casc.yaml
COPY casc.yaml /usr/share/jenkins/casc.yaml
