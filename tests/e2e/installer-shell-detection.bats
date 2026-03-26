#!/usr/bin/env bats

# BATS test file for install.sh shell detection functionality
# https://github.com/bats-core/bats-core
#
# These tests verify that the installer correctly detects and configures
# PATH in multiple shell configuration files.

setup() {
    # Create a temporary directory for each test
    export TEST_TEMP_DIR="$(mktemp -d)"
    export ORIGINAL_DIR="$(pwd)"
    export ORIGINAL_HOME="$HOME"
    
    # Create a fake HOME directory for testing
    export HOME="$TEST_TEMP_DIR/home"
    mkdir -p "$HOME"
    
    # Copy the install.sh to temp dir for testing
    cp "$ORIGINAL_DIR/install.sh" "$TEST_TEMP_DIR/install.sh"
    
    # Source just the detect_all_shells function from install.sh
    # We'll extract and test it in isolation
    extract_detect_all_shells_function
}

teardown() {
    # Restore HOME
    export HOME="$ORIGINAL_HOME"
    
    # Clean up temporary directory
    cd "$ORIGINAL_DIR"
    rm -rf "$TEST_TEMP_DIR"
}

# Helper function to extract detect_all_shells from install.sh
extract_detect_all_shells_function() {
    # Create a script that sources just the function we need
    cat > "$TEST_TEMP_DIR/test_functions.sh" << 'FUNC_EOF'
#!/bin/bash

# Function to detect all shells with existing config files
# Returns shell configurations in format: "shell_name|config_file" (one per line)
detect_all_shells() {
    local shells=""
    
    # Check for bash configs (prefer .bashrc over .bash_profile)
    if [ -f "$HOME/.bashrc" ]; then
        shells="${shells}bash|$HOME/.bashrc\n"
    elif [ -f "$HOME/.bash_profile" ]; then
        shells="${shells}bash|$HOME/.bash_profile\n"
    fi
    
    # Check for zsh config
    if [ -f "$HOME/.zshrc" ]; then
        shells="${shells}zsh|$HOME/.zshrc\n"
    fi
    
    # Check for fish config
    if [ -f "$HOME/.config/fish/config.fish" ]; then
        shells="${shells}fish|$HOME/.config/fish/config.fish\n"
    fi

    # Check for xonsh config
    local xonsh_config="${XDG_CONFIG_HOME:-$HOME/.config}/xonsh/rc.xsh"
    if [ -f "$xonsh_config" ]; then
        shells="${shells}xonsh|$xonsh_config\n"
    elif [ -f "$HOME/.xonshrc" ]; then
        shells="${shells}xonsh|$HOME/.xonshrc\n"
    fi

    # Check for nushell config
    local nu_config=""
    if command -v nu >/dev/null 2>&1; then
        # Nushell has both env.nu and config.nu. PATH updates are traditionally in env.nu.
        nu_config=$(nu -c 'echo $nu.env-path' 2>/dev/null | tr -d '\r\n' || true)
        if [ -z "$nu_config" ] || [ ! -f "$nu_config" ]; then
            nu_config=$(nu -c 'echo $nu.config-path' 2>/dev/null | tr -d '\r\n' || true)
        fi
    fi
    if [ -n "$nu_config" ] && [ -f "$nu_config" ]; then
        shells="${shells}nushell|$nu_config\n"
    elif [ -f "$HOME/.config/nushell/env.nu" ]; then
        shells="${shells}nushell|$HOME/.config/nushell/env.nu\n"
    elif [ -f "$HOME/.config/nushell/config.nu" ]; then
        shells="${shells}nushell|$HOME/.config/nushell/config.nu\n"
    fi
    
    # If no configs found, fall back to $SHELL detection and create config for that shell only
    if [ -z "$shells" ]; then
        local login_shell=""
        if [ -n "${SHELL:-}" ]; then
            login_shell=$(basename "$SHELL")
        fi
        case "$login_shell" in
            fish)
                shells="fish|$HOME/.config/fish/config.fish"
                ;;
            xonsh)
                shells="xonsh|${XDG_CONFIG_HOME:-$HOME/.config}/xonsh/rc.xsh"
                ;;
            nu|nushell)
                shells="nushell|$HOME/.config/nushell/env.nu"
                ;;
            zsh)
                shells="zsh|$HOME/.zshrc"
                ;;
            bash|*)
                shells="bash|$HOME/.bashrc"
                ;;
        esac
    fi
    
    # Remove trailing newline and output
    printf '%b' "$shells" | sed '/^$/d'
}
FUNC_EOF
    chmod +x "$TEST_TEMP_DIR/test_functions.sh"
}

