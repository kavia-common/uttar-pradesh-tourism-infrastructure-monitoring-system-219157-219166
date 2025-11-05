#!/usr/bin/env bash
set -euo pipefail
WS="/home/kavia/workspace/code-generation/uttar-pradesh-tourism-infrastructure-monitoring-system-219157-219166/upstdc_backend_spring"
sudo mkdir -p "$WS" && cd "$WS"
PKGS=()
# check Java >=17 (prefer headless JDK)
JAVA_OK=0
if command -v java >/dev/null 2>&1; then
  JAVA_BIN=$(readlink -f "$(command -v java)")
  JAVA_HOME_CAND=$(dirname "$(dirname "$JAVA_BIN")")
  JAVA_VER_STR=$(java -version 2>&1 | awk -F '"' '/version/ {print $2}' || true)
  JAVA_MAJOR=$(echo "${JAVA_VER_STR:-0}" | awk -F. '{print ($1=="1"? $2 : $1)}' || echo 0)
  if [ "${JAVA_MAJOR:-0}" -ge 17 ]; then JAVA_OK=1; fi
fi
if [ "$JAVA_OK" -ne 1 ]; then PKGS+=(openjdk-17-jdk-headless); fi
# check maven >=3.6
MVN_OK=0
if command -v mvn >/dev/null 2>&1; then
  MVN_VER=$(mvn -v 2>/dev/null | awk '/Apache Maven/ {print $3}' || true)
  if [ -n "$MVN_VER" ]; then
    MVN_MAJOR=$(echo "$MVN_VER" | awk -F. '{print $1}')
    MVN_MINOR=$(echo "$MVN_VER" | awk -F. '{print $2+0}')
    if [ "$MVN_MAJOR" -gt 3 ] || ( [ "$MVN_MAJOR" -eq 3 ] && [ "$MVN_MINOR" -ge 6 ] ); then MVN_OK=1; fi
  fi
fi
if [ "$MVN_OK" -ne 1 ]; then PKGS+=(maven); fi
# ensure unzip
if ! command -v unzip >/dev/null 2>&1; then PKGS+=(unzip); fi
if [ ${#PKGS[@]} -gt 0 ]; then
  sudo apt-get update -q && sudo DEBIAN_FRONTEND=noninteractive apt-get install -yq "${PKGS[@]}" >/dev/null
fi
# recompute computed paths
if command -v java >/dev/null 2>&1; then
  JAVA_BIN=$(readlink -f "$(command -v java)")
  JAVA_HOME_COMPUTED=$(dirname "$(dirname "$JAVA_BIN")")
else
  echo "java not found after install" >&2; exit 2
fi
MAVEN_HOME_COMPUTED=""
if command -v mvn >/dev/null 2>&1; then
  MVN_BIN=$(readlink -f "$(command -v mvn)")
  MAVEN_HOME_COMPUTED=$(dirname "$(dirname "$MVN_BIN")")
fi
# write persistent env via tee so variable expansions occur literally in file
sudo mkdir -p /etc/profile.d
sudo tee /etc/profile.d/spring_env.sh >/dev/null <<'EOF'
# Spring dev environment variables (generated)
export JAVA_HOME="${JAVA_HOME_COMPUTED}"
$( [ -n "${MAVEN_HOME_COMPUTED}" ] && echo "export MAVEN_HOME=\"${MAVEN_HOME_COMPUTED}\"" || true )
export SPRING_PROFILES_ACTIVE=dev
# add tool bins to existing PATH
export PATH="${JAVA_HOME_COMPUTED}/bin${MAVEN_HOME_COMPUTED:+:${MAVEN_HOME_COMPUTED}/bin}:$PATH"
EOF
# set permissions
sudo chmod 644 /etc/profile.d/spring_env.sh
# Source for current session — also export computed vars explicitly
# shellcheck disable=SC1091
source /etc/profile.d/spring_env.sh || true
# If variables used in heredoc weren't expanded (because we used single-quote heredoc), set them here
export JAVA_HOME="${JAVA_HOME_COMPUTED}"
[ -n "${MAVEN_HOME_COMPUTED}" ] && export MAVEN_HOME="${MAVEN_HOME_COMPUTED}"
# verify
if ! java -version >/dev/null 2>&1; then echo "java not usable" >&2; exit 3; fi
if ! mvn -v >/dev/null 2>&1; then echo "mvn not usable" >&2; exit 4; fi
# record detected env
echo "JAVA_HOME=$JAVA_HOME" > "$WS/.env_detected" || true
[ -n "${MAVEN_HOME:-}" ] && echo "MAVEN_HOME=$MAVEN_HOME" >> "$WS/.env_detected" || true
