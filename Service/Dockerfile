# Built from the root of the repository, because the rules are the app's own files:
# docker build -f Service/Dockerfile .
FROM swift:6.3-noble AS build
WORKDIR /src/Service
COPY Service/Package.swift Service/Package.resolved ./
RUN swift package resolve
COPY Sources/Egg/Pan.swift Sources/Egg/Trace.swift Sources/Egg/Share.swift /src/Sources/Egg/
COPY Service/Sources ./Sources
# Not every core: this gets built on a computer that has other work.
RUN swift build -c release --static-swift-stdlib -j 6 && cp "$(swift build -c release --show-bin-path)/Service" /service

FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl tzdata && rm -rf /var/lib/apt/lists/*
COPY --from=build /service /service
USER 10001:10001
EXPOSE 8080
CMD ["/service"]