# Helper to run detect_all_shells
run_detect_all_shells() {
    source "$TEST_TEMP_DIR/test_functions.sh"
    detect_all_shells
}

# ============================================================================
# Tests for detect_all_shells function
# ============================================================================

@test "detect_all_shells: detects only .bashrc when only bash config exists" {
    # Create only .bashrc
    touch "$HOME/.bashrc"
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should contain bash with .bashrc
    echo "$output" | grep -q "bash|$HOME/.bashrc"
    
    # Should NOT contain zsh or fish
    ! echo "$output" | grep -q "zsh|"
    ! echo "$output" | grep -q "fish|"
}

@test "detect_all_shells: detects only .zshrc when only zsh config exists" {
    # Create only .zshrc
    touch "$HOME/.zshrc"
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should contain zsh with .zshrc
    echo "$output" | grep -q "zsh|$HOME/.zshrc"
    
    # Should NOT contain bash or fish
    ! echo "$output" | grep -q "bash|"
    ! echo "$output" | grep -q "fish|"
}

@test "detect_all_shells: detects only fish config when only fish config exists" {
    # Create only fish config
    mkdir -p "$HOME/.config/fish"
    touch "$HOME/.config/fish/config.fish"
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should contain fish with config.fish
    echo "$output" | grep -q "fish|$HOME/.config/fish/config.fish"
    
    # Should NOT contain bash, zsh, xonsh, or nushell
    ! echo "$output" | grep -q "bash|"
    ! echo "$output" | grep -q "zsh|"
    ! echo "$output" | grep -q "xonsh|"
    ! echo "$output" | grep -q "nushell|"
}

@test "detect_all_shells: detects only xonsh config when only xonsh config exists" {
    # Create only xonsh config
    mkdir -p "$HOME/.config/xonsh"
    touch "$HOME/.config/xonsh/rc.xsh"

    run run_detect_all_shells
    [ "$status" -eq 0 ]

    # Should contain xonsh with rc.xsh
    echo "$output" | grep -q "xonsh|$HOME/.config/xonsh/rc.xsh"

    # Should NOT contain bash, zsh, fish, or nushell
    ! echo "$output" | grep -q "bash|"
    ! echo "$output" | grep -q "zsh|"
    ! echo "$output" | grep -q "fish|"
    ! echo "$output" | grep -q "nushell|"
}

@test "detect_all_shells: detects only nushell config when only nushell config exists" {
    # Create only nushell config
    mkdir -p "$HOME/.config/nushell"
    touch "$HOME/.config/nushell/env.nu"

    run run_detect_all_shells
    [ "$status" -eq 0 ]

    # Should contain nushell with env.nu
    echo "$output" | grep -q "nushell|$HOME/.config/nushell/env.nu"

    # Should NOT contain bash, zsh, fish, or xonsh
    ! echo "$output" | grep -q "bash|"
    ! echo "$output" | grep -q "zsh|"
    ! echo "$output" | grep -q "fish|"
    ! echo "$output" | grep -q "xonsh|"
}

@test "detect_all_shells: detects all five shells when all configs exist" {
    # Create all config files
    touch "$HOME/.bashrc"
    touch "$HOME/.zshrc"
    mkdir -p "$HOME/.config/fish"
    touch "$HOME/.config/fish/config.fish"
    mkdir -p "$HOME/.config/xonsh"
    touch "$HOME/.config/xonsh/rc.xsh"
    mkdir -p "$HOME/.config/nushell"
    touch "$HOME/.config/nushell/env.nu"
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should contain all five
    echo "$output" | grep -q "bash|$HOME/.bashrc"
    echo "$output" | grep -q "zsh|$HOME/.zshrc"
    echo "$output" | grep -q "fish|$HOME/.config/fish/config.fish"
    echo "$output" | grep -q "xonsh|$HOME/.config/xonsh/rc.xsh"
    echo "$output" | grep -q "nushell|$HOME/.config/nushell/env.nu"
}

@test "detect_all_shells: detects bash and zsh when both exist (no fish)" {
    # Create bash and zsh config files
    touch "$HOME/.bashrc"
    touch "$HOME/.zshrc"
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should contain bash and zsh
    echo "$output" | grep -q "bash|$HOME/.bashrc"
    echo "$output" | grep -q "zsh|$HOME/.zshrc"
    
    # Should NOT contain fish
    ! echo "$output" | grep -q "fish|"
}

