# Base images come from the pipeline (infra.yaml -> vault-operator, AVM Release Hub):
#   BUILDER_CONTAINER_IMAGE : golang (devops,base)
#   SRC_CONTAINER_IMAGE     : alpine (devops,base)
ARG BUILDER_CONTAINER_IMAGE=0
ARG SRC_CONTAINER_IMAGE=0

FROM --platform=$BUILDPLATFORM ${BUILDER_CONTAINER_IMAGE} AS builder

ARG TARGETOS
ARG TARGETARCH

WORKDIR /usr/local/src/vault-operator

ARG GOPROXY

# Pure-Go static binary; cross-compiles via GOOS/GOARCH (replaces the previous xx/clang toolchain).
ENV CGO_ENABLED=0

COPY go.* ./
RUN go mod download

COPY . .

RUN GOOS=${TARGETOS:-linux} GOARCH=${TARGETARCH:-amd64} go build -o /usr/local/bin/vault-operator ./cmd/


FROM ${SRC_CONTAINER_IMAGE}

ARG SRC_CONTAINER_IMAGE

# Pick up Alpine security updates newer than the base image (musl, zlib, openssl ...)
RUN apk upgrade --no-cache && \
    apk add --no-cache ca-certificates tzdata

COPY --from=builder /usr/local/bin/vault-operator /usr/local/bin/vault-operator

USER 65534

ENTRYPOINT ["vault-operator"]

LABEL org.opencontainers.image.baseImage="${SRC_CONTAINER_IMAGE}"
