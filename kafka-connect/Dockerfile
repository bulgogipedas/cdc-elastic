FROM debezium/connect:2.4

USER root

ARG ES_SINK_VERSION=14.1.6
ARG ES_SINK_PLUGIN_DIR=/kafka/connect/confluentinc-kafka-connect-elasticsearch

RUN microdnf install -y curl unzip && microdnf clean all

RUN set -eux; \
    mkdir -p /tmp/es-sink "${ES_SINK_PLUGIN_DIR}"; \
    (curl -fSL \
      "https://hub-downloads.confluent.io/api/plugins/confluentinc/kafka-connect-elasticsearch/versions/${ES_SINK_VERSION}/confluentinc-kafka-connect-elasticsearch-${ES_SINK_VERSION}.zip" \
      -o /tmp/es-sink/plugin.zip || \
     curl -fSL \
      "https://hub-downloads.confluent.io/api/plugins/confluentinc/kafka-connect-elasticsearch/versions/${ES_SINK_VERSION}/confluentinc-kafka-connect-elasticsearch-${ES_SINK_VERSION}.zip" \
      -o /tmp/es-sink/plugin.zip); \
    unzip -q /tmp/es-sink/plugin.zip -d /tmp/es-sink; \
    cp -R /tmp/es-sink/confluentinc-kafka-connect-elasticsearch-"${ES_SINK_VERSION}"/* "${ES_SINK_PLUGIN_DIR}/"; \
    rm -rf /tmp/es-sink

USER kafka
