# BF6 Clip Manager

A bash-based utility for organizing and managing video clips with tagging, duplicate detection, and easy searching.

## Features

- 📁 Automatic organization by creator using subfolder structure
- 🔍 Duplicate detection using file hashing (first & last 10MB)
- 🏷️ Flexible tagging system (creator, type, category, date)
- ✂️ LosslessCut integration for trimming clips
- 📝 Searchable descriptions
- 🔗 Quick links to download sources
- 📊 Processing history tracking

## Installation

1. **Install jq (if not already installed):**
   ```bash
   brew install jq
   ```

2. **Install LosslessCut:**
   - Download from: https://github.com/mifi/lossless-cut/releases
   - Or install via Homebrew: `brew install --cask losslesscut`

3. **Run the installation script:**
   ```bash
   chmod +x install.sh
   ./install.sh
   ```

4. **Download the config file:**
   - Get it from: https://drive.google.com/file/d/1S6ivve7dOmWjWR5Y-6e-TzdxBWERLwhU/view?usp=sharing
   - (Note: You must have been granted access to this file)
   - Save it to: `<git-root>/bf6-clip-manager/.clip-manager/config.json`

## Directory Structure

The script uses git to determine the project root and creates the following structure:

```
<git-root>/
└── bf6-clip-manager/
    ├── working/
    │   ├── james/
    │   ├── al/
    │   ├── brian/
    │   ├── john/
    │   └── steve/
    ├── storage/           # Can be a symlink to external drive
    └── .clip-manager/
        ├── config.json       # Downloaded from Google Drive
        ├── processed.json    # Auto-generated
        └── descriptions.txt  # Auto-generated
```

**Important:**
- Make sure to add `bf6-clip-manager/` to your `.gitignore` to keep clips and working files out of source control.
- The `storage/` directory can be a symlink to an external drive. The script will validate that it's accessible before processing.

### Using External Storage

To store processed clips on an external drive:

1. Create a folder on your external drive (e.g., `/Volumes/MyDrive/bf6-clips/`)
2. Create a symlink:
   ```bash
   ln -s /Volumes/MyDrive/bf6-clips bf6-clip-manager/storage
   ```
3. The script will check if the external drive is accessible and fail gracefully if not

## Usage

### Basic Workflow

1. **Download new clips** into the appropriate creator subfolder in `bf6-clip-manager/working/`
   - For example: Drop John's clips into `bf6-clip-manager/working/john/`

2. **Run the script:**
   ```bash
   ./clip-manager.sh
   ```

3. **Review the startup summary** which shows:
   - Last processed date for each creator
   - Quick links to download new clips
   - Auto-opens Finder windows for all creator folders

4. **Process each clip:**
   - Clip plays automatically in QuickTime
   - Select type (skilled/unskilled/funny)
   - Category list displayed (sniper, rpg, hammer, unusual, tank, heli, etc.)
   - Add a short description
   - Trim in LosslessCut (exports with `_trimmed` suffix)
   - Confirm when done

5. **Clips are automatically:**
   - Renamed: `creator_type_category_YYYYMMDD.ext`
   - Moved to: `bf6-clip-manager/storage/`
   - Logged in processing history
   - Added to searchable descriptions

### Example Session

```
=== Video Clip Manager ===

james:  Last processed 2025-12-28 (25 days ago)
        https://1drv.ms/f/c/b59850a1040d558b/...
al:     Never processed
        https://drive.google.com/drive/folders/...

Opening Finder windows for all creator folders...

Ready to process clips? (y/n): y

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Processing: awesome_snipe.mp4
Creator: james
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

▶ Playing clip...
> Type (skilled/unskilled/funny or 'new'): skilled

Available categories:
sniper          rpg             hammer          unusual
tank            heli            suprise-motherfucker    takedown
smooth-brained  medic           intelligent

> Category (from list above, or 'new'): sniper
> Short description: 360 noscope from across map

Opening in LosslessCut...
Trim the clip and export (it will add '_trimmed' to filename)
Press Enter when done...

✓ Found trimmed file
✓ Moved to storage/james_skilled_sniper_20251228.mp4
```

## Adding New Tags

You can add new types or categories on-the-fly during processing:

```
Available categories:
sniper          rpg             hammer          unusual
tank            heli            suprise-motherfucker    takedown
smooth-brained  medic           intelligent

> Category (from list above, or 'new'): jet
Add new category 'jet'? (y/n): y
✓ Added 'jet' to categories
```

## File Cleanup & Deletion

The script automatically cleans up original video files after each clip is processed to minimize disk space usage during processing.

### Default Behavior (Trash/Recycle Bin)

By default, original video files are moved to the Trash/Recycle Bin after processing:

- ✓ Safer - files can be recovered if needed
- ✓ Good for testing and learning the workflow
- ⚠️ Uses more disk space temporarily

### Permanent Delete Mode

For users who want to save disk space and are confident in their workflow, you can enable permanent deletion in `config.json`:

```json
"settings": {
  "permanent_delete": true
}
```

