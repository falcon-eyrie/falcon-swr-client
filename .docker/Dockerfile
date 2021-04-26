FROM vibbioinfocore/rust-node-ci:elm

USER root
RUN mkdir -p /client-source
RUN chown node:node /client-source
RUN mkdir -p /home/vibbioinfocore/client-source

USER vibbioinfocore
COPY . /home/vibbioinfocore/client-source
COPY ./.docker/build.sh /home/vibbioinfocore/client-source
ENV PATH /home/vibbioinfocore/.cargo/bin:${PATH}

RUN sudo chown -R vibbioinfocore:vibbioinfocore /home/vibbioinfocore/client-source

# Dependencies
RUN sudo apt install -y libzmq3-dev

WORKDIR /home/vibbioinfocore/client-source