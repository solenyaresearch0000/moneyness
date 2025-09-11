# MCP Configuration Profiles

This directory contains MCP (Model Context Protocol) server configurations organized by development profiles.

## Files Overview

- **`master-config.json`** - Complete collection of all MCP servers (inactive by default)
- **`switch-profile.sh`** - Script to switch between different profiles
- **Profile configs** - Lightweight configs with only relevant servers for specific tasks

## Available Profiles

### 1. **aptos-frontend-profile.json**
For building frontend applications on Aptos blockchain:
- **Core Tools**: context7, memory-keeper, playwright, github
- **Web3 & Aptos**: Multi-chain Web3 support, Aptos NPM package management

### 2. **solana-frontend-profile.json** 
For building frontend applications on Solana:
- **Core Tools**: context7, memory-keeper, playwright, github
- **Web3 & Solana**: Multi-chain Web3 support, Solana blockchain interaction

### 3. **evm-frontend-profile.json**
For building frontend applications on EVM chains:
- **Core Tools**: context7, memory-keeper, playwright, github
- **Web3 & EVM**: Multi-chain Web3 support (Ethereum, Base, Arbitrum, etc)

### 4. **icp-frontend-profile.json**
For building frontend applications on Internet Computer:
- **Core Tools**: context7, memory-keeper, playwright, github
- **Web3**: Multi-chain Web3 support
- *Note: No verified ICP-specific MCP servers found in npm registry*

### 5. **master-config.json**
Complete collection with all available servers:
- All existing working servers (context7, memory-keeper, playwright, ssh-vps)
- Official MCP servers (filesystem, github, puppeteer, brave-search, postgres)
- Real Web3 MCP servers (solana-mcp, web3-strangelove, aptos-npm-mcp)
- Commented enterprise/experimental servers

## Usage

### Switch to a Profile
```bash
./switch-profile.sh aptos-frontend
./switch-profile.sh solana-frontend
./switch-profile.sh evm-frontend
./switch-profile.sh icp-frontend
./switch-profile.sh master
```

### List Available Profiles
```bash
./switch-profile.sh list
```

### Check Current Profile
```bash
./switch-profile.sh current
```

### Backup Current Config
```bash
./switch-profile.sh backup
```

### View Help
```bash
./switch-profile.sh help
```

## Available Servers

### ✅ Verified Working Servers
- **context7** - Up-to-date documentation and code examples
- **memory-keeper** - Context management and session tracking
- **playwright** - Cross-browser automation and testing
- **ssh-vps** - SSH server management and deployment

### ✅ Official MCP Servers (npm installable)
- **@modelcontextprotocol/server-filesystem** - File operations
- **@modelcontextprotocol/server-github** - GitHub integration
- **@modelcontextprotocol/server-puppeteer** - Browser automation
- **@modelcontextprotocol/server-brave-search** - Web search
- **@modelcontextprotocol/server-postgres** - Database integration

### ✅ Real Web3 MCP Servers
- **solana-mcp** - Solana blockchain interaction
- **@strangelove-ventures/web3-mcp** - Multi-chain Web3 support
- **@aptos-labs/aptos-npm-mcp** - Aptos package management

## Benefits

✅ **Memory Efficient** - Only load MCP servers you need  
✅ **Context Optimized** - Reduced AI context clutter  
✅ **Real Servers** - Only verified, npm-installable servers
✅ **Easy Switching** - One command to change entire toolset  
✅ **Backup Safety** - Automatic config backups before switching  

## Notes

- All servers are verified as installable via npm
- Profiles use only your existing working servers + real Web3 MCP servers
- Enterprise servers (Chainstack) require API keys and are commented out
- Restart Claude Desktop after switching profiles
- Backups are stored in `backups/` directory with timestamps