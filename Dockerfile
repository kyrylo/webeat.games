# syntax=docker/dockerfile:1
# check=error=true

# Ruby 4.1.0 does not yet have an official slim image. Build the verified
# upstream release separately so the production image excludes the compiler.
FROM debian:trixie-slim AS ruby-build
ARG RUBY_VERSION=4.1.0
ARG RUBY_SHA256=26d71377347b7d8c608b562684ebdcd052737586da1b0891c4766ec65a6be2d3
RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends \
      build-essential ca-certificates curl libffi-dev libgmp-dev libssl-dev libyaml-dev zlib1g-dev && \
    rm -rf /var/lib/apt/lists/*
WORKDIR /usr/src/ruby
RUN curl --fail --silent --show-error --location \
      "https://cache.ruby-lang.org/pub/ruby/${RUBY_VERSION%.*}/ruby-${RUBY_VERSION}.tar.gz" -o ruby.tar.gz && \
    echo "${RUBY_SHA256}  ruby.tar.gz" | sha256sum --check && \
    tar -xzf ruby.tar.gz --strip-components=1 && \
    ./configure --prefix=/usr/local --disable-install-doc --disable-yjit --disable-zjit && \
    make -j"$(nproc)" && make install

FROM debian:trixie-slim AS base
WORKDIR /rails
RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends \
      ca-certificates libffi8 libgmp10 libsqlite3-0 libssl3t64 libyaml-0-2 zlib1g && \
    rm -rf /var/lib/apt/lists/*
COPY --from=ruby-build /usr/local/ /usr/local/

ENV RAILS_ENV=production \
    BUNDLE_DEPLOYMENT=1 \
    BUNDLE_PATH=/usr/local/bundle \
    BUNDLE_WITHOUT=development:test

FROM base AS build
RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends \
      build-essential libgmp-dev libsqlite3-dev libssl-dev libyaml-dev pkg-config zlib1g-dev && \
    rm -rf /var/lib/apt/lists/*
COPY .ruby-version Gemfile Gemfile.lock ./
RUN bundle install && \
    rm -rf /usr/local/bundle/ruby/*/cache && \
    bundle exec bootsnap precompile -j 1 --gemfile
COPY . .
RUN bundle exec bootsnap precompile -j 1 app/ lib/ && \
    SECRET_KEY_BASE_DUMMY=1 bin/rails assets:precompile && \
    rm -f tmp/local_secret.txt

FROM base
RUN groupadd --system --gid 1000 rails && \
    useradd --uid 1000 --gid 1000 --create-home rails
COPY --from=build /usr/local/bundle /usr/local/bundle
COPY --from=build /rails /rails
RUN chown -R rails:rails log storage tmp
USER 1000:1000

EXPOSE 3000
ENTRYPOINT ["/rails/bin/docker-entrypoint"]
CMD ["./bin/rails", "server"]
