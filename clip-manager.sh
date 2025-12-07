#!/usr/bin/env bash

# Video Clip Manager
# Manages and organizes video clips with tagging and duplicate detection

set -e

# Path to the project root directory
ROOT_DIR="$(git rev-parse --show-toplevel)"

# Configuration
BASE_DIR="$ROOT_DIR/bf6-clip-manager"
WORKING_DIR="$BASE_DIR/working"
STORAGE_DIR="$BASE_DIR/storage"
STATE_DIR="$BASE_DIR/.clip-manager"
CONFIG_FILE="$STATE_DIR/config.json"
PROCESSED_FILE="$STATE_DIR/processed.json"
DESCRIPTIONS_FILE="$STATE_DIR/descriptions.txt"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Initialize directory structure and config files
init() {
  echo "Initializing clip manager..."

  # Create directories
  mkdir -p "$WORKING_DIR"/{james,al,brian,john,steve}
  mkdir -p "$STORAGE_DIR"
  mkdir -p "$STATE_DIR"

  # Check for config.json and prompt user to download if missing
  if [[ ! -f "$CONFIG_FILE" ]]; then
    echo -e "${RED}Error: config.json not found!${NC}"
    echo
    echo "Please download the config file from Google Drive:"
    echo -e "${BLUE}https://drive.google.com/file/d/1S6ivve7dOmWjWR5Y-6e-TzdxBWERLwhU/view?usp=sharing${NC}"
    echo
    echo "Save it to: $CONFIG_FILE"
    echo
    echo "Note: You must have been granted access to this file."
    exit 1
  fi

  # Create processed.json if it doesn't exist
  if [[ ! -f "$PROCESSED_FILE" ]]; then
    echo '{"clips":[]}' > "$PROCESSED_FILE"
  fi

  # Create descriptions.txt if it doesn't exist
  touch "$DESCRIPTIONS_FILE"

  echo -e "${GREEN}✓ Initialization complete${NC}"
}

# Calculate hash of first and last 10MB of a file
hash_file_parts() {
  local file="$1"
  local filesize=$(stat -f%z "$file")
  local chunk_size=$((10 * 1024 * 1024)) # 10MB

  # Hash first 10MB (or entire file if smaller)
  local hash_start=$(head -c "$chunk_size" "$file" | shasum -a 256 | cut -d' ' -f1)

  # Hash last 10MB (or skip if file is too small)
  local hash_end=""
  if [[ $filesize -gt $chunk_size ]]; then
    hash_end=$(tail -c "$chunk_size" "$file" | shasum -a 256 | cut -d' ' -f1)
  else
    hash_end="$hash_start" # Use same hash if file is small
  fi

  echo "${hash_start}:${hash_end}"
}

# Delete a file (either to trash or permanently based on config)
delete_file() {
  local file="$1"
  local permanent_delete=$(jq -r '.settings.permanent_delete // false' "$CONFIG_FILE")

  if [[ "$permanent_delete" == "true" ]]; then
    # Permanent delete
    rm -f "$file"
    echo -e "${YELLOW}🗑️  Permanently deleted: $(basename "$file")${NC}"
  else
    # Move to trash using macOS osascript
    osascript -e "tell application \"Finder\" to delete POSIX file \"$file\"" 2>/dev/null
    if [[ $? -eq 0 ]]; then
      echo -e "${YELLOW}🗑️  Moved to Trash: $(basename "$file")${NC}"
    else
      # Fallback if osascript fails
      echo -e "${RED}Warning: Could not move to Trash, deleting permanently${NC}"
      rm -f "$file"
    fi
  fi
}

# Check if clip is a duplicate
check_duplicate() {
  local hashes="$1"
  local hash_start=$(echo "$hashes" | cut -d':' -f1)
  local hash_end=$(echo "$hashes" | cut -d':' -f2)

  # Check against processed clips
  local matches=$(jq -r --arg hs "$hash_start" --arg he "$hash_end" \
    '.clips[] | select(.hash_start == $hs and .hash_end == $he) | .filename + "|" + .original_path' \
    "$PROCESSED_FILE")

  if [[ -n "$matches" ]]; then
    echo "$matches"
    return 0
  fi
  return 1
}

