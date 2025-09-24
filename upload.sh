# TFE Token must be set before running this script
TFE_HOST="https://decent-sturgeon.matthew-albert.sbx.hashidemos.io"
TFE_ORG="test"
PROVIDER="aws"
PROVIDER_VERSION="6.14.1"
SUPPORTED_ARCHITECTURES=("linux_amd64" "windows_amd64" "darwin_arm64")
GPG_KEY_ID="34365D9472D7468F"

# Source for provider binaries to upload to Private Registry
SOURCE_REPO="https://releases.hashicorp.com"

if [ ! -d "providers/${PROVIDER}/${PROVIDER_VERSION}" ]; then
    mkdir -p "providers/${PROVIDER}/${PROVIDER_VERSION}"
fi

# Pull binaries from source
for ARCH in "${SUPPORTED_ARCHITECTURES[@]}"; do
    curl -s "${SOURCE_REPO}/terraform-provider-${PROVIDER}/${PROVIDER_VERSION}/terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_${ARCH}.zip" > providers/${PROVIDER}/${PROVIDER_VERSION}/terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_${ARCH}.zip
done

# Pull SHASUMS and SHASUMS_SIG
curl -s "${SOURCE_REPO}/terraform-provider-${PROVIDER}/${PROVIDER_VERSION}/terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_SHA256SUMS" > providers/${PROVIDER}/${PROVIDER_VERSION}/terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_SHA256SUMS
curl -s "${SOURCE_REPO}/terraform-provider-${PROVIDER}/${PROVIDER_VERSION}/terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_SHA256SUMS.sig" > providers/${PROVIDER}/${PROVIDER_VERSION}/terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_SHA256SUMS.sig

# Create Provider
RESPONSE=$(curl -H "Authorization: Bearer ${TFE_TOKEN}" -H "Content-Type: application/vnd.api+json" --request POST "${TFE_HOST}/api/v2/organizations/${TFE_ORG}/registry-providers" --data "{\"data\": {\"type\": \"registry-providers\", \"attributes\": {\"name\": \"${PROVIDER}\", \"namespace\": \"${TFE_ORG}\", \"registry-name\": \"private\"}}}")

# Create Provider Version
RESPONSE=$(curl -H "Authorization: Bearer ${TFE_TOKEN}" -H "Content-Type: application/vnd.api+json" --request POST "${TFE_HOST}/api/v2/organizations/${TFE_ORG}/registry-providers/private/${TFE_ORG}/${PROVIDER}/versions" --data "{\"data\": {\"type\": \"registry-provider-versions\", \"attributes\": {\"version\": \"${PROVIDER_VERSION}\", \"key-id\": \"${GPG_KEY_ID}\", \"protocols\": [\"5.0\"]}}}")

# Retrieve SHASUMS and SHASUM_SIG upload links
SHASUMS_UPLOAD_LINK=$(echo "$RESPONSE" | jq -r '.data.links."shasums-upload"')
SHASUMS_SIG_UPLOAD_LINK=$(echo "$RESPONSE" | jq -r '.data.links."shasums-sig-upload"')

# Upload SHASUMS and SHASUM_SIG
curl -T providers/${PROVIDER}/${PROVIDER_VERSION}/terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_SHA256SUMS "${SHASUMS_UPLOAD_LINK}"
curl -T providers/${PROVIDER}/${PROVIDER_VERSION}/terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_SHA256SUMS.sig "${SHASUMS_SIG_UPLOAD_LINK}"

# Create Provider Platform
for ARCH in "${SUPPORTED_ARCHITECTURES[@]}"; do
    PLATFORM="${ARCH%%_*}"
    ARCHITECTURE="${ARCH##*_}"
    SHASUM=$(cat "providers/${PROVIDER}/${PROVIDER_VERSION}/terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_SHA256SUMS" | grep "terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_${ARCH}.zip" | awk '{print $1}') 
    
    RESPONSE=$(curl -H "Authorization: Bearer ${TFE_TOKEN}" -H "Content-Type: application/vnd.api+json" --request POST "${TFE_HOST}/api/v2/organizations/${TFE_ORG}/registry-providers/private/${TFE_ORG}/${PROVIDER}/versions/${PROVIDER_VERSION}/platforms" --data "{\"data\": {\"type\": \"registry-provider-version-platforms\", \"attributes\": {\"os\": \"${PLATFORM}\", \"arch\": \"${ARCHITECTURE}\", \"shasum\": \"${SHASUM}\", \"filename\": \"terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_${ARCH}.zip\"}}}")
    PROVIDER_BINARY_UPLOAD_LINK=$(echo $RESPONSE | jq -r '.data.links."provider-binary-upload"')
    
    # Upload Provider Binary 
    curl -T "providers/${PROVIDER}/${PROVIDER_VERSION}/terraform-provider-${PROVIDER}_${PROVIDER_VERSION}_${ARCH}.zip" "${PROVIDER_BINARY_UPLOAD_LINK}"
done
