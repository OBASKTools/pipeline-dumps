FROM python:3.6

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

# This is appended to all ROBOT commands. It basically filters out all lines in stdout that match the grep.

ENV PATH "/opt/OBASK/:/opt/OBASK/shacl/bin:$PATH"

RUN pip3 install wheel requests psycopg2 pandas base36 PyYAML

# python:3.6 is based on Debian 11 (bullseye), which is end-of-life: its packages
# (including security updates) now only exist on archive.debian.org, and
# security.debian.org returns 404 for them. Point apt there before installing.
RUN sed -i -e 's|http://deb.debian.org/debian-security|http://archive.debian.org/debian-security|g' \
           -e 's|http://security.debian.org/debian-security|http://archive.debian.org/debian-security|g' \
           -e 's|http://deb.debian.org/debian|http://archive.debian.org/debian|g' \
           /etc/apt/sources.list && \
    (apt-get -qq -o Acquire::Check-Valid-Until=false update || apt-get -qq -o Acquire::Check-Valid-Until=false update) && \
    apt-get -qq -y install git curl wget default-jdk pigz maven libpq-dev python-dev tree gawk

RUN mkdir $WORKSPACE
RUN mkdir $CONF_BASE

###### ROBOT ######
ENV ROBOT v1.7.2
ENV ROBOT_ARGS -Xmx20G
ARG ROBOT_JAR=https://github.com/ontodev/robot/releases/download/$ROBOT/robot.jar
ENV ROBOT_JAR ${ROBOT_JAR}
RUN wget $ROBOT_JAR -O $WORKSPACE/robot.jar && \
    wget https://raw.githubusercontent.com/ontodev/robot/$ROBOT/bin/robot -O $WORKSPACE/robot && \
    chmod +x $WORKSPACE/robot && chmod +x $WORKSPACE/robot.jar

###### SHACL ######
ENV SHACL_VERSION 1.3.2
ARG SHACL_ZIP=https://repo1.maven.org/maven2/org/topbraid/shacl/$SHACL_VERSION/shacl-$SHACL_VERSION-bin.zip
ENV SHACL_ZIP ${SHACL_ZIP}
RUN wget $SHACL_ZIP -O $WORKSPACE/shacl.zip && \
    unzip $WORKSPACE/shacl.zip -d $WORKSPACE && \
    mv $WORKSPACE/shacl-$SHACL_VERSION $WORKSPACE/shacl && \
    rm $WORKSPACE/shacl.zip && chmod +x $WORKSPACE/shacl/bin/shaclvalidate.sh && chmod +x $WORKSPACE/shacl/bin/shaclinfer.sh

###### Copy pipeline files ########
ENV STDOUT_FILTER=\|\ \{\ grep\ -v\ \'OWLRDFConsumer\\\|InvalidReferenceViolation\\\|RDFParserRegistry\'\ \|\|\ true\;\ \}
ENV INFER_ANNOTATE_RELATION=http://n2o.neo/property/nodeLabel
ENV UNIQUE_FACETS_ANNOTATION=http://n2o.neo/property/uniqueFacets
COPY process.sh $WORKSPACE/process.sh
COPY dumps.Makefile $WORKSPACE/Makefile
RUN chmod +x $WORKSPACE/process.sh
# COPY obask*.txt $WORKSPACE/
COPY /scripts $WORKSPACE/scripts

# owl2neo4jcsv.jar comes from a neo4j2owl release, pinned by URL and sha256. It replaces the
# older scripts/owl2neo4jcsv.jar. To try another jar, pass --build-arg NEO4J2OWL_JAR_URL=<url>
# and either its NEO4J2OWL_JAR_SHA256 or an empty one to skip the check. An empty URL keeps
# scripts/owl2neo4jcsv.jar.
ARG NEO4J2OWL_JAR_URL="https://github.com/OBASKTools/neo4j2owl/releases/download/2.1.0/owl2neo4jcsv.jar"
ARG NEO4J2OWL_JAR_SHA256="c3c784e6554cf232e85c9b2f6b7aa98b3fb7d255d6657baf832cf7347195eddf"
RUN if [ -n "$NEO4J2OWL_JAR_URL" ]; then \
      wget -q "$NEO4J2OWL_JAR_URL" -O $WORKSPACE/scripts/owl2neo4jcsv.jar && \
      if [ -n "$NEO4J2OWL_JAR_SHA256" ]; then \
        echo "$NEO4J2OWL_JAR_SHA256  $WORKSPACE/scripts/owl2neo4jcsv.jar" | sha256sum -c - ; \
      fi && \
      unzip -p $WORKSPACE/scripts/owl2neo4jcsv.jar META-INF/MANIFEST.MF | grep -q N2OImporterRunner; \
    fi
# COPY /shacl $WORKSPACE/shacl
# COPY /shex $WORKSPACE/shex
# COPY /test.ttl $WORKSPACE/

CMD ["/opt/OBASK/process.sh"]