# Get creation date from file
get_file_date() {
  local file="$1"
  # Get file creation date and format as YYYYMMDD
  stat -f "%SB" -t "%Y%m%d" "$file"
}

# Calculate days ago from a date
days_ago() {
  local date="$1"
  if [[ "$date" == "null" ]] || [[ -z "$date" ]]; then
    echo "never"
    return
  fi

  local date_seconds=$(date -j -f "%Y-%m-%d" "$date" "+%s" 2>/dev/null || echo "0")
  local now_seconds=$(date "+%s")
  local diff_days=$(( (now_seconds - date_seconds) / 86400 ))

  echo "$diff_days days ago"
}

# Show startup summary
show_startup_summary() {
  echo -e "\n${BLUE}=== Video Clip Manager ===${NC}\n"

  local creators=$(jq -r '.creators | keys[]' "$CONFIG_FILE")

  for creator in $creators; do
    local last=$(jq -r --arg c "$creator" '.creators[$c].last_processed' "$CONFIG_FILE")
    local url=$(jq -r --arg c "$creator" '.creators[$c].url' "$CONFIG_FILE")
    local ago=$(days_ago "$last")

    if [[ "$last" == "null" ]]; then
      echo -e "${YELLOW}$creator:${NC} Never processed"
    else
      echo -e "${YELLOW}$creator:${NC} Last processed $last ($ago)"
    fi
    echo -e "    ${BLUE}$url${NC}"
    echo
  done

  echo "Opening Finder windows for all creator folders..."
  for creator in $creators; do
    open "$WORKING_DIR/$creator"
  done

  echo
}

# Get attribute with autocomplete
get_attribute() {
  local attr_name="$1"
  local attr_key="$2"
  local existing_array=($(jq -r --arg k "$attr_key" '.[$k][]' "$CONFIG_FILE"))

  # For categories (which have many options), display them in a formatted list
  if [[ "$attr_key" == "categories" ]]; then
    echo -e "\n${BLUE}Available categories:${NC}"
    # Display in columns for readability
    printf '%s\n' "${existing_array[@]}" | column -c 80
    echo
  fi

  # Build inline list for types (fewer options) or as reference
  local existing=$(printf '%s/' "${existing_array[@]}")
  existing="${existing%/}"  # Remove trailing slash

  while true; do
    # Show simplified prompt for categories since list is displayed above
    if [[ "$attr_key" == "categories" ]]; then
      echo -ne "${GREEN}> $attr_name${NC} (from list above, or 'new'): "
    else
      echo -ne "${GREEN}> $attr_name${NC} (${existing} or 'new'): "
    fi

    read -r value
    value=$(echo "$value" | tr '[:upper:]' '[:lower:]' | xargs)  # Lowercase and trim

    if [[ -z "$value" ]]; then
      echo -e "${RED}Value cannot be empty${NC}"
      continue
    fi

    # Check if it's a new value
    local is_existing=$(jq -r --arg k "$attr_key" --arg v "$value" \
      '.[$k] | map(select(. == $v)) | length' "$CONFIG_FILE")

    if [[ "$is_existing" == "0" ]]; then
      # New value - ask for confirmation
      echo -ne "${YELLOW}Add new $attr_name '$value'? (y/n): ${NC}"
      read -r confirm
      if [[ "$confirm" =~ ^[Yy] ]]; then
        # Add to config
        jq --arg k "$attr_key" --arg v "$value" \
          '.[$k] += [$v]' "$CONFIG_FILE" > "$CONFIG_FILE.tmp"
        mv "$CONFIG_FILE.tmp" "$CONFIG_FILE"
        echo -e "${GREEN}✓ Added '$value' to $attr_key${NC}"
      else
        continue
      fi
    fi

    echo "$value"
    return 0
  done
}

# Get description
get_description() {
  while true; do
    echo -ne "${GREEN}> Short description${NC}: "
    read -r desc
    desc=$(echo "$desc" | xargs) # Trim whitespace

    if [[ -z "$desc" ]]; then
      echo -e "${RED}Description cannot be empty${NC}"
      continue
    fi

    echo "$desc"
    return 0
  done
}

