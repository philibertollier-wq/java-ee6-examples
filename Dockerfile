# Multi-stage build for Java EE 6 REST application
# Stage 1: Build the application
FROM public.ecr.aws/amazonlinux/amazonlinux:2023 AS builder

# Install Java 17 and Maven
RUN dnf update -y && \
    dnf install -y java-17-amazon-corretto-devel maven && \
    dnf clean all

# Set JAVA_HOME
ENV JAVA_HOME=/usr/lib/jvm/java-17-amazon-corretto

# Set working directory
WORKDIR /build

# Copy everything to satisfy parent POM module requirements
COPY . .

# Build only the common-service and rest-example modules with Java 17 compatibility flags
ENV MAVEN_OPTS="--add-opens java.base/java.util=ALL-UNNAMED --add-opens java.base/java.lang.reflect=ALL-UNNAMED --add-opens java.base/java.text=ALL-UNNAMED --add-opens java.desktop/java.awt.font=ALL-UNNAMED"
RUN mvn clean install -pl common-service,rest-example -am -DskipTests

# Stage 2: Runtime with Tomcat
FROM public.ecr.aws/amazonlinux/amazonlinux:2023

# Install Java 17 runtime and create appuser
RUN dnf update -y && \
    dnf install -y java-17-amazon-corretto-headless shadow-utils tar gzip && \
    dnf clean all && \
    groupadd -r appuser && useradd -r -g appuser appuser

# Install Tomcat 9
ENV CATALINA_HOME=/opt/tomcat
ENV TOMCAT_VERSION=9.0.98

RUN mkdir -p ${CATALINA_HOME} && \
    curl -o /tmp/tomcat.tar.gz https://archive.apache.org/dist/tomcat/tomcat-9/v${TOMCAT_VERSION}/bin/apache-tomcat-${TOMCAT_VERSION}.tar.gz && \
    tar xzf /tmp/tomcat.tar.gz -C ${CATALINA_HOME} --strip-components=1 && \
    rm /tmp/tomcat.tar.gz && \
    rm -rf ${CATALINA_HOME}/webapps/* && \
    chown -R appuser:appuser ${CATALINA_HOME}

# Copy the WAR file from builder stage
COPY --from=builder --chown=appuser:appuser /build/rest-example/target/rest-example-1.0-SNAPSHOT.war ${CATALINA_HOME}/webapps/rest-example.war

# Switch to non-root user
USER appuser

# Expose Tomcat port
EXPOSE 8080

# Set working directory
WORKDIR ${CATALINA_HOME}

# Start Tomcat
CMD ["bin/catalina.sh", "run"]
