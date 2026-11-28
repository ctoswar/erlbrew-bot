# Build stage: compile the Rust binary
FROM rust:1-bookworm AS builder

# Install build dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    pkg-config \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Copy Cargo files first for layer caching
COPY Cargo.toml Cargo.lock ./

# Copy source code
COPY src ./src

# Build in release mode
RUN cargo build --release

# Data directory for the SQLite database (bind-mounted in docker-compose).
# Pre-created here because the runtime image has no shell to mkdir with.
RUN mkdir -p /app/data

# ==========================
# Runtime stage
# ==========================
# Distroless: no shell, no package manager, no libc sources — just the
# runtime libraries (glibc, libgcc, OpenSSL) plus CA certificates.
FROM gcr.io/distroless/cc-debian12:latest

WORKDIR /app

# Copy the compiled binary from the builder stage
COPY --from=builder /app/target/release/erlbrew-bot /usr/local/bin/bot

# zlib: mysql_async links against the system libz (flate2/zlib), and the
# distroless image ships no zlib. Same Debian 12 build as the runtime image.
COPY --from=builder /usr/lib/x86_64-linux-gnu/libz.so.1 /usr/lib/x86_64-linux-gnu/libz.so.1

# Data directory for the SQLite database (bind-mounted in docker-compose)
COPY --from=builder --chown=1000:1000 /app/data /app/data

# Copy editable content (live-editable via bind-mount in docker-compose)
COPY faq.yaml knowledge.md ./

# Expose the port
EXPOSE 8000

# Health check
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=2 \
    CMD ["/usr/local/bin/bot", "--health-check"]

# Run the bot
CMD ["/usr/local/bin/bot"]
