#!/usr/bin/env bash
set -euo pipefail

# --- config ---
ACR_NAME="${ACR_NAME:-devrevinciacrdemo}"     # must be lowercase for docker auth
NS="${NS:-revinci-platform}"
TAG="${TAG:-$(date +%Y%m%d-%H%M%S)}"
GRADLE_ARGS="${GRADLE_ARGS:--Pci=true -PskipDocker=true -PskipAzChecks=true}"

# ensure lowercase ACR for docker
ACR_NAME_LC="$(echo "$ACR_NAME" | tr '[:upper:]' '[:lower:]')"
if [ "$ACR_NAME" != "$ACR_NAME_LC" ]; then
  echo "Warning: ACR_NAME contains uppercase. Using lowercase for docker: $ACR_NAME_LC"
fi
ACR_SERVER="${ACR_NAME_LC}.azurecr.io"

# sanity: gradlew
if [ ! -x ./gradlew ]; then
  echo "gradlew not found or not executable. Run: chmod +x ./gradlew" >&2
  exit 1
fi

echo "Discovering Gradle projects..."
PROJECTS_RAW="$(./gradlew projects --console=plain | grep -o "Project ':[^']*'")"
# Turn into newline-separated project names without the leading "Project ':" and trailing "'"
ALL_PROJECTS="$(printf "%s\n" "$PROJECTS_RAW" | sed "s/Project ':\(.*\)'/\1/" | sort -u)"

# filter to runnable services (have bootJar)
echo "Checking which projects expose :bootJar ..."
SERVICES=""
while IFS= read -r P; do
  [ -z "$P" ] && continue
  if ./gradlew -q ":${P}:tasks" --all | grep -qE '^bootJar[[:space:]]'; then
    SERVICES="${SERVICES}
${P}"
  fi
done <<EOF
$ALL_PROJECTS
EOF

# trim leading newline
SERVICES="$(echo "$SERVICES" | sed '/^$/d')"

if [ -z "$SERVICES" ]; then
  echo "No services with bootJar found. Aborting." >&2
  exit 2
fi

echo ""
echo "✅ Services to build:"
printf ' - %s\n' $SERVICES
echo ""

echo "Logging into ACR: ${ACR_NAME_LC}"
az acr login --name "$ACR_NAME_LC" >/dev/null

# build & push each service
for SVC in $SERVICES; do
  IMAGE="${ACR_SERVER}/${NS}/${SVC}:${TAG}"
  echo ""
  echo "🚀 Building ${SVC} -> ${IMAGE}"
  docker build \
    --build-arg SERVICE="$SVC" \
    --build-arg GRADLE_ARGS="$GRADLE_ARGS" \
    -t "$IMAGE" .

  echo "📦 Pushing ${IMAGE}"
  docker push "$IMAGE"
done

echo ""
echo "🎉 Done. Built & pushed $(printf '%s\n' $SERVICES | wc -l | tr -d ' ') images with tag: ${TAG}"
echo "Registry: ${ACR_SERVER}"
echo "Namespace: ${NS}"

