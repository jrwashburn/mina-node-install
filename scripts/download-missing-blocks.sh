#!/bin/bash
# lifted from https://github.com/MinaProtocol/mina/blob/master/src/app/rosetta/download-missing-blocks.sh

O1BLOCKS_BUCKET=mina_network_block_data
JKWH1_BLOCKS_BUCKET=$3
set -u

MINA_NETWORK=$2
# Postgres database connection string and related variables
PG_CONN=$1

function jq_parent_json() {
  jq -rs 'map(select(.metadata.parent_hash != null and .metadata.parent_height != null)) | "\(.[0].metadata.parent_height)-\(.[0].metadata.parent_hash).json"'
}
function jq_skip_parent_json() {
  jq -rs 'map(select(.metadata.parent_hash != null and .metadata.parent_height != null)) | "\(.[1].metadata.parent_height)-\(.[1].metadata.parent_hash).json"'
}

function jq_parent_hash() {
  jq -rs 'map(select(.metadata.parent_hash != null and .metadata.parent_height != null)) | .[0].metadata.parent_hash'
}

function populate_db() {
  echo "Attempting to populate archive db with $2"
  mina-archive-blocks --precomputed --archive-uri "$1" "$2" | jq -rs '"[BOOTSTRAP] Populated database with block: \(.[-1].message)"'
  rm "$2"
}

# The primary bucket is private. gsutil reads it with the service account the mina daemon
# activates for block uploads, which gcloud stores per user.
function download_block() {
  local block=$1
  if gsutil -q cp "gs://${JKWH1_BLOCKS_BUCKET}/${block}" "$block"; then
    echo "Block $block downloaded from $JKWH1_BLOCKS_BUCKET"
    return 0
  fi
  echo "Block $block not available from $JKWH1_BLOCKS_BUCKET, trying $O1BLOCKS_BUCKET"
  if curl -sSf -o "$block" "https://storage.googleapis.com/${O1BLOCKS_BUCKET}/${block}"; then
    echo "Block $block downloaded from $O1BLOCKS_BUCKET"
    return 0
  fi
  echo "Block $block not found in either bucket"
  exit 1
}

HASH='map(select(.metadata.parent_hash != null and .metadata.parent_height != null)) | .[0].metadata.parent_hash'
# Bootstrap finds every missing state hash in the database and imports them from the o1labs bucket of .json blocks
function bootstrap() {
  echo "[BOOTSTRAP] Restoring blocks individually from ${JKWH1_BLOCKS_BUCKET}..."

  until [[ "$PARENT" == "null" ]] ; do
    PARENT_FILE="${MINA_NETWORK}-$(mina-missing-blocks-auditor --archive-uri $PG_CONN | jq_parent_json)"
    echo "[BOOTSTRAP] next block is $PARENT_FILE"; date
    download_block "${PARENT_FILE}"
    populate_db "$PG_CONN" "$PARENT_FILE"
    echo "[BOOTSTRAP] loaded $PARENT_FILE"; date
    NEXT="$(mina-missing-blocks-auditor --archive-uri $PG_CONN | jq_parent_hash)"
    [[ "$NEXT" == "$PARENT" ]] && echo "[BOOTSTRAP] import of $PARENT_FILE failed" && exit 1
    PARENT="$NEXT"
  done

  echo "[BOOTSTRAP] Top 10 blocks in bootstrapped archiveDB:"
  psql "${PG_CONN}" -c "SELECT state_hash,height FROM blocks ORDER BY height DESC LIMIT 10"
  echo "[BOOTSTRAP] This rosetta node is synced with no missing blocks back to genesis!"
}

# Wait until there is a block missing
PARENT=null
while true; do # Test once every 5 minutes forever
  PARENT="$(mina-missing-blocks-auditor --archive-uri $PG_CONN | jq_parent_hash)"
  echo Result from missing blocks auditor: $PARENT
  [[ "$PARENT" == "null" ]] && echo ran mina-missing-blocks-auditor and found no missing blocks.
  [[ "$PARENT" != "null" ]] && echo "[BOOSTRAP] Some blocks are missing, moving to recovery logic... starting with $PARENT" && bootstrap
  echo "Sleeping for 2 minutes - will check again."
  sleep 120
done
echo "[BOOTSTRAP] This rosetta node is synced with no missing blocks back to genesis!"