# Process a single clip
process_clip() {
  local file="$1"
  local creator="$2"
  local filename=$(basename "$file")

  echo -e "\n${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${YELLOW}Processing:${NC} $filename"
  echo -e "${YELLOW}Creator:${NC} $creator"
  echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"

  # Check for duplicates
  local hashes=$(hash_file_parts "$file")
  if duplicate_info=$(check_duplicate "$hashes"); then
    local dup_filename=$(echo "$duplicate_info" | cut -d'|' -f1)
    local dup_path=$(echo "$duplicate_info" | cut -d'|' -f2)
    echo -e "${RED}⚠ WARNING: Possible duplicate detected!${NC}"
    echo -e "Previous file: ${YELLOW}$dup_filename${NC}"
    echo -e "Location: ${YELLOW}$dup_path${NC}"
    echo -ne "\n${YELLOW}Continue processing anyway? (y/n): ${NC}"
    read -r override
    if [[ ! "$override" =~ ^[Yy] ]]; then
      echo "Skipping..."
      return 0
    fi
  fi

  # Play the clip
  echo "▶ Playing clip..."
  open "$file"
  sleep 1 # Give it a moment to open

  # Get attributes
  local type=$(get_attribute "Type" "types")
  local category=$(get_attribute "Category" "categories")
  local description=$(get_description)

  # Get file date
  local file_date=$(get_file_date "$file")

  # Open in LosslessCut
  echo -e "\n${BLUE}Opening in LosslessCut...${NC}"
  echo "Trim the clip and export (it will add '_trimmed' to filename)"
  echo "Press Enter when done..."
  open -a LosslessCut "$file"
  read -r

  # Look for trimmed file
  local dir=$(dirname "$file")
  local base="${filename%.*}"
  local ext="${filename##*.}"
  local trimmed_file="$dir/${base}_trimmed.$ext"

  local final_source="$file"
  if [[ -f "$trimmed_file" ]]; then
    echo -e "${GREEN}✓ Found trimmed file${NC}"
    final_source="$trimmed_file"
  else
    echo -e "${YELLOW}No trimmed file found, using original${NC}"
  fi

  # Build final filename
  local final_filename="${creator}_${type}_${category}_${file_date}.${ext}"
  local final_path="$STORAGE_DIR/$final_filename"

  # Check if destination exists (add counter if needed)
  local counter=1
  while [[ -f "$final_path" ]]; do
    final_filename="${creator}_${type}_${category}_${file_date}_${counter}.${ext}"
    final_path="$STORAGE_DIR/$final_filename"
    ((counter++))
  done

  # Move to storage
  mv "$final_source" "$final_path"

  # Clean up original files from working directory
  if [[ "$final_source" == "$trimmed_file" ]]; then
    # We used the trimmed version, so delete the original
    delete_file "$file"
  else
    # We used the original file directly (no trimming)
    # The file has been moved to storage, so nothing left to clean up
    echo -e "${GREEN}✓ No cleanup needed (file was moved, not trimmed)${NC}"
  fi

  # If trimming created additional LosslessCut temp files, clean those up too
  # LosslessCut may create files with -converted suffix
  local dir=$(dirname "$file")
  local base="${filename%.*}"
  local converted_file="$dir/${base}-converted.$ext"
  if [[ -f "$converted_file" ]]; then
    delete_file "$converted_file"
  fi

  # Add to processed.json
  local hash_start=$(echo "$hashes" | cut -d':' -f1)
  local hash_end=$(echo "$hashes" | cut -d':' -f2)
  local today=$(date "+%Y-%m-%d")

  jq --arg fn "$final_filename" \
    --arg hs "$hash_start" \
    --arg he "$hash_end" \
    --arg cr "$creator" \
    --arg tp "$type" \
    --arg ct "$category" \
    --arg dt "$file_date" \
    --arg op "$file" \
    --arg pd "$today" \
    '.clips += [{
      filename: $fn,
      hash_start: $hs,
      hash_end: $he,
      creator: $cr,
      type: $tp,
      category: $ct,
      date: $dt,
      original_path: $op,
      processed_date: $pd
    }]' "$PROCESSED_FILE" > "$PROCESSED_FILE.tmp"
  mv "$PROCESSED_FILE.tmp" "$PROCESSED_FILE"

  # Add description
  echo "$final_filename: $description" >> "$DESCRIPTIONS_FILE"

  # Update creator's last processed date
  jq --arg cr "$creator" --arg dt "$file_date" \
    '.creators[$cr].last_processed = $dt' "$CONFIG_FILE" > "$CONFIG_FILE.tmp"
  mv "$CONFIG_FILE.tmp" "$CONFIG_FILE"

  echo -e "\n${GREEN}✓ Moved to storage/$final_filename${NC}"
}

