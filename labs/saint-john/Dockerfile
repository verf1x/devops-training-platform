FROM alpine:3.22

RUN adduser -D learner
COPY --chmod=755 prepare-lab.sh log-writer.sh check.sh /usr/local/bin/

ENTRYPOINT ["/usr/local/bin/prepare-lab.sh"]
