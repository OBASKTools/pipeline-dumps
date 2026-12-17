# syntax=docker/dockerfile:1

# A Java 21 runtime (JRE only, no compiler) copied into a slim Python image. The old
# image was python:3.6 (full Debian 11, end-of-life) with default-jdk, maven, the
# Python/PostgreSQL build headers and SHACL, none of which the dumps step uses.
ARG PYTHON_IMAGE=python:3.13-slim-trixie
ARG JRE_IMAGE=eclipse-temurin:21-jre-noble

FROM ${JRE_IMAGE} AS jre

FROM ${PYTHON_IMAGE}

COPY --from=jre /opt/java/openjdk /opt/java/openjdk
ENV JAVA_HOME=/opt/java/openjdk

VOLUME /logs
VOLUME /out

# from compose args
ARG CONF_REPO
ARG CONF_BRANCH

ENV CONF_BASE=/opt/conf_base
ENV CONF_DIR=${CONF_BASE}/config/dumps

ENV WORKSPACE=/opt/OBASK
ENV VALIDATE=true
ENV VALIDATESHEX=true
ENV VALIDATESHACL=true

ENV PATH="/opt/OBASK/:/opt/java/openjdk/bin:${PATH}"

# Run-time tools only: make runs dumps.Makefile, curl queries the triplestore, and
# unzip reads the owl2neo4jcsv.jar version for the log.
RUN apt-get -qq update && \
    apt-get -qq -y install --no-install-recommends ca-certificates curl wget make unzip && \
    rm -rf /var/lib/apt/lists/*

# obographs-solr.py needs PyYAML.
RUN pip install --no-cache-dir PyYAML

RUN mkdir -p $WORKSPACE/scripts $CONF_BASE

###### ROBOT ######
# Pinned by version and sha256. To try another release, pass --build-arg ROBOT_VERSION=...
# with its ROBOT_JAR_SHA256 (or an empty one to skip the check).
ARG ROBOT_VERSION=v1.9.11
ARG ROBOT_JAR_SHA256=53cd275c8e4c0dad1fc2c1c34174876795cd7d6b6926e1444adcbb0cb3c7ab26
ENV ROBOT_VERSION=${ROBOT_VERSION}
ENV ROBOT_ARGS=-Xmx20G
RUN wget -q https://github.com/ontodev/robot/releases/download/$ROBOT_VERSION/robot.jar -O $WORKSPACE/robot.jar && \
    if [ -n "$ROBOT_JAR_SHA256" ]; then echo "$ROBOT_JAR_SHA256  $WORKSPACE/robot.jar" | sha256sum -c - ; fi && \
    wget -q https://raw.githubusercontent.com/ontodev/robot/$ROBOT_VERSION/bin/robot -O $WORKSPACE/robot && \
    chmod +x $WORKSPACE/robot && \
    robot --version

# owl2neo4jcsv.jar comes from a neo4j2owl release, pinned by URL and sha256. To try
# another jar, pass --build-arg NEO4J2OWL_JAR_URL=<url> and either its
# NEO4J2OWL_JAR_SHA256 or an empty one to skip the check. (scripts/owl2neo4jcsv.jar in
# the repository is no longer copied into the image; see .dockerignore.)
ARG NEO4J2OWL_JAR_URL="https://github.com/OBASKTools/neo4j2owl/releases/download/2.1.3/owl2neo4jcsv.jar"
ARG NEO4J2OWL_JAR_SHA256="879c508de6a0187abf73a5f377d7cc038955fcfcdf0679a2f3e5862dc227bdcb"
RUN wget -q "$NEO4J2OWL_JAR_URL" -O $WORKSPACE/scripts/owl2neo4jcsv.jar && \
    if [ -n "$NEO4J2OWL_JAR_SHA256" ]; then \
      echo "$NEO4J2OWL_JAR_SHA256  $WORKSPACE/scripts/owl2neo4jcsv.jar" | sha256sum -c - ; \
    fi && \
    unzip -p $WORKSPACE/scripts/owl2neo4jcsv.jar META-INF/MANIFEST.MF | grep -q N2OImporterRunner

###### Copy pipeline files ########
# Last, so that a change to the scripts only rebuilds these layers.
# This is appended to all ROBOT commands. It filters out all lines in stdout that match the grep.
ENV STDOUT_FILTER=\|\ \{\ grep\ -v\ \'OWLRDFConsumer\\\|InvalidReferenceViolation\\\|RDFParserRegistry\'\ \|\|\ true\;\ \}
ENV INFER_ANNOTATE_RELATION=http://n2o.neo/property/nodeLabel
ENV UNIQUE_FACETS_ANNOTATION=http://n2o.neo/property/uniqueFacets
COPY --chmod=755 process.sh $WORKSPACE/process.sh
COPY dumps.Makefile $WORKSPACE/Makefile
COPY scripts $WORKSPACE/scripts

CMD ["/opt/OBASK/process.sh"]