**When enabled:**
- ⚠️ **Files are deleted immediately and cannot be recovered**
- Script requires typing "DELETE" at startup to confirm understanding
- Saves disk space during processing
- Only use this after you're comfortable with the workflow

**Files that get cleaned up:**
- Original imported video files (after trimming or moving to storage)
- LosslessCut temporary files (e.g., `-converted` files)
- Any other temporary files created during processing

## Searching Clips

### Search descriptions:
```bash
grep -i "noscope" bf6-clip-manager/.clip-manager/descriptions.txt
```

### Find clips by attribute:
```bash
# All sniper clips
ls bf6-clip-manager/storage/*_sniper_*.mp4

# All of James's skilled clips
ls bf6-clip-manager/storage/james_skilled_*.mp4

# All clips from December 2025
ls bf6-clip-manager/storage/*_202512*.mp4
```

### Search processed clips metadata:
```bash
jq '.clips[] | select(.type == "skilled")' bf6-clip-manager/.clip-manager/processed.json
```

## Duplicate Detection

The script hashes the first and last 10MB of each file. If a duplicate is detected:

```
⚠ WARNING: Possible duplicate detected!
Previous file: james_skilled_sniper_20251220.mp4
Location: /path/to/bf6-clip-manager/working/james/old_clip.mp4

Continue processing anyway? (y/n):
```

You can:
- Type `n` to skip the duplicate
- Type `y` to process it anyway (useful if it's a false positive)

## File Structure

### config.json
Stores creator information, URLs, known tags, and settings:
```json
{
  "creators": {
    "james": {
      "url": "https://...",
      "last_processed": "2025-12-28"
    }
  },
  "types": ["skilled", "unskilled", "funny"],
  "categories": ["sniper", "rpg", "hammer", "unusual", "tank", "heli", "suprise-motherfucker", "takedown", "smooth-brained", "medic", "intelligent"],
  "settings": {
    "permanent_delete": false
  }
}
```

**Settings:**
- `permanent_delete` (default: `false`): Controls how original video files are deleted after processing
  - `false`: Files are moved to Trash/Recycle Bin (safer, can be recovered)
  - `true`: Files are permanently deleted immediately (saves disk space, cannot be recovered)
  - When set to `true`, the script will require you to type "DELETE" to confirm you understand the risk

### processed.json
Complete history of all processed clips with metadata and hashes.

### descriptions.txt
Searchable line-by-line descriptions:
```
james_skilled_sniper_20251228.mp4: 360 noscope from across map
steve_unskilled_rpg_20251229.mp4: rocket backfired into wall
al_funny_tank_20251230.mp4: ran over teammate by accident
```

## Supported Video Formats

- .mp4
- .mov
- .avi
- .mkv
- .m4v
- .wmv

## Tips

1. **Batch Processing:** Drop all of one creator's clips into their folder before running the script
2. **Date Context:** The startup summary helps you know which date range to download from sources
3. **Quick Trim:** In LosslessCut, use the bracket keys `[` and `]` to set in/out points
4. **Backup:** The `.clip-manager` folder contains all your metadata - back it up occasionally!
5. **Git Integration:** The script uses `git rev-parse --show-toplevel` to find the project root, so make sure you're in a git repository
6. **External Storage:** Use a symlink for the storage directory to keep processed clips on an external drive and save local disk space
7. **Start Safe:** Keep `permanent_delete: false` until you're comfortable with the workflow, then switch to `true` to save disk space

## Troubleshooting

**"Not a git repository" error:**
- Make sure you're running the script from within a git repository
- Initialize git if needed: `git init`

**Config file not found:**
- Download config.json from the Google Drive URL (see Installation step 4)
- Make sure it's placed in the correct location: `<git-root>/bf6-clip-manager/.clip-manager/config.json`

**Storage directory not accessible:**
- If using a symlink to an external drive, make sure the drive is connected
- Check that the symlink target exists: `ls -la bf6-clip-manager/storage`
- Verify write permissions on the storage directory

**"Cannot write to storage directory" error:**
- Check if your external drive is mounted and accessible
- Verify you have write permissions: `touch bf6-clip-manager/storage/test && rm bf6-clip-manager/storage/test`
- If using an external drive, make sure it's not read-only

**LosslessCut doesn't open:**
- Make sure it's installed and in your Applications folder
- Try opening it manually first to ensure it's not blocked by macOS security

**Clips not found:**
- Make sure clips are directly in the creator subfolders (not in nested folders)
- Check that file extensions are supported

**Duplicate detection too sensitive:**
- This is expected for very similar clips
- You can always override the warning

**Script permission denied:**
- Run: `chmod +x clip-manager.sh`

## Advanced: Editing Creators

To add a new creator, edit `bf6-clip-manager/.clip-manager/config.json`:

```json
"newperson": {
  "url": "https://their-clip-source.com",
  "last_processed": null
}
```

Then create their folder:
```bash
mkdir bf6-clip-manager/working/newperson
```