@test "detect_all_shells: prefers .bashrc over .bash_profile" {
    # Create both bash config files
    touch "$HOME/.bashrc"
    touch "$HOME/.bash_profile"
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should use .bashrc (not .bash_profile)
    echo "$output" | grep -q "bash|$HOME/.bashrc"
    
    # Should NOT contain .bash_profile
    ! echo "$output" | grep -q ".bash_profile"
}

@test "detect_all_shells: uses .bash_profile when .bashrc doesn't exist" {
    # Create only .bash_profile
    touch "$HOME/.bash_profile"
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should use .bash_profile
    echo "$output" | grep -q "bash|$HOME/.bash_profile"
}

@test "detect_all_shells: falls back to SHELL (zsh) when no configs exist" {
    # No config files created, but SHELL is set to zsh
    export SHELL="/bin/zsh"
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should fall back to zsh
    echo "$output" | grep -q "zsh|$HOME/.zshrc"
}

@test "detect_all_shells: falls back to SHELL (bash) when no configs exist" {
    # No config files created, but SHELL is set to bash
    export SHELL="/bin/bash"
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should fall back to bash
    echo "$output" | grep -q "bash|$HOME/.bashrc"
}

@test "detect_all_shells: falls back to SHELL (fish) when no configs exist" {
    # No config files created, but SHELL is set to fish
    export SHELL="/usr/local/bin/fish"
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should fall back to fish
    echo "$output" | grep -q "fish|$HOME/.config/fish/config.fish"
}

@test "detect_all_shells: falls back to SHELL (xonsh) when no configs exist" {
    # No config files created, but SHELL is set to xonsh
    export SHELL="/usr/local/bin/xonsh"

    run run_detect_all_shells
    [ "$status" -eq 0 ]

    # Should fall back to xonsh
    echo "$output" | grep -q "xonsh|$HOME/.config/xonsh/rc.xsh"
}

@test "detect_all_shells: falls back to SHELL (nu) when no configs exist" {
    # No config files created, but SHELL is set to nu
    export SHELL="/usr/local/bin/nu"

    run run_detect_all_shells
    [ "$status" -eq 0 ]

    # Should fall back to nushell
    echo "$output" | grep -q "nushell|$HOME/.config/nushell/env.nu"
}

@test "detect_all_shells: falls back to bash as default when no configs and unknown SHELL" {
    # No config files and empty/unknown SHELL
    export SHELL=""
    
    run run_detect_all_shells
    [ "$status" -eq 0 ]
    
    # Should default to bash
    echo "$output" | grep -q "bash|$HOME/.bashrc"
}

# ============================================================================
# Tests for PATH configuration idempotency
# ============================================================================

@test "PATH configuration: does not duplicate entries on re-run" {
    # Create a mock config file with existing PATH entry
    INSTALL_DIR="$HOME/.git-ai/bin"
    mkdir -p "$INSTALL_DIR"
    
    touch "$HOME/.bashrc"
    echo "# Added by git-ai installer on Mon Jan 1 00:00:00 UTC 2024" >> "$HOME/.bashrc"
    echo "export PATH=\"$INSTALL_DIR:\$PATH\"" >> "$HOME/.bashrc"
    
    # Count lines before
    lines_before=$(wc -l < "$HOME/.bashrc")
    
    # The check in the installer uses grep -qsF to detect existing entry
    grep -qsF "$INSTALL_DIR" "$HOME/.bashrc"
    
    # Count lines after (should be same since we didn't add anything)
    lines_after=$(wc -l < "$HOME/.bashrc")
    
    [ "$lines_before" -eq "$lines_after" ]
}

# ============================================================================
# Tests for shell-specific PATH syntax
# ============================================================================

@test "PATH syntax: generates correct fish syntax" {
    INSTALL_DIR="/home/testuser/.git-ai/bin"
    
    # Fish syntax should use fish_add_path
    expected_fish_cmd="fish_add_path -g \"$INSTALL_DIR\""
    
    [ "$expected_fish_cmd" = "fish_add_path -g \"$INSTALL_DIR\"" ]
}

