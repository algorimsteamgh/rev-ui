# ---- Build stage ----
FROM eclipse-temurin:21-jdk AS build
WORKDIR /workspace

# Copy Gradle wrapper & settings first (better layer caching)
COPY gradlew gradlew
COPY gradle gradle
RUN chmod +x gradlew

# Copy the whole repo
COPY . .

# Expect a module path like services/platform-initializer
ARG MODULE_PATH
# Build the bootable jar for just that module
RUN ./gradlew :${MODULE_PATH//\//:}:clean :${MODULE_PATH//\//:}:bootJar -x test

# ---- Runtime stage ----
FROM eclipse-temurin:21-jre
WORKDIR /app

# Copy the produced jar (pick the first *.jar in the module's build/libs)
ARG MODULE_PATH
RUN mkdir -p /tmp/libs
COPY --from=build /workspace/${MODULE_PATH}/build/libs/*.jar /tmp/libs/
RUN cp /tmp/libs/*.jar /app/app.jar

ENV JAVA_OPTS=""
EXPOSE 8080
ENTRYPOINT ["sh","-c","java $JAVA_OPTS -jar /app/app.jar"]

