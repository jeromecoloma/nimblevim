# A clean Debian machine with only what the README asks for, and Neovim's own release build.
FROM debian:trixie-slim

ARG NVIM_VERSION=0.11.6
ARG NVIM_SHA256_ARM64=8ddc0c101846145e830b17bbca50782ca9307eee4fab539d9e2ddaf8793c06f1
ARG NVIM_SHA256_X86_64=2fc90b962327f73a78afbfb8203fd19db8db9cdf4ee5e2bef84704339add89cc

# The README's Debian and Ubuntu install line, package for package (tests/docs.lua checks), with the
# recommended packages apt adds for a user.
RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y \
    git build-essential curl unzip ripgrep fd-find \
    nodejs npm php-cli php-xml composer python3 python3-venv \
  && rm -rf /var/lib/apt/lists/*

# For the test itself, not Nimble Vim: tmux runs the real start.
RUN apt-get update \
  && apt-get install -y --no-install-recommends tmux \
  && rm -rf /var/lib/apt/lists/*

RUN set -eu; \
  case "$(uname -m)" in \
    aarch64|arm64) arch=arm64; sum="$NVIM_SHA256_ARM64" ;; \
    x86_64|amd64) arch=x86_64; sum="$NVIM_SHA256_X86_64" ;; \
    *) echo "no Neovim release for $(uname -m)" >&2; exit 1 ;; \
  esac; \
  curl -fsSL -o /tmp/nvim.tar.gz \
    "https://github.com/neovim/neovim/releases/download/v${NVIM_VERSION}/nvim-linux-${arch}.tar.gz"; \
  echo "$sum  /tmp/nvim.tar.gz" | sha256sum -c -; \
  tar -xzf /tmp/nvim.tar.gz -C /opt; \
  ln -s "/opt/nvim-linux-${arch}/bin/nvim" /usr/local/bin/nvim; \
  rm /tmp/nvim.tar.gz; \
  nvim --version | head -1

ENV LANG=C.UTF-8 LC_ALL=C.UTF-8 TERM=xterm-256color COLORTERM=truecolor
RUN useradd --create-home --shell /bin/bash dev
USER dev
WORKDIR /home/dev