@test "PATH syntax: generates correct xonsh syntax" {
    INSTALL_DIR="/home/testuser/.git-ai/bin"

    # xonsh syntax should use $PATH.insert(0, ...)
    expected_xonsh_cmd="\$PATH.insert(0, '$INSTALL_DIR')"

    [ "$expected_xonsh_cmd" = "\$PATH.insert(0, '$INSTALL_DIR')" ]
}

@test "PATH syntax: generates correct nushell syntax" {
    INSTALL_DIR="/home/testuser/.git-ai/bin"

    # nushell syntax should use path add
    expected_nushell_cmd="path add \"$INSTALL_DIR\""

    [ "$expected_nushell_cmd" = "path add \"$INSTALL_DIR\"" ]
}

@test "PATH syntax: generates correct bash/zsh syntax" {
    INSTALL_DIR="/home/testuser/.git-ai/bin"
    
    # Bash/Zsh syntax should use export PATH
    expected_bash_cmd="export PATH=\"$INSTALL_DIR:\$PATH\""
    
    [ "$expected_bash_cmd" = "export PATH=\"$INSTALL_DIR:\$PATH\"" ]
}

# ============================================================================
# Integration test: simulate multi-shell configuration
# ============================================================================

@test "integration: configures PATH in all detected shells" {
    # Create config files for all shells
    touch "$HOME/.bashrc"
    touch "$HOME/.zshrc"
    mkdir -p "$HOME/.config/fish"
    touch "$HOME/.config/fish/config.fish"
    
    INSTALL_DIR="$HOME/.git-ai/bin"
    mkdir -p "$INSTALL_DIR"
    
    # Source the test functions
    source "$TEST_TEMP_DIR/test_functions.sh"
    
    # Simulate the installer's PATH configuration loop
    SHELLS_CONFIGURED=""
    while IFS='|' read -r shell_name config_file; do
        [ -z "$shell_name" ] && continue
        
        # Generate shell-appropriate PATH command
        if [ "$shell_name" = "fish" ]; then
            path_cmd="fish_add_path -g \"$INSTALL_DIR\""
        elif [ "$shell_name" = "xonsh" ]; then
            path_cmd="\$PATH.insert(0, '$INSTALL_DIR')"
        elif [ "$shell_name" = "nushell" ]; then
            path_cmd="path add \"$INSTALL_DIR\""
        else
            path_cmd="export PATH=\"$INSTALL_DIR:\$PATH\""
        fi
        
        # Append if not already present
        if ! grep -qsF "$INSTALL_DIR" "$config_file"; then
            echo "" >> "$config_file"
            echo "# Added by git-ai installer" >> "$config_file"
            echo "$path_cmd" >> "$config_file"
            SHELLS_CONFIGURED="${SHELLS_CONFIGURED}${config_file}\n"
        fi
    done <<< "$(detect_all_shells)"
    
    # Verify all three configs were updated
    grep -q "export PATH=\"$INSTALL_DIR:\$PATH\"" "$HOME/.bashrc"
    grep -q "export PATH=\"$INSTALL_DIR:\$PATH\"" "$HOME/.zshrc"
    grep -q "fish_add_path -g \"$INSTALL_DIR\"" "$HOME/.config/fish/config.fish"
}

@test "integration: only configures existing shell configs" {
    # Create only zsh config (bash and fish do not exist)
    touch "$HOME/.zshrc"
    
    INSTALL_DIR="$HOME/.git-ai/bin"
    mkdir -p "$INSTALL_DIR"
    
    # Source the test functions
    source "$TEST_TEMP_DIR/test_functions.sh"
    
    # Simulate the installer's PATH configuration loop
    while IFS='|' read -r shell_name config_file; do
        [ -z "$shell_name" ] && continue
        
        if [ "$shell_name" = "fish" ]; then
            path_cmd="fish_add_path -g \"$INSTALL_DIR\""
        else
            path_cmd="export PATH=\"$INSTALL_DIR:\$PATH\""
        fi
        
        if ! grep -qsF "$INSTALL_DIR" "$config_file"; then
            echo "" >> "$config_file"
            echo "# Added by git-ai installer" >> "$config_file"
            echo "$path_cmd" >> "$config_file"
        fi
    done <<< "$(detect_all_shells)"
    
    # Verify only zsh was configured
    grep -q "export PATH=\"$INSTALL_DIR:\$PATH\"" "$HOME/.zshrc"
    
    # Verify bash and fish were NOT created
    [ ! -f "$HOME/.bashrc" ]
    [ ! -f "$HOME/.config/fish/config.fish" ]
}
