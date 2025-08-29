# --- Stage 1: Build with your Gradle wrapper (exact repo version) ---
FROM eclipse-temurin:21-jdk AS build
WORKDIR /workspace

# Install Azure CLI because some subprojects probe `az` during configuration
RUN apt-get update && apt-get install -y curl ca-certificates apt-transport-https lsb-release gnupg \
 && curl -sL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor | tee /etc/apt/trusted.gpg.d/microsoft.gpg > /dev/null \
 && AZ_REPO=$(lsb_release -cs) && echo "deb [arch=amd64,arm64,armhf] https://packages.microsoft.com/repos/azure-cli/ $AZ_REPO main" | tee /etc/apt/sources.list.d/azure-cli.list \
 && apt-get update && apt-get install -y azure-cli \
 && rm -rf /var/lib/apt/lists/*

# Copy Gradle wrapper + catalog first (critical)
COPY gradlew settings.gradle* build.gradle* ./
COPY gradle/ gradle/
RUN chmod +x ./gradlew

# Lombok config so log field is generated as LOGGER (not 'log')
COPY lombok.config ./

# Project sources
COPY buildSrc/ buildSrc/
COPY commons/ commons/
COPY services/ services/
COPY utilities/ utilities/

# Build the selected module (pass SERVICE at build time)
ARG SERVICE=platform-initializer
ARG GRADLE_ARGS=""
RUN ./gradlew ":${SERVICE}:bootJar" -x test --no-daemon $GRADLE_ARGS

# ✅ Place the built JAR at a fixed path for the next stage
RUN JAR_FILE=$(find . -path "*/${SERVICE}/build/libs/*.jar" -maxdepth 6 -type f | head -n1) \
 && test -n "$JAR_FILE" \
 && cp "$JAR_FILE" /app.jar

# --- Stage 2: Runtime (slim JRE) ---
FROM eclipse-temurin:21-jre
RUN useradd -r -u 1001 spring
USER 1001
WORKDIR /app

# ✅ Copy the fixed-path jar from the build stage
COPY --from=build /app.jar /app/app.jar

EXPOSE 8080
ENV JAVA_OPTS="-XX:MaxRAMPercentage=75 -XX:+ExitOnOutOfMemoryError"
ENTRYPOINT ["sh","-c","java $JAVA_OPTS -jar /app/app.jar"]