# Main processing loop
process_all_clips() {
  local creators=$(jq -r '.creators | keys[]' "$CONFIG_FILE")
  local total_processed=0

  for creator in $creators; do
    local creator_dir="$WORKING_DIR/$creator"

    # Find all video files (common extensions)
    local files=$(find "$creator_dir" -maxdepth 1 -type f \
      \( -iname "*.mp4" -o -iname "*.mov" -o -iname "*.avi" -o \
        -iname "*.mkv" -o -iname "*.m4v" -o -iname "*.wmv" \) \
      2>/dev/null || true)

    if [[ -z "$files" ]]; then
      continue
    fi

    while IFS= read -r file; do
      process_clip "$file" "$creator"
      ((total_processed++))
    done <<< "$files"
  done

  if [[ $total_processed -eq 0 ]]; then
    echo -e "\n${YELLOW}No clips found to process${NC}"
  else
    echo -e "\n${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${GREEN}✓ Processing complete! Processed $total_processed clip(s)${NC}"
    echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  fi
}

# Validate storage directory accessibility
validate_storage() {
  # Check if storage directory exists
  if [[ ! -e "$STORAGE_DIR" ]]; then
    echo -e "${RED}Error: Storage directory does not exist: $STORAGE_DIR${NC}"
    echo "Please create it or create a symlink to your external drive."
    exit 1
  fi

  # Check if it's a symlink
  if [[ -L "$STORAGE_DIR" ]]; then
    local target=$(readlink "$STORAGE_DIR")
    echo -e "${BLUE}Storage is a symlink to: $target${NC}"

    # Check if the symlink target is accessible
    if [[ ! -d "$STORAGE_DIR" ]]; then
      echo -e "${RED}Error: Storage symlink target is not accessible!${NC}"
      echo "Is your external drive connected?"
      exit 1
    fi
  fi

  # Try to write a test file to verify write access
  local test_file="$STORAGE_DIR/.write_test_$$"
  if ! touch "$test_file" 2>/dev/null; then
    echo -e "${RED}Error: Cannot write to storage directory: $STORAGE_DIR${NC}"
    echo "Check permissions or drive availability."
    exit 1
  fi
  rm -f "$test_file"

  echo -e "${GREEN}✓ Storage directory is accessible${NC}"
}

# Main execution
main() {
  # Initialize if needed
  if [[ ! -d "$STATE_DIR" ]]; then
    init
  fi

  # Validate storage accessibility
  validate_storage

  # Check for permanent delete warning
  local permanent_delete=$(jq -r '.settings.permanent_delete // false' "$CONFIG_FILE")
  if [[ "$permanent_delete" == "true" ]]; then
    echo -e "\n${RED}⚠️  WARNING: PERMANENT DELETE ENABLED ⚠️${NC}"
    echo -e "${YELLOW}Original video files will be permanently deleted after processing.${NC}"
    echo -e "${YELLOW}They will NOT be sent to the Trash/Recycle Bin.${NC}"
    echo -ne "\n${RED}Type 'DELETE' to confirm you understand: ${NC}"
    read -r confirm
    if [[ "$confirm" != "DELETE" ]]; then
      echo "Aborting for safety."
      exit 1
    fi
    echo
  fi

  # Show startup summary
  show_startup_summary

  # Confirm ready to process
  echo -ne "${GREEN}Ready to process clips? (y/n): ${NC}"
  read -r ready

  if [[ ! "$ready" =~ ^[Yy] ]]; then
    echo "Exiting..."
    exit 0
  fi

  # Process all clips
  process_all_clips
}

# Run main
main
