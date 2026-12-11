FROM golang:1.21-alpine AS builder
WORKDIR /app
COPY go.mod ./
COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -o /nestclean-server ./cmd/nestclean-server

FROM alpine:3.20
RUN apk add --no-cache ca-certificates tzdata
WORKDIR /srv/nestclean
COPY --from=builder /nestclean-server /usr/local/bin/nestclean-server
COPY data/playbooks.json /srv/nestclean/data/playbooks.json
VOLUME ["/srv/nestclean/state"]
EXPOSE 8787
ENTRYPOINT ["/usr/local/bin/nestclean-server", "serve", "--addr", ":8787", "--data-dir", "/srv/nestclean/state", "--playbooks", "/srv/nestclean/data/playbooks.json"]
