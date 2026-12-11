# NoxOS Global Kabuk ve Terminal Yapılandırması
# Kullanıcı oturum açtığında modern araçları ve takma adları (aliases) aktif eder.

if [ -n "$PS1" ]; then
    # Modern Araç Takma Adları
    if command -v eza >/dev/null 2>&1; then
        alias ls='eza --icons --group-directories-first'
        alias ll='eza -lh --icons --group-directories-first'
        alias la='eza -lah --icons --group-directories-first'
    fi

    if command -v bat >/dev/null 2>&1; then
        alias cat='bat --paging=never'
    fi

    if command -v zoxide >/dev/null 2>&1; then
        eval "$(zoxide init bash)"
        alias cd='z'
    fi

    if command -v starship >/dev/null 2>&1; then
        eval "$(starship init bash)"
    fi

    # Terminal açılışında Fastfetch sistem bilgisi
    if command -v fastfetch >/dev/null 2>&1 && [ -z "$FASTFETCH_SHOWN" ]; then
        export FASTFETCH_SHOWN=1
        # Logoda tek geçişlik animasyon (hilal bir tur döner) (yalnız etkileşimli yerel terminal; NO_ANIM=1 ile kapanır).
        # "bash BETİK": fastfetch üst süreci "bash" görür ve terminali (kitty) doğru bulur; betik adıyla çağrılırsa "Term" yanlış çıkar.
        if command -v noxos-fastfetch >/dev/null 2>&1; then bash "$(command -v noxos-fastfetch)"; else fastfetch; fi
    fi
fi
