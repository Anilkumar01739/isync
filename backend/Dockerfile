# Stage 1: Build release binary
FROM rust:1.86-slim-bookworm AS builder
WORKDIR /app

# Cache dependencies first
COPY Cargo.toml Cargo.lock* ./
RUN mkdir src && echo "fn main() {}" > src/main.rs
RUN cargo build --release || true
RUN rm -rf src

# Build actual backend binary (force Cargo to recompile real main.rs)
COPY src ./src
RUN rm -f target/release/gk-cinema-backend target/release/deps/gk_cinema_backend* && touch src/main.rs && cargo build --release

# Stage 2: Minimal runtime image
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app

COPY --from=builder /app/target/release/gk-cinema-backend /usr/local/bin/gk-cinema-backend

ENV PORT=8080
ENV RUST_LOG=gk_cinema_backend=info
EXPOSE 8080

CMD ["/usr/local/bin/gk-cinema-backend"]
