#!/bin/bash

# MCP Profile Switcher
# Usage: ./switch-profile.sh [profile-name]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_CONFIG_DIR="$HOME/.config/claude-desktop"
BACKUP_DIR="$SCRIPT_DIR/backups"

# Available profiles
PROFILES=("master" "aptos-frontend" "solana-frontend" "evm-frontend" "icp-frontend")

show_help() {
    echo "MCP Profile Switcher"
    echo ""
    echo "Usage: $0 [profile-name]"
    echo ""
    echo "Available profiles:"
    for profile in "${PROFILES[@]}"; do
        echo "  - $profile"
    done
    echo ""
    echo "Commands:"
    echo "  list     - Show available profiles"
    echo "  current  - Show current active profile"
    echo "  backup   - Backup current config"
    echo "  restore  - Restore from backup"
    echo ""
}

list_profiles() {
    echo "Available MCP profiles:"
    for profile in "${PROFILES[@]}"; do
        config_file="$SCRIPT_DIR/${profile}-profile.json"
        if [ "$profile" = "master" ]; then
            config_file="$SCRIPT_DIR/master-config.json"
        fi
        
        if [ -f "$config_file" ]; then
            echo "  ✅ $profile"
        else
            echo "  ❌ $profile (config missing)"
        fi
    done
}

show_current() {
    if [ -f "$CLAUDE_CONFIG_DIR/claude_desktop_config.json" ]; then
        echo "Current config found at: $CLAUDE_CONFIG_DIR/claude_desktop_config.json"
        
        # Try to determine which profile is active by comparing
        for profile in "${PROFILES[@]}"; do
            config_file="$SCRIPT_DIR/${profile}-profile.json"
            if [ "$profile" = "master" ]; then
                config_file="$SCRIPT_DIR/master-config.json"
            fi
            
            if [ -f "$config_file" ]; then
                if diff -q "$CLAUDE_CONFIG_DIR/claude_desktop_config.json" "$config_file" > /dev/null 2>&1; then
                    echo "Active profile: $profile"
                    return
                fi
            fi
        done
        
        echo "Active profile: custom (doesn't match any standard profile)"
    else
        echo "No Claude config found"
    fi
}

backup_current() {
    mkdir -p "$BACKUP_DIR"
    
    if [ -f "$CLAUDE_CONFIG_DIR/claude_desktop_config.json" ]; then
        timestamp=$(date +"%Y%m%d_%H%M%S")
        backup_file="$BACKUP_DIR/claude_desktop_config_$timestamp.json"
        cp "$CLAUDE_CONFIG_DIR/claude_desktop_config.json" "$backup_file"
        echo "Config backed up to: $backup_file"
    else
        echo "No config to backup"
    fi
}

restore_from_backup() {
    if [ -d "$BACKUP_DIR" ]; then
        echo "Available backups:"
        ls -la "$BACKUP_DIR"/*.json 2>/dev/null || echo "No backups found"
    else
        echo "No backup directory found"
    fi
}

switch_profile() {
    local profile="$1"
    
    # Validate profile
    if [[ ! " ${PROFILES[@]} " =~ " ${profile} " ]]; then
        echo "Error: Invalid profile '$profile'"
        echo "Run '$0 list' to see available profiles"
        exit 1
    fi
    
    # Determine config file path
    local config_file="$SCRIPT_DIR/${profile}-profile.json"
    if [ "$profile" = "master" ]; then
        config_file="$SCRIPT_DIR/master-config.json"
    fi
    
    # Check if config file exists
    if [ ! -f "$config_file" ]; then
        echo "Error: Config file not found: $config_file"
        exit 1
    fi
    
    # Create Claude config directory if it doesn't exist
    mkdir -p "$CLAUDE_CONFIG_DIR"
    
    # Backup current config if it exists
    if [ -f "$CLAUDE_CONFIG_DIR/claude_desktop_config.json" ]; then
        backup_current
    fi
    
    # Copy new profile
    cp "$config_file" "$CLAUDE_CONFIG_DIR/claude_desktop_config.json"
    
    echo "✅ Switched to profile: $profile"
    echo "📝 Config file: $config_file"
    echo "🔄 Restart Claude Desktop to apply changes"
    
    # Show active servers
    echo ""
    echo "Active MCP servers:"
    grep '"description":' "$config_file" | sed 's/.*"description": "//; s/".*//' | while read -r desc; do
        echo "  • $desc"
    done
}

# Main script logic
case "${1:-}" in
    "help"|"-h"|"--help")
        show_help
        ;;
    "list"|"ls")
        list_profiles
        ;;
    "current"|"status")
        show_current
        ;;
    "backup")
        backup_current
        ;;
    "restore")
        restore_from_backup
        ;;
    "")
        show_help
        ;;
    *)
        switch_profile "$1"
        ;;
esac