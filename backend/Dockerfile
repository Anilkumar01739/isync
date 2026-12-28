# Stage 1: Build release binary
FROM rust:slim-bookworm AS builder
WORKDIR /app

COPY Cargo.toml Cargo.lock ./
COPY src ./src
RUN cargo build --release

# Stage 2: Minimal runtime image
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app

COPY --from=builder /app/target/release/gk-cinema-backend /usr/local/bin/gk-cinema-backend

ENV PORT=8080
ENV RUST_LOG=gk_cinema_backend=info
EXPOSE 8080

CMD ["/usr/local/bin/gk-cinema-backend"]
